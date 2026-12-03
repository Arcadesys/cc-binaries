# Mekanism Processing

A computer that keeps your Mekanism machines fed from your Refined Storage network.
You say what goes into which kind of machine. The machines send their results back
into storage themselves.

![Processing screen](../docs/img/processing.png)

## Set up

1. Put a **wired modem** on the computer, the **RS Bridge** and **every machine**, and join
   them with networking cable. Right-click each modem so it turns red.
2. Set each machine to send its output back into storage: auto-eject into a pipe, or an
   RS Importer on the output side.
3. Install with the installer: **MORE**, then **PROCESSING**. It starts on boot.

It finds the bridge and the machines by itself, and looks again every 30 seconds and
whenever something is connected, so new machines join on their own.

## The screen

Each pattern has a number and a status in words:

| Status | Means |
| --- | --- |
| WORKING | Items went into a machine this round |
| STOCKED | Storage already has the "stock" amount |
| NO INPUT | Storage has none to spare (after "keep") |
| MACHINES FULL | Every machine for it is full or busy with something else |
| NO MACHINE | No machine of that kind on the network |
| OFF | Turned off |

Keys: **1-9** turn a pattern off and on (or tap it on a monitor), **P** adds a ready-made
pattern, **Q** stops. A monitor anywhere on the network shows the same, as big as it fits.

## Ready-made patterns

| Pattern | Machine | What it does |
| --- | --- | --- |
| Raw ores to dust | Enrichment Chamber | Every raw ore (`c:raw_materials`) the chamber knows |
| Dust to ingots | Energized Smelter | Every dust (`c:dusts`) with a furnace recipe |
| Infused alloy | Metallurgic Infuser | Iron + redstone until 256 alloys, keeps 64 iron |
| Cobblestone to gravel | Crusher | Until 1,024 gravel, keeps 256 cobblestone |
| Gravel to sand | Crusher | Until 1,024 sand, keeps 256 gravel |
| Logs to planks | Precision Sawmill | Keeps 64 of each log |

Don't turn on two patterns that undo each other (dust to ingots and ingots to dust).

## Your own patterns

Type `process add` and paste one line of JSON:

```
{"name":"Iron dust","machine":"enrichment","in":["minecraft:raw_iron"],"out":"mekanism:dust_iron","stock":512}
```

- `machine`: enrichment, crusher, smelter, compressor, combiner, infuser, purifier,
  injector, sawmill, pigment, dissolution, oxidizer. Factories of any tier count. Any
  other word matches part of a peripheral name, for other mods' machines.
- `in`: the items. `["a","b"]` is one of each. For different amounts, use
  `[{"name":"a","count":8},{"name":"b","count":1}]`; the first is the main item and
  the rest follow it in that ratio.
- `tag` instead of `in`: anything in storage with that tag, one item at a time.
- `out` + `stock`: stop once storage has this many. `makes`: how many one operation makes.
- `keep`: leave this many of each input in storage.

Other commands: `process list`, `process load` (ready-made, by number), `process remove N`,
`process off N`, `process on N`, `process machines` (what it found). Patterns are saved in
`/process.json`.

## How it moves items

The RS Bridge exports straight into each machine by its network name. A machine that is
full, busy, or has no recipe for the item takes nothing, so it is safe to try again.
It sends 16 at a time per machine (`"batch"` in `/process.json`) every 5 seconds (`"wait"`).

Tests: `lua5.4 tests/run.lua` and `lua5.4 tests/screens.lua OUT_DIR` from this folder.
