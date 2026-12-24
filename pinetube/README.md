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
| 5 | `big` BIG SCREEN | No set: the picture fills the monitor, still drawn in 3D |
| 6 | `screen` FULL SCREEN | **Where every video starts.** No 3D at all: the video's own pixels drawn straight onto the monitor, the right shape, black bars at the edges. The most faithful picture |

The camera drifts slowly in the 3D views. In those, the video's title shows in big
letters at the top when it starts, and a view's name shows at the bottom for 3 seconds
when you change to it. FULL SCREEN shows only the picture.

## How it fits together

A ComputerCraft computer can't decode video, so the work happens at home:

1. **People ask.** On the THEATER computer, anyone can paste a YouTube link. It is
   saved to a list (`/pinetube/requests.txt`), not played.
2. **You make the videos.** Copy the list off the computer and run
   `tools/make_tube.py` on your own computer. It turns each link into a small
   `.tube` file: 32 x 18 squares, 10 frames a second, each frame with its own best 13
   colours, plus the sound when it fits.
3. **You drop them in.** Drag the `.tube` files onto the THEATER computer's screen in
   Minecraft. They show up in its list, and play with no network at all.

The player (`tube.lua`) recolours the squares of a Pine3D model every frame.

13 of the monitor's 16 colours go to the picture, changing every frame. The other 3
(black, gray and lightGray) belong to the 3D set, so seats and neon stay steady.

## Making videos at home

On your own computer, with ffmpeg and yt-dlp (`brew install ffmpeg yt-dlp` on a Mac):

```
python3 tools/make_tube.py requests.txt          # every link in the list
python3 tools/make_tube.py https://youtu.be/...  # or links straight away
```

It writes one `NAME.tube` per video into `./tubes` and says what each one got.

**Getting the requests list off the computer:** in Minecraft, `tube requests` shows
it, and `pastebin put /pinetube/requests.txt` uploads it and prints a code (open
`https://pastebin.com/CODE`). Or open the file in the world folder:
`<world>/computercraft/computer/<id>/pinetube/requests.txt`. `tube requests clear`
empties it once you're done.

**Size.** ComputerCraft refuses a dragged-in file over 512 KB (`upload_max_size`),
so each video is kept under 500 KB (`--max-kb`). A computer has about 1 MB of disk
and Pine Tube uses about 150 KB. The picture is about 3 KB a
second, the sound 6 KB a second at 48 kHz (about a minute fits). For longer videos
the sound is made at a lower rate (24, 16, then 12 kHz: 3, 2 and 1.5 KB a second,
duller but still there) and the frame rate drops (down to 4) until it fits; a
2-minute song comes out at 16 kHz and 6 fps. Only when even that is too big is the
sound left out. `--audio-rate 48000` keeps full sound or none. Lower-rate files need
this version of Pine Tube (and Listen) to play. For more room, raise
`upload_max_size` and `computer_space_limit` in `computercraft-server.toml` and pass a
bigger `--max-kb` (700 gives a 2-minute song 24 kHz sound and 8 fps).
`--quiet` never adds sound; `--res 48x27` makes a sharper, bigger file.

**Getting a video onto the computer:** drag the `.tube` file onto the computer's
screen (CC:Tweaked copies it in), and the theater moves it into its list. Or
`tube add FILE`, or `tube add https://...` for a file on the web.

## A live converter (optional)

`server/pinetube_server.py` plays links straight away instead of saving them, on a
computer with ffmpeg and yt-dlp that the Minecraft server can reach:

```
pip install yt-dlp
python3 server/pinetube_server.py  # listens on port 8460
```

With its address set (`tube server http://ADDRESS:8460`, or the installer's question),
links typed in the theater play live. CC:Tweaked blocks home-network addresses until
they are allowed in `computercraft-server.toml`:

```
[[http.rules]]
    host = "192.168.1.20"   # the converter's address
    action = "allow"
```

## Installing the player: the THEATER role

On the computer next to the monitor (speakers optional), run the main installer and
pick **6 THEATER**, or name it:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/install.lua theater
```

(`install tube` works too.) It asks for a live converter address: most people just
press **Enter**.

After that the computer starts in **theater mode** every time it boots. It lists the
videos on it, A to Z: **type a number** to play one on the biggest colour monitor.
**Paste a YouTube link** and it is saved as a request ("Saved your request."). When a
video ends or you press Q, the list comes back.

**For a back wall that plays one video forever:** `tube autoplay TITLE` (a video on
the computer) and reboot. Theater mode then loops that video instead of asking.
`tube autoplay off` goes back to asking.

## Using it

- `tube list` shows the videos; `tube 3` or `tube Fell in Love with a Girl` plays one.
- `tube ask LINK` saves a request; `tube requests` lists them.
- `tube add FILE` adds a video; `tube remove 3` deletes one.
- **Tap the monitor** for the next view. On the computer: **Right** or **Space** next,
  **Left** back, **1** to **6** pick a view, **Q** stop.
- Videos start on FULL SCREEN; `--view landscape` starts on another. `--every 30` changes view every 30 seconds.
- `--loop` plays again forever (good for a back wall). `--quiet` plays no sound.
- `--res 48x27` asks for more squares (sharper, slower). `--fps 8` fewer frames.
- `--chunky` uses bigger pixels (text scale 1): about 4 times less drawing.
- `--monitor monitor_3` picks the monitor (default: the biggest colour one).

Videos longer than 30 minutes are refused.

## Tests

```
python3 tests/make_fixture.py /tmp/pt      # makes 3 clips with ffmpeg and converts them
lua5.4 tests/run.lua /tmp/pt [SHOTS_DIR]
python3 tests/test_make_tube.py            # the home script on made-up clips
python3 ../cc-arcade/tools/screens/png.py SHOTS_DIR
```

These use a pretend monitor, speaker and converter, not Minecraft or YouTube. Drawing
one frame takes about 7 to 18 ms on a 164 x 81 pretend monitor in plain Lua (the sets
with seats and cars are the slow ones); the real frame rate in Minecraft is not checked.
