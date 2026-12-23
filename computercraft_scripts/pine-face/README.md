# Pine Face

A first-person maze tag game for CC:Tweaked in the style of early-90s Smiley shooters, drawn in Pine3D. Four Smileys roam a maze. Two hits tag a bot and five hits tag a person. The shooter scores a point, and the tagged Smiley respawns just over a second later at the spawn point farthest from everyone else, with a white-flashing shield (three seconds for a person). The first to 10 tags wins.

Each player uses their own Advanced Computer (or a computer with a color monitor), connected by any modem, wired or wireless. Bots play any seat without a person, so a match always has four Smileys, and one computer with no modem plays you against three bots.

## Playing

There is only ever one game on the network. Every computer just opens Pine Face (from the Pine Arcade menu, or `/pine-face/face.lua`):

- **The first computer to open it claims host.** It looks for a game for about a second and a half, finds none, and becomes the host (seat 1).
- **Every computer after that finds the game and joins it.** Players fill seats 2–4 in the lobby. The host presses ENTER (or START) when everyone is in; empty seats play as bots.
- **Late arrivals** join the match in progress and take over a bot's seat. A fifth player waits and gets the next seat that opens.
- **Two computers opening at the same moment** still end up in one game: the one with the higher computer ID gives way and joins the other, bringing its players with it.
- **If a player's computer goes quiet** for three seconds, a bot takes their seat; when it comes back it gets the same seat.
- **If the host quits,** its players look for the game again, one of them becomes the new host, and the rest join it.

| Option | What it does |
|---|---|
| (none) | Join the game, or host it if there is none. |
| `--join` | Join only; never host. `--join <computer ID>` joins that computer's game. |
| `--solo` | No network: you against three bots. |

`--terminal` uses the computer's own screen; `--monitor NAME` picks a monitor. Without either, the first color monitor attached is used. The minimum display is 39×19 characters; at 46 columns or more a radar appears beside the view.

## Help for players

The game is set up so a first match is winnable.

- **Arrow:** a big yellow arrow points the way to the nearest rival, round corners too. The words above say the same thing ("RIVAL: TURN LEFT").
- **Lined up:** when a rival is in your aim, big yellow brackets stand either side of it, the FIRE button changes to **FIRE NOW!**, and a speaker chirps. You can fire by ear.
- **Aim help:** anywhere within 30 degrees is close enough. The shot goes to the rival, your view swings to face it, and shots at bots bend after them.
- **More room for mistakes:** you can take five hits, have two shots in the air at once, and pick things up from further away.
- **Gentler bots:** they walk and turn slowly, wait before their first shot and between shots, aim less well, and only the closest bot comes after you. Their shots are slow enough to sidestep.

The numbers are at the top of `lib/world.lua` (`BOT_...`, `AIM`, `HP`) and `lib/bot.lua` (`REACT`, `PAUSE`, `WOBBLE`).

## Arenas

The host picks the arena in the lobby with M (or the ARENA button). All seven are original maps built for 2–4 players: each seat starts in its own corner, and there are spare respawn points spread around.

The first three are deathmatch arenas: big rooms joined by corridors, with loops everywhere so there are no dead ends. Rooms are told apart by their walls (Pine3D has no real lights or heights): blue tech, tan stone, and hot rust rooms with a dark red floor. Rapid fire sits in the hottest room, and health packs are tucked away in the quieter rooms, so you are always pulled back toward the fight.

| Arena | Size | Feel |
|---|---|---|
| THE FOUNDRY | 21×17 | Four corner rooms around a small, pillared furnace room with rapid fire in the middle. Every room has two ways out. |
| SLAG PIT | 24×18 | One huge hot room with four pillars, stone side rooms, and a corridor loop all the way round the outside. |
| NINE ROOMS | 19×16 | A three-by-three block of rooms, doors on every side, the hot room in the centre. |
| PINE MAZE | 16×16 | Twisty corridors and short sightlines. |
| RING ROAD | 18×18 | An outer loop around a walled core with a crossroads inside. Good for chases. |
| PILLAR HALL | 16×16 | One big room broken up by pillars. Long sightlines, so keep sidestepping. |
| TWIN COURTS | 20×16 | Two courtyards joined by a central hall and side doors. |

