# Loot Provider

Ask for an item over the wireless network. Loot Provider pulls it out of Refined Storage and drops it in a chest.

## Install

On a CC:Tweaked computer with HTTP enabled:

```
wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/loot-provider/install.lua
```

Options: `--startup` starts it at boot. `--client` also installs the `loot_ask` test client. `--base URL` installs from a fork or branch.

## Build

- A computer with an Advanced Peripherals RS Bridge attached.
- A wireless modem on another side of the computer.
- A chest touching the RS Bridge block (not the computer).
- Optional: a monitor for a live log.

Tell it which side of the bridge the chest sits on:

```
set loot.output east
```

Values: `north`, `south`, `east`, `west`, `up`, `down`. For a chest on a wired modem network, use `set loot.peripheral minecraft:chest_3` instead. `set loot.max 128` changes the per-request cap (default 256).

Start it with `loot`.

## Ask

Any computer with a wireless modem can ask. Replies come back on protocol `loot_reply`.

```lua
rednet.open("back") -- the modem side
local provider = rednet.lookup("loot", "provider")
rednet.send(provider, { type = "request", item = "diamond", count = 16 }, "loot")
local _, reply = rednet.receive("loot_reply", 5)
-- reply = { ok, item, delivered, requested, error, matches }
```

Names match partially. If more than one item matches, nothing is delivered and `matches` lists up to eight candidates. Use the full id (`minecraft:diamond`) to be exact.

Test from the shell with `loot_ask diamond 16` (install with `--client`).

## Safety

Anyone on the wireless network can ask. Edit `CONFIG.allow` in `loot_provider.lua` to list the computer IDs that may order, for example `{ 4, 17 }`.
