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

## The converter on the RetroMachine Pi (the default)

Pine Tube uses **`https://pinetube.vercel.app`** unless told otherwise. That is only a
front door ([vercel/](vercel/README.md), no code, no function time): it passes Pine
Tube's requests through the Pi's tunnel to the converter on the RetroMachine Pi, which
does all the work.

```
ComputerCraft  ->  pinetube.vercel.app  ->  Pi's tunnel (Tailscale Funnel)  ->  converter on the Pi
```

To set up the Pi (or update it), run this **on the Pi**:

```
curl -fsSL https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/pinetube/server/setup-pi.sh | bash
```

It installs ffmpeg if needed, puts the converter and its own yt-dlp in `~/pinetube`,
and adds a `pinetube` service that starts on boot. The service runs at low priority
so games stay smooth, updates yt-dlp each time it starts, and restarts once a week.
At the end it prints two lines:

```
  CONVERTER:          http://localhost:8460 on this Pi
  APPROVE REQUESTS:   http://house.local:8461/admin?key=...
```

**Bookmark the approval page.** Players can't play just anything: they ask for a video
in Minecraft, it shows up on that page, and only the ones you **APPROVE** play.
**TURN DOWN** drops a request; **REMOVE** takes an approved video away. Approving
starts converting it, so it plays at once later. The key is in
`~/pinetube/cache/admin-key.txt` if you lose the link. The page is on its own port
(8461), so it only answers on your home network.

**The tunnel.** If the Pi has Tailscale, the setup opens a Funnel to port 8460 (never
8461) and prints its public address. Put that address in `vercel/vercel.json`. Any
other tunnel works too: point it at `http://localhost:8460`.

**To skip Vercel with a Minecraft server on the home network:** use
`tube server http://house.local:8460`. CC:Tweaked blocks home-network addresses by
default. Allow the Pi in the world's
`serverconfig/computercraft-server.toml`, above the `$private` deny rule, then restart
the Minecraft server (the setup prints the Pi's IP for this):

```
[[http.rules]]
    host = "192.168.86.36"   # the Pi's address
    action = "allow"
```

The Minecraft server also has to be able to find `house.local`. If it can't (a
hosted server, or a machine without mDNS), point the computers at the Pi's IP or a
public address instead: `tube server http://ADDRESS:8460`.

### Another converter, or no approval

`server/pinetube_server.py` runs on any computer with Python 3, ffmpeg and yt-dlp:

```
pip install yt-dlp          # and ffmpeg: brew install ffmpeg (Mac), apt install ffmpeg (Linux)
python3 pinetube_server.py  # listens on port 8460
```

`--port` changes the port. `--name house.local` sets the address it prints.
`--media FOLDER` lets computers also play your own video files from that folder by
name (`tube myclip.mp4`); those need no approval. `--open` turns approval off: every
link or search plays, like before.

## Installing the player: the THEATER role

On the computer next to the monitor (speakers optional), run the main installer and
pick **6 THEATER**, or name it:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/install.lua theater
```

(`install tube` works too.) It asks for a **converter address**: press **Enter** to use
the RetroMachine Pi. To use another converter, type its address. Typing just
`192.168.1.20:8460` is fine; it adds `http://`. It then knocks on the converter and
says **Found it.** or **Couldn't reach it** (the address is saved either way).

After that the computer starts in **theater mode** every time it boots. It lists the
approved videos, newest first: **type a number** to watch one on the biggest colour
monitor. **Paste a YouTube link** (or search words) to ask for a new one; it says
"Asked for: TITLE" and the video shows up in the list once you approve it. When the
video ends or you press Q, it shows the list again. Updates come in at each boot like
every other role.

**To change the converter address later:** type `install`, then pick
**SET CONVERTER ADDRESS** in the admin menu (type `default` there to go back to the
Vercel front door). Or type `tube server http://ADDRESS:8460`, and
`tube server default` to go back.

**For a back wall that plays one video forever:** `tube autoplay LINK` (or search
words) and reboot. Theater mode then loops that video instead of asking.
`tube autoplay off` goes back to asking.

## Using it

- `tube https://youtu.be/...` plays a link, once it is approved. Not approved yet? It
  asks for it and says so.
- `tube never gonna give you up` does the same with the first search hit.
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
python3 tests/test_approval.py             # requests, the approval page, the library
python3 ../cc-arcade/tools/screens/png.py SHOTS_DIR
```

These use a pretend monitor, speaker and converter, not Minecraft or YouTube. Drawing
one frame takes about 7 to 18 ms on a 164 x 81 pretend monitor in plain Lua (the sets
with seats and cars are the slow ones); the real frame rate in Minecraft is not checked.
