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
- `turtleos/strategies/crafter/autocraft.lua`: the one Autocrafter, a stationary Crafting Turtle job that is also a standalone program (the installer's AUTOCRAFTER role, alias `autocraft`). Its patterns and sides live in `/autocraft.json` (one pattern per line; a missing file starts with the tier-ups and obsidian, plus any old `/recipes.lua`). Patterns are `{name, pattern = "EEE|E E|EEE", key, keep, makes, stock, yields}` (with `stock`, `possible` caps crafts at what's short of `stock` of `makes`, counted in `list()` plus a separate output chest) or the compress short form `{compress, into, tiers, base}`. Ready-made sets are in `turtleos/autocraft_presets.json`, built by `python3 cc-turtleos/tools/autocraft_presets.py` from the tables in `compress.lua` and `essence.lua`. An Advanced Peripherals RS Bridge directly below or above wins over chests: the network is input and output (`bridgeItems` from `getItems`, `bmove` exportItem/importItem with the AP 0.8 then 0.7 shapes, dir "up"/"down"), and the first step of a compress chain (`keepIn`) leaves `keep` (default 64) of the plain item. Otherwise chests are found by `layout` each start unless `autocraft sides` fixed them (`"fixed": true`): input is the chest in front, else it turns to the first chest beside or behind; an empty chest on top is an optional buffer; output is a chest below, beside, behind or on top, else the input itself. With a buffer, items move `input.pushItems(buffer)` then suck, and out by dropping into the buffer and `buffer.pushItems(dest)`. Without one, `take` moves the wanted stack to the input's slot 1 (moving slot 1's item to a free slot first) and sucks, and results are dropped straight into front/top/bottom. A result that is an ingredient of another pattern goes back to the input; Infusion Crystals only ever go back to the input. Ready-made configurations (`CONFIGS`: COMPRESSOR, ESSENCE, ESSENCE TIER-UPS, OBSIDIAN, MY OWN) replace the patterns with preset sets; the first start asks (`pickConfig`), `autocraft setup` asks again, and the TurtleOS job has it as the "Makes" option (applied only when it differs from the saved `config`, so patterns added later stay). Commands: setup, list, add (paste JSON), learn, load, remove, sides.
- `turtleos/strategies/crafter/compress.lua`: stationary Crafting Turtle job. It turns (never moves) to take recipe inputs from chests on its four sides and the spare chest on top, picking a stack by moving it to the chest's slot 1 with `pushItems` and sucking. An adjacent RS Interface (peripheral type contains `interface`) is never sorted: the turtle sucks its first filled slot only if that's a recipe input. An Advanced Peripherals RS Bridge (type `rs_bridge`) directly above or below the turtle moves items straight into and out of the turtle through `bmove`. Advanced Peripherals changed the argument order: 0.8 (ATM10) is `exportItem("@up", {name=, count=, toSlot=})` with slots from 1 and returns `nil, "INVENTORY_NOT_FOUND"` on a miss; 0.7 is `exportItem({name=, count=, toSlot=}, "up")` with slots from 0. `bmove` tries 0.8 first, falls back to 0.7 on "bad argument", and remembers which worked. Errors print the call, way, item, count, slot and reason on short lines. The mock bridge (`AP_VERSION`) throws "bad argument" for the wrong shape and checks slot ranges. AP reads side names like `"left"` relative to the bridge itself, so a bridge beside the turtle is reached by compass direction: `findDir` sends 1 item north/east/south/west, keeps the way that lands in the turtle (taking strays back with `importItem`), and saves it in `/.compress_bridge_dir`. Calls to a side bridge go through `bcall`, which faces home first. Totals use one `getItems()` call. `keep` (option "Keep singles in storage", default 64, bridge only): the first input of each chain (`chains[base]`, built from `RECIPES` rows marked `uncraft`) keeps `keep` in the network; compressing uses only the amount above it. When it drops below, `refill` uncrafts from the lowest tier the network has (All The Compressed has a shapeless 1 -> 9 decompress recipe for every block), only as many as needed, so leftovers stay under 9 and are not re-pressed. Built-in recipes come from `ATC_BLOCKS` (All The Compressed 1.21.1 compress recipes: 199 blocks, tiers 1-9, three with a tier-0 "makes" step); recipes carry `group` (the block) and an optional `tier`; `upTo` skips higher tiers, and `chainOrder` runs higher tiers first. `compressor choose` saves block words in `/.compress_blocks`. `compressor setup` (standalone) saves input and results sides in `/.compress_setup` (`input=top left` / `output=left`); when that file exists the job uses it and never guesses (`compressor auto` deletes it). Auto refuses to guess when the only chest is beside the turtle and there's no Interface or bridge. `outputSide` names a fixed output chest (never an input or the bridge buffer); a buffer that empties itself is taken to be an Importer chest and becomes the output. `resultsTo` (Auto by default) picks the output: the side saved in `/.compress_output` (prefixed `v2:`), a plain chest beside when inputs come from an Interface or bridge (the Importer chest), the bridge, an Interface, a chest below, or a plain chest beside (which then stops being an input). It only sends its own craft results out, stashes anything else in a chest, saves its facing in `/.compress_facing`, and puts everything back on stop or error. It also runs as a standalone program: it returns the job only when `...` is the module name from `require`.
- `turtleos/strategies/crafter/essence.lua`: stationary Crafting Turtle job for Mystical Agriculture, between a big essence chest and a tube. It turns (raw `turtle.turnLeft/Right`, not `nav`, since it never moves) and saves its facing in `/.turtleos/essence_facing` before every turn. Every adjacent inventory except the tube side and output sides is a source; each turtle slot remembers which chest it came from and goes back there. It picks a stack by having the chest `pushItems` that exact slot into an empty buffer chest (found on the first run as the first empty inventory beside, above or below it, and saved in `/.turtleos/essence_buffer`) and then sucking the buffer; items go back the same way. Don't reorder slots within a chest: Sophisticated Storage chests move one stack per call and merge inserts into matching stacks, so slot order can't be controlled. Infusion Crystals (any name containing `infusion_crystal`) may only ever be dropped into the chest: `sendOut` takes an explicit slot-to-item list and refuses them, `pull` puts back anything it didn't ask for, and errors or stops return everything to the chest. Its recipe table was generated from the MA 1.21 `recipe/essence/*.json` files (single-ingredient shaped recipes only); essences with several outputs use `DEFAULTS` unless the player picked one with `essence choose` (saved in `/.turtleos/essence_choices`). It also runs as a standalone program: it returns the job only when `...` is the module name from `require`.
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

turtlesim has no `turtle.craft`, so the Autocrafter has its own mock run in plain Lua (5.2 or newer, with its own mock JSON and file system), from `cc-turtleos/`: `lua tests/autocraft_mock.lua`. The Compressor has one too: `lua tests/compress_mock.lua`. The Essence crafter has one as well (Lua 5.3 or newer): `lua tests/essence_mock.lua`.

`cycles=N` (farm jobs only) stops after N cycles. `stop_resume.lua` presses Q after N forward moves (`hard` presses it twice, stopping in place), then resumes. `preview.lua` shows the menu at the real 39x13 turtle size.
