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

When a scene starts, its name shows in giant letters for 4 seconds, then the picture fills
the screen.

## Install

On the computer next to the monitor, type:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/wallpapers/install.lua
```

It starts right away and again whenever the computer turns on. Add a scene name to the
end of that line (for example `city`) to always show that one scene.

## Using it

- **Tap the monitor** for the next scene. Scenes also change on their own every 90 seconds.
- On the computer: **Right** or **Space** for the next, **Left** for the one before,
  **1** to **6** to pick one, **Q** to stop.
- `wallpaper` plays them all. `wallpaper city` (or `wallpaper 2`) plays just one.
  `wallpaper --every 30` changes every 30 seconds. `wallpaper --no-names` never shows the
  name. `wallpaper --monitor monitor_3` picks a monitor (default: the biggest colour one).
  `wallpaper list` lists the scenes.

## Tests

From this folder: `lua5.4 tests/run.lua`. Add a folder name to also save screen dumps,
then turn them into pictures with `python3 ../cc-arcade/tools/screens/png.py FOLDER`.
These use a pretend monitor, not Minecraft, so frame rate on a real 8 x 6 wall is not
checked.