Map key, for anyone drawing a new arena in `lib/world.lua`: `#` blue wall, `%` stone wall, `&` rust wall, `.` floor, `,` hot floor, `1`–`4` seat starts, `r` respawn point, `R` rapid fire, `+` health pack.

## Health packs and streaks

A white box with a red cross is a health pack. Touch it while hurt and you are back to full health; at full health you run straight past it. It comes back 10 seconds after it is taken. Tag three rivals without being tagged and everyone hears about it ("ON A TEAR!"), then again at five and eight.

## Rapid fire

An orange diamond floats near the middle of every arena, and the radar marks it with an orange **R**. Run through it to grab **RAPID FIRE** for 8 seconds: three shots in the air at once instead of two, and a much shorter wait between shots. Your shots turn orange and the status line counts down. Getting tagged ends it early. The diamond comes back 15 seconds after someone takes it, and bots go for it too.

## Controls

| Action | Keys | Buttons (click or monitor tap) |
|---|---|---|
| Run forward or back | W/S, or Up/Down (hold) | ↑ GO, ↓ BACK |
| Sidestep (strafe) left or right | A/D, or comma/period (hold) | |
| Turn left or right | Q/E, or Left/Right arrows (hold) | ← TURN, TURN → |
| Fire (a quick tap counts) | Space or either Ctrl | FIRE |
| Pick the arena (host, lobby or results) | M | ARENA |
| Start or restart the match (host) | Enter | START, NEW MATCH |
| Scores during play | Tab | |
| Help | F1 or H | HELP |
| Menu (the match keeps running) | P | MENU |
| Rejoin after losing the host | R | RETRY |
| Quit | Backspace | QUIT |

Each tap on a button holds that control briefly; for continuous movement, hold the keys.

## How it works

`lib/world.lua` is the whole game: the arena, movement with wall sliding, bullets, hits, tags, respawns and the win. It runs at a fixed ten ticks per second and has no clock, terminal or network dependency, so a match from a given seed always plays the same way. `lib/bot.lua` routes bots through the maze by breadth-first search, turns them toward any rival in plain sight, and fires once they are lined up.

`lib/net.lua` speaks rednet protocol `pine-face-v3` (every computer in a match needs this version). Players find the game by broadcasting `find`; the host answers `here` and also broadcasts `here` every two seconds, which is how two hosts notice each other and merge. The host owns the only copy of the world, steps it, and sends every player a compact snapshot each tick. Players send only which keys they're holding. The host remembers a fire press until its next tick, so a quick tap is never lost between two ticks. `lib/render.lua` builds the walls, floor, Smileys and bullets as Pine3D objects once per arena, and each frame draws only those near you and in front of you. `lib/ui.lua` draws the scoreboard, hearts, radar, lobby and results.

## Tests

`tests/beginner.lua` plays a slow, clumsy pretend player against three bots in every arena and fails if it stops winning most matches. `tests/display.lua` checks that the screen never flickers. Both run in CI: `lua5.4 tools/screens/pinegames.lua --test pine-face tests.beginner tests.display` from `cc-arcade`.

Run `tools/test_craftos.sh RESULT_DIRECTORY` (CraftOS-PC, headless). The tests cover:
- an arena where every tile can be reached
- wall sliding
- bullets that stop at walls
- the hit, tag and respawn timings
- spawn shields
- the tenth tag ending the match
- snapshot round trips
- a deterministic four-bot match played to a winner
- host and clients over a fake rednet: finding the game, joining, a full game, dropouts, rejoining, the host quitting, two hosts at once
- whole apps opened with no options: the first hosts, the rest join, always exactly one game
- input
- layouts at three sizes
- rendering every phase, plus the real event loop

The tests also leave screen dumps (`*.json`) in the result directory, which `tools/render.py` turns into PNGs.

These are emulator checks. Networked play has not yet been tried between real Minecraft computers.
