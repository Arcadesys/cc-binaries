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

Approval (on unless --open)
---------------------------
Players can't play just anything: they ask, and the owner approves.
/request?q=..                 ask for a video (link or search words). Text answer, one
                              line: "approved<TAB>title" or "requested<TAB>title" or
                              "error<TAB>why"
/library                      approved videos, one per line: "link<TAB>title"
/load?q=..                    only plays approved videos (and --media files); anything
                              else is filed as a request and refused with a message
/admin?key=..                 the owner's page: approve or turn down requests, remove
                              videos. The key is printed at start (cache/admin-key.txt).
                              Only on the admin port (--admin-port, default 8461), so
                              a tunnel to the main port never shows it

Network note: CC:Tweaked refuses private addresses (127.0.0.1, 192.168.x.x ...) until
you allow them in computercraft-server.toml. See ../README.md.
"""
import argparse
import hashlib
import html
import json
import os
import re
import secrets
import shutil
import socket
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, quote, urlparse

FRAME_PALETTE = 13           # colours per frame given to the picture
MAX_W, MAX_H = 96, 54        # biggest picture we will make
MAX_FPS = 20
MAX_SECONDS = 60 * 30        # refuse to convert more than 30 minutes
AUDIO_RATE = 48000
KEEP_JOBS = 12               # finished conversions kept on disk
MAX_PENDING = 50             # requests waiting for the owner


def yt_dlp_cmd():
    """yt-dlp, with Node as its JavaScript runtime when deno isn't installed
    (the RetroMachine Pi has Node)."""
    cmd = ['yt-dlp', '--no-playlist', '--no-warnings']
    if not shutil.which('deno') and shutil.which('node'):
        cmd += ['--js-runtimes', 'node']
    return cmd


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
    def __init__(self, root, q, w, h, fps, media):
        self.q, self.w, self.h, self.fps = q, w, h, fps
        self.id = hashlib.sha1(f'{q}|{w}|{h}|{fps}'.encode()).hexdigest()[:12]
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
                'palette': FRAME_PALETTE, 'audio_rate': AUDIO_RATE, 'audio_bytes': audio,
                'done': self.done, 'error': self.error}

    def source(self):
        """Returns (input for ffmpeg, title)."""
        q = self.q.strip()
        local = self.media and os.path.join(self.media, os.path.basename(q))
        if local and os.path.isfile(local):
            return local, os.path.splitext(os.path.basename(q))[0]
        if not shutil.which('yt-dlp'):
            raise RuntimeError('yt-dlp is not installed on the server')
        target = q if is_link(q) else 'ytsearch1:' + q
        # Smallest stream that has both picture and sound; we shrink it a lot anyway.
        cmd = yt_dlp_cmd() + ['-f', 'worst[vcodec!=none][acodec!=none]/worst',
               '--print', 'title', '--print', 'duration', '--print', 'url', '--', target]
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=90)
        lines = [x for x in out.stdout.splitlines() if x.strip()]
        if out.returncode != 0 or len(lines) < 3:
            raise RuntimeError('could not find that video: ' + (out.stderr.strip().splitlines() or ['?'])[-1][:120])
        title, duration, url = lines[0], lines[1], lines[2]
        try:
            if float(duration) > MAX_SECONDS:
                raise RuntimeError('video is longer than %d minutes' % (MAX_SECONDS // 60))
        except ValueError:
            pass
        return url, title

    def convert(self):
        try:
            src, title = self.source()
            self.title = title
            w, h, fps = self.w, self.h, self.fps
            vf = (f'fps={fps},scale={w}:{h}:force_original_aspect_ratio=decrease:flags=area,'
                  f'pad={w}:{h}:(ow-iw)/2:(oh-ih)/2:black,split[a][b];'
                  f'[a]palettegen=max_colors={FRAME_PALETTE}:reserve_transparent=0:stats_mode=single[p];'
                  f'[b][p]paletteuse=new=1:dither=none')
            cmd = ['ffmpeg', '-v', 'error', '-nostdin', '-t', str(MAX_SECONDS), '-i', src,
                   '-filter_complex', f'[0:v:0]{vf}[v]', '-map', '[v]', '-f', 'rawvideo', '-pix_fmt', 'rgb24', 'pipe:1',
                   '-map', '0:a:0?', '-ac', '1', '-ar', str(AUDIO_RATE), '-f', 'dfpwm', '-y', self.audio_path]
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


def look_up(q):
    """Ask yt-dlp what a link or search is, without converting it.
    Returns {key, title, url, duration}."""
    if not shutil.which('yt-dlp'):
        raise RuntimeError('yt-dlp is not installed on the server')
    target = q if is_link(q) else 'ytsearch1:' + q
    cmd = yt_dlp_cmd() + ['--skip-download', '--print', 'id', '--print', 'title', '--print', 'duration',
                          '--print', 'webpage_url', '--', target]
    out = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    lines = [x for x in out.stdout.splitlines() if x.strip()]
    if out.returncode != 0 or len(lines) < 4:
        raise RuntimeError('could not find that video: ' + (out.stderr.strip().splitlines() or ['?'])[-1][:120])
    try:
        duration = float(lines[2])
    except ValueError:
        duration = 0
    return {'key': lines[0], 'title': lines[1], 'duration': duration, 'url': lines[3]}


class Library:
    """Requested and approved videos, kept in library.json in the cache folder."""

    def __init__(self, root):
        self.path = os.path.join(root, 'library.json')
        self.lock = threading.Lock()
        self.pending, self.approved = [], []
        if os.path.exists(self.path):
            with open(self.path) as f:
                d = json.load(f)
            self.pending, self.approved = d.get('pending', []), d.get('approved', [])

    def save(self):
        tmp = self.path + '.tmp'
        with open(tmp, 'w') as f:
            json.dump({'pending': self.pending, 'approved': self.approved}, f, indent=1)
        os.replace(tmp, self.path)

    def find(self, q):
        """The approved video a /load or /request means: its link, id or exact title."""
        q = q.strip()
        for v in self.approved:
            if q in (v['url'], v['key']) or q.lower() == v['title'].lower():
                return v
        return None

    def ask(self, video):
        """File a request. Returns 'approved' or 'requested'."""
        with self.lock:
            if any(v['key'] == video['key'] for v in self.approved):
                return 'approved'
            if not any(v['key'] == video['key'] for v in self.pending):
                if len(self.pending) >= MAX_PENDING:
                    raise RuntimeError('too many requests waiting; ask again later')
                self.pending.append(dict(video, asked=time.strftime('%Y-%m-%d %H:%M')))
                self.save()
            return 'requested'

    def decide(self, key, what):
        with self.lock:
            hit = [v for v in self.pending if v['key'] == key]
            self.pending = [v for v in self.pending if v['key'] != key]
            if what == 'approve':
                for v in hit:
                    if not any(a['key'] == key for a in self.approved):
                        self.approved.append({k: v[k] for k in ('key', 'title', 'url', 'duration')})
            elif what == 'remove':
                self.approved = [v for v in self.approved if v['key'] != key]
            self.save()
            return hit[0] if hit else None


class Server:
    def __init__(self, root, media, open_mode=False):
        self.root, self.media = root, media
        self.open = open_mode
        self.jobs = {}
        self.lock = threading.Lock()
        os.makedirs(root, exist_ok=True)
        self.library = Library(root)
        key_path = os.path.join(root, 'admin-key.txt')
        if not os.path.exists(key_path):
            with open(key_path, 'w') as f:
                f.write(secrets.token_urlsafe(9))
        with open(key_path) as f:
            self.admin_key = f.read().strip()

    def is_media(self, q):
        local = self.media and os.path.join(self.media, os.path.basename(q.strip()))
        return bool(local and os.path.isfile(local))

    def allowed(self, q):
        """What /load may convert for q: the approved link, or q itself in open mode or
        for a --media file. Otherwise files a request and raises with a message."""
        if self.open or self.is_media(q):
            return q
        hit = self.library.find(q)
        if hit:
            return hit['url']
        video = look_up(q)
        if self.library.ask(video) == 'approved':
            return video['url']
        raise RuntimeError('Not approved yet. Asked the owner for "%s".' % video['title'][:60])

    def load(self, q, w, h, fps):
        w = max(4, min(MAX_W, w)); h = max(4, min(MAX_H, h)); fps = max(1, min(MAX_FPS, fps))
        key = (q, w, h, fps)
        with self.lock:
            job = self.jobs.get(key)
            if job is None or job.status == 'error':
                if job is not None:
                    shutil.rmtree(job.dir, ignore_errors=True)
                job = Job(self.root, q, w, h, fps, self.media)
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


def make_handler(server, admin=True):
    """admin=False: the public port (what a tunnel exposes) has no /admin page."""
    class Handler(BaseHTTPRequestHandler):
        def send(self, code, body, kind):
            self.send_response(code)
            self.send_header('Content-Type', kind)
            self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def json(self, obj, code=200):
            self.send(code, json.dumps(obj).encode(), 'application/json')

        def text(self, s):
            self.send(200, s.encode(), 'text/plain; charset=utf-8')

        def do_POST(self):
            """The admin page's buttons: key, do (approve, reject, remove), video."""
            if not admin or urlparse(self.path).path != '/admin':
                return self.json({'error': 'not found'}, 404)
            size = min(int(self.headers.get('Content-Length') or 0), 4096)
            form = {k: v[0] for k, v in parse_qs(self.rfile.read(size).decode(errors='replace')).items()}
            key = form.get('key', '')
            if not secrets.compare_digest(key, server.admin_key):
                return self.send(403, b'Wrong key.', 'text/plain')
            what, vid = form.get('do', ''), form.get('video', '')
            note = ''
            if what in ('approve', 'reject', 'remove'):
                hit = server.library.decide(vid, what)
                if what == 'approve' and hit:
                    server.load(hit['url'], 32, 18, 10)      # convert now so it starts fast
                    note = 'Approved: ' + hit['title']
                elif what == 'reject' and hit:
                    note = 'Turned down: ' + hit['title']
                elif what == 'remove':
                    note = 'Removed.'
            self.send_response(303)
            self.send_header('Location', '/admin?key=%s&note=%s' % (quote(key), quote(note)))
            self.send_header('Content-Length', '0')
            self.end_headers()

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
                try:
                    q = server.allowed(q)
                except Exception as e:
                    return self.json({'status': 'error', 'error': str(e), 'done': True})
                return self.json(server.load(q, num('w', 32), num('h', 18), num('fps', 10)).info())
            if url.path == '/request':
                q = qs.get('q', '').strip()
                try:
                    if not q:
                        raise RuntimeError('say what to ask for: a YouTube link or search words')
                    if server.open:
                        return self.text('approved\t' + q)
                    hit = server.library.find(q)
                    video = hit or look_up(q)
                    return self.text(server.library.ask(video) + '\t' + video['title'])
                except Exception as e:
                    return self.text('error\t' + str(e).replace('\n', ' '))
            if url.path == '/library':
                return self.text(''.join('%s\t%s\n' % (v['url'], v['title'].replace('\t', ' '))
                                         for v in server.library.approved))
            if url.path == '/admin' and admin:
                if not secrets.compare_digest(qs.get('key', ''), server.admin_key):
                    return self.send(403, b'Wrong or missing key. It is in the converter cache folder: admin-key.txt',
                                     'text/plain; charset=utf-8')
                return self.send(200, admin_page(server, qs.get('note', '')).encode(), 'text/html; charset=utf-8')
            job = server.find(qs.get('id', ''))
            if url.path == '/' or url.path == '/health':
                return self.json({'pinetube': 1, 'yt_dlp': bool(shutil.which('yt-dlp')), 'approval': not server.open})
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


