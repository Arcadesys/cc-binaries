# Pine Grand Prix and the diamond house

A shared four-car race on a fixed monitor wall, a touch betting kiosk beneath it,
and a central diamond-backed arcade wallet. The `race.lua` launch path is kept.
Live Minecraft installation and physical diamond transfers remain an acceptance
gate; new hosts start paused.

## Imagine the room

![Diamond betting-house concept](docs/diamond-house-concept.png)

The race wall is as big as it gets: an 8 × 6 wall of advanced monitors at text
scale 0.5 (164 × 81 characters) that shows only the race. A touch betting kiosk
sits below it, and a side cashier exchanges diamonds and credits. The image is a
concept from the horse-race days; the room is the same.

Four cars race three laps of a four-lane oval:

| # | Car | Style |
| ---: | --- | --- |
| 1 | RED BLAZE | Front-runner: quick away, fades late |
| 2 | BLUE COMET | Closer: saves its pace for the last lap |
| 3 | GREEN GHOST | Drafter: gains most from the slipstream |
| 4 | GOLD STORM | Wildcard: surges and the odd spin |

Cars jockey for position: they slipstream the car ahead, pull out to pass, get
blocked when the lane beside them is taken, and drift back to the inside line.
A camera director cuts between broadcast shots like a TV race: starting grid,
helicopter, chase cam, corner cam, a battle cam that cuts in whenever there's a
pass, and the finish line. The leaderboard along the bottom shows places, laps
and gaps in big letters. Every car carries its number on the roof and on the
leaderboard, so colour is never the only way to tell them apart.

## Try the exhibition

Install the ArcadeOS arcade package, or copy the `cc-arcade` runtime folder with
its complete `derby` subfolder. In ArcadeOS, open a terminal and change to
`/pkg/arcade`; for a standalone copy, change to its installation directory.

On any computer with no house set up, just run:

```lua
race
```

