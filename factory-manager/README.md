# Factory Manager

Shows your factory on a monitor: power, item storage, machines, and alerts.

- The monitor opens on a 3D view. Tap it to see big-text pages. Tap **3D** to go back.
- The computer's own screen lists the keys.
- Every status is spelled out in words (OK, LOW, FULL, BUSY, IDLE). Nothing depends on color alone.

## Install

On the computer, type:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/factory-manager/install.lua
```

It downloads 7 files (about 115K) into `/factory-manager` and starts right away. It also starts whenever the computer turns on. No reboot needed.

If an old ArcadeOS install is on the computer, the installer asks whether to remove it. Type `Y`. Your `/home` folder is kept.

If the computer already had a `startup.lua` from another program, it is saved as `startup.lua.bak`.

## What to connect

- **Advanced Monitor**, any size. A plain monitor works for the text pages, but the 3D view needs an Advanced Monitor.
- **RS Bridge** (Advanced Peripherals) for item storage. An ME Bridge works too.
- **Energy storage**: Mekanism induction matrix port, energy cubes, or any block that reports energy.
- **Machines**: Mekanism machines report whether they are working.

Put them next to the computer, or connect them with wired modems. Factory Manager finds them on its own.

## Keys on the computer

| Key | What it does |
| --- | --- |
| Left / Right | change page |
| Up / Down | scroll the item list |
| + or - | text size on the monitor |
| A | warn when an item runs low |
| D | stop all item warnings |
| R | refresh now |
| Q | quit |

After quitting, type `fm` to start it again.

## Starting over

- **Stop a program**: hold `Ctrl` + `T` for one second.
- **Restart the computer**: hold `Ctrl` + `R` for one second.
- **Turn it off**: hold `Ctrl` + `S` for one second.
- **Remove Factory Manager**: `rm /factory-manager` and `rm /startup.lua`.

## Settings

Saved in `/.factory-manager`: the watch list, text sizes, and which monitor to use (`monitor = "monitor_3"`). Other keys: `ignore` (peripheral names to leave out), `labels` (names to show instead), `lowPower` (warn below this fraction, default 0.2), `start = "text"` (open on the text pages), `clock24`.

## Tests

`python3 factory-manager/tests/ccsim.py` runs the checks on a simulated 1 MB CC:Tweaked computer (needs `pip install lupa` and a copy of the CC:Tweaked ROM; see the top of `ccsim.py`). It installs from this checkout, starts Factory Manager with a fake factory and monitor, and checks the 3D view, touch, the ArcadeOS cleanup and startup handling.
