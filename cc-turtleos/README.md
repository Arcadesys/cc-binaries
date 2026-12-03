# TurtleOS

Back to the [main README](../README.md).

TurtleOS is a menu of turtle jobs. The easy way to install it is the main installer: pick **TURTLE**. To install only TurtleOS on a turtle:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/cc-turtleos/install.lua
```

Pick a role, then a job. Each job has a **How to set up** page, options you can change with the arrow keys, a fuel estimate, and **Start on boot**, which keeps it working after a chunk reload. Press Q while it runs to send it home.

| Job | What it does |
| --- | --- |
| Builder › Arcade console | Builds a 5x4 advanced monitor screen with the computer in the floor under it, three button pedestals 3 blocks in front, and redstone in floor grooves from each button to its own side of the computer |
| Crafter › Autocrafter | One Crafting Turtle for any grid recipe. Its patterns live in `/autocraft.json`: load ready-made sets (essence, tier-ups, compressed blocks, obsidian), paste JSON, or show it a recipe once. Crafts whatever its chest has enough for |
| Crafter › Compressor | A Crafting Turtle that compresses every block All The Compressed knows (cobblestone, darkstone, dirt, ores and nearly 200 more), 1x up to 9x, plus Mekanism Refined Obsidian. Easiest with one RS Bridge touching it; chests and Interfaces work too. Built for Refined Storage (an Importer takes the results); only moves items it knows; add more inputs in `/compress_recipes.lua` |
| Crafter › Essence crafter | A Crafting Turtle between a big chest of Mystical Agriculture essence and a tube into storage. Sends Fertilized Essence into the tube, makes Supremium from every 256 Inferium, and crafts resource essence into items (9 diamond essence into a diamond) |
| Farmer › Crop farm | Harvests ripe wheat, carrots, potatoes and beetroot, replants, and fills empty farmland |
| Farmer › Sugar cane farm | Cuts cane (or cactus) down to the bottom block so it regrows |
| Farmer › Tree farm | Chops and replants a 4x4 grid of trees |
| Miner › Branch miner | Main tunnel with side branches, follows ore veins, tosses stone, places torches, unloads at a chest when full, and resumes after a reboot |

Every moving job drops its output in a chest behind the turtle's start spot and takes fuel from the turtle's inventory or a chest under that spot. The Autocrafter, the Compressor and the Essence crafter are different: they never move and need no fuel. See [Autocrafter setup](#autocrafter-setup), [Compressor setup](#compressor-setup) and [Essence crafter setup](#essence-crafter-setup) below. Writing a new job: see [`agents.md`](./agents.md).

## Autocrafter setup

One Autocrafter for any crafting-grid recipe: essence into items, essence tier-ups, compressed blocks, obsidian, or anything you add. Each turtle keeps its patterns in `/autocraft.json` and crafts whichever one its input chest has enough for. It can't run machines or the Mystical Agriculture Infusion Altar.

1. **Make a Crafting Turtle**: craft a turtle together with a crafting table. It needs no fuel and never moves.
2. **An RS Bridge right below (or above) it**, or **a chest next to it** on any side. With a bridge it takes ingredients straight from your Refined Storage network and puts results back in, no chests needed; compressing keeps 64 of each plain block in the network. Otherwise: It turns to face the chest, takes ingredients from it and puts results back in it, so your storage can import and export through that one chest.
3. **Optional: an output chest** below (or beside) the turtle gets the results instead.
4. **Optional: an empty chest on top**, connected to nothing. Every item then passes through it, which helps with big chests (Sophisticated Storage) that don't keep their slot order.
5. Install it: pick **AUTOCRAFTER** in the installer (it starts on boot by itself), or **Crafter › Autocrafter** in TurtleOS.
6. **Pick what it makes.** The first time it starts, it asks: **COMPRESSOR** (every All The Compressed block, 1x to 4x), **ESSENCE** (every essence into its item, plus Inferium up to Supremium), **ESSENCE TIER-UPS**, **OBSIDIAN**, or **MY OWN** (start empty). Change it later with `autocraft setup`, or the **Makes** option in TurtleOS. These replace the old Compressor and Essence crafter set-ups; add or remove patterns on top of them as below.

It finds its chests by itself each time it starts. To fix them instead: `autocraft sides left bottom` (input on the left, output below; add `top` for an empty buffer chest on top). `autocraft sides auto` goes back to finding them.

**Chains run by themselves.** A result that is an ingredient of another pattern goes back into the input chest, so 256 Inferium becomes 1 Supremium and cobblestone goes all the way to 4x. Everything else goes to the output. Infusion Crystals only ever go back to the input chest.

### Patterns

| Command | What it does |
| --- | --- |
| `autocraft setup` | Pick a ready-made configuration: COMPRESSOR, ESSENCE, ESSENCE TIER-UPS, OBSIDIAN or MY OWN |
| `autocraft list` | Shows the turtle's patterns, numbered |
| `autocraft load essence` | Every Mystical Agriculture essence recipe, including Clay balls (water + dirt essence) and Sand (fire + dirt essence). Dirt essence never becomes plain dirt. `autocraft load essence coal iron` loads just those |
| `autocraft load compress cobblestone dirt` | All The Compressed blocks, 1x to 4x. Add `9x` for more tiers |
| `autocraft load tiers` / `obsidian` | Essence tier-ups, and 8 Obsidian Essence into Obsidian |
| `autocraft add` | Paste one line of JSON: a pattern, a list of them, or a whole `/autocraft.json` |
| `autocraft learn` | Put one of each ingredient in the turtle's left 3x3 in the recipe's shape. It crafts once and saves the pattern |
| `autocraft remove 3` | Deletes pattern 3 |

A pattern is one line of JSON. Copy the shape from JEI: rows split by `|`, a space for an empty cell, and a letter for each item:

```json
{"name":"Iron block","pattern":"III|III|III","key":{"I":"#c:ingots/iron"}}
```

A key is an item ID, a tag starting with `#`, or a list of either. `"keep":"X"` marks a tool that stays after crafting, like an Infusion Crystal. `"makes":"refinedstorage:64k_storage_part","stock":7` crafts only until 7 are in the system (the RS network with a bridge, or the chests without one); `autocraft load storage` adds 64k storage parts that way. A compressing chain has a short form: `{"name":"Cobble","compress":"minecraft:cobblestone","into":"allthecompressed:cobblestone","tiers":4}`. To find an item's ID, turn on advanced tooltips with F3+H.

**Copying a turtle.** `/autocraft.json` is the whole setup. Paste its contents into `autocraft add` on another turtle to give it the same patterns and sides. An essence with several results (Chicken makes Feathers, Eggs or Chicken) loads its usual one; ask for another by its result: `autocraft load essence egg`.

If a pattern doesn't craft, the turtle puts the items back, says "didn't craft", and skips it until it restarts. The old `/recipes.lua` is read once, the first time, and copied into `/autocraft.json`.

## Compressor setup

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

## Essence crafter setup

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

[`turtlesim/`](../turtlesim/README.md) runs any turtle script against a simulated turtle and world in CraftOS-PC, with a report of fuel, ores and failed actions:

```
turtlesim/turtle path/to/script.lua
turtlesim/turtle mine --seeds 1-8 --length 64   # cc-factory branch miner across 8 ore layouts
turtlesim/turtle harness                        # all cc-factory harnesses, headless
```