Practice races run back to back with no money, host or cards. **Q** exits.
To make a computer boot straight into the free demo, install it with
`--startup`:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/install.lua arcade race --startup
```

`race --demo` still works, and forces the demo even on a house computer. The colour display
must be at least 39 × 19 characters; the big-letter leaderboard turns on from
100 × 40.

## Set up a house

Use house-owned advanced computers and colour monitors, a private wired modem
network, and disk drives at betting kiosks and the cashier. Bearer cards identify
accounts; they do not authenticate Minecraft players. This is scoped to a private
friends' server, not a hostile public network.

**The house bank keeps data only.** It holds balances, rounds, records and the
count of items backing the credits. It has no chests and moves no items. It
advertises itself on the wired network as `house-bank` (rednet protocol
`pine-casino-v2`), so nobody types its computer ID.

**The cashier moves the items.** It has its own storage connection: an RS Bridge,
an ME Bridge or a plain chest, plus an intake chest (players put iron in) and a
payout chest (players take iron out). For a cash in or out it asks the bank what
to do; the bank answers with a transfer (take or give N items); the cashier moves
them and reports the count it really moved. The bank only credits that count.

Run setup on each computer from its installed arcade directory:

| Computer | Setup | Run |
| --- | --- | --- |
| House bank | `house setup host <wired-modem>` | `house host` |
| Overhead display | `house setup display <wired-modem>` | `house display` |
| Betting kiosk (one or more) | `house setup station <wired-modem>` | `house station` or `race` |
| Cashier | `house setup cashier <wired-modem>` | `house cashier` |

Bank setup asks for nothing but the modem. Cashier setup lists the storage on the
network and asks for the storage, intake and payout names. Then pair each
computer: `house pair` (or admin menu, PAIR WITH HOUSE BANK) finds the bank by
name, shows a 6-digit code, and you press **K** on the bank and type it. Pairing
saves the bank's ID; an unpaired computer sends nothing. Configuration is stored
at `/house-config.json`. The bank and client journals live at `/house-bank/state.*`
and `/house-client/state.*`, the cashier's transfer note at `/house-cashier/till.*`;
retain those files and the config when updating.

Press **F** at the cashier to count its storage: that count backs the credits (the
cashier also counts once when it starts). A count below what players are owed is
refused. Issue an account on an inserted disk using cashier **N**. Fresh balances
are zero.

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

Not covered: a lost card cannot be replaced yet.

## Pairing and signed messages

The old protocol trusts the computer ID a message claims, and sends the card key
in plain text. Anyone who puts their own computer on the casino cable could fake a
cabinet or copy a key. Paired computers use `pine-casino-v2` instead:

1. On the cabinet, kiosk, race wall or cashier: admin menu, **PAIR WITH HOUSE
   BANK** (or type `house pair`). It shows a 6-digit code.
2. On the house bank: press **K** and type that code. The bank saves the
   computer's key and role, so you no longer list computer IDs by hand.
3. When the bank shows `Paired N of N`, press **O** to turn the old protocol off.

What changes once paired:

- Every request is signed with the computer's own key (HMAC-SHA256). The bank
  drops anything unsigned, wrongly signed, or with a `seq` it has already seen.
- Every money reply is signed, so a fake bank can't tell a cabinet it was paid.
  Race pictures (`snapshot`) are not signed: they are large and only shown.
- The card key and its fingerprint never cross the cable. The cabinet sends a
  card proof made from the fingerprint and the message's `seq`. A new card's
  fingerprint is hidden with a pad from the cashier's key. Existing cards keep
  working with no visit to the cashier.
- A paired computer's ID is refused on the old protocol, so it can't be faked
  there either.

Limits: pairing sends the key once, hidden with the code. Someone recording the
cable at that moment could try all million codes, so pair when nobody else is
around. Anyone who can open a computer's terminal can read its key: claim the
casino chunks so others can't break or open the computers.

## Player records

The house bank keeps each player's record, so the card never has to:

- **Lifetime totals** (games, bet, won, net, best win) and the **last 10 games**
  live in the saved balances file. They are kept forever. At the cashier, press
  **H** (or tap the top of the screen) to see them for the card in the drive.
- **Daily record files** in `/house-bank/records/YYYY-MM-DD.log`: one JSON line per
  finished game, prize, refund, deposit or cash-out. Only added to. Days older
  than 30 are deleted, and the oldest days go first if the files pass 300 KB, so
  the bank's disk never fills. A busy casino may keep fewer than 30 days.
- A game may send `detail` (up to 48 characters, such as `21 vs 19`) with
  `settle`; it shows in the history.
- **Stuck rounds:** an arcade round nobody finishes for 10 minutes (no settle,
  refund or raise) gets its stake back automatically, recorded as
  `auto: no reply for 10 min`. A late settle for it is refused. Race bets are
  left to the race.
- Closed rounds and receipts older than 7 days are forgotten, so every save stays
  small. Totals and the last 10 games stay.
- A bank from before records works out totals from the rounds it still has, the
  first time it runs.

## Iron and pay to play

`house setup host` now writes an iron currency policy: iron ingots in and out
at 1 credit each, diamonds and other items switched off. A brand-new bank
starts on it right away. An existing bank keeps its saved currency until the
operator applies a new policy with host **M** (see [CURRENCY.md](CURRENCY.md)).
The iron stays in the bank chest and backs every credit in play.

Arcade games (Pine Ball, Links, Lanes, Dungeon, Face and Wordle) charge 1
credit from the house card each time a new game starts, through
`casino/coin.lua`. The house keeps the credit. Set up each arcade computer as a
house station (`house setup station <wired-modem>`) and paired with the bank
(pairing adds it to the bank's list); a computer that is not a house station plays free.

A good game pays iron back: the prize lands on the card as credits, which the
cashier turns into iron. The steps per game live in `casino/prizes.lua`; change
them on a game computer with `/casino-prizes.json` (see the main README).

Gambling games keep their own bet steps. `/casino-limits.json` on a game
computer, such as `{"minBet": 2, "maxBet": 20}`, trims Pine Jack's and Pine Shut
the Box's steps to that range. Pine Slots keeps its 1 to 5 line bets.

## Practice on casino cabinets

With no card in, Pine Jack, Pine Slots and Pine Box on a casino cabinet say
`INSERT YOUR HOUSE CARD, OR TAP PRACTICE` and show a **PRACTICE** button (on
Slots, CASH OUT turns into PRACTICE). Practice is the free-play meter: it starts
at 100, never talks to the house bank and pays no iron. The title bar says
PRACTICE the whole time. If a card can't be read because the house bank is
offline, the screen says `HOUSE OFFLINE: TAP PRACTICE TO PLAY FOR FUN`.

Practice ends when a card goes in (after any practice round finishes) or after
3 minutes with no play. A round started in practice always settles in practice.
The cashier computer stays live only. Arcade games keep their 1-credit price.

## Test mode

`house test on` gives this computer a pretend house card with 100 credits
(`house test on 500` for more). Every casino and arcade game on the computer
uses it. You don't need a host, cashier or floppy. Credits carry from game to
game in `/casino-test.json`. They are not real and never reach the house bank.
`house test off` goes back to real cards. The race keeps its own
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

Each account can confirm one ticket per race for 5, 10 or 20 credits. The kiosk
takes three taps: pick a car, pick a stake, then confirm on a screen that shows
the exact **total return including stake**. Number keys work too (1 to 4 for a
car, then the number on each button), and Backspace goes back. Pulling the card
before confirming sends nothing.

Calibration ran 100,000 seeds and targets a 10% house margin before whole-credit
rounding. `odds.json` records the sample counts and version; `odds.lua` is the
bundled runtime table. Observed wins were 26,854 / 29,766 / 21,251 / 22,129; the
mean winning time was 43.7 seconds. Final payouts include the stake:

| Car | Stake 5 | Stake 10 | Stake 20 |
| --- | ---: | ---: | ---: |
| 1 RED BLAZE | 16 | 33 | 67 |
| 2 BLUE COMET | 15 | 30 | 60 |
| 3 GREEN GHOST | 21 | 42 | 84 |
| 4 GOLD STORM | 20 | 40 | 81 |

Updating a host from the three-horse race: on restart, the host switches to the
new odds, refunds every ticket on a race that hadn't finished, and shows it as
cancelled. A finished race moves straight on to the next one.

Wagers reserve enough house diamonds for their maximum return. Slots, Blackjack,
RPS Rogue and Track use acknowledged reservations and settlements through the
same wallet. RPS reserves the next floor's reward before continuing. Removing a
card after a wager does not redirect winnings.

Network timeouts retain the request ID for **R** retry at a station or cashier.
An interrupted arcade round is shown on the host; review it and use **U** to
refund by round ID. The cashier writes each transfer down before moving items and
writes the moved count down before reporting it, so **R** at the cashier finishes
a transfer without moving items twice. A move cut off part way (power, unplugged
peripheral) is never repeated: look in the cashier's chests, then press **R** at
the house bank and type the transaction ID and the count that really moved.
Financial actions wait until then. Keep the cashier's storage out of players'
reach while it backs balances.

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
