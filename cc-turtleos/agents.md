# TurtleOS Agent Guide

TurtleOS is a menu for ComputerCraft turtles. The player picks a role (Farmer, Miner), then a job, sets its options, and starts it. Jobs can be set to start on boot, so a turtle keeps working after a chunk reload or server restart.

## Layout

- `boot.lua`: entry point (`startup.lua` runs it). Adds `/` to `package.path` and calls `core.init()`.
- `install.lua`: downloads the files from GitHub. **Its `FILES` list must name every file under `turtleos/`**; update it when adding or removing one.
- `turtleos/menu.lua`: the menu (main → role → job screen).
- `turtleos/lib/`
  - `core.lua`: runs a start-on-boot job (5 second countdown, any key skips it), then the menu.
  - `jobs.lua`: finds jobs, saves their options, runs them with a status screen and a Q-to-stop listener.
  - `nav.lua`: position tracking relative to the job's start spot, saved on every move.
  - `inv.lua`: inventory helpers (find, refuel, refuel from a chest, unload).
  - `field.lua`: the snake-over-a-field loop shared by the crop and sugar cane jobs.
  - `ui.lua`: drawing helpers sized for the 39x13 turtle screen.
- `turtleos/strategies/<role>/<job>.lua`: one file per job. A folder here is a role in the menu.
- `turtleos/strategies/crafter/autocraft.lua`: the one Autocrafter, a stationary Crafting Turtle job that is also a standalone program (the installer's AUTOCRAFTER role, alias `autocraft`). Its patterns and sides live in `/autocraft.json` (one pattern per line; a missing file starts with the tier-ups and obsidian, plus any old `/recipes.lua`). Patterns are `{name, pattern = "EEE|E E|EEE", key, keep, makes, stock, yields}` (with `stock`, `possible` caps crafts at what's short of `stock` of `makes`, counted in `list()` plus a separate output chest) or the compress short form `{compress, into, tiers, base}`. Ready-made sets are in `turtleos/autocraft_presets.json`, built by `python3 cc-turtleos/tools/autocraft_presets.py` from the tables in `cc-turtleos/tools/recipe_tables.lua` (not shipped; the old Compressor and Essence crafter jobs were removed and their tables moved there). An Advanced Peripherals RS Bridge directly below or above wins over chests: the network is input and output (`bridgeItems` from `getItems`, `bmove` exportItem/importItem with the AP 0.8 then 0.7 shapes, dir "up"/"down"), and the first step of a compress chain (`keepIn`) leaves `keep` (default 64) of the plain item. Otherwise chests are found by `layout` each start unless `autocraft sides` fixed them (`"fixed": true`): input is the chest in front, else it turns to the first chest beside or behind; an empty chest on top is an optional buffer; output is a chest below, beside, behind or on top, else the input itself. With a buffer, items move `input.pushItems(buffer)` then suck, and out by dropping into the buffer and `buffer.pushItems(dest)`. Without one, `take` moves the wanted stack to the input's slot 1 (moving slot 1's item to a free slot first) and sucks, and results are dropped straight into front/top/bottom. A result that is an ingredient of another pattern goes back to the input; Infusion Crystals only ever go back to the input. Ready-made configurations (`CONFIGS`: COMPRESSOR, ESSENCE, ESSENCE TIER-UPS, OBSIDIAN, MY OWN) replace the patterns with preset sets; the first start asks (`pickConfig`), `autocraft setup` asks again, and the TurtleOS job has it as the "Makes" option (applied only when it differs from the saved `config`, so patterns added later stay). Commands: menu, setup, list, on/off N, add (paste JSON), learn, load, remove, sides. The menu (`menu`, or M while crafting) is built from `bands` (full-width coloured bands, tap/number/arrows, ON/OFF written in words) and `pages` (long lists with NEXT PAGE and BACK); a pattern with `"off": true` is skipped by `recipesOf`.
- `turtleos/apis/movement.lua`: older movement API, still used by `tree.lua`.
- `extras/`: standalone scripts that run without the menu, e.g. `supremium.lua` (256 inferium essence piped into a Crafting Turtle becomes 1 supremium in the chest on top).
- `tests/`: turtlesim worlds and runners (see below).

Saved state lives in `/.turtleos/` on the turtle: `nav` (position), `options/<role>.<job>`, `progress/<role>.<job>`, `autorun`.

## Job format

```lua
return {
    title = "Crop farm",
    summary = "One line for the job list",
    description = "A paragraph, shown first under How to set up",
    setup = { "1. Step", "2. Step" },
    options = {
        { key = "length", label = "Length", type = "number", default = 9, min = 1, max = 64, step = 1 },
        { key = "side", label = "Field is to the", type = "choice", default = "right", choices = { "right", "left" } },
        { key = "veins", label = "Follow ore veins", type = "bool", default = true },
    },
    estimateFuel = function(opts) return 100 end, -- optional, shown on the job screen
    repeats = true,          -- optional: the fuel estimate is per cycle
    bootResumeOnly = true,   -- optional: on boot, only resume saved progress
    progressText = function(saved, opts) return "branch 3 of 10" end, -- optional: enables Resume
    run = function(opts, ctx) return "Result shown to the player" end,
}
```

`ctx` gives the job: `ctx.opts`, `ctx.resume` (true when continuing after a reboot or Resume), `ctx.status(text)`, `ctx.count(name, n)`, `ctx.log(text)`, `ctx.stopping()`, `ctx.wait(seconds, label)`, `ctx.progress()`, `ctx.saveProgress(table)`, `ctx.clearProgress()`.

Rules for jobs:

- Move with `nav`, never raw `turtle.forward()`, so the position stays saved. `nav.goTo` takes an axis order; pick one that keeps the path inside tunnels or above the field.
- When `ctx.resume` is true, the turtle may be anywhere: go home first.
- Check `ctx.stopping()` at safe points, then go home and return.
- Throw `error("message", 0)` for failures the player should see.

Strategies with only `execute(schema)` (like `tree.lua`) still run: the runner calls `execute` in a loop.

## Testing

[turtlesim](../turtlesim/README.md) runs jobs headless in CraftOS-PC:

```bash
turtlesim/turtle --root cc-turtleos --world cc-turtleos/tests/world_crops.lua cc-turtleos/tests/run_job.lua farmer crops length=5 width=5 cycles=1
turtlesim/turtle --root cc-turtleos --world cc-turtleos/tests/world_cane.lua cc-turtleos/tests/run_job.lua farmer sugarcane length=4 width=3 cycles=1
turtlesim/turtle --root cc-turtleos --world cc-turtleos/tests/world_mine.lua cc-turtleos/tests/run_job.lua miner branch length=24 branch=8
turtlesim/turtle --root cc-turtleos --world cc-turtleos/tests/world_mine.lua cc-turtleos/tests/stop_resume.lua miner branch 150 length=24 branch=8 hard
turtlesim/turtle --root cc-turtleos --world empty --key enter --key enter cc-turtleos/tests/preview.lua
```

turtlesim has no `turtle.craft`, so the Autocrafter has its own mock run in plain Lua (5.2 or newer, with its own mock JSON and file system), from `cc-turtleos/`: `lua tests/autocraft_mock.lua`.

`cycles=N` (farm jobs only) stops after N cycles. `stop_resume.lua` presses Q after N forward moves (`hard` presses it twice, stopping in place), then resumes. `preview.lua` shows the menu at the real 39x13 turtle size.
