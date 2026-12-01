# Factory Manager

Shows your factory on a monitor: power, item storage, machines, and alerts.

- The monitor opens on the **Storage Vault**: your Refined Storage as a neon 3D city, in the style of the movie *Hackers*. It is the same show as the standalone [Storage Vault](../storage-vault/README.md) app. Tap the picture for the next camera shot. Tap the gray bottom row for the big-text pages.
- The **3D** page shows the whole factory: power, storage and machines. Tap it for the big-text pages.
- **Do you have...?** Tap the yellow **FIND** button (a magnifying glass) at the top of any page. A search bar and an on-screen keyboard open. As you type, it answers in big letters: **YES** with the item's name and how many you have, or **NO**. Tap **SHOW** to fly the vault camera to that item's tower for 30 seconds. **X CLOSE** goes back. You can also press `F` on the computer and type.
- The computer's own screen lists the keys.
- Every status is spelled out in words (OK, LOW, FULL, BUSY, IDLE). Nothing depends on color alone.

## Install

On the computer, type:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/factory-manager/install.lua
```

It downloads 11 files (about 160K) into `/factory-manager` and starts right away. It also starts whenever the computer turns on. No reboot needed.

If an old ArcadeOS install is on the computer, the installer asks whether to remove it. Type `Y`. Your `/home` folder is kept.

If the computer already had a `startup.lua` from another program, it is saved as `startup.lua.bak`.

## What to connect

- **Advanced Monitor**, any size. A plain monitor works for the text pages, but the 3D view needs an Advanced Monitor.
- **RS Bridge** (Advanced Peripherals) for item storage. An ME Bridge works too. On ATM10 (Advanced Peripherals 0.8) it reads how full storage is with `getMaxItemStorage`.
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
| F | do you have...? (search; Enter shows it in the vault) |
| R | refresh now |
| Q | quit |

After quitting, type `fm` to start it again.

## Sending items

On the search screen, SEND moves the item you found into a chest. Factory Manager picks the chest on its own:

1. The chest saved in settings (`chest`).
2. A side of the RS Bridge with a chest on it. It probes with one item to find out.
3. A basic chest on the wired network.
4. Other storage on the network: barrels, drawers, vaults, shulkers.

If a chest fills up, the rest goes to the next one. The first working side is saved, so later sends skip the probe.

## Sound

With a speaker attached, tapping a search result you have narrowed down asks "Would you like one?" with YES and NO buttons. YES sends the item and plays a chest-open jingle. A failed send plays two low notes.

The jingle is an original arpeggio plus Minecraft's own chest sound. It is not the Zelda fanfare. To use your own, save a DFPWM file as `/factory-manager/sounds/success.dfpwm`, or set `successClip = "path/to/file.dfpwm"`. The cues pause the dashboard for about a second. No speaker means no sound and no errors.

## Starting over

- **Stop a program**: hold `Ctrl` + `T` for one second.
- **Restart the computer**: hold `Ctrl` + `R` for one second.
- **Turn it off**: hold `Ctrl` + `S` for one second.
- **Remove Factory Manager**: `rm /factory-manager` and `rm /startup.lua`.

## Settings

Saved in `/.factory-manager`: the watch list, text sizes, and which monitor to use (`monitor = "monitor_3"`). Other keys: `ignore` (peripheral names to leave out), `labels` (names to show instead), `lowPower` (warn below this fraction, default 0.2), `start = "3d"` (open on the factory view) or `start = "text"` (open on the text pages), `clock24`. Sending: `chest` (a side or peripheral name), `sendCount` (default 64), `probe = false` (skip the one-item probe). Sound: `sound = false` (mute), `successClip`.

## Tests

`python3 factory-manager/tests/ccsim.py` runs the checks on a simulated 1 MB CC:Tweaked computer (needs `pip install lupa` and a copy of the CC:Tweaked ROM; see the top of `ccsim.py`). It installs from this checkout, starts Factory Manager with a fake factory and monitor, and checks the 3D view, the Storage Vault page, the search, touch, the ArcadeOS cleanup and startup handling. `python3 factory-manager/tests/shots.py DIR` saves pictures of the monitor during the search test (also needs pillow).
