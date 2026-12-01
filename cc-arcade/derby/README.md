# Pine3D Derby and the diamond house

A working prototype of a shared horse race, separate betting terminals, and a
central diamond-backed arcade wallet. The existing `race.lua` / Horse Race
launch path is retained. Live Minecraft installation and physical diamond
transfers remain an acceptance gate; new hosts start paused.

## Imagine the room

![Diamond betting-house concept](docs/diamond-house-concept.png)

The venue has a constantly running race on an overhead monitor wall and **three
betting stations** beneath it. Each station can select any horse, showing its
name, odds, portrait and racing personality. A side cashier exchanges diamonds
and credits. The image is a visual concept: its portraits, fractional odds,
extra signage and monitor graphics illustrate the room rather than the current
ComputerCraft interface. Horse portraits are a future interface addition.

The prototype preserves **COPPER COMET** (steady), **LEDGER LIZARD** (closer), and
**NEON PANIC** (chaotic). Its generated oval includes rails, starting gates,
finish gantry, infield, grandstand and a scenery tote board. The live interface
uses numbered saddlecloths, text labels and large controls. Camera choices are
follow, fixed overview and finish line.

## Try the exhibition

Install the ArcadeOS arcade package, or copy the `cc-arcade` runtime folder with
its complete `derby` subfolder. In ArcadeOS, open a terminal and change to
`/pkg/arcade`; for a standalone copy, change to its installation directory.

```lua
race --demo
```

Use **1 / 2 / 3** to choose follow / overview / finish, **C** to cycle cameras,
and **Q** to exit. The camera preference is saved. The colour display must be at
least 39 × 19 characters. The exhibition has no redeemable funds.

## Set up a house

Use house-owned advanced computers and colour monitors, a private wired modem
network, disk drives at player stations and the cashier, and three separate
cashier inventories: intake, bank and output. Bearer cards identify accounts;
they do not authenticate Minecraft players. This is scoped to a private friends'
server, not a hostile public network.

Run setup on each computer from its installed arcade directory:

| Computer | Setup | Run |
| --- | --- | --- |
| House host | `house setup host <wired-modem>` | `house host` |
| Overhead display | `house setup display <wired-modem> <host-id>` | `house display` |
| Each of three betting stations | `house setup station <wired-modem> <host-id>` | `house station` or `race` |
| Cashier | `house setup cashier <wired-modem> <host-id>` | `house cashier` |

Host setup asks for the intake, bank and output peripheral names and the allowed
client computer IDs, grouped by role. Configuration is stored at
`/house-config.json`. The bank and client journals live at `/house-bank/state.*`
and `/house-client/state.*`; retain those files and the config when updating.
Reconfiguration requires backing up and removing the config explicitly.

The host alone owns balances, race state and item transfers. Its **F** command
recognises house diamonds placed into the bank; ordinary players deposit through
the cashier intake instead. Issue an account on an inserted disk using cashier
**N**. Fresh balances are zero. Old `credits.json` files remain intact but their
balances are neither imported nor redeemable. Exchange is diamonds only at
**1 diamond = 1 credit**. Obsidian, eye and pearl exchanges are retired.

Before unattended operation, verify one host, the display, concurrent wagers at
two or more stations, and a cashier deposit → winning race → withdrawal against
actual Minecraft inventory counts. Only then use host **P** to start/resume the
schedule. To launch after reboot, put `shell.run` for the configured role in the
computer's startup file, using the installed absolute `house.lua` path.

## Card keys

A house card holds its account name and a random 32-character key. The host
stores only a SHA-256 hash of the key and the floppy's disk ID, and refuses a
lookup, bet, wager or cashier exchange unless both match. A hand-written card
naming another account has no key; an exact copy on another floppy has the
wrong disk ID. Settle, refund and raise act on a round the station already
owns, so pulling a card mid-round still pays out. Stations keep keys in memory
only, never in their saved state.

Cards issued before keys exist are refused at games. Insert one at the cashier
once and it is secured automatically. Until it is, someone holding a forged
copy of that old card could secure it first, so secure old cards promptly. An
operator who must keep old cards playing can set `"legacyCards": true` in
`/house-config.json`; that turns the protection off for unsecured cards.

Not covered: a lost card cannot be replaced yet, and the wired network must
stay where players can't reach it.

## Iron and pay to play

`house setup host` now writes an iron currency policy: iron ingots in and out
at 1 credit each, diamonds and other items switched off. A brand-new bank
starts on it right away. An existing bank keeps its saved currency until the
operator applies a new policy with host **M** (see [CURRENCY.md](CURRENCY.md)).
The iron stays in the bank chest and backs every credit in play.

Arcade games (Pine Ball, Links, Lanes, Dungeon, Face and Wordle) charge 1
credit from the house card each time a new game starts, through
`casino/coin.lua`. The house keeps the credit. Set up each arcade computer as a
house station (`house setup station <wired-modem> <host-id>`) and add its ID to
the host's station list; a computer that is not a house station plays free.

