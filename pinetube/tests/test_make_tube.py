#!/usr/bin/env python3
"""Checks tools/make_tube.py on clips made by ffmpeg (no YouTube needed).

    python3 tests/test_make_tube.py
"""
import os, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, '..', 'tools', 'make_tube.py')
fails = 0


def check(ok, what):
    global fails
    print(('ok   ' if ok else 'FAIL ') + what)
    if not ok:
        fails += 1


def head(path):
    data = open(path, 'rb').read()
    tag, nums, title, rest = data.split(b'\n', 3)
    w, h, fps, frames, ab, *rate = (int(x) for x in nums.split())
    head.rate = rate[0] if rate else 48000
    return tag, w, h, fps, frames, ab, title.decode(), len(rest)


def run(tmp, *args):
    p = subprocess.run([sys.executable, TOOL, *args], cwd=tmp, capture_output=True, text=True)
    return p.stdout + p.stderr


def main():
    tmp = tempfile.mkdtemp()
    try:
        for name, secs in (('short', 10), ('long', 90)):
            subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'lavfi', '-i', 'testsrc2=s=320x180:rate=25',
                            '-f', 'lavfi', '-i', 'sine=frequency=220:sample_rate=48000', '-t', str(secs),
                            '-pix_fmt', 'yuv420p', '-shortest', os.path.join(tmp, name + '.mp4')], check=True)
        with open(os.path.join(tmp, 'requests.txt'), 'w') as f:
            f.write('short.mp4\nlong.mp4\n\n')
        out = run(tmp, 'requests.txt', '--max-kb', '200')
        check('2 of 2 made' in out, 'makes every line of requests.txt: ' + out.strip().splitlines()[-1])

        tag, w, h, fps, frames, ab, title, rest = head(os.path.join(tmp, 'tubes', 'short.tube'))
        fb = 13 * 3 + (w * h + 1) // 2
        check(tag == b'PINETUBE 1' and (w, h) == (32, 18), 'header: PINETUBE 1, 32 x 18')
        check(fps == 10 and frames == 100, 'a 10 second clip: 100 frames at 10 fps')
        check(abs(ab - 60000) < 500, 'short enough for sound: 10 seconds of DFPWM (%d bytes)' % ab)
        check(rest == frames * fb + ab, 'file length matches its header')
        check(title == 'short', 'title in the header')

        _, _, _, fps2, frames2, ab2, _, rest2 = head(os.path.join(tmp, 'tubes', 'long.tube'))
        check(ab2 == 0, 'too long for sound: the sound is left out')
        check(fps2 < 10 and rest2 + 40 <= 200 * 1024, 'and the frame rate drops until it fits (%d fps)' % fps2)

        out = run(tmp, 'long.mp4', '--max-kb', '400', '--out', 'lo')
        _, _, _, fps3, frames3, ab3, _, rest3 = head(os.path.join(tmp, 'lo', 'long.tube'))
        check(ab3 > 0 and head.rate < 48000 and rest3 + 40 <= 400 * 1024,
              'with a bit more room the sound goes in at a lower rate (%d Hz, %d fps)' % (head.rate, fps3))
        check(abs(ab3 - 90 * head.rate // 8) < 500, '... 90 seconds of it (%d bytes)' % ab3)

        out = run(tmp, 'short.mp4', '--quiet', '--out', 'q')
        check(head(os.path.join(tmp, 'q', 'short.tube'))[5] == 0, '--quiet leaves sound out')
        out = run(tmp, 'nothing.mp4')
        check('could not make it' in out and '0 of 1 made' in out, 'a bad link is reported, not fatal')
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    print('%d failed' % fails if fails else 'all passed')
    sys.exit(1 if fails else 0)


if __name__ == '__main__':
    main()
