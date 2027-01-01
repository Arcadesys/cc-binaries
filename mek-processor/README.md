# Mekanism Processing

A computer that keeps your Mekanism factories fed from your Refined Storage network.
A pattern is an item and what to do with it. The factories send their results back
into storage themselves.

![Processing screen](../docs/img/processing.png)

Type **f** (or **process**) at the computer's prompt to open it. It also starts by itself
when the computer boots.

## Set up

1. Put **one of each Mekanism factory** on the network (smelting, enriching, crushing,
   compressing, combining, purifying, injecting, infusing, sawing; any tier). More of a
   kind share the work.
2. Put a **wired modem** on the computer, the **RS Bridge** and every factory, and join
   them with networking cable. Right-click each modem so it turns red. The factories
   can stand anywhere on the cable.
3. Set each factory's security to **Public**, so the computer can clear a left-over
   chemical when a build needs another one.
4. Nothing to set up for the output: every few seconds the computer takes what each
   factory made back into storage itself (it asks Mekanism what is in the output
   slots). To do it right now and see what it found, type `process empty`.
5. Install with the installer: **MORE**, then **PROCESSING**. It starts on boot.

It finds the bridge and the factories by itself, and looks again every 30 seconds and
whenever something is connected. If a kind of factory is missing, the second line of the
screen turns orange and names it.

## Smelt every dust into ingots

Press **S**, then a number:

1. **SMELT ALL OF IT**
2. **KEEP 64 OF EACH**: smelts the rest.
3. **KEEP 256 OF EACH**: smelts the rest.
4. **TURN IT OFF** (when it is on).

Every dust a furnace can smelt, from any mod, goes through the Smelting Factories and
furnaces and comes back as ingots. The dusts take turns, so a small pile of tin isn't
stuck behind a big pile of something else.

It never takes:

- redstone, glowstone, lithium, sulfur, gems and other dusts that don't make ingots,
- dust a **BUILD** order is using,
- dust another pattern is told to keep.

From the command line: `process smelt`, `process smelt 64`, `process smelt off`.

## Add a pattern

Press **P**, then:

1. **PICK AN ITEM FROM STORAGE**: type part of its name, press its number.
2. **WHAT SHOULD THE FACTORY DO?**: SMELT, ENRICH, CRUSH, COMPRESS, COMBINE, PURIFY,
   INJECT, INFUSE or SAW.
3. **KEEP HOW MANY?**: storage keeps this many; the rest is processed. Enter = all.
4. **STOP AT A MAXIMUM?**: no limit, or stop once storage has 64, 256, 1,024, 4,096
   (or any number) of the result. The result is guessed for ores and dusts (raw
   copper -> copper ingot); press 2 to pick another item. If the result isn't known,
   the pattern waits rather than run without a limit.

Or press **2** for a ready-made one:

| Pattern | Factory | Keeps |
| --- | --- | --- |
| Raw ores (`c:raw_materials`) | Enriching | none |
| Dust to ingots (the same as **S**; `c:dusts`, never redstone, glowstone or other dusts no furnace smelts) | Smelting | none |
| Iron for alloy | Infusing | 256 iron |
| Redstone for alloy | Infusing | 256 redstone |
| Cobblestone (to gravel) | Crushing | 1,024 |
| Gravel (to sand) | Crushing | 1,024 |
| Logs (to planks) | Sawing | 64 of each |

Two-input factories get each input from its own pattern: iron AND redstone into
infusing make infused alloy. Don't turn on two patterns that undo each other (dusts to
ingots and ingots to dust).

## Smelting in furnaces

Every **Furnace**, **Blast Furnace** and **Smoker** with a wired modem smelts too. SMELT
patterns are spread across them and the Smelting Factories; add more furnaces at any
time and they join in. Each round the computer:

- takes what each furnace made back into storage,
- tops up its fuel from storage (coal block, charcoal, coal or blaze rod),
- gives back anything a furnace won't smelt (a Smoker only cooks food, a Blast Furnace
  only ores) and stops offering it that item. Redstone dust goes straight back.

Smelting Factories and Energized Smelters get the same care: their ingots, and anything
in one that a SMELT pattern doesn't feed it (old redstone), go back into storage. An
energy tablet in its battery slot is left alone.

The screen says how many furnaces it found, or **NO FUEL** when they need coal.

## The Crafter (optional)

