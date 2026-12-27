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
Cars are solid. They clip each other, and a bad clip spins a car or wrecks it: the
wreck sits in the road for the others to miss (or not), then a fresh car sets off
from the same place. About half the races have a crash. All four cars always finish,
so a crash can cost a car the race but never voids a bet.

A camera director cuts between broadcast shots like a TV race: starting grid,
helicopter, chase cam, corner cam, a battle cam that cuts in whenever there's a
pass, a crash cam, and the finish line. The leaderboard along the bottom shows places, laps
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

Practice races run back to back with no money, host or players. **Q** exits.
To make a computer boot straight into the free demo, install it with
`--startup`:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/install.lua arcade race --startup
```

`race --demo` still works, and forces the demo even on a house computer. The colour display
must be at least 39 × 19 characters; the big-letter leaderboard turns on from
100 × 40.

## Set up a house

Use house-owned advanced computers and colour monitors, a private wired modem
network. Players sign in by picking their five-letter word on screen (see
Players below); nothing checks who is really at the screen. This is scoped to a private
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
| House bank | `house setup host` | `house host` |
| Overhead display | `house setup display` | `house display` |
| Betting kiosk (one or more) | `house setup station` | `house station` or `race` |
| Cashier | `house setup cashier` | `house cashier` |

The modem name is optional: every computer finds any wired modem attached to it.
There is only one casino network, so there is no pairing step: each cabinet, kiosk,
race wall and cashier looks the bank up by name (`house-bank`) and joins it by
itself the first time it needs it. If the bank moves to another computer, or loses
its keys, they find it and join again. `house pair` forces a fresh join. Configuration is stored
at `/house-config.json`. The bank and client journals live at `/house-bank/state.*`
and `/house-client/state.*`, the cashier's transfer note at `/house-cashier/till.*`;
retain those files and the config when updating.

Press **F** at the cashier to count its storage: that count backs the credits (the
cashier also counts once when it starts). A count below what players are owed is
refused. Players sign up themselves with NEW PLAYER on any WHO ARE YOU? screen. Fresh
balances are zero.

Before unattended operation, verify one host, the display, concurrent wagers at
two or more stations, and a cashier deposit → winning race → withdrawal against
actual Minecraft inventory counts. Only then use host **P** to start/resume the
schedule. To launch after reboot, put `shell.run` for the configured role in the
computer's startup file, using the installed absolute `house.lua` path.

## Players (WHO ARE YOU?)

There are no house cards. Each player picks a **five-letter word**,
such as `CRANE`. The word is both their name and their account. It is
not a secret: this is a private server.

- Every casino screen (cashier, Pine Jack, Pine Slots, Pine Box, Pine
  Roulette, the race kiosk) shows **WHO ARE YOU?** when nobody is signed in. It
  lists every player A to Z as big tiles, a few per page, with **MORE >** for
  the rest. Tap your name, then **PLAY**.
- **NEW PLAYER** asks for a five-letter word (on-screen keyboard or the real
  one), then a mascot: Fox, Cat, Bunny, Wolf, Raccoon, Bear, Deer or Otter.
  A word can only be taken once.
- The mascot is kept with the player at the house bank, so every game shows the
  same avatar and name plate. Change it from the hello screen with **MASCOT**.
- Signing in lasts on that computer while you play. It ends after **3 minutes**
  with no play, or when you tap **SIGN OUT**.
- To hide the list and make players type their word instead, run
  `house players word` on that computer. `house players list` brings the list
  back, and `house players` says which one the computer uses. It is saved as
  `"signIn"` in `/house-config.json`.

Old `house-N` card accounts stay in the ledger with their balances, but are not
listed. Moving one to a word is an operator job for now.

## Joining and signed messages

The old protocol trusts the computer ID a message claims, and sends the card key
in plain text. Anyone who puts their own computer on the casino cable could fake a
cabinet or copy a key. Joined computers use `pine-casino-v2` instead:

Each computer makes its own key and hands it to the bank the first time it
connects. Joining needs no code, so the key is only as private as the cable at
that moment; after that every message is signed.

What changes once joined:

- Every request is signed with the computer's own key (HMAC-SHA256). The bank
  drops anything unsigned, wrongly signed, or with a `seq` it has already seen.
- Every money reply is signed, so a fake bank can't tell a cabinet it was paid.
  Race pictures (`snapshot`) are not signed: they are large and only shown.
- A paired computer's ID is refused on the old protocol, so it can't be faked
  there either.

Limits: pairing sends the key once, hidden with the code. Someone recording the
cable at that moment could try all million codes, so pair when nobody else is
around. Anyone who can open a computer's terminal can read its key: claim the
casino chunks so others can't break or open the computers.

## Player records

The house bank keeps each player's record:

- **Lifetime totals** (games, bet, won, net, best win) and the **last 10 games**
  live in the saved balances file. They are kept forever. At the cashier, press
  **H** (or tap the top of the screen) to see them for the signed-in player.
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

Arcade games (Links, Lanes, Face and Pine Words) charge 1
credit from the signed-in player each time a new game starts, through
`casino/coin.lua`. The house keeps the credit. Set up each arcade computer as a
house station (`house setup station`); it joins the bank by itself
(joining adds it to the bank's list); a computer that is not a house station plays free.

A good game pays iron back: the prize lands on the player's account as credits, which the
cashier turns into iron. The steps per game live in `casino/prizes.lua`; change
them on a game computer with `/casino-prizes.json` (see the main README).

Gambling games keep their own bet steps. `/casino-limits.json` on a game
computer, such as `{"minBet": 2, "maxBet": 20}`, trims Pine Jack's and Pine Shut
the Box's steps to that range. Pine Slots keeps its 1 to 5 line bets.

## Practice on casino cabinets

With nobody signed in, Pine Jack, Pine Slots, Pine Box and Pine Roulette on a
casino cabinet say `WHO ARE YOU? TAP SIGN IN, OR PRACTICE` and show **SIGN IN**
and **PRACTICE** buttons (on Slots, BET ONE turns into SIGN IN and CASH OUT
into PRACTICE). Practice is the free-play meter: it starts
at 100, never talks to the house bank and pays no iron. The title bar says
PRACTICE the whole time. If a player can't be looked up because the house bank is
offline, the screen says `HOUSE OFFLINE: TAP PRACTICE TO PLAY FOR FUN`.

Practice ends when someone signs in (after any practice round finishes) or after
3 minutes with no play. A round started in practice always settles in practice.
The cashier computer stays live only. Arcade games keep their 1-credit price.

## Test mode

`house test on` gives this computer a pretend player, TESTS, with 100 credits
(`house test on 500` for more). Every casino and arcade game on the computer
uses it. You don't need a host, cashier or sign-in. Credits carry from game to
game in `/casino-test.json`. They are not real and never reach the house bank.
`house test off` goes back to real players. The race keeps its own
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
car, then the number on each button), and Backspace goes back. If the player changes
before confirming, nothing is sent.

Calibration ran 100,000 seeds and targets a 10% house margin before whole-credit
rounding. `odds.json` records the sample counts and version; `odds.lua` is the
bundled runtime table. Observed wins were 23,752 / 30,002 / 21,442 / 24,804; the
mean winning time was 43.1 seconds. Final payouts include the stake:

| Car | Stake 5 | Stake 10 | Stake 20 |
| --- | ---: | ---: | ---: |
| 1 RED BLAZE | 14 | 30 | 60 |
| 2 BLUE COMET | 11 | 24 | 47 |
| 3 GREEN GHOST | 15 | 32 | 62 |
| 4 GOLD STORM | 14 | 30 | 59 |

Updating a host from the three-horse race: on restart, the host switches to the
new odds, refunds every ticket on a race that hadn't finished, and shows it as
cancelled. A finished race moves straight on to the next one.

Wagers reserve enough house diamonds for their maximum return. Slots, Blackjack,
RPS Rogue and Track use acknowledged reservations and settlements through the
same wallet. RPS reserves the next floor's reward before continuing. Signing out
after a wager does not redirect winnings.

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
