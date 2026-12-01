# Pine Tube

Play a YouTube video on a big Advanced Monitor, **redrawn as a 3D scene** with Pine3D,
with the sound on every attached speaker. Like YouCube, but the picture lives in a 3D
set instead of lying flat.

| # | View | What you see |
| --- | --- | --- |
| 1 | `theater` THEATER | A cinema screen in a gold frame between red curtains, rows of seats in front |
| 2 | `drivein` DRIVE-IN | The screen up on poles over a neon grid, parked cars facing it |
| 3 | `landscape` LANDSCAPE | The picture lies down like a map; its bright parts rise into hills |
| 4 | `cube` TV CUBE | A spinning box with the video on all four sides |
| 5 | `big` BIG SCREEN | No set: the picture fills the monitor. Easiest to watch |

The camera drifts slowly in every view. When a video starts its title shows in big
letters at the top; when the view changes its name shows at the bottom for 3 seconds.

## How it fits together

A ComputerCraft computer can't decode video, so two parts work together:

1. **The converter** (`server/pinetube_server.py`) runs on a real computer with
   `ffmpeg` and `yt-dlp`. It finds the video, shrinks it to 32 x 18 squares at 10 frames
   a second, gives each frame its own best 13 colours, and turns the sound into DFPWM
   (the speaker format). It starts sending after a second or two and keeps going while
   the video plays. About 9 KB a second in all.
2. **The player** (`tube.lua`) runs in Minecraft. It fetches frames and sound from the
   converter and recolours the squares of a Pine3D model every frame.

13 of the monitor's 16 colours go to the picture, changing every frame. The other 3
(black, gray and lightGray) belong to the 3D set, so seats and neon stay steady.

## Setting up the converter

On any computer the Minecraft server can reach (the server machine itself is easiest):

```
pip install yt-dlp          # and ffmpeg: brew install ffmpeg (Mac), apt install ffmpeg (Linux)
python3 pinetube_server.py  # listens on port 8460
```

When it starts it prints the line to copy:

```
  CONVERTER ADDRESS:  http://192.168.1.20:8460
```

`--port` changes the port. `--media FOLDER` lets computers also play your own video
files from that folder by name (`tube myclip.mp4`). Leave it running while people watch.

**CC:Tweaked blocks local addresses by default.** If the converter is on the same
machine or home network as the Minecraft server, allow it in
`config/computercraft-server.toml` (in the world's `serverconfig` folder), above the
`$private` deny rule, then restart the server:

```
[[http.rules]]
    host = "192.168.1.20"   # the converter's address (or 127.0.0.1)
    action = "allow"
```

## Installing the player: the THEATER role

On the computer next to the monitor (speakers optional), run the main installer and
pick **6 THEATER**, or name it:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/install.lua theater
```

(`install tube` works too.) It asks for the **converter address**: paste the one the
converter printed. Typing just `192.168.1.20:8460` is fine; it adds `http://`. It then
knocks on the converter and says **Found it.** or **Couldn't reach it** (the address
is saved either way, so you can start the converter later). Enter skips the question.

After that the computer starts in **theater mode** every time it boots: it asks
"What should we watch?" on the computer, plays it on the biggest colour monitor, and
asks again when the video ends or you press Q. Updates come in at each boot like every
other role.

**To change the converter address later:** type `install`, then pick
**SET CONVERTER ADDRESS** in the admin menu. Or type `tube server http://ADDRESS:8460`.

**For a back wall that plays one video forever:** `tube autoplay LINK` (or search
words) and reboot. Theater mode then loops that video instead of asking.
`tube autoplay off` goes back to asking.

## Using it

- `tube never gonna give you up` searches YouTube and plays the first hit.
- `tube https://youtu.be/...` plays a link.
- **Tap the monitor** for the next view. On the computer: **Right** or **Space** next,
  **Left** back, **1** to **5** pick a view, **Q** stop.
- `--view landscape` starts on one view. `--every 30` changes view every 30 seconds.
- `--loop` plays again forever (good for a back wall). `--quiet` plays no sound.
- `--res 48x27` asks for more squares (sharper, slower). `--fps 8` fewer frames.
- `--chunky` uses bigger pixels (text scale 1): about 4 times less drawing.
- `--monitor monitor_3` picks the monitor (default: the biggest colour one).

Videos longer than 30 minutes are refused. The converter keeps the last 12 videos, so
playing one again starts at once.

## Tests

```
python3 tests/make_fixture.py /tmp/pt      # makes 3 clips with ffmpeg and converts them
lua5.4 tests/run.lua /tmp/pt [SHOTS_DIR]
python3 ../cc-arcade/tools/screens/png.py SHOTS_DIR
```

These use a pretend monitor, speaker and converter, not Minecraft or YouTube. Drawing
one frame takes about 7 to 18 ms on a 164 x 81 pretend monitor in plain Lua (the sets
with seats and cars are the slow ones); the real frame rate in Minecraft is not checked.
