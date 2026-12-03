# Mekanism Processing

A computer that keeps your Mekanism factories fed from your Refined Storage network.
A pattern is an item and what to do with it. The factories send their results back
into storage themselves.

![Processing screen](../docs/img/processing.png)

## Set up

1. Put **one of each Mekanism factory** on the network (smelting, enriching, crushing,
   compressing, combining, purifying, injecting, infusing, sawing; any tier). More of a
   kind share the work.
2. Put a **wired modem** on the computer, the **RS Bridge** and every factory, and join
   them with networking cable. Right-click each modem so it turns red.
3. Set each factory to send its output back into storage: auto-eject into a pipe, or an
   RS Importer on the output side.
4. Install with the installer: **MORE**, then **PROCESSING**. It starts on boot.

It finds the bridge and the factories by itself, and looks again every 30 seconds and
whenever something is connected. If a kind of factory is missing, the second line of the
screen turns orange and names it.

## Add a pattern

Press **P**, then:

1. **PICK AN ITEM FROM STORAGE**: type part of its name, press its number.
2. **WHAT SHOULD THE FACTORY DO?**: SMELT, ENRICH, CRUSH, COMPRESS, COMBINE, PURIFY,
   INJECT, INFUSE or SAW.
3. **KEEP HOW MANY?**: storage keeps this many; the rest is processed. Enter = all.

Or press **2** for a ready-made one:

| Pattern | Factory | Keeps |
| --- | --- | --- |
| Raw ores (`c:raw_materials`) | Enriching | none |
| Dusts (`c:dusts`) | Smelting | none |
| Iron for alloy | Infusing | 256 iron |
| Redstone for alloy | Infusing | 256 redstone |
| Cobblestone (to gravel) | Crushing | 1,024 |
| Gravel (to sand) | Crushing | 1,024 |
| Logs (to planks) | Sawing | 64 of each |

Two-input factories get each input from its own pattern: iron AND redstone into
infusing make infused alloy. Don't turn on two patterns that undo each other (dusts to
ingots and ingots to dust).

## The screen

| Status | Means |
| --- | --- |
| WORKING fed 32 | 32 items went into a factory this round |
| NOTHING TO DO | Storage has no more than the "keep" amount |
| FACTORY FULL | Every factory of that kind is full or busy with something else |
| NO ... FACTORY FOUND | That kind of factory isn't on the network |
| OFF | Turned off |

Keys: **1-9** turn a pattern off and on (or tap it on a monitor), **P** adds, **D**
deletes, **Q** stops. A monitor anywhere on the network shows the same, as big as fits.

## Commands

`process list`, `process load` (ready-made, by number), `process remove N`,
`process off N`, `process on N`, `process factories` (what it found), and
`process add` to paste a pattern as one line of JSON:

```
{"item":"minecraft:raw_iron","process":"enriching","keep":64}
{"tag":"c:raw_materials","process":"enriching"}
```

Patterns are saved in `/process.json`. Patterns from the first version (`machine`, `in`)
still load.

## How it moves items

The RS Bridge exports straight into each factory by its network name. A factory that is
full, busy, or has no recipe for the item takes nothing, so it is safe to try again.
It sends 16 at a time per factory (`"batch"` in `/process.json`) every 5 seconds (`"wait"`).

Tests: `lua5.4 tests/run.lua` and `lua5.4 tests/screens.lua OUT_DIR` from this folder
(then `python3 ../cc-arcade/tools/screens/png.py OUT_DIR` for the pictures).
