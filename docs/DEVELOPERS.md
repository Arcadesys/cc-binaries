# For developers

Back to the [main README](../README.md). This page keeps the full details: installer internals, single-game downloads, tests, and where each folder came from.

## The installer in detail

On a CC:Tweaked computer with HTTP enabled, type:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/install.lua
```

A big menu asks what the computer is for. Tap a choice or type its number:

| # | Choice | What it installs |
| --- | --- | --- |
| 1 | **FACTORY** | Factory Manager: the *Hackers*-style Refined Storage vault, the FIND search, and the genie, which hands any item out of storage into a chest. |
| 2 | **TURTLE** | TurtleOS farming, mining and crafting jobs. Turtles only. |
| 3 | **ARCADE** | Pine Arcade and seven games (Links, Lanes, Face, Pine 500, Pine Words, Jack, Shut the Box). Free to play, no sign-in. |
| 4 | **CASINO** | Asks which casino computer this is: game cabinet, race wall, betting kiosk, cashier or house bank. Every game costs credits; every game pays out in iron. |
| 5 | **DISCO** | Pine Wallpapers in disco mode: one computer drives every colour monitor attached to it. |
| 6 | **THEATER** | Pine Tube: YouTube videos redrawn as a 3D cinema on the biggest colour monitor, sound on every speaker. Plays `.tube` files made at home with `pinetube/tools/make_tube.py`; a live converter is optional. See [pinetube/README.md](../pinetube/README.md). |
| 7 | MORE | Single programs: Storage Vault, one wallpaper, one arcade game, cc-factory, the screensaver. |

Or skip the menu with one line per computer:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/install.lua factory
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/install.lua turtle
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/install.lua arcade
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/install.lua casino
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/install.lua disco
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/install.lua theater
```

**Updates at every start.** The installer keeps itself at `/cc/install.lua` and `startup.lua` runs it first. It checks one small file on GitHub (`install/version.txt`), waits at most 5 seconds, and downloads only the files that changed. Offline, it starts anyway. A turtle in the middle of a saved job is not updated. Files of the old role are removed when you pick a new one; settings files are kept.

**Releases.** There are two branches:

- `main` gets every merged change. Computers on it say **UPDATES: EVERY CHANGE**.
- `release` is what everyone installs. It moves only when a version is published.

To publish, move `release` up to a commit on `main` whose checks passed. Never commit to `release` directly:

```
git fetch origin
git push origin origin/main:release
```

Computers installed before the release branch existed keep following `main`. `--early` on the install line follows `main` from the start. The channel is saved as `channel` in `/.install.json`.

**Admin menu.** Type `install`, or press **A** on the STARTING screen. It offers:

- **UPDATE NOW**
- **CHANGE WHAT IT IS** (another role)
- **CHANGE CASINO JOB** (casino computers): joins the house again in the new job with the same house bank
- **UPDATES**: ON (follows `release`), OFF, or EVERY CHANGE (follows `main`)
- **GO BACK TO LAST VERSION**, after an update: puts the replaced files back, and later updates skip that version
- **SET ADMIN PIN**: casino setup offers one too. It keeps players out of this menu; it is not a lock on the computer
- **INFO**: version, source, disk space, computer ID
- **REMOVE EVERYTHING** (asks first; settings files stay)

**Crash safety.** If the program stops with an error twice in a row, each time within a minute of starting, right after an update, the computer goes back to the version before it and starts that. Ctrl+T doesn't count.

**No half-updated files.** Every file's size and checksum is listed in [`install/index.json`](../install/index.json). The installer downloads everything first, checks every file, checks the disk space, and only then writes. A stale or cut-off file from GitHub's cache means "Nothing was changed", never a broken computer.

**Adding a role.** Each choice is a small file in [`install/roles/`](../install/roles), for example `theater.json` with a title, a line of text, the packages from [`install/packages.json`](../install/packages.json) or `arcade` programs, and what to start. Then run `python3 install/build.py` and commit `install/index.json` and `install/version.txt` (CI checks they are up to date).

**Casino set-up.** The house bank keeps data only and advertises itself on the wired network as `house-bank`. A game cabinet, race wall, kiosk or cashier finds it through its wired modem and joins by itself, so nobody types a computer ID. The cashier finds its own storage. See [the house guide](../cc-arcade/derby/README.md).

**Arcade prizes in the casino.** On a house station each arcade game costs 1 credit, and a good game pays iron back as credits to the signed-in player (the cashier turns each credit into an iron ingot):

| Game | Prize |
| --- | --- |
| Pine Lanes | best score 120: 1 iron, 160: 2, 200: 4, 250: 8, a perfect 300: 25 |
| Pine Links | par: 1 iron (your credit back), birdie: 3, hole in one: 10 |
| Pine Face | win the match: 1 iron (your credit back) |
| Pine 500 | win the race: 2 iron |
| Pine Words | solved with guesses to spare: 1 to 5 iron, once a day per player on each computer |

