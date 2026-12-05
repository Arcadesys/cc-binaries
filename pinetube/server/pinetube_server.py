#!/usr/bin/env python3
"""Pine Tube converter: turns a YouTube video (or any video ffmpeg can read) into
tiny 16-colour frames and DFPWM sound that a ComputerCraft computer can stream and
redraw as a Pine3D scene.

    python3 pinetube_server.py                     listen on 0.0.0.0:8460
    python3 pinetube_server.py --port 9000 --media ~/videos

Needs ffmpeg on the PATH, and yt-dlp for YouTube links and searches
(pip install yt-dlp). No other Python packages.

How it works
------------
A CC computer calls  GET /load?q=<link or search words>&w=32&h=18&fps=10
The server asks yt-dlp for a direct, low-quality stream address, then ONE ffmpeg
process reads it and writes two things as fast as it can:
  * video: scaled to w x h (black bars keep the shape), each frame reduced to its own
    13 best colours (ffmpeg palettegen/paletteuse, one palette per frame), and
  * sound: 48 kHz mono DFPWM, the format CC:Tweaked speakers play.
The computer can start playing after a second or two; it keeps asking for more while
the conversion runs ahead.

Only 13 colours go to the picture: the other 3 of the computer's 16 stay free for the
3D set around it (black, and two "house" colours each view picks).

HTTP API (all GET, all small)
-----------------------------
/load?q=..&w=..&h=..&fps=..   start (or reuse) a conversion. JSON:
                              {id,status,title,w,h,fps,frames,audio_bytes,done,error}
/info?id=..                   the same JSON, to poll progress
/frames?id=..&from=N&count=M  frames N .. N+M-1 that are ready, back to back (binary).
                              Frame N starts at byte (N * frame_bytes) of the stream.
/audio?id=..&from=B&len=L     DFPWM bytes B .. B+L-1 that are ready (binary)

One frame is FRAME_PALETTE (13) colours x 3 bytes (R, G, B), then w*h colour numbers
(0..12) packed two to a byte, high half first, rows top to bottom. So a 32 x 18 frame
is 39 + 288 = 327 bytes; 10 frames a second is about 3 KB/s, and sound is 6 KB/s.

Network note: CC:Tweaked refuses private addresses (127.0.0.1, 192.168.x.x ...) until
you allow them in computercraft-server.toml. See ../README.md.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

FRAME_PALETTE = 13           # colours per frame given to the picture
MAX_W, MAX_H = 96, 54        # biggest picture we will make
MAX_FPS = 20
MAX_SECONDS = 60 * 30        # refuse to convert more than 30 minutes
AUDIO_RATE = 48000
AUDIO_RATES = (48000, 24000, 16000, 12000)  # lower rates: the computer stretches them back to 48 kHz
KEEP_JOBS = 12               # finished conversions kept on disk


def frame_bytes(w, h):
    return FRAME_PALETTE * 3 + (w * h + 1) // 2


def pack_frame(rgb, w, h):
    """rgb: bytes of w*h*3 (already reduced to <= FRAME_PALETTE colours by ffmpeg).
    Returns one packed frame. Colours past the 13th (should not happen) map to the
    nearest kept one."""
    colours = {}
    order = []
    idx = bytearray(w * h)
    for i in range(w * h):
        c = rgb[i * 3:i * 3 + 3]
        n = colours.get(c)
        if n is None:
            if len(order) < FRAME_PALETTE:
                n = len(order)
                order.append(c)
            else:
                n = min(range(len(order)), key=lambda k: sum((order[k][j] - c[j]) ** 2 for j in range(3)))
            colours[c] = n
        idx[i] = n
    # Darkest colour first: the view uses colour 0 for "off" bits of the set.
    perm = sorted(range(len(order)), key=lambda k: sum(order[k]))
    remap = {old: new for new, old in enumerate(perm)}
    pal = bytearray(FRAME_PALETTE * 3)
    for new, old in enumerate(perm):
        pal[new * 3:new * 3 + 3] = order[old]
    out = bytearray(pal)
    for i in range(0, w * h, 2):
        a = remap[idx[i]]
        b = remap[idx[i + 1]] if i + 1 < w * h else 0
        out.append(a * 16 + b)
    return bytes(out)


def is_link(q):
    return re.match(r'^https?://', q) is not None


class Job:
    def __init__(self, root, q, w, h, fps, media, audio_rate=AUDIO_RATE):
        self.q, self.w, self.h, self.fps, self.audio_rate = q, w, h, fps, audio_rate
        key = f'{q}|{w}|{h}|{fps}' + ('' if audio_rate == AUDIO_RATE else f'|{audio_rate}')
        self.id = hashlib.sha1(key.encode()).hexdigest()[:12]
        self.dir = os.path.join(root, self.id)
        self.media = media
        self.title = q
        self.status = 'working'
        self.error = None
        self.frames = 0
        self.done = False
        self.touched = time.time()
        self.lock = threading.Lock()
        os.makedirs(self.dir, exist_ok=True)
        self.video_path = os.path.join(self.dir, 'video.bin')
        self.audio_path = os.path.join(self.dir, 'audio.dfpwm')
        meta = os.path.join(self.dir, 'meta.json')
        if os.path.exists(meta):
            with open(meta) as f:
                m = json.load(f)
            self.title, self.frames, self.done, self.status = m['title'], m['frames'], True, 'ready'
        else:
            threading.Thread(target=self.convert, daemon=True).start()

    def info(self):
        self.touched = time.time()
        audio = os.path.getsize(self.audio_path) if os.path.exists(self.audio_path) else 0
        return {'id': self.id, 'status': self.status, 'title': self.title, 'w': self.w, 'h': self.h,
                'fps': self.fps, 'frames': self.frames, 'frame_bytes': frame_bytes(self.w, self.h),
                'palette': FRAME_PALETTE, 'audio_rate': self.audio_rate, 'audio_bytes': audio,
                'done': self.done, 'error': self.error}

    def source(self):
        """Returns (ffmpeg input arguments, title). A YouTube video can come as one
        stream, or as separate picture and sound streams (then sound is input 1)."""
        q = self.q.strip()
        local = self.media and os.path.join(self.media, os.path.basename(q))
        if local and os.path.isfile(local):
            return ['-i', local], os.path.splitext(os.path.basename(q))[0]
        if not shutil.which('yt-dlp'):
            raise RuntimeError('yt-dlp is not installed on the server')
        target = q if is_link(q) else 'ytsearch1:' + q
        # Smallest stream with both picture and sound; many videos no longer have one,
        # so else the smallest picture-only plus sound-only pair. We shrink it a lot anyway.
        cmd = ['yt-dlp', '--no-playlist', '--no-warnings', '-f',
               'worst[vcodec!=none][acodec!=none]/wv*+wa/worst', '-j', '--', target]
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=90)
        try:
            info = json.loads(out.stdout.strip().splitlines()[-1])
        except (ValueError, IndexError):
            info = None
        if out.returncode != 0 or not info:
            raise RuntimeError('could not find that video: ' + (out.stderr.strip().splitlines() or ['?'])[-1][:120])
        if float(info.get('duration') or 0) > MAX_SECONDS:
            raise RuntimeError('video is longer than %d minutes' % (MAX_SECONDS // 60))
        args = []
        for f in info.get('requested_formats') or [info]:
            head = ''.join('%s: %s\r\n' % kv for kv in (f.get('http_headers') or {}).items())
            args += (['-headers', head] if head else []) + ['-i', f['url']]
        return args, info.get('title') or q

    def convert(self):
        try:
            inputs, title = self.source()
            self.title = title
            w, h, fps = self.w, self.h, self.fps
            vf = (f'fps={fps},scale={w}:{h}:force_original_aspect_ratio=decrease:flags=area,'
                  f'pad={w}:{h}:(ow-iw)/2:(oh-ih)/2:black,split[a][b];'
                  f'[a]palettegen=max_colors={FRAME_PALETTE}:reserve_transparent=0:stats_mode=single[p];'
                  f'[b][p]paletteuse=new=1:dither=none')
            sound = '1:a:0?' if inputs.count('-i') > 1 else '0:a:0?'
            cmd = ['ffmpeg', '-v', 'error', '-nostdin', '-t', str(MAX_SECONDS)] + inputs + [
                   '-filter_complex', f'[0:v:0]{vf}[v]', '-map', '[v]', '-f', 'rawvideo', '-pix_fmt', 'rgb24', 'pipe:1',
                   '-map', sound, '-ac', '1', '-ar', str(self.audio_rate), '-f', 'dfpwm', '-y', self.audio_path]
            p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            size = w * h * 3
            with open(self.video_path, 'wb') as out:
                while True:
                    raw = p.stdout.read(size)
                    if len(raw) < size:
                        break
                    out.write(pack_frame(raw, w, h))
                    out.flush()
                    with self.lock:
                        self.frames += 1
            err = p.stderr.read().decode(errors='replace')
            if p.wait() != 0 and self.frames == 0:
                raise RuntimeError('ffmpeg failed: ' + err.strip()[-200:])
            if not os.path.exists(self.audio_path):
                open(self.audio_path, 'wb').close()
            with open(os.path.join(self.dir, 'meta.json'), 'w') as f:
                json.dump({'title': self.title, 'frames': self.frames}, f)
            self.status, self.done = 'ready', True
        except Exception as e:  # report any failure to the computer
            self.status, self.error, self.done = 'error', str(e), True

    def read(self, path, start, length):
        if start < 0 or length <= 0 or not os.path.exists(path):
            return b''
        with open(path, 'rb') as f:
            f.seek(start)
            return f.read(length)


class Server:
    def __init__(self, root, media):
        self.root, self.media = root, media
        self.jobs = {}
        self.lock = threading.Lock()
        os.makedirs(root, exist_ok=True)

    def load(self, q, w, h, fps, audio_rate=AUDIO_RATE):
        w = max(4, min(MAX_W, w)); h = max(4, min(MAX_H, h)); fps = max(1, min(MAX_FPS, fps))
        if audio_rate not in AUDIO_RATES:
            audio_rate = AUDIO_RATE
        key = (q, w, h, fps, audio_rate)
        with self.lock:
            job = self.jobs.get(key)
            if job is None or job.status == 'error':
                if job is not None:
                    shutil.rmtree(job.dir, ignore_errors=True)
                job = Job(self.root, q, w, h, fps, self.media, audio_rate)
                self.jobs[key] = job
                self.tidy()
            return job

    def find(self, id):
        for job in self.jobs.values():
            if job.id == id:
                return job
        return None

    def tidy(self):
        done = sorted((j for j in self.jobs.values() if j.done), key=lambda j: j.touched)
        while len(done) > KEEP_JOBS:
            j = done.pop(0)
            shutil.rmtree(j.dir, ignore_errors=True)
            self.jobs = {k: v for k, v in self.jobs.items() if v is not j}


def make_handler(server):
    class Handler(BaseHTTPRequestHandler):
        def send(self, code, body, kind):
            self.send_response(code)
            self.send_header('Content-Type', kind)
            self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def json(self, obj, code=200):
            self.send(code, json.dumps(obj).encode(), 'application/json')

        def log_message(self, fmt, *args):
            sys.stderr.write('[pinetube] ' + (fmt % args) + '\n')

        def do_GET(self):
            url = urlparse(self.path)
            qs = {k: v[0] for k, v in parse_qs(url.query).items()}

            def num(name, default):
                try:
                    return int(qs.get(name, default))
                except ValueError:
                    return default
            if url.path == '/load':
                q = qs.get('q', '').strip()
                if not q:
                    return self.json({'error': 'say what to play: /load?q=LINK or search words'}, 400)
                return self.json(server.load(q, num('w', 32), num('h', 18), num('fps', 10)).info())
            job = server.find(qs.get('id', ''))
            if url.path == '/' or url.path == '/health':
                return self.json({'pinetube': 1, 'yt_dlp': bool(shutil.which('yt-dlp'))})
            if job is None:
                return self.json({'error': 'unknown id'}, 404)
            if url.path == '/info':
                return self.json(job.info())
            if url.path == '/frames':
                fb = frame_bytes(job.w, job.h)
                start = max(0, num('from', 0))
                count = max(0, min(200, num('count', 20), job.frames - start))
                return self.send(200, job.read(job.video_path, start * fb, count * fb), 'application/octet-stream')
            if url.path == '/audio':
                return self.send(200, job.read(job.audio_path, max(0, num('from', 0)), min(64 * 1024, num('len', 6000))),
                                 'application/octet-stream')
            return self.json({'error': 'not found'}, 404)
    return Handler


def lan_address():
    """This machine's address on the local network (no packet is sent)."""
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(('10.255.255.255', 1))
        return s.getsockname()[0]
    except OSError:
        return '127.0.0.1'
    finally:
        s.close()