A vanilla **Crafter** can craft too: iron ingots into blocks, essence into clay, and so on.

1. Put a wired modem on the Crafter (or put the Crafter right against the computer).
2. Redstone: a Crafter against the computer needs nothing more. Otherwise put a
   **Redstone Relay** (CC:Tweaked) against the Crafter, with its own wired modem. Keep
   other redstone things away from that relay: it pulses all its sides.
3. Point the Crafter's face at a chest or hopper that leads back into storage.

Add a pattern with **P**:

- **PICK AN ITEM FROM STORAGE**, then **0 CRAFT**, then how many go in the grid: all 9
  slots (9 ingots -> 1 block), 4 slots (2 x 2), or one slot (1 block -> 9 ingots).
- **AUTOCRAFTER RECIPE**: type part of a name (clay, sand, obsidian, any essence recipe)
  and pick it. These are the turtle Autocrafter's recipes.

Each round it fills the grid from storage (up to 16 crafts), pulses the Crafter once
per craft, and checks the grid emptied. If the Crafter can't make anything from the
grid, everything goes back into storage and the pattern says **CAN'T CRAFT**. Anything
else found in the grid is sent back first (**CRAFTER CLEARED**). Recipes that keep a
tool in the grid (the essence tier-ups with an Infusion Crystal) aren't offered.

## BUILD: make something, and everything it needs

Press **B**, type part of a name (**steel casing**, **enrichment chamber**, **basic
enriching factory**...), pick it, and say how many more. The computer works backwards:
whatever storage doesn't have, it finds a recipe for, and the ingredients of that, all
the way down. Then it shows the plan before anything starts:

![BUILD plan](../docs/img/processing-build-plan.png)

```
ENRICH 4 Enriched Carbon       coal -> enriched carbon
INFUSE 16 Enriched Iron        iron + carbon
INFUSE 16 Steel Dust           enriched iron + carbon
SMELT 16 Steel Ingot
SMELT 16 Glass                 sand
CRAFT 4 Steel Casing
```

Press **1** to start. Every round, each step whose ingredients are in storage runs:
grid recipes go into the Crafter, the rest into the factories (and furnaces for
smelting). The results come back into storage and the next steps run from them. The
screen shows the order (**BUILD Steel Casing 1 / 4**) and what it's making; when storage
holds the amount, it says **DONE**.

- **NEEDS 4 Osmium Ingot** (orange): something nothing on the network can make. Put
  some in storage and it carries on by itself.
- Chemicals come from items: carbon from coal, redstone for circuits, osmium for the
  compressor, flint for oxygen, salt for hydrogen chloride. It enriches first (one
  enriched carbon is worth 8 coal).
- It never takes storage below what a pattern keeps, and **essences always keep a full
  stack (64)**.
- **D** stops an order. It keeps going after a restart.

Some Mekanism parts come from machines that run on gases and liquids, not from a factory,
so BUILD can't make them. Set those machines up to make them on their own into storage,
and BUILD carries on when they arrive. For the **Meka-Tool** that's three things:

| Part | Made by |
| --- | --- |
| HDPE Pellet | Pressurized Reaction Chamber, from ethylene |
| Polonium Pellet | Solar Neutron Activator (fission reactor waste -> polonium), then a Chemical Crystallizer |
| Lithium Dust | Thermal Evaporation Plant (water -> brine -> lithium), Rotary Condensentrator (liquid -> gas), then a Chemical Crystallizer |

Everything else for it (circuits up to ultimate, steel, alloys up to atomic, refined
obsidian, energy tablets, the energy cube, the basic induction cell, the configurator,
the Atomic Disassembler, HDPE sheets from pellets) BUILD makes itself.

**A crafting turtle can do the grid recipes** instead of a Crafter. For an Ultimate
Induction Cell: `autocraft focus induction` on a turtle touching an RS Bridge on the same
storage, and `process build ultimate induction cell` here. The turtle crafts, the
factories make the alloys, steel and glass.

Ultimate Induction Providers work the same way: `autocraft focus provider 2` on the
turtle and `process build ultimate induction provider 2` here, which also makes the
control circuits. Two is what one Gravitational Modulating Unit (creative flight) takes
in All the Mods 10. Each provider needs 256 lithium dust.

A factory holds one chemical at a time. When the next step needs another one, the
computer waits until the factory is empty and dumps the little that is left.

