# The casino host's voice

Short, crunchy DFPWM clips for CC:Tweaked speakers (6,000 bytes per second).
`casino/voice.lua` downloads a clip from this folder on GitHub the first time a
program needs it, then keeps it in `/.voice` on the computer when there is room.
The clips are not in `install.lua`, so the installer stays small.

- The script for every line is in `lines.json`.
- To add a line: generate it in the same ElevenLabs voice, then run
  `python3 cc-arcade/tools/voice/crunch.py take.mp3 cc-arcade/voice/host/<name>.dfpwm`
  and call `host:say('<name>')` from the program.
- Every line has five takes: `<name>.dfpwm` is take 1, then `<name>-2.dfpwm` up to
  `<name>-5.dfpwm`. The host picks one at random each time (never the same twice
  running). After adding or removing takes, run `python3 cc-arcade/tools/voice/takes.py`
  to update `casino/voicetakes.lua`, then `python3 cc-arcade/derby/tools/bundle.py`.
- To mute the host on one computer: `set casino.voice false`.
