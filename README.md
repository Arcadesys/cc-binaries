# cc-binaries

ComputerCraft (CC:Tweaked) programs for All the Mods 10: a factory dashboard, turtle jobs, a free arcade, a casino that pays out in iron, a disco, and a movie theater.

One line installs any of them. Every computer then keeps itself up to date.

![The installer's menu: FACTORY, TURTLE, ARCADE, CASINO, DISCO, THEATER and MORE, each on its own coloured band](docs/img/install-menu.png)

## Contents

- [Install](#install)
- [FACTORY: dashboard and storage genie](#factory)
- [TURTLE: farming, mining and crafting jobs](#turtle)
- [PROCESSING: Mekanism machines fed from storage](#processing)
- [FISSION REACTOR: stops it before it gets hurt](#fission-reactor)
- [DRACONIC REACTOR: runs it, stops it before it explodes](#draconic-reactor)
- [POCKET TO-DO: what to do next](#pocket-to-do)
- [PINE FACE: a network of Smiley tag computers](#pine-face)
- [PINE 500: a network of racing computers](#pine-500)
- [ARCADE: games, free to play](#arcade)
- [The games](#the-games)
- [Attract mode: a cabinet that plays itself](#attract-mode)
- [CASINO: games cost credits, pay out iron](#casino)
- [Pine Grand Prix: the race wall](#pine-grand-prix)
- [DISCO: 3D wallpapers on every monitor](#disco)
- [THEATER: Pine Tube](#theater)
- [Updates and the admin menu](#updates-and-the-admin-menu)
- [Controls](#controls)
- [More programs](#more-programs)
- [For developers](#for-developers)
- [License and credits](#license-and-credits)

---

## Install

Use an **Advanced Computer**, because most programs need colour. Turtle jobs need a turtle. HTTP must be on, which it is unless the server's owner turned it off. Type this one line:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/install.lua
```

A big menu asks what the computer is for. Tap a choice, or type its number.

| Choice | What the computer becomes |
| --- | --- |
| **FACTORY** | Factory dashboard and the storage genie |
| **TURTLE** | TurtleOS jobs. Turtles only |
| **AUTOCRAFTER** | Just the Autocrafter, started on boot. Paste a JSON pattern to set one up. Turtles only |
| **ARCADE** | Seven games, free to play. Small screens are fine |
| **CASINO** | Every game costs credits and pays out in iron |
| **DISCO** | 3D wallpapers on every colour monitor |
| **THEATER** | Pine Tube: YouTube videos on a 3D cinema screen |
| **MORE** | Single programs and older tools, **PROCESSING** (Mekanism factories), **FISSION REACTOR**, **DRACONIC REACTOR**, **POCKET TO-DO**, **PINE FACE** and **PINE 500** |

To skip the menu, add the choice to the end of the line. For example, an arcade:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/install.lua arcade
```

The other words are `factory`, `turtle`, `processing`, `reactor`, `draconic`, `pocket`, `faceball`, `pine500`, `casino`, `disco` and `theater`.

---

## FACTORY

Your base on a monitor: power, items in storage, and which machines are working. It needs an RS Bridge on your Refined Storage network.

![Factory dashboard: two 3D machine blocks, with POWER, 71% ITEMS and MACH in giant letters underneath](docs/img/factory-3d.png)

**FIND** searches your storage with a big on-screen keyboard. The answer is a giant YES or NO.

![Search screen: the word IRON typed in, a giant YES, and 48,850 Iron Ingots in storage](docs/img/factory-find.png)

**GET** is the storage genie. Ask for any item and the genie puts it in a chest.

![Genie screen: GRANTED in giant letters, and 16 Iron Ingot in the chest](docs/img/factory-genie.png)

Type `fm` to start it again after quitting. More in the [Factory Manager README](./factory-manager/README.md).

---

## TURTLE

TurtleOS is a menu of turtle jobs: farms, a branch miner, and crafting turtles. Each job has a **How to set up** page and a **Start on boot** switch.

| Job | What it does |
| --- | --- |
| Crop farm | Harvests and replants wheat, carrots, potatoes and beetroot |
| Sugar cane farm | Cuts cane or cactus so it regrows |
| Tree farm | Chops and replants a 4 x 4 grid of trees |
| Branch miner | Tunnels, follows ore veins, places torches, unloads at a chest |
| Autocrafter | Crafts any saved JSON recipe from a chest or RS Bridge, with a menu to turn recipes on and off (also its own installer choice, AUTOCRAFTER) |
| Arcade console | Builds a 5 x 4 monitor arcade cabinet with three buttons |

Set-up steps for every job are in the [TurtleOS README](./cc-turtleos/README.md).

---

## PROCESSING

Feeds the Mekanism factories from your Refined Storage network. A pattern is an item and what to do with it: smelt, enrich, crush, compress, combine, purify, inject, infuse or saw. The factories send their results back into storage themselves.

![Processing screen: Raw Iron ENRICH keep 64 WORKING, Cobblestone CRUSH keep 1,024 OFF, Raw ores ENRICH WORKING, Logs SAW NOTHING TO DO](docs/img/processing.png)

1. Put one of each Mekanism factory on the network: a wired modem on the computer, the RS Bridge and every factory. Right-click each modem so it turns red.
2. Set each factory to push its output back into storage (auto-eject into a pipe or an RS Importer).
3. Install it: **MORE**, then **PROCESSING** (or add `processing` to the end of the install line).
4. Press **P**, pick an item from storage, pick what the factory does, and say how many to keep. Or pick a ready-made pattern.

Press **S** to smelt every dust into ingots, from any mod. It keeps as many of each dust as you say, and never takes redstone.

![Dust smelter menu: 1 smelt all of it, 2 keep 64 of each, 3 keep 256 of each](docs/img/processing-dust-smelter.png)

Every furnace on the network smelts too: SMELT is spread across all of them and the Smelting Factories, with fuel and results handled for you. Any pattern can stop at a maximum (for example, 1,024 copper ingots in storage).

A vanilla **Crafter** on the network can craft too (**0 CRAFT** after picking an item, or an Autocrafter recipe). It needs to touch the computer or a Redstone Relay.

**B BUILD** works backwards from something you want: type **steel casing** (or any Mekanism machine), say how many, and it crafts, enriches, infuses and smelts whatever is missing, ingredient by ingredient, from what's in storage. Anything nothing can make is named in orange (**NEEDS 4 Osmium Ingot**).

![BUILD plan for 4 steel casings: enrich carbon, infuse enriched iron and steel dust, smelt steel ingots and glass, craft the casings](docs/img/processing-build-plan.png)

Stuck leftovers too small for any recipe (2 raw iron in an enricher) are pulled back into storage by themselves.

Press a pattern's number (or tap it on a monitor) to turn it off and on. **D** deletes one. More in the [Mekanism Processing README](./mek-processor/README.md).

---

## FISSION REACTOR

Watches a Mekanism fission reactor and stops it (SCRAM) when it gets too hot, takes any damage, runs low on coolant, or its hot coolant or waste tank is nearly full. After a stop it stays off until you press **START** and every gauge reads OK.

![Fission Reactor screen: RUNNING, Temperature 640 K OK, Damage 0 % OK, Coolant 97 % OK, Hot coolant 12 % OK, Waste 31 % OK, Fuel 86 % OK, with STOP, START and burn rate buttons](docs/img/reactor.png)

1. Put a wired modem on the computer and on the reactor's Logic Adapter (or a Reactor Port). Right-click each modem so it turns red.
2. Install it: **MORE**, then **FISSION REACTOR** (or add `reactor` to the end of the install line).
3. A monitor and a speaker on the same network are used too: big text with touch buttons, and an alarm when it stops the reactor.

**S** stops it, **R** starts it, **+** and **-** change the burn rate. Closing the program stops the reactor too. More in the [Fission Reactor README](./fission/README.md).

---

## DRACONIC REACTOR

Charges, runs and steers a Draconic Evolution reactor. It opens and closes the two flux gates by itself to keep the heat and the shield steady, and shuts the reactor down before it gets dangerous.

![Draconic Reactor screen: RUNNING, Steering for 5000 C, Temperature 5000 C OK, Shield 53 % OK, Core energy 37 % OK, Fuel used 0 % OK, Backup 506 B OK, Making 3.83 M OP/t, You keep 2.00 M OP/t, with STOP, START and power buttons](docs/img/draconic.png)

1. Put a wired modem on the computer, on one Reactor Stabilizer and on both flux gates. Right-click each modem so it turns red.
2. Install it: **MORE**, then **DRACONIC REACTOR** (or add `draconic` to the end of the install line).
3. Press **G** and pick the gate that feeds the reactor. Then **R** charges it and starts it.

**One thing it can't save you from: losing the power line that feeds the shield.** Feed it from full storage, never straight from a generator. Read the [Draconic Reactor README](./draconic/README.md) before you put fuel in.

---

## POCKET TO-DO

A home screen for the pocket computer that always shows what to do next in your world, big and plain, black on white.

![Pocket To-Do: NEXT UP, Build a Mekanism Enrichment Chamber for ore doubling, D DONE and L LATER buttons, then the next four tasks](docs/img/pocket-todo.png)

1. Install it on a pocket computer: **POCKET TO-DO** is first on a pocket's menu (on a computer it's under **MORE**), or add `pocket` to the end of the install line. It opens every time the pocket turns on.
2. **A** adds a task: type it, then pick **DO IT NEXT** or **ADD TO THE END**.
3. **D** marks the next task done. **L** moves it to the end of the list.
4. **T** shows every task: pick one with the arrows or a tap, then **T** moves it to the top, **U** and **J** move it up and down, **E** edits it, **X** deletes it. **F** shows finished tasks; **R** puts one back on top.
5. **P** opens apps: **Pine Tube (sound)**, Factory, the Storage Vault, the arcade if they are installed, GPS, the installer, and any program you add with **N**.

**Pine Tube (sound)** plays the sound of Pine Tube videos on a pocket with a speaker (craft the pocket with a speaker). Drag `.tube` or `.dfpwm` files onto the pocket's screen; **O** plays, **P** pauses, **S** stops. Make small song files at home with `python3 pinetube/tools/make_tube.py --sound-only requests.txt` (about 2 minutes fit in 700 KB). **F** saves a YouTube link for that list, or plays it live when a converter is set. From the shell: `listen`.

From the shell: `todo add <text>`, `todo next <text>` (do it next) and `todo list`. Tasks are saved in `/.todo.json`. Every button shows its key and a word, so nothing depends on colour, and a plain (grey) pocket works too.


---

## PINE FACE

A computer that is only for Pine Face, the four-player Smiley tag game. Use it for a room of Pine Face computers on their own network.

1. Put a wireless or ender modem on every Pine Face computer. A colour monitor is optional; without one the game uses the computer's screen.
2. Install it on each one: **MORE**, then **PINE FACE** (or add `faceball` to the end of the install line).
3. Each computer boots straight into Pine Face. The first one turned on hosts the game, and every other one joins it. There is only ever one game.
4. The host presses **ENTER** (or **START**). Empty seats play as bots.

If the host is switched off, the others find each other and one of them takes over as host. Keys: **W/S** run, **A/D** sidestep, **Q/E** turn, **SPACE** fires, **BACKSPACE** quits. From the shell: `face`. More in the [Pine Face README](./computercraft_scripts/pine-face/README.md).

---

## PINE 500

A driving game for up to four players, one computer each. It starts on **EASY**: you only steer. On **HARD**, hard hits wreck cars.

![Pine 500 on EASY: a giant white sign says RIGHT with an arrow, before a bend to the right](docs/img/game-500-easy.png)

![Pine 500 on HARD: your red car from behind on a wide grey road, three other cars ahead, 4TH, LAP 2/5, 205 MPH, and a yellow banner saying CRASH LEFT](docs/img/game-500.png)

1. Put a wireless or ender modem on every racing computer. With no modem you race three bots.
2. Install it on each one: **MORE**, then **PINE 500** (or add `pine500` to the end of the install line).
3. The first computer on hosts the race, and every other one joins it. The host presses **ENTER** (or **START**).
4. The host picks the track with **M**: the Pine Speedway oval, the Grand Prix circuit, or **Laguna Seca**, the real track with its Corkscrew.
5. Steer with **A** and **D**. On **EASY**, which is how it starts, the car does the gas and brakes, and nothing wrecks you. Press **E** in the lobby for **HARD**: then **W** is gas and **S** brakes. **V** changes the view. On a touch screen, tap **GAS** once and it stays on.

![Pine 500 at Laguna Seca: turning left into the Corkscrew at the top of the hill, with the rest of the track far below](docs/img/game-500-laguna.png)

![Pine 500: a red banner says CRASH, the wrecked red car tumbles nose down beside the concrete wall with wheels off](docs/img/game-500-crash.png)

A wreck stays on the road for everyone else to dodge, then you get a new car. **YELLOW FLAG** tells you which side a crash ahead is on.

**Sound.** Attach a speaker for simple arcade noises: a buzz for the engine, a high squeal when the tyres slide, a lower chirp when you brake, a rumble on grass, and thumps for knocks and crashes.

**Spectator screen.** Put a modem and a wall of Advanced Monitors on one more computer and install **MORE**, then **PINE 500 SCREEN** (or add `pine500tv` to the end of the install line). It finds the race by itself and follows the cars with a chase camera. It cuts to crashes, spins, close fights, a new leader and the finish as they happen, with everyone's place down the side. It never takes a car. Touch it for the next camera.

![Pine 500 spectator screen: the red car from the driver's seat, the four places down the left side, and 1ST AUSTEN, 199 MPH in giant letters along the bottom](docs/img/game-500-screen.png)

From the shell: `drive`. More in the [Pine 500 README](./cc-arcade/pine500/README.md).

---

## ARCADE

Pine Arcade: Links, Lanes, Face, Pine 500, Pine Words, Jack and Shut the Box on one computer, free to play. No card, no credits, no iron. Small screens are fine.

Slots, Roulette and the Grand Prix are in the [CASINO](#casino), so the arcade fits on one computer's disk.

![Pine Arcade menu: Pine Shut the Box on the carousel, with BACK, PLAY and STARTUP buttons along the bottom](docs/img/arcade-menu.png)

Turn the carousel with the arrows at the sides. Tap **PLAY**.

**STARTUP** picks what the computer starts into: the menu, or one game in [attract mode](#attract-mode).

When you install, the installer asks **WHAT DOES THIS CABINET PLAY?** Pick EVERY GAME for the menu, or one game for a one-game cabinet.

---

## The games

The arcade has every game except Slots, Roulette and the Grand Prix. A casino **GAME CABINET** has every game except Links, Lanes and Pine 500, and every game costs credits.

### Pine Links: mini golf

Aim, set the power, swing. Par 3.

![Pine Links: a green fairway with the cup marked, big AIM, POWER and SWING buttons](docs/img/game-links.png)

### Pine Lanes: bowling

Ten frames, one to four players.

![Pine Lanes: a bowling lane with the pins at the end, big MOVE, AIM, POWER, HOOK and ROLL buttons](docs/img/game-lanes.png)

### Pine Face: maze tag

Four Smileys tag each other in a maze. Bots fill empty seats. A big yellow arrow points to the nearest rival, and the button says FIRE NOW! when you are lined up.

![Pine Face: a Smiley between big yellow brackets, a radar on the right and a red FIRE NOW! button](docs/img/game-face.png)

### Pine 500: driving

Race three bots, or your friends. Try not to hit the wall. See [PINE 500](#pine-500).

### Pine Words

Guess the day's Minecraft word in six tries.

![Pine Words: CRANE guessed, a grid of empty rows, a big on-screen keyboard](docs/img/game-words.png)

### Pine Slots

Pull the arm or press SPIN.

![Pine Slots: three reels on a red and gold machine, WINNER! 1 CREDITS](docs/img/game-slots.png)

### Pine Jack: blackjack

Hit, stand, double or split.

![Pine Jack: a pair of eights against a dealer six, with HIT, STAND, DOUBLE and SPLIT buttons](docs/img/game-jack.png)

### Pine Shut the Box

Roll two dice and shut the tiles that add up. In the Arcade it is free for 1 to 4 players: tap how many, take turns, lowest score wins.

![Pine Shut the Box: tiles 1 to 9 on a scoreboard, a fox mascot, and a ROLL button](docs/img/game-box.png)

### Pine Roulette

A small wheel, 0 to 15. Tap the board to put chips on bets, then SPIN.

![Pine Roulette: the 3D wheel stopped on 13 ODD, YOU WIN 3, with ODD and 11-15 marked WON](docs/img/game-roulette.png)

### Pine Grand Prix

A four-car race you bet on. See [Pine Grand Prix](#pine-grand-prix).

---

## Attract mode

A cabinet can sit on one game. It shows a title card, then the game plays itself, with **TOUCH TO PLAY** along the bottom.

![Attract mode title card: PINE LANES in big yellow letters, a bowling pin and ball, TOUCH TO PLAY](docs/img/attract-title.png)

![Attract mode demo: Pine Lanes bowling by itself, with TOUCH TO PLAY along the bottom](docs/img/attract-demo.png)

- It is silent until someone touches it.
- A tap starts the real game.
- After 90 seconds with nobody playing, a countdown shows, then the cabinet goes back to attract mode.

To start it by hand, type `attract` and the game's name:

```
attract pinelanes
```

Hold **Ctrl+T** at the computer to leave attract mode.

---

## CASINO

Every game costs credits. Good games pay out in iron.

The casino is several computers on one wired network. The installer asks which one this is:

![Casino question: GAME CABINET, RACE WALL, BETTING KIOSK, CASHIER and HOUSE BANK](docs/img/install-casino-jobs.png)

| Computer | What it does |
| --- | --- |
| **GAME CABINET** | Slots, Jack, Box, Roulette, the race, Face and Pine Words. Can be one game |
| **RACE WALL** | The big race screen, 8 x 6 monitors |
| **BETTING KIOSK** | Touch screen under the race wall |
| **CASHIER** | Iron in, credits to a player, iron out |
| **HOUSE BANK** | The one computer that keeps the money. Set this up first |

Set-up steps:

1. Join every casino computer with wired modems. Right-click each modem so it turns red.
2. Install **HOUSE BANK** first. It only keeps the records, so it needs no chests.
3. Install the other computers. Each one finds the house bank and joins it by itself.
4. Put the iron in the **CASHIER**'s storage: an RS Bridge, a drawer or a chest. The cashier finds it by itself. Press **F** there to count it.
5. Press **P** on the house bank to open the casino.
6. The installer offers an admin PIN. It keeps players out of the admin menu.

This casino is for friends on a private server. Nothing checks who is really at the screen.

More in [the house guide](./cc-arcade/derby/README.md).

### Prizes in iron

Each arcade game costs 1 credit. The cashier turns each credit into one iron ingot.

| Game | Prize |
| --- | --- |
| Pine Lanes | Score 120: 1 iron. 160: 2. 200: 4. 250: 8. A perfect 300: 25 |
| Pine Links | Par: 1 iron. Birdie: 3. Hole in one: 10 |
| Pine Face | Win the match: 1 iron (your credit back) |
| Pine 500 | Win the race on HARD: 2 iron |
| Pine Words | 1 to 5 iron, once a day per player |

To change them, edit `/casino-prizes.json` on a game computer. The defaults are in [`cc-arcade/casino/prizes.lua`](./cc-arcade/casino/prizes.lua).

**Who are you?** There are no cards. Each player picks a five-letter word and a mascot. Every casino screen lists the players A to Z in big tiles. Tap your name, then PLAY. NEW PLAYER makes a new one. Your mascot and name show in every game. You are signed out after 3 minutes without play, or when you tap SIGN OUT.

![WHO ARE YOU? screen: big name tiles with a mascot each, and EXIT, NEW PLAYER and MORE buttons](docs/img/casino-who-are-you.png)

---

## Pine Grand Prix

Four cars race on the race wall. Players bet at the kiosk.

![Race wall: BETS CLOSE IN 42S in giant letters over the starting grid, with the four cars and their odds below](docs/img/race-betting.png)

**The betting clock.** The wall shows PLACE YOUR BETS. The first bet starts a 2-minute clock. Then the race starts.

![Race wall during the race: a helicopter shot of the cars, with the running order at the bottom](docs/img/race-racing.png)

**Crashes.** Cars bump, spin and crash. About half the races have a crash. A crashed car gets going again, so all four cars finish and every bet still counts. The wall shows CRASH, the car's number and its name in big letters.

![Race wall crash: LIVE, CRASH, 1 RED BLAZE in big letters over a wrecked red car, with CRASHED beside its name in the running order](docs/img/race-crash.png)

![Race wall result: WINNER: BLUE COMET in giant letters, with the finishing order](docs/img/race-result.png)

**At the kiosk**, tap SIGN IN and pick your name. The kiosk shows your mascot and name in big letters at the top, so you know the bet is yours. Tap the name to switch players. Pick a car, then pick a stake. The ticket goes on your account, and a win is paid to your balance. If someone else signs in halfway through, the kiosk starts over for them.

**Try it without a house.** Type `race practice` on any computer. The kiosk runs with three pretend players (ALPHA, BRAVO and DELTA) and a pretend house on that one computer. Tap the name strip to swap players. If a monitor is attached, the race shows on it. Nothing is real money and nothing is saved.

![Kiosk: four big car buttons, RED BLAZE, BLUE COMET, GREEN GHOST and GOLD STORM, each with what it pays](docs/img/kiosk-pick.png)

![Kiosk stake screen: BET 5, BET 10 or BET 20, with what each pays, and 2ND: HALF BACK, 3RD: QUARTER BACK](docs/img/kiosk-stake.png)

**The podium.** After the finish, the race wall shows the podium: 1st, 2nd and 3rd, then who bet on which car and how much each player won or lost, by player name. It stays up until the next race opens. To show it on a screen of its own, set up a computer like the race wall and run `race podium`.

**Payouts.** A winning car pays its odds. Second place gets about half the stake back. Third gets about a quarter back. Fourth gets nothing.

---

## DISCO

One computer plays 3D wallpapers on every colour monitor attached to it. Tap a monitor for the next scene.

![The six wallpaper scenes: sunset drive, neon city, high roller dice, data tunnel, lucky sevens and warp speed](docs/img/disco-scenes.png)

![Two monitor walls at once: HIGH ROLLER and ROULETTE](docs/img/disco-two-walls.png)

---

## THEATER

Pine Tube plays YouTube videos on a 3D cinema screen on your biggest colour monitor, with sound on every speaker.

![Pine Tube: a sunset video on the screen of a red-curtained cinema](docs/img/theater.png)

Videos are small `.tube` files. You make them on your real computer with `make_tube.py`, then drag them onto the THEATER computer's screen in Minecraft. Only convert videos you have the right to use.

The installer asks for a live converter address. Most people press **Enter** to skip it.

Set-up steps are in the [Pine Tube README](./pinetube/README.md).

---

## Updates and the admin menu

**Updates at every start.** Each computer checks GitHub when it starts, and installs the newest release. It waits at most 5 seconds. Offline, it starts anyway. To stay on the version you have, tap **UPDATES ARE ON** in the admin menu, so it says **UPDATES ARE OFF**.

**New changes early.** Most computers wait for a release. To get every change as soon as it is made, bugs and all, tap the **UPDATES** button in the admin menu until it says **UPDATES: EVERY CHANGE**.

**Admin menu.** Type `install`, or press **A** on the STARTING screen.

```
install
```

![Admin menu: UPDATE NOW, CHANGE WHAT IT IS, UPDATES ARE ON, SET ADMIN PIN, INFO and REMOVE EVERYTHING](docs/img/install-admin.png)

| Choice | What it does |
| --- | --- |
| UPDATE NOW | Gets the newest version |
| CHANGE WHAT IT IS | Picks another role |
| CHANGE CASINO JOB | Casino computers only |
| UPDATES | Each tap changes it: ON (finished versions), OFF, or EVERY CHANGE |
| GO BACK TO LAST VERSION | Puts back the files from before the last update |
| SET ADMIN PIN | Keeps players out of this menu |
| INFO | Version, disk space, computer ID |
| REMOVE EVERYTHING | Asks first. Settings files stay |

**Automatic go-back.** If a program crashes twice in a row right after an update, the computer goes back to the version before and starts that.

**No half-updated files.** The installer downloads and checks every file before it writes any. A bad download changes nothing.

---

## Controls

- **Touch.** Every game has big buttons along the bottom of the screen. Tap them on a monitor, or click them.
- **Keys.** Arrow keys, Enter, and 1, 2, 3 work too.
- **Cabinet buttons.** A cabinet can have three real buttons. Type `config` to teach them.
- **Leaving a game.** Tap the small **X** at the top right. At the computer, hold **Ctrl+T**.

---

## More programs

Pick **MORE** in the installer for single programs.

### Storage Vault

A 3D show of your Refined Storage network: the disk drive, a tower for each of your biggest items, and cubes flying in and out.

![Storage Vault: a glowing disk drive in the middle of a blue grid, surrounded by towers of items, 50% FULL](docs/img/storage-vault.png)

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/storage-vault/install.lua
```

Add `demo` to the end to try it without a network.

### One game on one computer

Install one game. `--startup` makes the computer start straight into it.

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/cc-arcade/get.lua pineslots --startup
```

The game names are `pinelinks`, `pinelanes`, `pineface`, `pinewords`, `pineslots`, `pinejack`, `pinebox`, `pineroulette`, `pine500` and `race`. Use `all` for every game.

### Pine Software: games on floppy disks

A casino kiosk that sells games on floppy disks for Eyes of Ender. At home, put the disk in a drive and restart the computer to install the game.

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/cc-arcade/get.lua softstore --startup
```

### cc-factory

An older turtle mining system. Pick it under MORE, or type `install cc-factory`. Read the [safe mining guide](./cc-factory/SAFE_MINING.md) before mining.

---

## For developers

How the installer, the game downloads and the tests work: [docs/DEVELOPERS.md](./docs/DEVELOPERS.md).

---

## License and credits

The code here is under the [MIT License](./LICENSE). Parts made by other people are listed in [THIRD_PARTY.md](./THIRD_PARTY.md), with their own terms.

- 3D graphics: [Pine3D](https://github.com/Xella37/Pine3D) by Xella (MIT).
- Voices: made with ElevenLabs (elevenlabs.io).
- Much of the code was written with Claude, an AI model.

This is a fan project. It is not made or approved by Mojang, Microsoft, the All the Mods team, or the owners of any game or place it is inspired by.
