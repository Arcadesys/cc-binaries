# Pine Dungeon

A small first-person dungeon crawler for CC:Tweaked. The left pane is a real Pine3D corridor view; the right pane is the full ASCII map of the current floor, north at the top. Four hand-built floors, each with its own stone colour and its own trick, end in the Warden's arena. Slay the Warden, then step through the End Portal (`O`) to escape.

Copy the entire `pine-dungeon` folder to an Advanced Computer and run `/pine-dungeon/dungeon.lua`. Use `--terminal` for the computer terminal, or `--monitor left` for a named Advanced Monitor. Without either option, the first attached colour monitor is used. The minimum display is 39×19 characters.

## The floors

1. **Stone Halls**: zombies, an emerald, a steak and a treasure chest. Learn to walk and fight.
2. **Mossy Cells**: the ladder is behind a locked door (`+`). The key (`=`) is in the west cell, past a skeleton archer. Behind the door waits a vault chest.
3. **Spike Gallery**: two ways down. The short top corridor has spike traps; the long bottom hall has a skeleton and a creeper. A second key opens a little vault with a golden apple.
4. **Deep Dark**: a campfire heals you, then the Warden.

## Controls

Touch first: the 3D view is the move pad. Tap its left or right side to turn, the middle to step forward (into a monster, chest or door to use it), the bottom middle to step back. Tap the map to enlarge it. The buttons below are ATTACK, EAT, WAIT, MAP and MENU (HELP, NEW GAME and QUIT live in the menu). The arcade's X in the top-right corner always leaves.

Keyboard: arrows or WASD move and turn, Space attacks, E eats, Period waits, Tab shows the map, P opens the menu, F1 help, Q quits.

## What is down there

| Map | What | How it plays |
|---|---|---|
| `z` | Zombie | 1 hit. Walks at you and hits for 1. |
| `k` | Skeleton | 2 hits. Shoots an arrow (1 heart) down any open row or column within 4, then reloads for two turns. Hits for 2 up close. |
| `c` | Creeper | 1 hit. Silent until it is beside you, then it HISSES (it turns white and red). Next turn it explodes for 4, unless you hit it first or step away. |
| `W` | Warden | 14 health. Slams for 2 up close. In an open line it charges a sonic boom (chest glows red) for two turns, then hits for 4; get behind a pillar. Raises two zombies at half health. |
| `=` `+` | Key, locked door | Walk into a door with a key to open it. Keys do not carry between floors. |
| `&` | Chest | Walk into it or ATTACK it: 10 emeralds, or 20 and a steak in a vault. |
| `^` `_` | Spike trap | The spikes stand up every other turn. The map shows what happens after your next move: `_` is safe to step on, `^` hurts for 2. Spikes about to rise next to you click. |
| `%` `$` `*` | Steak, emeralds, golden apple | Steak heals 5 (EAT). The apple adds 2 max hearts and heals you. |

When your hearts are 3 or lower, the HEARTS label turns red and says LOW, and you hear a heartbeat.

## Sound

With a speaker attached, every action has a note cue plus a Minecraft sound: footsteps change with each floor's stone (stone, moss, gravel, sculk), mobs grunt when they notice you, doors creak, chests open, keys jingle, arrows fly, creepers hiss and blow up, spikes clank before they rise, and the Warden sniffs, roars and booms. The speaker plays one Minecraft sound per tick, so they queue up in order. With Pine Arcade installed, the casino host talks too (start, each new floor, the Warden's fall, a vault chest, escape, and death).

## Development

`lib/world.lua` owns the dungeon, combat, movement, and progression with no terminal, renderer, or clock dependency. `lib/render.lua` builds the Pine3D first-person view and restores the terminal palette. `lib/ui.lua` supplies the ASCII map and large tap targets; `lib/input.lua` translates keys and touch coordinates.

`tests/bot.lua` is a simple player used by both campaign tests. Run `tools/test_craftos.sh RESULT_DIRECTORY` for the pure game, input, and display checks. Run `tools/test_runtime.sh RESULT_DIRECTORY` for complete keyboard and monitor campaigns through the real event loop, including monitor resize and detachment. Both scripts use isolated CraftOS-PC data directories. These emulator checks do not establish Minecraft/ATM10 compatibility.