Change them on a game computer with `/casino-prizes.json`, for example `{"pinelanes": [[150,2],[220,6]]}` (each step is `[score, iron]`; `[]` turns a game's prizes off). The table lives in [`cc-arcade/casino/prizes.lua`](../cc-arcade/casino/prizes.lua).

The older ids still work: `install genie`, `install fm`, `install turtleos`, `install wallpapers`, and `install arcade <program> [--startup]` for one cabinet game, for example:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/install.lua arcade pineslots --startup
```

cc-factory (under MORE, or `install cc-factory`) installs into `/cc-factory`; after installation, run `cd /cc-factory` and then `turtle_os`. See the [safe mining pilot guide](../cc-factory/SAFE_MINING.md) before mining.

Use `--base https://raw.githubusercontent.com/<owner>/cc-binaries/<branch>` to install from a fork or branch (the first URL must point to that branch too). Updates stay on that branch.

## Single-game downloads (`get.lua`)

For a computer that runs a single game, install just that game and the files it needs. `--startup` makes the computer boot straight into it:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/cc-arcade/get.lua pineslots --startup
```

| Program | Game |
| --- | --- |
| `pineslots` | [Pine Slots](../cc-arcade/pineslots/README.md): slot machine with a physical pull arm and three buttons |
| `pinejack` | [Pine Jack](../cc-arcade/pinejack/README.md): blackjack |
| `pinebox` | [Pine Shut the Box](../cc-arcade/pinebox/README.md): High Rollers–style grand prize round with thrown dice |
| `pineroulette` | [Pine Roulette](../cc-arcade/pineroulette/README.md): touchscreen roulette, wheel 0 to 15 |
| `race` | Pine Grand Prix: four-car race wall, touch betting kiosk or exhibition. `race practice` runs the kiosk with pretend players (ALPHA, BRAVO, DELTA) and a pretend house (derby/practice.lua); `race podium` shows the last race's podium and bets (derby/podium.lua) |
| `pine500` | [Pine 500](../cc-arcade/pine500/README.md): drive the Grand Prix cars, up to four networked players, bots in the rest; `--watch` is a spectator screen |
| `pinelinks` | [Pine Links](../computercraft_scripts/pine-links/README.md): mini golf |
| `pinelanes` | [Pine Lanes](../computercraft_scripts/pine-lanes/README.md): bowling |
| `pineface` | [Pine Face](../computercraft_scripts/pine-face/README.md): Faceball-style Smiley tag for up to four networked players, bots filling empty seats |
| `pinewords` | [Pine Words](../cc-arcade/pinewords/README.md): the server's Minecraft word of the day in six guesses |

To put every Pine game on one computer and choose between them, install `all`:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/cc-arcade/get.lua all --startup
```

That boots into [Pine Arcade](../cc-arcade/pinearcade/README.md), a Pine3D carousel of the installed games (about 950 KiB in all; the games share one copy of Pine3D). Pick a game to play it, or to make it what the computer starts into; the STARTUP tile switches back to the menu or turns autostart off.

Run it with no program name to choose from a menu. Every install also includes `house`, which joins the computer to the house bank (`house setup station`; it finds the bank by itself), and `config`, which teaches the three cabinet buttons. Games run on a practice meter until the computer is a house station.

- `get update`, run in `/arcade`, re-downloads everything for that cabinet from the same source.
- `get boot <program|off>` changes what the computer starts into (the same thing the Pine Arcade menu does).
- `get list` shows the programs.
- `--monitor NAME` picks the screen.
- `--base https://raw.githubusercontent.com/<owner>/cc-binaries/<branch>` installs from a fork or branch.

The download list is [`cc-arcade/manifest.json`](../cc-arcade/manifest.json). It is generated by following each game's `require` calls (`python3 cc-arcade/tools/manifest.py`, also run by `derby/tools/bundle.py`), so regenerate it after adding a module.

## Pine Software kiosk

`softstore` is a casino kiosk. A customer picks a title, puts a floppy in the kiosk's disk drive and Eyes of Ender in the payment chest, and presses BUY. The kiosk moves the price into the vault chest, writes the disk, labels it with the title and ejects it. At home, the customer puts the disk in a drive next to their computer and restarts it; the disk offers to install the title (or run `disk/install`), then starts the computer as usual.

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/cc-arcade/get.lua softstore --startup
```

The kiosk needs a disk drive and two chests joined to the computer by wired modems: customers put Eyes of Ender in the payment chest, and the takings go to the vault. The first run asks which chest is which (`softstore setup` asks again). A title costs 1 Eye of Ender; `softstore price N` changes it. Add `--monitor NAME` for a touch screen.

The shelf is every Pine game, Pine Arcade Complete (all of them) and TurtleOS. Disks hold an installer, not the game, so they stay small and always install the latest version from GitHub; the home computer needs HTTP. Game disks add to the games already installed, and the Pine Arcade menu shows them all. The kiosk only writes on a blank floppy or a Pine Software disk.

## Testing Pine arcade contracts without Minecraft

Run `python3 cc-arcade/tools/test_contracts.py` with Python 3 and Lua 5.3/5.4
(or an existing LuaTeX installation). The [contract harness](../cc-arcade/tests/README.md)
boots the real house/client modules on isolated fake computers, faults Rednet
messages, checks wallet consumers, and documents the remaining in-game release gate.
The [payout analysis](../cc-arcade/tests/payout-analysis.md) contains proposed,
not-yet-applied single-player tables and the four requested play-mode boundaries.

## Pine Grand Prix and diamond house

The [race prototype](../cc-arcade/derby/README.md) adds a shared 3D four-car race on a fixed monitor wall with broadcast camera angles, a touch betting kiosk, and a central diamond-backed arcade wallet. It includes the [venue concept](../cc-arcade/derby/docs/diamond-house-concept.png); live Minecraft acceptance remains pending.

## Pine games as folders

The standalone Pine3D games are in [`computercraft_scripts`](../computercraft_scripts). Copy an entire game folder to a CC:Tweaked computer so its bundled libraries stay beside the launcher.

| Game | Launcher after copying its folder | Details |
| --- | --- | --- |
| [Pine Links](../computercraft_scripts/pine-links/README.md) | `/pine-links/golf.lua` | Furball's Marovitz-inspired Hole 3, par 3 |
| [Pine Lanes](../computercraft_scripts/pine-lanes/README.md) | `/pine-lanes/bowl.lua` | Furball ten-frame bowling for 1–4 players |
| [Pine Face](../computercraft_scripts/pine-face/README.md) | `/pine-face/face.lua` | Faceball 2000–style maze tag: four Smileys over rednet, bots in empty seats |

Pine Links and Pine Lanes run Lua ports of the furball-simulator (a private repository) sport engines, checked against fixtures generated from the TypeScript. After tuning furball, run `computercraft_scripts/tools/furball-fixtures/update.sh` and then each game's `tools/test_craftos.sh`.

## Programs and source repositories

| Folder | Source repo |
| --- | --- |
| [`cc-turtleos`](../cc-turtleos) | [Arcadesys/cc-turtleos](https://github.com/Arcadesys/cc-turtleos) |
| [`cc-arcade`](../cc-arcade) | [Arcadesys/cc-arcade](https://github.com/Arcadesys/cc-arcade) |
| [`cc-factory`](../cc-factory) | [Arcadesys/cc-factory](https://github.com/Arcadesys/cc-factory) |
| [`cc-screensaver`](../cc-screensaver) | [Arcadesys/cc-screensaver](https://github.com/Arcadesys/cc-screensaver) |
| [`cc-jukebox`](../cc-jukebox) | [Arcadesys/cc-jukebox](https://github.com/Arcadesys/cc-jukebox) |
| [`computercraft_scripts`](../computercraft_scripts) | [Arcadesys/computercraft_scripts](https://github.com/Arcadesys/computercraft_scripts) |

For turtle branch mining, start with the [safe mining pilot guide](../cc-factory/SAFE_MINING.md). It covers bounded jobs, checked return/unload, restart recovery, installation, and the supervised in-world checks required before scaling.

Playing ATM10 from an underground starter base? Follow the [first private mining turtle checklist](../cc-factory/ATM10_FIRST_TURTLE.md), using the cc-factory installer and its down-output/up-supply bay. This is a different implementation from the cc-turtleos miner above; keep the first run supervised.

The [mining fleet guide](../cc-factory/FLEET_MINING.md) adds automatic assignment of pre-approved jobs, durable area reservations, and shared-world turtle-tester scenarios. A lost turtle's area remains quarantined until manually reconciled.

## Screenshots in the README

The pictures in [`docs/img/`](./img) come from the repository's own screen tools, run against the real game code on a pretend monitor. To make them again:

```
cd cc-arcade
lua5.4 tools/screens/shoot.lua /tmp/shots        # Slots, Jack, Box, Roulette, race wall, kiosk, Pine Words
lua5.4 tools/screens/pinegames.lua /tmp/shots    # Pine Arcade, Links, Lanes, Face
lua5.4 tools/screens/attract.lua /tmp/shots      # attract mode title cards and demos
python3 tools/screens/png.py /tmp/shots
cd ..
python3 factory-manager/tests/shots.py /tmp/shots test_root_install.lua   # installer menus
python3 factory-manager/tests/shots.py /tmp/shots                         # Factory Manager
```

The 51 x 19 game pictures are scaled up 2x (nearest neighbour) so they stay sharp on GitHub. The installer and Factory Manager tools need the CC:Tweaked ROM; see [`factory-manager/tests/ccsim.py`](../factory-manager/tests/ccsim.py).
