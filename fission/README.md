# Fission Reactor

A computer that watches a Mekanism fission reactor and stops it (SCRAM) before it can
get hurt. Every state is written in words on a big, high-contrast screen, so nothing
depends on colour alone.

![Reactor screen: RUNNING, every gauge OK](../docs/img/reactor.png)

Type **reactor** at the computer's prompt to open it. It also starts by itself when the
computer boots.

## Set up

1. Build the reactor with a **Fission Reactor Logic Adapter** (or use one of its
   **Fission Reactor Ports**).
2. Put a **wired modem** on the computer and on the Logic Adapter, and join them with
   networking cable. Right-click each modem so it turns red.
3. Optional: a **monitor** (big text, touch buttons) and a **speaker** (rings when it
   stops the reactor) on the same network.
4. Install with the installer: **MORE**, then **FISSION REACTOR**.

## When it stops the reactor

It reads the reactor 4 times a second and stops it when any of these happens:

| Gauge | Stops at | Why |
|---|---|---|
| TEMPERATURE | 1,000 K | Mekanism starts damaging the reactor above 1,200 K |
| DAMAGE | more than 0 % | At 100 % it can melt down |
| COOLANT | under 25 % | No coolant means the heat has nowhere to go |
| HOT COOLANT | 80 % full | A full steam/sodium tank stops cooling |
| WASTE | 80 % full | A full waste tank stops the reactor and backs up |
| MEKANISM | LOCKED | Mekanism itself has locked the reactor |

It also stops it when it can't read the reactor (not formed, a broken reading). If the
modem is knocked off it can't reach the reactor at all; the screen says
**REACTOR NOT FOUND** and the reactor stays off once it is reachable again.

Each gauge says **OK**, **WATCH** (close to its limit) or **STOP**.

![Reactor screen: STOPPED: TOO HOT, the temperature row says STOP](../docs/img/reactor-stopped.png)

## After a stop

The reactor stays off. Starting it from Mekanism's own screen doesn't work: the
computer stops it again. Press **START** (or **R**) on the computer or monitor once every
gauge reads **OK**. START is refused while a gauge says WATCH or STOP.

**Q** or Ctrl+T closes the program, and stops the reactor first, because nothing would
be watching it.

## Keys and buttons

| Key | Button | Does |
|---|---|---|
| S or Space | STOP | Stop the reactor |
| R | START | Start it (only when every gauge is OK) |
| + / - | + BURN / - BURN | Burn rate up or down by 1 mB/t (0.1 on small reactors) |
| Q | | Stop the reactor and close the program |

![Monitor: big text, STOP and START buttons](../docs/img/reactor-monitor.png)

## Limits

```
reactor limits              where it stops the reactor
reactor set maxTemp 900     stop at 900 K instead
reactor set maxWaste 60     stop when the waste tank is 60 % full
reactor set maxBurn 20      never set the burn rate above 20 mB/t
reactor status              the readings, once
```

Limits can be made stricter, never looser than a safe ceiling: 1,150 K, 5 % damage,
10 % coolant, 90 % hot coolant, 90 % waste. Saved in `/reactor.json`. Add
`"alarmSide": "top"` there to also send a redstone signal out of that side while it is
stopped for safety.

## Tests

From this folder: `lua5.4 tests/run.lua` (the safety rules, with a pretend reactor) and
`lua5.4 tests/screens.lua OUT_DIR` then `python3 ../cc-arcade/tools/screens/png.py OUT_DIR`
(pictures of every screen). Not yet tried in Minecraft.
