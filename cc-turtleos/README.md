# TurtleOS

Back to the [main README](../README.md).

TurtleOS is a menu of turtle jobs. The easy way to install it is the main installer: pick **TURTLE**. To install only TurtleOS on a turtle:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/cc-turtleos/install.lua
```

Pick a role, then a job. Each job has a **How to set up** page, options you can change with the arrow keys, a fuel estimate, and **Start on boot**, which keeps it working after a chunk reload. Press Q while it runs to send it home.

| Job | What it does |
| --- | --- |
| Builder › Arcade console | Builds a 5x4 advanced monitor screen with the computer in the floor under it, three button pedestals 3 blocks in front, and redstone in floor grooves from each button to its own side of the computer |
| Crafter › Autocrafter | One Crafting Turtle for any grid recipe. Its patterns live in `/autocraft.json`: load ready-made sets (essence, tier-ups, compressed blocks, obsidian), paste JSON, or show it a recipe once. Crafts whatever its chest has enough for |
| Farmer › Crop farm | Harvests ripe wheat, carrots, potatoes and beetroot, replants, and fills empty farmland |
| Farmer › Sugar cane farm | Cuts cane (or cactus) down to the bottom block so it regrows |
| Farmer › Tree farm | Chops and replants a 4x4 grid of trees |
| Miner › Branch miner | Main tunnel with side branches, follows ore veins, tosses stone, places torches, unloads at a chest when full, and resumes after a reboot |

Every moving job drops its output in a chest behind the turtle's start spot and takes fuel from the turtle's inventory or a chest under that spot. The Autocrafter is different: it never moves and needs no fuel. See [Autocrafter setup](#autocrafter-setup) below. Writing a new job: see [`agents.md`](./agents.md).

## Autocrafter setup

One Autocrafter for any crafting-grid recipe: essence into items, essence tier-ups, compressed blocks, obsidian, or anything you add. Each turtle keeps its patterns in `/autocraft.json` and crafts whichever one its input chest has enough for. It can't run machines or the Mystical Agriculture Infusion Altar.

1. **Make a Crafting Turtle**: craft a turtle together with a crafting table. It needs no fuel and never moves.
2. **An RS Bridge touching it** on any side, or **a chest next to it** on any side. With a bridge it takes ingredients straight from your Refined Storage network and puts results back in, no chests needed (beside the turtle, it finds which way the turtle is by sending one item each way, and takes back any that lands elsewhere); compressing keeps 64 of each plain block in the network. Otherwise: It turns to face the chest, takes ingredients from it and puts results back in it, so your storage can import and export through that one chest. A chest on the crafting table's side is hidden from the turtle, so it turns to face it.
3. **Optional: an output chest** below (or beside) the turtle gets the results instead.
4. **Optional: an empty chest on top**, connected to nothing. Every item then passes through it, which helps with big chests (Sophisticated Storage) that don't keep their slot order.
5. Install it: pick **AUTOCRAFTER** in the installer (it starts on boot by itself), or **Crafter › Autocrafter** in TurtleOS.
6. **Pick what it makes.** The first time it starts, it asks: **COMPRESSOR** (every All The Compressed block, 1x to 4x), **ESSENCE** (every essence into its item, plus Inferium up to Supremium), **ESSENCE TIER-UPS**, **OBSIDIAN**, or **MY OWN** (start empty). Change it later with `autocraft setup`, or the **Makes** option in TurtleOS. These replace the old Compressor and Essence crafter, which are gone; add or remove recipes on top of them in the menu.

It finds its chests by itself each time it starts. To fix them instead: `autocraft sides left bottom` (input on the left, output below; add `top` for an empty buffer chest on top). `autocraft sides auto` goes back to finding them.

**Chains run by themselves.** A result that is an ingredient of another pattern goes back into the input chest, so 256 Inferium becomes 1 Supremium and cobblestone goes all the way to 4x. Everything else goes to the output. Infusion Crystals only ever go back to the input chest.

### Changing its focus

Press **F** while it's crafting (or pick **FOCUS** in the menu, or run `autocraft focus`). Pick **EVERYTHING**, one ready-made set (**ESSENCE INTO ITEMS**, **ESSENCE TIER-UPS**, **OBSIDIAN**, **ALL THE COMPRESSED**, **STORAGE PARTS**, **ULTIMATE INDUCTION CELL**, **ULTIMATE INDUCTION PROVIDER**), **MY OWN RECIPES**, or **ONE RECIPE ONLY**. It goes straight back to crafting that. Nothing is deleted: the other recipes are only turned OFF, so switching back is one tap. A set the turtle didn't have yet is added. The crafting screen says what it is making now, and the current choice is marked **NOW**. The key works even in the middle of a craft.

From the shell: `autocraft focus compress` (or `all`, `essence`, `tiers`, `obsidian`, `storage`, `induction`, `provider`, `own`, or a recipe number from `autocraft list`).

### The menu

Press **M** while it's crafting, or run `autocraft menu`. Every screen is a stack of big coloured bands with the words written on them. Tap one, type its number, or use the arrow keys and Enter. **Q** goes back.

| Menu | What it does |
| --- | --- |
| **START CRAFTING** | Leaves the menu and crafts |
| **FOCUS: ...** | Shows what it's making now. Tap to change it (see above) |
| **RECIPES** | Every recipe on the turtle, marked **ON** (green) or **OFF** (gray). Tap one to switch it. An OFF recipe is kept but never crafted |
| **ADD RECIPES** | From a ready-made set (essence, tier-ups, obsidian, All The Compressed, storage parts: tap to add, tap again to take out), by showing it in the turtle's grid, or by pasting JSON |
| **REMOVE A RECIPE** | Tap one, then say yes |
| **START OVER AS...** | Replace every recipe with a ready-made configuration |
| **EXIT TO SHELL** | Back to the shell |

### Patterns

| Command | What it does |
| --- | --- |
| `autocraft setup` | Pick a ready-made configuration: COMPRESSOR, ESSENCE, ESSENCE TIER-UPS, OBSIDIAN or MY OWN |
| `autocraft menu` | The menu above |
| `autocraft focus compress` | Makes only that set (or `all`, `essence`, `tiers`, `obsidian`, `storage`, `induction`, `provider`, `own`, or a number) |
| `autocraft list` | Shows the turtle's patterns, numbered, with (OFF) on the ones turned off |
| `autocraft off 3` / `on 3` | Turns pattern 3 off or back on |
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

A key is an item ID, a tag starting with `#`, or a list of either. `"keep":"X"` marks a tool that stays after crafting, like an Infusion Crystal. `"off":true` is a recipe turned off in the menu. `"leave":64` keeps 64 of each ingredient in storage and uses only what's above it. Combining essence (a tier-up: essence around an Infusion Crystal) always does this: a full stack of every essence stays behind; set `"leave":0` on a pattern to use it all. `"makes":"refinedstorage:64k_storage_part","stock":7` crafts only until 7 are in the system (the RS network with a bridge, or the chests without one); `autocraft load storage` adds 64k storage parts that way. `"goal":1` is a stock that calls for its parts: recipes marked `"part":true` (with `"makes"`) are crafted only as many as the goal still needs, all the way down, then the turtle stops. `autocraft focus induction` makes one Mekanism Ultimate Induction Cell that way, and `autocraft focus provider 2` makes two Ultimate Induction Providers (the menu asks how many). Providers also need control circuits of every tier in storage. A compressing chain has a short form: `{"name":"Cobble","compress":"minecraft:cobblestone","into":"allthecompressed:cobblestone","tiers":4}`. To find an item's ID, turn on advanced tooltips with F3+H.

**Copying a turtle.** `/autocraft.json` is the whole setup. Paste its contents into `autocraft add` on another turtle to give it the same patterns and sides. An essence with several results (Chicken makes Feathers, Eggs or Chicken) loads its usual one; ask for another by its result: `autocraft load essence egg`.

If a pattern doesn't craft, the turtle puts the items back, says "didn't craft", and skips it until it restarts. The old `/recipes.lua` is read once, the first time, and copied into `/autocraft.json`.

## Testing turtle scripts without Minecraft

[`turtlesim/`](../turtlesim/README.md) runs any turtle script against a simulated turtle and world in CraftOS-PC, with a report of fuel, ores and failed actions:

```
turtlesim/turtle path/to/script.lua
turtlesim/turtle mine --seeds 1-8 --length 64   # cc-factory branch miner across 8 ore layouts
turtlesim/turtle harness                        # all cc-factory harnesses, headless
```