ADMIN_STYLE = """
body{background:#000;color:#fff;font:28px/1.4 system-ui,sans-serif;margin:0;padding:24px;max-width:900px}
h1{font-size:44px;margin:0 0 8px;color:#ffe940} h2{font-size:34px;margin:32px 0 8px;color:#ffe940}
.note{background:#ffe940;color:#000;padding:12px 16px;font-weight:700;border-radius:8px}
.card{border:3px solid #fff;border-radius:12px;padding:16px;margin:12px 0}
.title{font-size:32px;font-weight:700} .meta{color:#ddd;font-size:24px}
a{color:#7fd8ff} form{display:inline}
button{font:700 30px system-ui,sans-serif;padding:14px 28px;margin:12px 12px 0 0;border-radius:10px;border:3px solid #fff;cursor:pointer}
.yes{background:#0a0;color:#fff} .no{background:#fff;color:#000}
"""


def admin_page(server, note):
    lib, key = server.library, html.escape(server.admin_key)

    def minutes(v):
        d = int(v.get('duration') or 0)
        return '%d:%02d' % (d // 60, d % 60)

    def card(v, buttons):
        title, url = html.escape(v['title']), html.escape(v['url'])
        btns = ''.join('<form method="post" action="/admin"><input type="hidden" name="key" value="%s">'
                       '<input type="hidden" name="do" value="%s"><input type="hidden" name="video" value="%s">'
                       '<button class="%s">%s</button></form>' % (key, do, html.escape(v['key']), cls, label)
                       for do, label, cls in buttons)
        when = (' &middot; asked ' + html.escape(v['asked'])) if v.get('asked') else ''
        return ('<div class="card"><div class="title">%s</div><div class="meta">%s%s &middot; '
                '<a href="%s" target="_blank" rel="noopener">watch on YouTube</a></div>%s</div>'
                % (title, minutes(v), when, url, btns))
    parts = ['<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width">',
             '<title>Pine Tube requests</title><style>%s</style>' % ADMIN_STYLE, '<h1>Pine Tube requests</h1>']
    if note:
        parts.append('<p class="note">%s</p>' % html.escape(note))
    parts.append('<h2>Waiting for you (%d)</h2>' % len(lib.pending))
    parts += [card(v, [('approve', 'APPROVE', 'yes'), ('reject', 'TURN DOWN', 'no')]) for v in lib.pending] \
        or ['<p>Nothing waiting.</p>']
    parts.append('<h2>Approved (%d)</h2>' % len(lib.approved))
    parts += [card(v, [('remove', 'REMOVE', 'no')]) for v in reversed(lib.approved)] or ['<p>None yet.</p>']
    return ''.join(parts)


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
    ap.add_argument('--open', action='store_true', help='play anything asked for, no approval needed')
    ap.add_argument('--name', default=None, help='address to print instead of the LAN IP, like house.local')
    ap.add_argument('--admin-port', type=int, default=8461,
                    help='port of the approval page, kept off the main port (0: on the main port)')
    a = ap.parse_args()
    if not shutil.which('ffmpeg'):
        sys.exit('Pine Tube needs ffmpeg on the PATH.')
    if not shutil.which('yt-dlp'):
        print('Note: yt-dlp is not installed, so only files in --media can play. pip install yt-dlp')
    srv = Server(a.cache, a.media, a.open)
    print(f'Pine Tube converter on http://{a.host}:{a.port}/  (cache: {a.cache})')
    address = f'http://{a.name or (lan_address() if a.host in ("0.0.0.0", "") else a.host)}:{a.port}'
    print()
    print('  CONVERTER ADDRESS:  ' + address)
    if not a.open:
        admin_at = address if not a.admin_port else address.rsplit(':', 1)[0] + ':' + str(a.admin_port)
        print('  APPROVE REQUESTS:   ' + admin_at + '/admin?key=' + srv.admin_key)
    print()
    print('  Give that address to the THEATER computer in Minecraft: the installer asks')
    print('  for it, or type  tube server ' + address)
    print('  Same machine as the Minecraft server? http://127.0.0.1:' + str(a.port) + ' also works,')
    print('  once config/computercraft-server.toml allows it (see README.md).')
    print()
    if a.admin_port and not a.open:
        admin_httpd = ThreadingHTTPServer((a.host, a.admin_port), make_handler(srv, admin=True))
        threading.Thread(target=admin_httpd.serve_forever, daemon=True).start()
    ThreadingHTTPServer((a.host, a.port), make_handler(srv, admin=not a.admin_port)).serve_forever()


if __name__ == '__main__':
    main()
