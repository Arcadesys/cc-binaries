# Draconic Reactor

A computer that charges, runs and steers a Draconic Evolution reactor, and shuts it down
before it can explode. Every state is written in words on a big, high-contrast screen.

![RUNNING, Steering for 5000 C, every gauge OK](../docs/img/draconic.png)

Type **draconic** to open it. It also starts by itself when the computer boots.

## Read this first

**If the power that feeds the shield is cut while the core is hot, the reactor explodes,
and no computer can stop it.** The shield keeps draining during a shutdown, and it empties
in seconds.

- Feed the shield from **full storage** (an energy core or an induction matrix), never
  straight from a generator.
- Keep the reactor, both gates, the storage and this computer in **loaded chunks**.
- Never break a stabilizer, a gate, a modem or a cable while it is hot.
- Try it with **one ingot** of awakened draconium first. The explosion is smaller (about 50
  blocks, against 350 for 8 blocks), and the power it needs is much less.
- This was tested against the mod's own math, **not yet in Minecraft**.

## Set up

1. Build the reactor: core, 4 stabilizers around it, 1 energy injector.
2. **Shield gate:** storage, then a flux gate, then the back of the **energy injector**.
3. **Power gate:** the back of **one stabilizer**, then a flux gate, then your storage.
   Leave the other 3 stabilizers with nothing behind them, or power gets out past the gate.
4. Put a **wired modem** on the computer, on **one stabilizer** and on **both flux gates**.
   Join them with networking cable and right-click each modem so it turns red.
5. Better: also put a modem on an **energy core pylon** (or an induction port) of the
   storage that feeds the shield. Then it watches your backup power too.
6. Optional: a **monitor** (big text, touch buttons) and a **speaker** (alarm).
7. Install with the installer: **MORE**, then **DRACONIC REACTOR**.
8. Press **G** and pick the gate that feeds the injector.

![Which gate feeds the reactor? 1 flow_gate_0, 2 flow_gate_1](../docs/img/draconic-gates.png)

The gates need no redstone. The computer sets them.

## Run it

Put in awakened draconium and press **R** (START). It charges, then starts by itself.
Charging a full 8 blocks takes about 750 M OP. One ingot takes about 13 M.

While it charges it measures your power line. If the line is too thin to hold the shield,
it says so and does **not** start the reactor.

| Key | Button | Does |
|---|---|---|
| R | START | Charge it, then run it |
| S or Space | STOP | Shut it down, with the shield held until it is cool |
| + / - | + POWER / - POWER | Heat goal up or down by 250 C. Hotter makes more power |
| G | | Pick which gate feeds the reactor (only when it is off) |
| Q | | Shut it down and close the program |

## When it shuts the reactor down

| Gauge | Stops at | Why |
|---|---|---|
| TEMPERATURE | 8,000 C | Above this the shield drains faster and faster |
| SHIELD | under 30 % | At 0 % it explodes. It is held at about 50 % |
| CORE ENERGY | under 5 % | An empty core heats up very fast |
| FUEL USED | 85 % | Nearly used-up fuel heats up by itself |
| BACKUP | less than 1.5 shutdowns' worth | A shutdown eats a lot of shield power |
| FLUX GATES | a gate is lost | It can't steer without both |

It also stops when it can't read the reactor. After a stop it stays off until you press
**START**. **BACKUP: NOT SEEN** means no storage has a modem, so it can't warn you there.

![STOPPING: BACKUP POWER LOW](../docs/img/draconic-stopping.png)

**MELTDOWN: GET AWAY NOW** means it is too late. You have about a minute. Run.

## Commands

```
draconic status              the readings, once
draconic gates               which gate does what
draconic gates in NAME NAME  two gates feed the shield (two injectors); the rest take power out
draconic limits              the heat goal, and where it stops
draconic set maxTemp 7000    stop at 7,000 C instead
draconic set minBackup 5000000000   keep 5 B OP on top of a shutdown's worth
```

Limits can't be set past a safe ceiling: 8,500 C, 20 % shield, 90 % fuel used. Saved in
`/draconic.json`. Add `"alarmSide": "top"` there for a redstone signal while it is stopped
for safety.

## Tests

From this folder: `lua5.4 tests/run.lua` (a pretend reactor running the math of Draconic
Evolution 3.1.4) and `lua5.4 tests/screens.lua OUT_DIR`, then
`python3 ../cc-arcade/tools/screens/png.py OUT_DIR` (the real program, tick by tick, with
pictures).