Gambling games keep their own bet steps. `/casino-limits.json` on a game
computer, such as `{"minBet": 2, "maxBet": 20}`, trims Pine Jack's and Pine Shut
the Box's steps to that range. Pine Slots keeps its 1 to 5 line bets.

## Test mode

`house test on` gives this computer a pretend house card with 100 credits
(`house test on 500` for more). Every casino and arcade game on the computer
uses it. You don't need a host, cashier or floppy. Credits carry from game to
game in `/casino-test.json`. They are not real and never reach the house bank.
`house test off` goes back to real cards. The horse race keeps its own
`race --demo`.

## Touch buttons

Pine Jack, Pine Slots and Pine Shut the Box use big touch buttons along the bottom of the
screen (`casino/buttons.lua`), like a video blackjack machine. Each button is a solid
block with an icon, a word and its number key. Buttons that can't be used right now are
left out, so DOUBLE and SPLIT only appear when they're allowed. On monitors 30 rows or
taller the words are drawn in big letters. The top-right corner stays clear for the
arcade's X exit button.

- Keys: number keys match the numbers on the buttons. Space or Enter presses a lone
  button, otherwise the middle one.
- Pine Slots: 1 BET ONE, 2 MAX BET, 3 SPIN, 4 CASH OUT. The redstone pull arm still
  spins, and so does a tap on the reels.

Screenshots without Minecraft: from `cc-arcade`, run
`lua5.4 tools/screens/shoot.lua OUT 51 19` and then `python3 tools/screens/png.py OUT`.
The letters use a desktop font, so they look a little different from the game's.

## Betting and recovery

The schedule opens betting for 60 seconds, locks for 5 seconds, runs the race,
then shows results for 15 seconds. Races use seeded fixed simulation steps;
rendering and terminal width cannot change the result. The host persists the
locked seed and accepted tickets. On restart it reconstructs the same simulation
from the saved seed and tick.

Each account can confirm one ticket per race for 5, 10 or 20 credits. The station
shows the exact **total return including stake** before final confirmation.
Calibration ran 100,000 seeds and targets a 10% house margin before whole-credit
rounding. `odds.json` records the sample counts and version; `odds.lua` is the
bundled runtime table. Observed wins were 38,045 / 26,209 / 35,746; mean winning
finish time was 42.33 seconds. Final payouts include the stake:

| Horse | Stake 5 | Stake 10 | Stake 20 |
| --- | ---: | ---: | ---: |
| COPPER COMET | 11 | 23 | 47 |
| LEDGER LIZARD | 17 | 34 | 68 |
| NEON PANIC | 12 | 25 | 50 |

Wagers reserve enough house diamonds for their maximum return. Slots, Blackjack,
RPS Rogue and Track use acknowledged reservations and settlements through the
same wallet. RPS reserves the next floor's reward before continuing. Removing a
card after a wager does not redirect winnings.

Network timeouts retain the request ID for **R** retry at a station or cashier.
An interrupted arcade round is shown on the host; review it and use **U** to
refund by round ID. A cashier transfer writes its intent before moving items and
credits only the returned transfer count. An uncertain result pauses financial
actions. Inspect intake, bank and output before using host **R** to reconcile the
transaction ID and actual moved count. Retries never repeat an uncertain physical
transfer. Keep the bank inaccessible to players and other automation while it
backs balances.

## Reproduce checks and packaging

These commands use a fresh isolated CraftOS-PC data directory. The default
executable is `/Applications/CraftOS-PC.app/Contents/MacOS/craftos`.

```sh
python3 cc-arcade/derby/tools/run.py
python3 cc-arcade/derby/tools/run.py derby.tests.games
python3 cc-arcade/derby/tools/run.py derby.tests.rendered
```

The rendered suite writes terminal dumps suitable for `tools/render.py`.
The game suite exercises actual source paths with input/pacing stubs. Inventory
acceptance in the core suite uses simulated peripherals, not real Minecraft
chests. See [verification and remaining gates](docs/verification.md).

```sh
python3 cc-arcade/derby/tools/bundle.py
```

That command rebuilds the standalone `cc-arcade/install.lua`. Tests, tools, docs and the concept image are excluded from runtime
packages. Pine3D is bundled at the revision in `vendor/REVISION.txt` with its MIT
license; no runtime library download is required.

`derby/vendor` is the canonical Pine3D. Each `computercraft_scripts/pine-*` game keeps
its own identical `vendor/` copy on purpose: those folders are copy-and-run installs
and ArcadeOS installs them under `/pkg/scripts`, away from the derby. `get.lua`
installs the derby copy once and the games fall back to it. To update Pine3D, change
`derby/vendor`, run `python3 cc-arcade/tools/sync_pine3d.py`, then the two commands
above; `tools/manifest.py` fails if any copy differs.

## Configurable item currencies

See [CURRENCY.md](CURRENCY.md) for explicit version-2 migration, operator-controlled
rates and identities, cashier selection, backups and physical acceptance. Existing
unmigrated banks remain diamond-only; gold and ender eyes are disabled by default.
