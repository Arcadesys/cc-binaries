#!/usr/bin/env python3
"""Turn requested YouTube links into Pine Tube video files (.tube) at home.

    python3 make_tube.py requests.txt              every link in the file
    python3 make_tube.py https://youtu.be/XXXX     one or more links (or search words)
    python3 make_tube.py --out ~/Desktop/tubes requests.txt

Needs ffmpeg and yt-dlp on this computer (brew install ffmpeg yt-dlp, or
pip install yt-dlp). Writes one NAME.tube per video into --out (default ./tubes).
Drag a .tube file onto the THEATER computer's screen in Minecraft and it shows up
in the list. Or: tube add FILE.

requests.txt is the list the THEATER computer saves (/pinetube/requests.txt). Get it
with  pastebin put /pinetube/requests.txt  on that computer, or from the world folder:
<world>/computercraft/computer/<id>/pinetube/requests.txt

For the pocket computer's Pine Tube (sound only), add --sound-only: no picture, so
about 2 minutes of sound fits in the default 700 KB (--max-kb 900 for 2.5 minutes).

A ComputerCraft computer has about 1 MB of disk, and Pine Tube itself uses about
150 KB, so each file is kept under --max-kb (default 700). Sound is 6 KB a second,
so it goes in only when it fits; then the frame rate drops (down to 4) until the
picture fits. Raise computer_space_limit in computercraft-server.toml for more.
"""
import argparse
import os
import re
import shutil
import sys
import tempfile
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'server'))
import pinetube_server as pt  # noqa: E402  (the converter: same frames and sound)


def convert(srv, q, w, h, fps):
    job = srv.load(q, w, h, fps)
    while not job.done:
        time.sleep(.2)
    if job.status != 'ready':
        raise RuntimeError(job.error)
    with open(job.video_path, 'rb') as f:
        video = f.read()
    with open(job.audio_path, 'rb') as f:
        sound = f.read()
    return job.title, job.frames, video, sound


def tube_bytes(title, w, h, fps, frames, video, sound):
    title = re.sub(r'[\r\n]+', ' ', title).strip()[:80]
    head = 'PINETUBE 1\n%d %d %d %d %d\n%s\n' % (w, h, fps, frames, len(sound), title)
    return head.encode('utf-8') + video + sound


def slug(title):
    s = re.sub(r'[^a-z0-9]+', '-', title.lower()).strip('-')
    return (s or 'video')[:40]


def make(srv, q, a):
    """Returns (path, note)."""
    budget = a.max_kb * 1024
    fps = a.fps
    if a.sound_only:
        # No picture: a tiny one is converted and dropped. Long songs are cut to fit.
        title, _, _, sound = convert(srv, q, 2, 2, 1)
        cut = max(0, budget - 200)
        note = 'sound only'
        if len(sound) > cut:
            note += ', cut to %d s to fit' % (cut // 6000)
            sound = sound[:cut]
        data = tube_bytes(title, 2, 2, 1, 0, b'', sound)
        path = os.path.join(a.out, slug(title) + '.tube')
        with open(path, 'wb') as f:
            f.write(data)
        return path, title, note, len(data)
    while True:
        title, frames, video, sound = convert(srv, q, a.w, a.h, fps)
        with_sound = tube_bytes(title, a.w, a.h, fps, frames, video, sound)
        if a.quiet:
            data, note = tube_bytes(title, a.w, a.h, fps, frames, video, b''), 'no sound (--quiet)'
        elif len(with_sound) <= budget:
            data, note = with_sound, 'with sound'
        else:
            data, note = tube_bytes(title, a.w, a.h, fps, frames, video, b''), 'no sound (too long to fit)'
        if len(data) <= budget or fps <= 4:
            break
        fps = max(4, fps - 2)
    if len(data) > budget:
        note += ', still %d KB: over --max-kb' % (len(data) // 1024)
    note += ', %d fps' % fps
    path = os.path.join(a.out, slug(title) + '.tube')
    with open(path, 'wb') as f:
        f.write(data)
    return path, title, note, len(data)


def main():
    ap = argparse.ArgumentParser(description='Make Pine Tube .tube files from YouTube links')
    ap.add_argument('items', nargs='+', help='requests.txt files, links, or search words')
    ap.add_argument('--out', default='tubes', help='folder for the .tube files (default ./tubes)')
    ap.add_argument('--max-kb', type=int, default=700, help='largest file to make (default 700)')
    ap.add_argument('--res', default='32x18', help='picture squares, WxH (default 32x18)')
    ap.add_argument('--fps', type=int, default=10, help='frames a second to start from (default 10)')
    ap.add_argument('--quiet', action='store_true', help='never include sound')
    ap.add_argument('--sound-only', action='store_true',
                    help='no picture: songs for the pocket computer (listen). 6 KB a second, cut at --max-kb')
    a = ap.parse_args()
    a.w, a.h = (int(x) for x in a.res.lower().split('x'))
    if not shutil.which('ffmpeg'):
        sys.exit('Needs ffmpeg: brew install ffmpeg (Mac) or apt install ffmpeg (Linux)')

    wanted = []
    for item in a.items:
        if os.path.isfile(item) and os.path.splitext(item)[1].lower() in ('.txt', ''):
            with open(item, encoding='utf-8', errors='replace') as f:
                wanted += [line.strip() for line in f if line.strip()]
        else:
            wanted.append(item)
    if not wanted:
        sys.exit('No links to make.')
    os.makedirs(a.out, exist_ok=True)
    cache = tempfile.mkdtemp()
    media = os.getcwd()   # video files here can be named instead of links
    srv = pt.Server(cache, media)
    made = 0
    try:
        for q in wanted:
            print('... ' + q)
            try:
                path, title, note, size = make(srv, q, a)
                made += 1
                print('    %s  (%s, %d KB)  %s' % (path, title, size // 1024, note))
            except Exception as e:  # keep going with the rest
                print('    could not make it: %s' % str(e).replace(' on the server', ''))
    finally:
        shutil.rmtree(cache, ignore_errors=True)
    where = 'pocket computer (Pine Tube in its apps)' if a.sound_only else 'THEATER computer'
    print('\n%d of %d made in %s. Drag them onto the %s.' % (made, len(wanted), a.out, where))


if __name__ == '__main__':
    main()
