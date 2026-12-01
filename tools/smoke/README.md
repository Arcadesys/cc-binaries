# Smoke tests in a real CraftOS-PC

Every pull request installs each role on a **blank CraftOS-PC computer**, from the
pull request's own files, boots it, and drives the screen like a player:

| Scenario | What it checks |
|---|---|
| `arcade` | Installs ARCADE from the menu, reboots, opens **every game** from the Pine Arcade grid (its attract mode, then the game) and leaves it (X or Ctrl+T); silent until touched, sound after |
| `arcade-attract` | A one-game cabinet: attract mode (TOUCH TO PLAY) moves, a tap starts the game, the X goes back to attract mode |
| `factory` | Factory dashboard and storage genie start and draw |
| `turtle` | TurtleOS installs and its job menu answers the arrow keys |
| `disco` | Wallpapers dance on two colour monitors, a tap changes the scene |
| `theater` | Pine Tube installs, finds the converter, asks what to watch |
| `casino-cabinet` | Casino cabinet joins the house, opens a game, leaves it |
| `casino-wall` | Race wall keeps moving on an 8 x 6 monitor |
| `casino-kiosk` | Betting kiosk comes up and takes a tap |
| `casino-cashier` | Cashier starts |
| `casino-host` | House bank is set up with three chests and runs |

A scenario fails on any Lua error, a program that stops when it should still be
running, a blank or frozen screen, or text that never appears. A role on the
installer's main menu with no scenario also fails the run, so a new role
(like THEATER was) needs one in `scenarios/`.

## Run it yourself

```
python3 tools/smoke/run.py                 # every scenario, files from this checkout
python3 tools/smoke/run.py arcade disco    # just these
python3 tools/smoke/run.py --base https://raw.githubusercontent.com/Arcadesys/cc-binaries/BRANCH
                                           # install from a branch on GitHub instead
```

It finds CraftOS-PC on the PATH or in `/Applications/CraftOS-PC.app` (set `CRAFTOS`
for another copy). Logs and screen pictures go to `smoke-results/` (needs `pillow` for
the PNGs). In GitHub Actions they are kept as the `smoke-results` artifact.

## How it works

- `run.py` serves this checkout on 127.0.0.1 and starts one `craftos --headless` per
  scenario with `--script smoke.lua`. The installer downloads from that address exactly
  as it would from GitHub, so a stale `install/index.json` fails here too.
- `smoke.lua` runs before the shell on every boot. It starts programs the way the shell
  does, sends taps, keys and Ctrl+T, and reads the screen back. `T.reboot()` really
  reboots the computer; the next boot runs the scenario's next phase.
- Monitors, chests and speakers are stand-ins (CraftOS-PC has no monitors in headless
  mode, no chests at all, and its speakers crash on machines with no sound card).
  Wired modems are CraftOS-PC's own.
- `casino.lua` holds the steps the casino scenarios share.

To write a scenario, copy one in `scenarios/`. The calls are listed in `smoke.lua`
under "the test API": `T.installRole`, `T.boot`, `T.tap`, `T.key`, `T.answer`,
`T.ctrlT`, `T.tapX`, `T.waitFor`, `T.alive`, `T.moving`, `T.notBlank`, `T.shot`.
