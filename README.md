# cc-binaries

ComputerCraft programs, consolidated from separate repositories via `git subtree` (each subfolder keeps its original commit history).

## One-command installer

On a CC:Tweaked computer with HTTP enabled, type:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/install.lua
```

A big menu asks what the computer is for. Tap a choice or type its number:

| # | Choice | What it installs |
| --- | --- | --- |
| 1 | **FACTORY** | Factory Manager: the *Hackers*-style Refined Storage vault, the FIND search, and the genie, which hands any item out of storage into a chest. |
| 2 | **TURTLE** | TurtleOS farming, mining and crafting jobs. Turtles only. |
| 3 | **ARCADE** | Pine Arcade and its games (Ball, Links, Lanes, Dungeon, Face, Wordle). Free to play, no house card. |
| 4 | **CASINO** | Asks which casino computer this is: game cabinet, race wall, betting kiosk, cashier or house bank. Every game costs credits; every game pays out in iron. |
| 5 | **DISCO** | Pine Wallpapers in disco mode: one computer drives every colour monitor attached to it. |
| 6 | **THEATER** | Pine Tube: YouTube videos redrawn as a 3D cinema on the biggest colour monitor, sound on every speaker. Needs the converter running on a real computer; the installer asks for its address. See [pinetube/README.md](./pinetube/README.md). |
| 7 | MORE | Single programs: Storage Vault, one wallpaper, one arcade game, cc-factory, the screensaver. |

Or skip the menu with one line per computer:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/install.lua factory
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/install.lua turtle
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/install.lua arcade
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/install.lua casino
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/install.lua disco
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/install.lua theater
```

**Updates at every start.** The installer keeps itself at `/cc/install.lua` and `startup.lua` runs it first. It checks one small file on GitHub (`install/version.txt`), waits at most 5 seconds, and downloads only the files that changed. Offline, it starts anyway. A turtle in the middle of a saved job is not updated. Files of the old role are removed when you pick a new one; settings files are kept.

**Admin menu.** Type `install`, or press **A** on the STARTING screen. It offers:

- **UPDATE NOW**
- **CHANGE WHAT IT IS** (another role)
- **CHANGE CASINO JOB** (casino computers): joins the house again in the new job with the same house bank, and says which computer ID to list on the bank
- **UPDATES ARE ON / OFF**
- **GO BACK TO LAST VERSION**, after an update: puts the replaced files back, and later updates skip that version
- **SET ADMIN PIN**: casino setup offers one too. It keeps players out of this menu; it is not a lock on the computer
- **INFO**: version, source, disk space, computer ID
- **REMOVE EVERYTHING** (asks first; settings files stay)

**Crash safety.** If the program stops with an error twice in a row, each time within a minute of starting, right after an update, the computer goes back to the version before it and starts that. Ctrl+T doesn't count.

**No half-updated files.** Every file's size and checksum is listed in [`install/index.json`](./install/index.json). The installer downloads everything first, checks every file, checks the disk space, and only then writes. A stale or cut-off file from GitHub's cache means "Nothing was changed", never a broken computer.

**Adding a role.** Each choice is a small file in [`install/roles/`](./install/roles), for example `theater.json` with a title, a line of text, the packages from [`install/packages.json`](./install/packages.json) or `arcade` programs, and what to start. Then run `python3 install/build.py` and commit `install/index.json` and `install/version.txt` (CI checks they are up to date).

**Casino set-up.** A game cabinet, race wall, kiosk or cashier joins the house through its wired modem; the installer finds the modem and asks once for the house bank's computer ID (type `id` on the bank computer to see it). The house bank asks for its chests and the IDs of the other computers. See [the house guide](./cc-arcade/derby/README.md).

**Arcade prizes in the casino.** On a house station each arcade game costs 1 credit, and a good game pays iron back as credits on the card (the cashier turns each credit into an iron ingot):

