# Pine Wallpapers

Looping 3D scenes for a big Advanced Monitor, drawn with Pine3D. Made for the back wall
of the casino: up to 8 x 6 monitors, pure decoration, no game attached.

Every scene is big, bold shapes in bright colours on black, with nothing that depends on
small detail. Each scene sets its own colours on the monitor while it plays and puts the
normal colours back when you stop it.

| # | Name | What you see |
| --- | --- | --- |
| 1 | `sunset` SUNSET DRIVE | Synthwave: a striped sun setting behind neon mountains, a pink grid road racing at you |
| 2 | `city` NEON CITY | *Hackers*-style flight down an avenue of black towers traced in neon, light trails zooming past |
| 3 | `dice` HIGH ROLLER | Two giant red dice tumbling over a green felt table, cards and casino chips circling |
| 4 | `tunnel` DATA TUNNEL | A twisting tunnel of neon rings, data blocks rushing at you |
| 5 | `sevens` LUCKY SEVENS | Three giant red 7s spinning like slot reels, a purple sunburst, gold coins floating up |
| 6 | `warp` WARP SPEED | Starlight streaking past at hyperspace speed, big neon hoops flying through |
| 7 | `discoball` DISCO BALL | A giant mirror ball over a lit dance floor, coloured beams sweeping out of it |
| 8 | `eq` BASS DROP | A giant 3D equaliser: columns of blocks jumping to the beat, white caps falling back |
| 9 | `lasers` LASER SHOW | Green, pink and blue laser fans sweeping over a bobbing crowd |
| 10 | `roulette` ROULETTE | A roulette wheel turning; the ball circles, drops into a pocket and rides round |

Scenes play in a **shuffled order**, and each time a scene comes up it gets a **random
look**: its colours turned round the colour wheel (about a third of the time it keeps its
own), the scenery placed differently, a slightly different speed, and a different starting
point in its loop. `--plain` keeps every scene's own look; `--in-order` plays them in order.

When a scene starts, its name shows in giant letters for 4 seconds, then the picture fills
the screen.

## Install

On the computer next to the monitor, type:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/wallpapers/install.lua
```

It starts right away and again whenever the computer turns on. Add a scene name to the
end of that line (for example `city`) to always show that one scene.

## Disco mode (two or more walls)

```
wallpaper disco
```

Uses every colour monitor attached to the computer (up to 4, biggest first), one scene
per wall. All walls change scene together and never show the same scene side by side.
The colours slowly turn round the colour wheel and pulse on a beat (120 a minute, every
fourth bar a little harder). To install straight into disco mode, add `disco` to the end
of the install line.

It is made to be comfortable to look at: the beat is capped at 150 a minute (2.5 pulses a
second, under the 3 flashes a second limit for flashing pictures), the pulses only dim the
bright colours to 72% and back, black stays black, and nothing ever flashes white.

- `--bpm 128` sets the beat (60 to 150).
- `--monitor monitor_3,monitor_4` picks which monitors, in order left to right.
- `--chunky` uses text scale 1: bigger pixels and about 4 times less drawing, if two big
  walls run slowly.
- Two computers, one wall each: run `wallpaper disco --sync` on the first and
  `wallpaper disco --sync --wall 2` on the second. Scenes and the beat then come from the
  clock, so both change together without any cable or modem. (Tapping one wall skips only
  that computer ahead until the next change.)

With two walls on one computer, the colours update on both every tick but the pictures
take turns being redrawn, so the beat stays smooth while each picture moves at about half
the frame rate of a single wall.

## Using it

- **Tap the monitor** for the next scene. Scenes also change on their own every 90 seconds.
- On the computer: **Right** or **Space** for the next, **Left** for the one before,
  **1** to **9** (and **0** for 10) to pick one, **Q** to stop.
- `wallpaper` plays them all, shuffled. `wallpaper city` (or `wallpaper 2`) plays just one.
  `wallpaper --every 30` changes every 30 seconds. `wallpaper --no-names` never shows the
  name. `wallpaper --monitor monitor_3` picks a monitor (default: the biggest colour one).
  `wallpaper list` lists the scenes.

## Tests

From this folder: `lua5.4 tests/run.lua`. Add a folder name to also save screen dumps,
then turn them into pictures with `python3 ../cc-arcade/tools/screens/png.py FOLDER`.
These use a pretend monitor, not Minecraft, so frame rate on a real 8 x 6 wall is not
checked. The tests print a rough drawing time per scene, useful only to compare scenes.
