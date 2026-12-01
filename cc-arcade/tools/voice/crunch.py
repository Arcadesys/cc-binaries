#!/usr/bin/env python3
"""Turn a voice clip (mp3/wav) into a crunchy, small DFPWM file for CC:Tweaked speakers.

The host's lo-fi sound: trim silence, phone-band EQ, hard compression, then a
sample-and-hold bit crusher (about 9.6 kHz, 6 bit), like an early-90s arcade sampler.
DFPWM is 1 bit per sample at 48 kHz, so every second is 6,000 bytes.

  python3 crunch.py in.mp3 out.dfpwm [--preview out.wav]

--preview decodes the DFPWM back to WAV, which is exactly what a speaker plays.
"""
import subprocess, sys

CRUNCH = ','.join([
    'silenceremove=start_periods=1:start_threshold=-45dB:stop_periods=-1:stop_duration=0.25:stop_threshold=-45dB',
    'highpass=f=220', 'lowpass=f=4200',
    'acompressor=threshold=-24dB:ratio=8:attack=2:release=60:makeup=8',
    'aresample=48000',
    'acrusher=bits=6:samples=5:mode=lin:mix=0.85',
    'alimiter=limit=0.9',
])

def run(*args):
    subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', *args], check=True)

def main(argv):
    src, out = argv[0], argv[1]
    run('-i', src, '-af', CRUNCH, '-ac', '1', '-ar', '48000', '-f', 'dfpwm', out)
    if '--preview' in argv:
        run('-f', 'dfpwm', '-ar', '48000', '-ac', '1', '-i', out, argv[argv.index('--preview') + 1])

if __name__ == '__main__':
    main(sys.argv[1:])