| Game | Prize |
| --- | --- |
| Pine Lanes | best score 120: 1 iron, 160: 2, 200: 4, 250: 8, a perfect 300: 25 |
| Pine Links | par: 1 iron (your credit back), birdie: 3, hole in one: 10 |
| Pine Ball | 2 runs an inning: 1 iron, 3: 2, 5: 4 |
| Pine Dungeon | reach the End Portal: 3 iron |
| Pine Face | win the match: 2 iron |
| Daily Wordle | solved with guesses to spare: 1 to 5 iron, once a day per card on each computer |

Change them on a game computer with `/casino-prizes.json`, for example `{"pinelanes": [[150,2],[220,6]]}` (each step is `[score, iron]`; `[]` turns a game's prizes off). The table lives in [`cc-arcade/casino/prizes.lua`](./cc-arcade/casino/prizes.lua).

The older ids still work: `install genie`, `install fm`, `install turtleos`, `install wallpapers`, and `install arcade <program> [--startup]` for one cabinet game, for example:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/install.lua arcade pineslots --startup
```

cc-factory (under MORE, or `install cc-factory`) installs into `/cc-factory`; after installation, run `cd /cc-factory` and then `turtle_os`. See the [safe mining pilot guide](./cc-factory/SAFE_MINING.md) before mining.

Use `--base https://raw.githubusercontent.com/<owner>/cc-binaries/<branch>` to install from a fork or branch (the first URL must point to that branch too). Updates stay on that branch.

## Storage Vault

[`storage-vault/`](./storage-vault) is a 3D show of your Refined Storage network on a monitor: the disk drive lit by how full it is, a tower for each of your biggest items, and cubes flying in and out as counts change, with broadcast-style camera shots. On a computer, run `wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/storage-vault/install.lua` (add `demo` to try it without a network).

## Pine Wallpapers

[`wallpapers/`](./wallpapers) plays looping 3D scenes on a big monitor, made for the casino's back wall: a synthwave sunset, a neon city flythrough, tumbling dice, a data tunnel, spinning lucky 7s and warp speed. Tap the monitor for the next scene. On a computer, run `wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/wallpapers/install.lua`.

## Factory Manager

[`factory-manager/`](./factory-manager) shows your factory on a monitor: power, item storage (through an RS Bridge), machines working or idle, and low-item alerts. It opens on a 3D view of the factory; tap the monitor for big-text pages. The computer's own screen lists the keys. On a computer, run:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/factory-manager/install.lua
```

It starts right away and again whenever the computer turns on. Type `fm` to start it after quitting. If an old ArcadeOS install is on the computer, the installer offers to remove it. See the [Factory Manager README](./factory-manager/README.md).

## Arcade cabinets

For a computer that runs a single game, install just that game and the files it needs. `--startup` makes the computer boot straight into it:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/cc-arcade/get.lua pineslots --startup
```

| Program | Game |
| --- | --- |
| `pineslots` | [Pine Slots](./cc-arcade/pineslots/README.md): slot machine with a physical pull arm and three buttons |
| `pinejack` | [Pine Jack](./cc-arcade/pinejack/README.md): blackjack |
| `pinebox` | [Pine Shut the Box](./cc-arcade/pinebox/README.md): High Rollers–style grand prize round with thrown dice |
| `race` | Pine Grand Prix: four-car race wall, touch betting kiosk or exhibition |
| `pineball` | [Pine Ball](./computercraft_scripts/pine-ball/README.md): baseball |
| `pinelinks` | [Pine Links](./computercraft_scripts/pine-links/README.md): mini golf |
| `pinelanes` | [Pine Lanes](./computercraft_scripts/pine-lanes/README.md): bowling |
| `pinedungeon` | [Pine Dungeon](./computercraft_scripts/pine-dungeon/README.md): dungeon crawler |
| `pineface` | [Pine Face](./computercraft_scripts/pine-face/README.md): Faceball-style Smiley tag for up to four networked players, bots filling empty seats |
| `wordle` | [Daily Wordle](./cc-arcade/wordle/README.md): the server's Minecraft word of the day in six guesses |

To put every Pine game on one computer and choose between them, install `all`:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/cc-arcade/get.lua all --startup
```

That boots into [Pine Arcade](./cc-arcade/pinearcade/README.md), a Pine3D carousel of the installed games (about 665 KiB in all; the games share one copy of Pine3D). Pick a game to play it, or to make it what the computer starts into; the STARTUP tile switches back to the menu or turns autostart off.

Run it with no program name to choose from a menu. Every install also includes `house`, which joins the computer to the house bank (`house setup station <modem> <host-id>`), and `config`, which teaches the three cabinet buttons. Games run on a practice meter until the computer is a house station.

- `get update`, run in `/arcade`, re-downloads everything for that cabinet from the same source.
- `get boot <program|off>` changes what the computer starts into (the same thing the Pine Arcade menu does).
- `get list` shows the programs.
- `--monitor NAME` picks the screen.
- `--base https://raw.githubusercontent.com/<owner>/cc-binaries/<branch>` installs from a fork or branch.

The download list is [`cc-arcade/manifest.json`](./cc-arcade/manifest.json). It is generated by following each game's `require` calls (`python3 cc-arcade/tools/manifest.py`, also run by `derby/tools/bundle.py`), so regenerate it after adding a module.

## Pine Software: a store that sells games on floppy disks

`softstore` is a casino kiosk. A customer picks a title, puts a floppy in the kiosk's disk drive and Eyes of Ender in the payment chest, and presses BUY. The kiosk moves the price into the vault chest, writes the disk, labels it with the title and ejects it. At home, the customer puts the disk in a drive next to their computer and restarts it; the disk offers to install the title (or run `disk/install`), then starts the computer as usual.

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/cc-arcade/get.lua softstore --startup
```

The kiosk needs a disk drive and two chests joined to the computer by wired modems: customers put Eyes of Ender in the payment chest, and the takings go to the vault. The first run asks which chest is which (`softstore setup` asks again). A title costs 1 Eye of Ender; `softstore price N` changes it. Add `--monitor NAME` for a touch screen.

The shelf is every Pine game, Pine Arcade Complete (all of them), ArcadeOS and TurtleOS. Disks hold an installer, not the game, so they stay small and always install the latest version from GitHub; the home computer needs HTTP. Game disks add to the games already installed, and the Pine Arcade menu shows them all. The kiosk only writes on a blank floppy or a Pine Software disk.

## Testing Pine arcade contracts without Minecraft

Run `python3 cc-arcade/tools/test_contracts.py` with Python 3 and Lua 5.3/5.4
(or an existing LuaTeX installation). The [contract harness](./cc-arcade/tests/README.md)
boots the real house/client modules on isolated fake computers, faults Rednet
messages, checks wallet consumers, and documents the remaining in-game release gate.
The [payout analysis](./cc-arcade/tests/payout-analysis.md) contains proposed,
not-yet-applied single-player tables and the four requested play-mode boundaries.

## TurtleOS: early-game turtle jobs

[`cc-turtleos/`](./cc-turtleos) is a menu of turtle jobs. Install it on a turtle:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/cc-turtleos/install.lua
```

Pick a role, then a job. Each job has a **How to set up** page, options you can change with the arrow keys, a fuel estimate, and **Start on boot**, which keeps it working after a chunk reload. Press Q while it runs to send it home.

| Job | What it does |
| --- | --- |
| Builder › Arcade console | Builds a 5x4 advanced monitor screen with the computer in the floor under it, three button pedestals 3 blocks in front, and redstone in floor grooves from each button to its own side of the computer |
| Crafter › Autocrafter | A Crafting Turtle that crafts from a chest whenever it holds enough for a recipe. Comes with Mystical Agriculture essence tier-ups (Inferium to Supremium) and obsidian; add your own grid recipes in `/recipes.lua` |
| Crafter › Compressor | A Crafting Turtle that compresses every block All The Compressed knows (cobblestone, darkstone, dirt, ores and nearly 200 more), 1x up to 9x, plus Mekanism Refined Obsidian. Easiest with one RS Bridge touching it; chests and Interfaces work too. Built for Refined Storage (an Importer takes the results); only moves items it knows; add more inputs in `/compress_recipes.lua` |
| Crafter › Essence crafter | A Crafting Turtle between a big chest of Mystical Agriculture essence and a tube into storage. Sends Fertilized Essence into the tube, makes Supremium from every 256 Inferium, and crafts resource essence into items (9 diamond essence into a diamond) |
| Farmer › Crop farm | Harvests ripe wheat, carrots, potatoes and beetroot, replants, and fills empty farmland |
| Farmer › Sugar cane farm | Cuts cane (or cactus) down to the bottom block so it regrows |
| Farmer › Tree farm | Chops and replants a 4x4 grid of trees |
| Miner › Branch miner | Main tunnel with side branches, follows ore veins, tosses stone, places torches, unloads at a chest when full, and resumes after a reboot |

Every moving job drops its output in a chest behind the turtle's start spot and takes fuel from the turtle's inventory or a chest under that spot. The Autocrafter, the Compressor and the Essence crafter are different: they never move and need no fuel. See [Autocrafter setup](#autocrafter-setup), [Compressor setup](#compressor-setup) and [Essence crafter setup](#essence-crafter-setup) below. Writing a new job: see [`cc-turtleos/agents.md`](./cc-turtleos/agents.md).

### Autocrafter setup

Use this when a storage system won't autocraft something, but the recipe works in a plain crafting table. It only does crafting-grid recipes. It can't run machines or the Mystical Agriculture Infusion Altar.

1. **Make a Crafting Turtle**: craft a turtle together with a crafting table. It needs no fuel.
2. **Input chest in front** of the turtle. Pipe, transport or export the ingredients into it.
3. **Empty chest on top** of the turtle. Connect nothing to it. A turtle can't pick one item out of a chest, so it moves each ingredient into this chest first and then takes it into the right crafting slot.
4. **Output chest below** the turtle. Pull the results out of it.
5. In TurtleOS, pick **Crafter › Autocrafter**, choose a recipe, and turn on **Start on boot**.

**Mystical Agriculture essence.** Built-in recipes turn 4 essence around an Infusion Crystal into 1 essence of the next tier: Prudentium, Tertium, Imperium and Supremium. Put one Infusion Crystal (or a Master Infusion Crystal) in the input chest along with the essence. The turtle uses it and puts it back in the input chest after each craft, so it never goes to the output. A regular crystal wears out, so a Master Infusion Crystal is best. **Every recipe** keeps upgrading essence all the way to Supremium, so pick the one tier you want unless that's what you're after.

It checks the input chest every few seconds (the **Seconds between checks** option) and crafts up to **Crafts at a time** batches at once. If a recipe doesn't craft, the turtle puts the items back, logs "didn't craft", and skips that recipe until it restarts.

**Adding recipes.** Run `edit /recipes.lua` on the turtle. This file isn't touched when you reinstall. Copy the shape from JEI, one string per row, with a space for an empty cell:

```lua
return {
    {
        name = "Obsidian (MA)",   -- shown in the Recipe option; keep it short
        pattern = { "EEE", "E E", "EEE" },
        key = { E = "mysticalagriculture:obsidian_essence" },
    },
    {
        name = "Iron block",
        pattern = { "III", "III", "III" },
        key = { I = "#c:ingots/iron" },   -- a tag, starting with #
    },
}
```

A key is an item ID, a tag starting with `#`, or a list of either. Add `keep = "X"` for a tool that stays after crafting, as the Infusion Crystal does. To find an item's ID, turn on advanced tooltips with F3+H and hover over the item. Restart the job after editing so it reads the file again. Obsidian (MA) is also built in: 8 Obsidian Essence in a ring makes 8 Obsidian.

### Compressor setup

Compresses every block All The Compressed has: 199 blocks, including cobblestone, cobbled deepslate, darkstone, dirt, sand, logs, ores and storage blocks, each from 1x up to 9x. It also turns Mekanism Refined Obsidian nuggets into ingots. Each tier is 9 of the tier below, so one 4x block is 6,561 cobblestone. The recipe list is built from All The Compressed's own 1.21.1 recipe files (and Mekanism's). Blocks from mods you don't have just never show up.

**The simplest setup: two blocks.**

- A Crafting Turtle.
- An **RS Bridge** (Advanced Peripherals) **touching it**, cabled to your Refined Storage network. Below is best; beside works too.

That's all: no chests, Interface, Importer or Exporter. Run `compressor setup` and answer `y`. The bridge puts inputs straight into the turtle and takes finished blocks and leftovers straight back into the network. A bridge **below or above** the turtle just works. A bridge **beside** it needs one test: the bridge reads "left" as its own left, so the turtle can't name its side. Instead, the first time it runs, the turtle has the bridge send 1 input north, east, south and west, and sees which one lands in the turtle. If the item lands in some other inventory, the turtle takes it straight back. It prints "RS Bridge reaches the turtle (west)" and saves that in `/.compress_bridge_dir`. If no way works, it says "RS Bridge can't reach the turtle".

It works with Advanced Peripherals 0.8 (ATM10) and 0.7. If the bridge reports an error, the turtle shows it on short lines: "RS Bridge error", then the call, the way, the item, the count, the slot and what the bridge said.

**Be careful with "everything".** With an RS Bridge, the turtle compresses every compressible block in your whole network, including iron, gold and diamond blocks. Run `compressor choose` to pick only some, for example `cobble darkstone`. Type `all` to go back to everything.

The rest of this section is for setups without an RS Bridge.

1. **Make a Crafting Turtle**: craft a turtle together with a crafting table. It needs no fuel. It turns in place but never moves.
2. **Inputs.** Put chests on any of the turtle's four sides: front, left, right or behind. Each side can be switched off in the options. **Leave a few empty slots in each chest**: to take one kind of item, the turtle moves that stack into the chest's first slot and then takes it. A chest with stack upgrades can hold hundreds in one slot but only moves 64 at a time, so clearing slot 1 can take several empty slots. If there aren't enough, the turtle says "Empty a few slots" and takes nothing from that chest. You can also point a Refined Storage **Exporter** at the turtle, filtered to the inputs.
3. **Somewhere for results.** The turtle finds it by itself (**Results go to: Auto**), in this order: when inputs come from the network (an Interface or RS Bridge), a **chest beside** it that an RS Importer drains (see below); an **RS Bridge**; an RS **Interface** beside or above it, a **chest below** it (put an RS Importer on it), or a **chest beside** it. It says where on start ("Results go to the Interface above") and remembers that choice. A chest beside that takes results is not used as an input. If there's nowhere, it says so and moves nothing. To choose yourself, set **Results go to** to RS Bridge, Interface, Chest below or Chest beside (standalone: `compressor bridge`, `compressor interface`, `compressor below` or `compressor beside`).
4. **Empty chest on top**, connected to nothing. Leftover inputs, and anything the turtle doesn't recognise, go there. Without it, they go back into an input chest.
5. In TurtleOS, pick **Crafter › Compressor** and turn on **Start on boot**.

**Tell it your sides: `compressor setup`.** The easiest way. It lists what the turtle sees on each side, then asks two questions:

1. **INPUT side?** For example `top` for an RS Interface on top. Several are fine: `top left`.
2. **RESULTS side?** For example `left` for the chest with the RS Importer on it.

It saves your answers and uses them every time, in TurtleOS too. Run `compressor setup` again to change them, or `compressor auto` to go back to guessing.

On every start the turtle also lists what it sees, one side per line ("Top: RS Interface", "Left: chest"). If it can't tell what a chest is for, or something is missing, it stops and says what to place and where, for example "ONLY ONE CHEST: in front. Is that chest input or results? Run: compressor setup".

**Results into a chest with an RS Importer.** Put a plain chest beside the turtle and an RS **Importer on that chest** (not on the turtle: an Importer on the turtle would pull out its inputs too). The turtle puts only finished blocks in that chest, never inputs or unknown items, and the Importer takes them into the network.

- With an Interface or RS Bridge feeding the turtle, **Auto** picks that chest by itself and says "Results go to the chest on the left" (or whichever side).
- To pick the side yourself, set **Output chest side** to Below, Front, Right, Back or Left (standalone: `compressor out=left`). That chest is then never an input.

**Keep singles in storage** (default 64). With an RS Bridge, the turtle always leaves 64 of each plain block (cobblestone, darkstone, flint...) in your network and only compresses what's above that. When you use some and it drops below 64, the turtle uncrafts compressed blocks to fill it back to 64: a 1x first, or a 2x into 1x if there's no 1x, and so on. It uncrafts only what it needs, so nothing gets pressed straight back. Set it to 0 to turn it off. Standalone: `keep=64`. Without an RS Bridge it does nothing, because the turtle can't see how much the network holds.

**Compress up to.** Pick 1x up to 9x (default 4x). The turtle keeps pressing each tier into the next until it reaches that one, and always works on the highest tier first, so 1x blocks don't pile up while cobblestone keeps coming. Only the top tier goes out as a result. Blocks of a lower tier that don't make a full 9 yet are kept as inputs: in the network (with an RS Bridge), in the spare chest, or in an input chest. Standalone: add `1x` to `9x`.

**Why an RS Bridge and not an Interface.** An Interface can't show the turtle what's in your network: Refined Storage 2 only lets a turtle see the 9 slots its filter fills. The RS Bridge finds and moves any item by name.

**Using a Refined Storage Interface.** An Interface can sit on any of the four sides instead of a chest, or **on top, with the turtle right under it** (then there's no spare chest, and leftover inputs go back into the Interface). It works differently from a chest, so set it up like this:

- **Set the Interface's filter to only the inputs**, such as cobblestone and cobbled deepslate. The turtle can't choose which slot to take from an Interface: it always gets the first filled slot. If that holds anything else, the turtle takes nothing and says "Set its filter to only the inputs".
- It compresses whatever the first filter slot holds until the network runs out of it, then moves on to the next one.
- To compress past 1x without an RS Bridge, add the 1x, 2x and 3x blocks to the filter too. Lower tiers go back into the network between crafts, and the turtle needs the filter to get them out again.
- With an Interface, **Results go to: Auto** sends the compressed blocks back **into the Interface**. An Interface sends anything put into a free slot on to the network, so **leave at least one of its slots without a filter**. If it has no room, the turtle waits and says "Interface full".
- Anything the turtle doesn't recognise is never put into the Interface. With nowhere else to put it, the turtle stops and tells you to take it out.
- This comes from Refined Storage 2's source code: an Interface's slots are filled only by its filter, and anything else in them goes back to the network.

**What it moves.** It only takes recipe inputs out of chests. It only sends the results of its own crafts to the output chest. Anything else that ends up in the turtle goes into a chest, never out to storage and never onto the ground. When you stop it, or it hits an error, it puts everything it holds back into a chest and turns back to face the way it started.

**Refined Obsidian.** 9 nuggets make 1 ingot (on by default). 9 ingots make 1 block: that's off by default so your ingots stay ingots. Turn on **Refined obsidian blocks** to compress them.

**Without TurtleOS.** The job file also runs as a program on its own:

```
wget https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/cc-turtleos/turtleos/strategies/crafter/compress.lua compressor
compressor
```

`compressor setup` picks the sides. `compressor choose` picks the blocks. `compressor` uses chests on every side; `compressor front left` uses only those sides. Add `2x` to stop at 2x compressed (default 4x). Add `blocks` to also turn Refined Obsidian ingots into blocks. Hold Ctrl+T to stop; it puts its items back first.

**Adding inputs.** Run `edit /compress_recipes.lua`. Each recipe names its input. `output` is optional, because the turtle learns what the craft made. `size = 2` means 4 in a 2x2 instead of 9 in a 3x3:

```lua
return {
    { name = "Cobblestone 5x", input = "allthecompressed:cobblestone_4x",
      output = "allthecompressed:cobblestone_5x", tier = 5 },
    { name = "Quartz block", input = "minecraft:quartz", size = 2 },
}
```

If one recipe's result is another's input, like compressed cobble into double compressed, the turtle keeps it and crafts again. `tier` is optional: a recipe with a tier above **Compress up to** is skipped. A recipe that doesn't craft is logged as "didn't craft" and skipped until the job restarts.

### Essence crafter setup

For a Mystical Agriculture farm that collects essence in one big chest.

1. **Make a Crafting Turtle**: craft a turtle together with a crafting table. It needs no fuel. It never moves; it only turns.
2. **Big essence chest on the turtle's left.** Chests with stack upgrades (like Sophisticated Storage) are fine.
3. **A tube or pipe on the turtle's right** that carries items into your storage system.
4. **An empty chest beside the turtle** (for example behind it), connected to nothing. This is the buffer. A turtle can't pick one item out of a big chest, so the big chest pushes the exact stack into the buffer and the turtle takes it from there. The turtle finds the buffer by itself on its first run (the first empty chest beside, above or below it), says which side it picked, and saves it in `/.turtleos/essence_buffer`. To choose the side yourself, set **Empty buffer chest is**. The buffer is always left empty.
5. **Put an Infusion Crystal in the chest.** A Master Infusion Crystal never wears out. The turtle takes it out for each Supremium and puts it back. It never sends a crystal into the tube or anywhere else: if anything goes wrong, or you stop the job, everything in the turtle goes back into the chest.
6. In TurtleOS, pick **Crafter › Essence crafter**. If your chest or tube is on another side, change **Chest is on the** and **Tube is on the**. Turn on **Start on boot**.

**More chests.** Any other chest beside, above or below the turtle is used too: the turtle takes essence from all of them, so 128 Inferium in one chest and 128 in another still make a Supremium. Leftovers go back to the chest they came from. It never takes from the tube side, the buffer, or a chest above or below that you picked as an output. To use only the main chest, set **Take essence from** to **main chest only**.

Every 10 seconds (the **Seconds between checks** option) it:

- sends all **Fertilized Essence** into the tube.
- makes **Supremium** whenever the chest holds 256 Inferium Essence: 256 Inferium, 64 Prudentium, 16 Tertium, 4 Imperium, 1 Supremium. The Supremium goes into the tube (option **Supremium goes to**).
- crafts **resource essence into items** whenever there is enough for a craft, for example 9 Diamond Essence into 1 Diamond, 8 Iron Essence into 6 Iron Ingots, or 8 Refined Obsidian Essence into 2 Mekanism Refined Obsidian Ingots. The items go into the tube (option **Crafted items go to**). Leftover essence stays in the chest.

If something is left in the buffer, the turtle moves it into the main chest first. It stops if nothing is on the tube side, so it never drops items on the ground.

The recipes come from Mystical Agriculture's own recipe files. If a crop is turned off in your pack, the turtle says "didn't craft" once and leaves that essence alone.

**Choosing what an essence makes.** Some essences make more than one thing: End essence makes End Stone or Purpur Blocks, Skeleton essence makes bones or arrows, and so on. To choose, stop the crafter and run:

```
essence choose
```

A big-text list shows each of those essences and what it makes now. Type the number of an essence and press Enter, then type the number of what it should make (or **Off** to leave it in the chest). **N** shows the next page and **Q** goes back. Your choices are saved on the turtle in `/.turtleos/essence_choices`, so they survive reinstalls. Start the crafter again to use them. Out of the box, Nature, Dye, Wood, Fish and Mystical Flower essence are off, and the others make the common item (End makes End Stone, Skeleton makes bones).

**Without TurtleOS.** The job file also runs as a program on its own, with the default sides:

```
wget https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/cc-turtleos/turtleos/strategies/crafter/essence.lua essence
essence
```

**Adding recipes.** Run `edit /essence_recipes.lua`. Each line is the essence, the crafting pattern (rows split by `|`, `E` for essence, a space for an empty cell), how many items one craft makes, and a label:

```lua
return {
    -- Check the pattern in JEI. "diamond" means mysticalagriculture:diamond_essence.
    { "diamond", "EEE|EEE|EEE", 1, "minecraft:diamond" },
    -- An essence from another mod: use its full ID (F3+H shows IDs).
    -- { "somemod:something_essence", "EEE|E E|EEE", 8, "label" },
}
```

A line here adds a choice for that essence and becomes what it makes, unless you picked something else with `essence choose`.

## Testing turtle scripts without Minecraft

[`turtlesim/`](./turtlesim/README.md) runs any turtle script against a simulated turtle and world in CraftOS-PC, with a report of fuel, ores and failed actions:

```
turtlesim/turtle path/to/script.lua
turtlesim/turtle mine --seeds 1-8 --length 64   # cc-factory branch miner across 8 ore layouts
turtlesim/turtle harness                        # all cc-factory harnesses, headless
```

## Programs

| Folder | Source repo |
| --- | --- |
| [`cc-turtleos`](./cc-turtleos) | [Arcadesys/cc-turtleos](https://github.com/Arcadesys/cc-turtleos) |
| [`cc-arcade`](./cc-arcade) | [Arcadesys/cc-arcade](https://github.com/Arcadesys/cc-arcade) |
| [`cc-factory`](./cc-factory) | [Arcadesys/cc-factory](https://github.com/Arcadesys/cc-factory) |
| [`cc-screensaver`](./cc-screensaver) | [Arcadesys/cc-screensaver](https://github.com/Arcadesys/cc-screensaver) |
| [`cc-jukebox`](./cc-jukebox) | [Arcadesys/cc-jukebox](https://github.com/Arcadesys/cc-jukebox) |
| [`computercraft_scripts`](./computercraft_scripts) | [Arcadesys/computercraft_scripts](https://github.com/Arcadesys/computercraft_scripts) |

For turtle branch mining, start with the [safe mining pilot guide](./cc-factory/SAFE_MINING.md). It covers bounded jobs, checked return/unload, restart recovery, installation, and the supervised in-world checks required before scaling.

Playing ATM10 from an underground starter base? Follow the [first private mining turtle checklist](./cc-factory/ATM10_FIRST_TURTLE.md), using the cc-factory installer and its down-output/up-supply bay. This is a different implementation from the cc-turtleos miner above; keep the first run supervised.

The [mining fleet guide](./cc-factory/FLEET_MINING.md) adds automatic assignment of pre-approved jobs, durable area reservations, and shared-world turtle-tester scenarios. A lost turtle's area remains quarantined until manually reconciled.

## Pine Grand Prix and diamond house

The [race prototype](./cc-arcade/derby/README.md) adds a shared 3D four-car race on a fixed monitor wall with broadcast camera angles, a touch betting kiosk, and a central diamond-backed arcade wallet. It includes the [venue concept](./cc-arcade/derby/docs/diamond-house-concept.png); live Minecraft acceptance remains pending.

## Pine games

The standalone Pine3D games are in [`computercraft_scripts`](./computercraft_scripts). Copy an entire game folder to a CC:Tweaked computer so its bundled libraries stay beside the launcher.

| Game | Launcher after copying its folder | Details |
| --- | --- | --- |
| [Pine Ball](./computercraft_scripts/pine-ball/README.md) | `/pine-ball/ball.lua` | Furball baseball vs CPU or a 2-player duel |
| [Pine Links](./computercraft_scripts/pine-links/README.md) | `/pine-links/golf.lua` | Furball's Marovitz-inspired Hole 3, par 3 |
| [Pine Lanes](./computercraft_scripts/pine-lanes/README.md) | `/pine-lanes/bowl.lua` | Furball ten-frame bowling for 1–4 players |
| [Pine Dungeon](./computercraft_scripts/pine-dungeon/README.md) | `/pine-dungeon/dungeon.lua` | First-person crawler with an ASCII map |
| [Pine Face](./computercraft_scripts/pine-face/README.md) | `/pine-face/face.lua` | Faceball 2000–style maze tag: four Smileys over rednet, bots in empty seats |

Pine Ball, Pine Links and Pine Lanes run Lua ports of the [furball-simulator](https://github.com/Arcadesys/furball-simulator) sport engines, checked against fixtures generated from the TypeScript. After tuning furball, run `computercraft_scripts/tools/furball-fixtures/update.sh` and then each game's `tools/test_craftos.sh`.

Note: [Arcadesys/computercraft](https://github.com/Arcadesys/computercraft) was skipped — it's an empty repository on GitHub (no commits).
