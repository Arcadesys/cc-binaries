#!/usr/bin/env python3
"""Make test videos with ffmpeg and convert them with the real converter code.

    python3 tests/make_fixture.py OUT_DIR

Writes OUT_DIR/<name>/{info.json,video.bin,audio.dfpwm} for tests/run.lua.
Clips are drawn by ffmpeg itself (no downloads): a Mandelbrot zoom, colour test
bars, and a sunset gradient with a bouncing ball.
"""
import json, os, shutil, subprocess, sys, tempfile, time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'server'))
import pinetube_server as pt

CLIPS = {
    'mandel': ['-f', 'lavfi', '-i', 'mandelbrot=s=320x180:rate=25', '-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=48000'],
    'bars': ['-f', 'lavfi', '-i', 'testsrc2=s=320x180:rate=25', '-f', 'lavfi', '-i', 'sine=frequency=220:sample_rate=48000'],
    'sunset': ['-f', 'lavfi', '-i',
               "gradients=s=320x180:c0=0x1a0040:c1=0xff2bd6:c2=0xff8a1e:c3=0xffe940:n=4:speed=0.02:rate=25,"
               "drawbox=x='140+120*sin(t*2)':y='70+50*abs(cos(t*3))':w=40:h=40:color=0x23f2ff:t=fill",
               '-f', 'lavfi', '-i', 'sine=frequency=330:sample_rate=48000'],
}


def main():
    out = sys.argv[1]
    seconds = float(sys.argv[2]) if len(sys.argv) > 2 else 10
    media = tempfile.mkdtemp()
    cache = tempfile.mkdtemp()
    try:
        srv = pt.Server(cache, media)
        for name, src in CLIPS.items():
            path = os.path.join(media, name + '.mp4')
            subprocess.run(['ffmpeg', '-v', 'error', '-y', *src, '-t', str(seconds), '-c:v', 'libx264', '-pix_fmt', 'yuv420p',
                            '-c:a', 'aac', '-shortest', path], check=True)
            job = srv.load(name + '.mp4', 32, 18, 10)
            while not job.done:
                time.sleep(.1)
            assert job.status == 'ready', job.error
            d = os.path.join(out, name)
            os.makedirs(d, exist_ok=True)
            shutil.copy(job.video_path, os.path.join(d, 'video.bin'))
            shutil.copy(job.audio_path, os.path.join(d, 'audio.dfpwm'))
            with open(os.path.join(d, 'info.json'), 'w') as f:
                json.dump(job.info(), f)
            print(name, job.frames, 'frames')
    finally:
        shutil.rmtree(media, ignore_errors=True); shutil.rmtree(cache, ignore_errors=True)


if __name__ == '__main__':
    main()