def main():
    ap = argparse.ArgumentParser(description='Pine Tube converter for ComputerCraft')
    ap.add_argument('--host', default='0.0.0.0')
    ap.add_argument('--port', type=int, default=8460)
    ap.add_argument('--cache', default=os.path.join(os.path.dirname(os.path.abspath(__file__)), 'cache'))
    ap.add_argument('--media', default=None, help='folder of your own video files the computers may play by name')
    a = ap.parse_args()
    if not shutil.which('ffmpeg'):
        sys.exit('Pine Tube needs ffmpeg on the PATH.')
    if not shutil.which('yt-dlp'):
        print('Note: yt-dlp is not installed, so only files in --media can play. pip install yt-dlp')
    srv = Server(a.cache, a.media)
    print(f'Pine Tube converter on http://{a.host}:{a.port}/  (cache: {a.cache})')
    address = f'http://{lan_address() if a.host in ("0.0.0.0", "") else a.host}:{a.port}'
    print()
    print('  CONVERTER ADDRESS:  ' + address)
    print()
    print('  Give that address to the THEATER computer in Minecraft: the installer asks')
    print('  for it, or type  tube server ' + address)
    print('  Same machine as the Minecraft server? http://127.0.0.1:' + str(a.port) + ' also works,')
    print('  once config/computercraft-server.toml allows it (see README.md).')
    print()
    ThreadingHTTPServer((a.host, a.port), make_handler(srv)).serve_forever()


if __name__ == '__main__':
    main()