Commands: `process plan NAME [N]` shows the plan without starting, `process build NAME
[N]` starts it, `process builds` lists the orders, `process cancel N` stops one.

The recipes come from Mekanism's, Mekanism Generators' and Minecraft's own recipe files
(Minecraft 1.21.1) in `recipes.lua`. A modpack that changes a recipe isn't known to it.
To rebuild it: `python3 tools/build_recipes.py MEKANISM NEOFORGE MCMETA_DATA
MCMETA_ASSETS` (sparse checkouts of the Mekanism `1.21.x` branch, NeoForge `1.21.1`, and
misode/mcmeta `1.21.1-data` and `1.21.1-assets`).

## Unclogging

A factory can end up holding a pile too small for any recipe: 2 raw iron in an
Enriching Factory (it takes 3 at a time) sit there for ever. Every round the computer
asks each factory what is in its inputs; a pile that is too small and hasn't changed for
3 rounds goes back into storage, where it joins the rest. Patterns also send whole
recipes only (15 raw iron, not 16), so this rarely happens. `process unclog` does it at
once and says what it took out.

Raw ore also never leaves a single one behind in a slot:

- A slot stops at 63 raw ore, not 64 (64 is 21 recipes and 1 left over).
- A leftover already in a slot is topped up to a whole recipe first.
- Raw ore from other mods (AllTheOres, Allthemodium) counts in threes too.

The odd 1 or 2 at the very end stay in storage until more ore comes in.

## The screen

| Status | Means |
| --- | --- |
| WORKING fed 32 | 32 items went into a factory this round |
| NOTHING TO DO | Storage has no more than the "keep" amount |
| FACTORY FULL | Every factory of that kind is full or busy with something else |
| NO ... FACTORY FOUND | That kind of factory isn't on the network |
| SET THE MACHINES TO PUBLIC | The computer isn't allowed to clear a left-over chemical |
| WAITING for the crafting turtle | Everything left is a grid recipe, and there is no Crafter |
| OFF | Turned off |
| AT MAX stops at 1,024 Copper Ingot | Storage has reached the maximum |
| WORKING crafted 4 | The Crafter made 4 this round |
| NO CRAFTER FOUND | A CRAFT pattern, but no Crafter on the network |
| PUT A REDSTONE RELAY ON THE CRAFTER | The computer can't pulse it: see above |
| CAN'T CRAFT THAT | The Crafter has no recipe for that grid; items sent back |

Keys: **1-9** turn a pattern off and on (or tap it on a monitor), **B** builds, **P**
adds, **D** deletes, **Q** stops. A monitor anywhere on the network shows the same, as big as fits.

## Commands

`process list`, `process load` (ready-made, by number), `process remove N`,
`process off N`, `process on N`, `process max N AMOUNT` (0 = no limit), `process factories`
(what it found), and
`process add` to paste a pattern as one line of JSON:

```
{"item":"minecraft:raw_iron","process":"enriching","keep":64}
{"tag":"c:raw_materials","process":"enriching"}
{"item":"minecraft:raw_copper","process":"smelting","max":1024}
{"item":"minecraft:beef","process":"smelting","max":64,"makes":"minecraft:cooked_beef"}
{"process":"crafting","item":"minecraft:iron_ingot","shape":"3x3"}
{"name":"Clay ball","process":"crafting","pattern":"EF |FE ","key":{"E":"mysticalagriculture:water_essence","F":"mysticalagriculture:dirt_essence"}}
```

Crafter patterns use the turtle Autocrafter's format, so its JSON pastes straight in
(add `"process":"crafting"`). `"shape"` is `3x3`, `2x2` or `1`.

Patterns are saved in `/process.json`. Patterns from the first version (`machine`, `in`)
still load.

## How it moves items

The RS Bridge exports straight into each factory by its network name. A factory that is
full, busy, or has no recipe for the item takes nothing, so it is safe to try again.
It sends 16 at a time per factory (`"batch"` in `/process.json`) every 5 seconds (`"wait"`).

Tests: `lua5.4 tests/run.lua`, `lua5.4 tests/build.lua`, `lua5.4 tests/slots.lua` and `lua5.4 tests/screens.lua OUT_DIR` from this folder
(then `python3 ../cc-arcade/tools/screens/png.py OUT_DIR` for the pictures).
