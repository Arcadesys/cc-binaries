-- turtleos/strategies/crafter/autocraft.lua
-- One Autocrafter for every grid recipe. A Crafting Turtle that never
-- moves: it watches a chest, and crafts any of its patterns as soon as
-- the chest holds enough for one.
--
-- The turtle's patterns live in /autocraft.json, one per line:
--
--   {"name":"Obsidian","pattern":"EEE|E E|EEE","key":{"E":"mysticalagriculture:obsidian_essence"}}
--
--   pattern : the crafting grid as in JEI, rows split by "|", a space
--             for an empty cell. A list of rows works too.
--   key     : what each letter is: an item id, a tag ("#c:ingots/iron"),
--             or a list of either.
--   keep    : letters for tools that survive the craft, like an Infusion
--             Crystal. One goes in, and it goes back to the input chest.
--   compress / into / tiers : a short way to write a compressing chain.
--             {"name":"Cobble","compress":"minecraft:cobblestone",
--              "into":"allthecompressed:cobblestone","tiers":4}
--             makes cobblestone_1x from 9 cobblestone, 2x from 9 1x...
--   makes / stock : craft only until `stock` of `makes` are in the system.
--   makes / goal : the same, and the recipes marked "part" (with "makes")
--             are crafted only as many as the goals still need, all the
--             way down. Nothing extra is made.
--   off     : true when turned off in the menu (kept, but not crafted).
--
-- The same JSON works for any grid crafter: the format is plain data.
--
-- The same file also holds the sides: input (default front), output
-- (default bottom) and buffer (default top: an EMPTY chest, connected to
-- nothing; every item passes through it, because a turtle can't pick
-- one item out of a chest). The buffer must be top, front or bottom.
--
-- A result that is an ingredient of another pattern goes back into the
-- input chest, so chains run on their own (inferium -> supremium,
-- cobblestone -> 4x). Everything else goes to the output chest.
-- Infusion Crystals only ever go back to the input chest.
--
-- Ready-made configurations (CONFIGS): COMPRESSOR, ESSENCE, ESSENCE
-- TIER-UPS, OBSIDIAN or MY OWN. The first start asks which; "autocraft
-- setup" asks again; the TurtleOS job has it as the "Makes" option.
--
-- Commands (also runs without TurtleOS):
--   autocraft              craft until Ctrl+T (asks what it makes, once).
--                          Press M for the menu.
--   autocraft menu         the menu: see recipes, turn them on and off,
--                          add (from a set, the grid, or JSON), remove
--   autocraft setup        pick a ready-made configuration
--   autocraft list         the patterns on this turtle
--   autocraft on N / off N turn pattern N on or off
--   autocraft add          paste one line of JSON: a pattern, a list of
--                          patterns, or a whole /autocraft.json
--   autocraft learn        lay one recipe out in the turtle's grid; it
--                          crafts it once and saves the pattern
--   autocraft load SET [words] [1x-9x]   add ready-made patterns
--   autocraft remove       pick a pattern to delete
--   autocraft sides INPUT OUTPUT [BUFFER]

local CONFIG = "/autocraft.json"
local PRESETS = "/turtleos/autocraft_presets.json"
local OLD_RECIPES = "/recipes.lua" -- the old Autocrafter's file, read once
local GRID = { 1, 2, 3, 5, 6, 7, 9, 10, 11 }
local IN_GRID = {}
for _, s in ipairs(GRID) do IN_GRID[s] = true end
local SIDES = { top = true, bottom = true, front = true, back = true, left = true, right = true }
local NEAR = { top = "Up", bottom = "Down", front = "" } -- buffer sides a turtle can suck from

---------------------------------------------------------------- files

local function readFile(path)
    if not fs.exists(path) then return nil end
    local h = fs.open(path, "r")
    if not h then return nil end
    local text = h.readAll()
    h.close()
    return text
end

local function decode(text)
    if type(text) ~= "string" then return nil, "empty" end
    local ok, v = pcall(textutils.unserializeJSON, text)
    if not ok or v == nil then return nil, "not valid JSON" end
    return v
end

local presetSets
local function presets()
    if not presetSets then
        local v = decode(readFile(PRESETS))
        presetSets = type(v) == "table" and v or {}
    end
    return presetSets
end

-- A preset pattern as it goes into /autocraft.json.
local function clean(p)
    local copy = {}
    for k, v in pairs(p) do
        if k ~= "for" and k ~= "extra" then copy[k] = v end
    end
    return copy
end

-- Ready-made configurations: what a turtle is for. Picking one replaces
-- the turtle's patterns with these preset sets (sides stay).
local CONFIGS = {
    { key = "compressor", title = "COMPRESSOR", line = "All The Compressed blocks, 1x to 4x", sets = { "compress" } },
    { key = "essence", title = "ESSENCE", line = "Essence into items, and up to Supremium", sets = { "essence", "tiers" } },
    { key = "tiers", title = "ESSENCE TIER-UPS", line = "Inferium up to Supremium only", sets = { "tiers" } },
    { key = "obsidian", title = "OBSIDIAN", line = "Obsidian Essence into Obsidian", sets = { "obsidian" } },
    { key = "own", title = "MY OWN", line = "Start empty: paste or learn patterns", sets = {} },
}

local function configNamed(key)
    for _, c in ipairs(CONFIGS) do
        if c.key == key or c.title == key then return c end
    end
end

local function configPatterns(key)
    local list, p = {}, presets()
    for _, set in ipairs(configNamed(key).sets) do
        for _, pat in ipairs(p[set] and p[set].patterns or {}) do
            if not pat.extra then list[#list + 1] = clean(pat) end
        end
    end
    return list
end

local function starter()
    local list = configPatterns("tiers")
    for _, pat in ipairs(configPatterns("obsidian")) do list[#list + 1] = pat end
    return list
end

-- The old Autocrafter's /recipes.lua: a Lua list in the same shape.
local function oldRecipes()
    if not fs.exists(OLD_RECIPES) then return {} end
    local fn = loadfile(OLD_RECIPES, "t", {})
    local ok, list = pcall(fn or error)
    if not ok or type(list) ~= "table" then return {} end
    local out = {}
    for _, r in ipairs(list) do
        if type(r) == "table" and r.name and r.pattern and r.key then
            out[#out + 1] = { name = r.name, pattern = r.pattern, key = r.key, keep = r.keep }
        end
    end
    return out
end

-- Returns the config table and a problem with the file, if any.
local function loadConfig()
    local text = readFile(CONFIG)
    local cfg, err
    if text then
        cfg, err = decode(text)
        if type(cfg) ~= "table" then
            cfg, err = nil, CONFIG .. " is " .. (err or "not a config")
        end
    end
    if not cfg then
        cfg = { patterns = starter() }
        for _, r in ipairs(oldRecipes()) do cfg.patterns[#cfg.patterns + 1] = r end
    end
    if cfg[1] then cfg = { patterns = cfg } end -- a bare list of patterns
    -- CC decodes "[]" as textutils.empty_json_array, which can't be added to.
    local list = {}
    for _, pat in ipairs(type(cfg.patterns) == "table" and cfg.patterns or {}) do list[#list + 1] = pat end
    cfg.patterns = list
    -- Dirt essence is for clay and sand, never plain dirt (Austen): drop
    -- the old ESSENCE preset's Dirt pattern from turtles that have it.
    for i = #list, 1, -1 do
        local p = list[i]
        if type(p) == "table" and p.name == "Dirt" and type(p.key) == "table"
            and p.key.E == "mysticalagriculture:dirt_essence" then
            table.remove(list, i)
        end
    end
    -- Sides are found by looking around, unless "autocraft sides" fixed them.
    cfg.fixed = cfg.fixed == true and SIDES[cfg.input] and SIDES[cfg.output] and true or nil
    if not cfg.fixed then cfg.input, cfg.output, cfg.buffer = nil, nil, nil end
    if cfg.fixed and not NEAR[cfg.buffer or ""] then cfg.buffer = nil end
    return cfg, err
end

-- One pattern per line, so the file is easy to read and edit.
local function saveConfig(cfg)
    local enc = textutils.serializeJSON
    local lines = { "{" }
    for _, k in ipairs({ "config", "input", "output", "buffer" }) do
        if type(cfg[k]) == "string" then lines[#lines + 1] = ("  %q: %q,"):format(k, cfg[k]) end
    end
    if cfg.fixed then lines[#lines + 1] = '  "fixed": true,' end
    for _, k in ipairs({ "wait", "batch" }) do
        if tonumber(cfg[k]) then lines[#lines + 1] = ("  %q: %d,"):format(k, cfg[k]) end
    end
    lines[#lines + 1] = '  "patterns": ['
    for i, p in ipairs(cfg.patterns) do
        lines[#lines + 1] = "    " .. enc(p) .. (i < #cfg.patterns and "," or "")
    end
    lines[#lines + 1] = "  ]"
    lines[#lines + 1] = "}"
    local h = fs.open(CONFIG, "w")
    h.write(table.concat(lines, "\n") .. "\n")
    h.close()
end

-- Switch the turtle to a ready-made configuration. Returns its patterns.
local function applyConfig(key)
    local c = configNamed(key)
    local cfg = loadConfig()
    cfg.patterns = configPatterns(c.key)
    cfg.config = c.key
    saveConfig(cfg)
    return cfg.patterns
end

---------------------------------------------------------------- patterns

local function rows(pattern)
    if type(pattern) == "table" then return pattern end
    if type(pattern) ~= "string" then return nil end
    local out = {}
    for line in (pattern .. "|"):gmatch("([^|]*)|") do out[#out + 1] = line end
    return out
end

-- Turn one pattern from the file into recipes the turtle can craft:
-- { name, cells = { {slot, key} }, key, keep }. A compress line becomes
-- one recipe per tier. Returns the list, or nil and a problem.
local function expand(p)
    if type(p) ~= "table" then return nil, "is not a pattern" end
    local name = type(p.name) == "string" and p.name or "?"
    if p.compress then
        if type(p.compress) ~= "string" or type(p.into) ~= "string" then
            return nil, name .. ": compress needs \"compress\" and \"into\""
        end
        local tiers = math.max(1, math.min(9, math.floor(tonumber(p.tiers) or 4)))
        local out, from = {}, p.compress
        if p.base then
            out[#out + 1] = { compress = from, into = p.into, name = name .. " block" }
            from = p.into
        end
        for n = 1, tiers do
            local into = p.into .. "_" .. n .. "x"
            out[#out + 1] = { compress = from, into = into, name = name .. " " .. n .. "x" }
            from = into
        end
        for i, c in ipairs(out) do
            local cells = {}
            for _, s in ipairs(GRID) do cells[#cells + 1] = { slot = s, key = "X" } end
            -- The first step eats the plain item: with an RS Bridge, `keep`
            -- of it stay in the network (Austen's rule).
            out[i] = { name = c.name, cells = cells, key = { X = c.compress }, makes = c.into, keepIn = i == 1 }
        end
        return out
    end
    local grid = rows(p.pattern)
    if not grid or #grid == 0 or #grid > 3 then return nil, name .. ": needs a pattern of 1 to 3 rows" end
    if type(p.key) ~= "table" then return nil, name .. ": needs a key" end
    local cells = {}
    for r, line in ipairs(grid) do
        if type(line) ~= "string" or #line > 3 then return nil, name .. ": rows are up to 3 cells" end
        for c = 1, #line do
            local ch = line:sub(c, c)
            if ch ~= " " then
                if p.key[ch] == nil then return nil, name .. ": no key for '" .. ch .. "'" end
                cells[#cells + 1] = { slot = (r - 1) * 4 + c, key = ch }
            end
        end
    end
    if #cells == 0 then return nil, name .. ": the pattern is empty" end
    -- "stock": N with "makes": item crafts only until N are in the system.
    -- "goal": N is a stock that also calls for its "part" recipes.
    local goal = tonumber(p.goal)
    local stock = tonumber(p.stock) or goal
    if (stock or p.part) and type(p.makes) ~= "string" then
        return nil, name .. ": " .. (goal and "goal" or p.part and "part" or "stock") .. " needs \"makes\""
    end
    -- "leave": N keeps N of each ingredient in storage. Combining essence
    -- (a tier-up: essence around an Infusion Crystal) always leaves a
    -- full stack of the essence it uses (Austen's rule).
    local leave = tonumber(p.leave)
    if not leave then
        local crystal, essence = false, false
        for _, v in pairs(p.key) do
            if type(v) == "string" and v:find("infusion_crystal", 1, true) then crystal = true
            elseif type(v) == "string" and v:find("_essence$") then essence = true end
        end
        if crystal and essence then leave = 64 end
    end
    return { { name = name, cells = cells, key = p.key, keep = type(p.keep) == "string" and p.keep or "",
        leave = leave and math.max(0, math.floor(leave)) or nil,
        makes = p.makes, stock = stock and math.max(0, math.floor(stock)),
        goal = goal and true or nil, part = p.part == true or nil,
        yields = math.max(1, math.floor(tonumber(p.yields) or 1)) } }
end

local function kept(recipe, letter)
    return recipe.keep and recipe.keep:find(letter, 1, true) ~= nil
end

local function isCrystal(name)
    return type(name) == "string" and name:find("infusion_crystal", 1, true) ~= nil
end

-- Does an item (name plus a way to read its tags) fit a key entry?
local function fits(spec, name, tags)
    if type(spec) == "table" then
        for _, s in ipairs(spec) do
            if fits(s, name, tags) then return true end
        end
        return false
    end
    if type(spec) ~= "string" then return false end
    if spec:sub(1, 1) ~= "#" then return spec == name end
    -- Infusion crystals by name too: an RS Bridge may list no tags.
    if spec:find("infusion_crystal", 1, true) and isCrystal(name) then return true end
    local t = tags()
    return t[spec:sub(2)] == true
end


---------------------------------------------------------------- chests

local function isInv(side)
    local p = peripheral.wrap(side)
    return p ~= nil and type(p.list) == "function" and type(p.pushItems) == "function"
end

-- What the turtle sees on each side, one short line each, for the
-- set-up screen: "Left: sophisticatedstorage:chest (chest)".
local SIDE_NAMES = { "front", "left", "right", "back", "top", "bottom" }
local function seen()
    local out = {}
    for _, side in ipairs(SIDE_NAMES) do
        local types = { peripheral.getType(side) }
        local what
        if #types == 0 then
            what = "nothing it can use"
        else
            local names = {}
            for _, t in ipairs(types) do
                if type(t) == "string" and t ~= "inventory" then names[#names + 1] = t end
            end
            what = (#names > 0 and table.concat(names, ", ") or "inventory")
            if what == "workbench" then
                what = "crafting table (hides a chest there)"
            elseif isInv(side) then
                what = what .. " (chest)"
            elseif peripheral.wrap(side) and type(peripheral.wrap(side).list) == "function" then
                what = what .. " (can't move items)"
            end
        end
        out[#out + 1] = side:sub(1, 1):upper() .. side:sub(2) .. ": " .. what
    end
    return out
end

-- Where the chests are: { input, output, buffer (or nil) }, or nil and
-- what's missing. Found by looking around, so any layout works:
--   input  : the chest the turtle faces. If it faces none, it turns to
--            the first chest beside or behind it (no fuel needed).
--   buffer : an EMPTY chest on top, if there is one. Optional; it helps
--            with big chests that don't keep their slot order.
--   output : a chest below, then beside, behind or on top. With none,
--            results go back into the input chest.
local function isBridge(side)
    local t = { peripheral.getType(side) }
    for _, v in ipairs(t) do
        -- "rs_bridge" (Advanced Peripherals 0.8) or "rsBridge" (0.7).
        if type(v) == "string" and v:lower():gsub("_", ""):find("rsbridge", 1, true) then return true end
    end
    return false
end

local function layout(cfg)
    if type(turtle) ~= "table" or type(turtle.craft) ~= "function" then
        return nil, "This turtle has no crafting table. Craft a turtle with a crafting table."
    end
    -- An RS Bridge on any side: the whole network is the input and the
    -- output, no chests needed. ("up" is the way from a bridge below to
    -- the turtle. Beside it, the way is a compass direction the turtle
    -- can't know, so the crafter finds it by trying: see findDir.)
    if not cfg.fixed then
        for _, side in ipairs({ "bottom", "top", "front", "left", "right", "back" }) do
            if isBridge(side) then
                local dir = side == "bottom" and "up" or side == "top" and "down" or nil
                return { bridge = side, dir = dir, input = side, output = side }
            end
        end
    end
    if cfg.fixed then
        if not isInv(cfg.input) then return nil, "No INPUT chest (" .. cfg.input .. "). Or: autocraft sides auto" end
        if not isInv(cfg.output) then return nil, "No OUTPUT chest (" .. cfg.output .. "). Or: autocraft sides auto" end
        local buffer = cfg.buffer and isInv(cfg.buffer) and cfg.buffer or nil
        if not buffer and not (NEAR[cfg.input] and NEAR[cfg.output]) then
            return nil, "Input and output on the sides need an empty chest on top."
        end
        return { input = cfg.input, output = cfg.output, buffer = buffer }
    end
    if not isInv("front") then
        local turns = {
            { "left", function() turtle.turnLeft() end },
            { "right", function() turtle.turnRight() end },
            { "back", function() turtle.turnRight() turtle.turnRight() end },
        }
        for _, t in ipairs(turns) do
            if isInv(t[1]) then t[2]() break end
        end
    end
    -- The crafting table's side hides whatever block is there (it shows
    -- as "workbench"). Turn so that side faces front, and look again.
    if not isInv("front") then
        for _, t in ipairs({ { "left", turtle.turnLeft }, { "right", turtle.turnRight } }) do
            if peripheral.getType(t[1]) == "workbench" and t[2]() and isInv("front") then break end
        end
    end
    if not isInv("front") then return nil, "No chest next to the turtle." end
    local L = { input = "front" }
    local top = isInv("top") and peripheral.wrap("top")
    if top and next(top.list()) == nil then L.buffer = "top" end
    for _, side in ipairs({ "bottom", "left", "right", "back", "top" }) do
        if side ~= L.buffer and isInv(side) and (L.buffer or NEAR[side]) then
            L.output = side
            break
        end
    end
    L.output = L.output or "front"
    return L
end

local BRIDGE_AT = { bottom = "below", top = "above", front = "in front",
    left = "on the left", right = "on the right", back = "behind" }
local function describe(L)
    if L.bridge then return "RS Bridge " .. (BRIDGE_AT[L.bridge] or L.bridge) .. ": in and out" end
    local out = L.output == L.input and "same chest" or L.output
    return ("In %s, out %s%s"):format(L.input, out, L.buffer and (", buffer " .. L.buffer) or "")
end

---------------------------------------------------------------- crafting

-- A crafter for one layout (see layout). ctx: the TurtleOS job context.
local function newCrafter(L, cfg, recipes, ctx)
    local input = peripheral.wrap(L.input)
    local output = L.output ~= L.input and not L.bridge and peripheral.wrap(L.output)
    local buffer = L.buffer and peripheral.wrap(L.buffer)
    local bridge = L.bridge and input
    local keep = math.max(0, tonumber(cfg.keep) or 64)
    local batch = math.max(1, math.min(64, tonumber(cfg.batch) or 8))
    local wait = math.max(1, tonumber(cfg.wait) or 10)
    local self = {}

    local function act(verb, side) return turtle[verb .. NEAR[side]] end

    -- Advanced Peripherals changed exportItem/importItem between versions:
    --   0.8 (ATM10): exportItem("@up", {name=, count=, toSlot=}), slots from 1
    --   0.7:         exportItem({name=, count=, toSlot=}, "up"), slots from 0
    -- Try 0.8 first; on "bad argument" use 0.7, and remember which worked.
    local apiNew, findDir, lost, missing
    local function bmove(method, name, count, slot, quiet)
        if not L.dir and not findDir() then
            if not lost then ctx.log("RS Bridge: can't tell which way the turtle is. Put an item in the network.") end
            lost = true
            return 0
        end
        local key = method == "exportItem" and "toSlot" or "fromSlot"
        local function try(new)
            local f = { name = name, count = count }
            if slot then f[key] = new and slot or slot - 1 end
            if new then return pcall(bridge[method], "@" .. L.dir, f) end
            return pcall(bridge[method], f, L.dir)
        end
        local ok, moved
        if apiNew == nil then
            ok, moved = try(true)
            if not ok and tostring(moved):find("bad argument", 1, true) then
                ok, moved = try(false)
                if ok then apiNew = false end
            elseif ok then
                apiNew = true
            end
        else
            ok, moved = try(apiNew)
        end
        if not ok and not quiet then ctx.log("RS Bridge: " .. tostring(moved)) end
        return ok and tonumber(moved) or 0
    end

    -- Tags as a set, from { "a:b", ... } or { ["a:b"] = true }.
    local function tagSet(raw)
        local tags = {}
        for k, v in pairs(raw) do
            if type(k) == "string" then tags[(k:gsub("^#", ""))] = v and true or nil
            elseif type(v) == "string" then tags[(v:gsub("^#", ""))] = true end
        end
        return tags
    end
    -- Tags of one network item, asked for when the list had none.
    local bridgeTags = {}
    local function tagsOf(name)
        if not bridgeTags[name] then
            local ok, it = pcall(bridge.getItem, { name = name })
            bridgeTags[name] = ok and type(it) == "table" and type(it.tags) == "table" and tagSet(it.tags) or {}
        end
        return bridgeTags[name]
    end

    -- The network as a list like a chest's: { {name, count, tags} }.
    local function bridgeItems()
        local ok, all = pcall(bridge.getItems)
        local out = {}
        if ok and type(all) == "table" then
            for _, it in pairs(all) do
                local n = type(it) == "table" and tonumber(it.count or it.amount)
                if n and n > 0 and type(it.name) == "string" then
                    out[#out + 1] = { name = it.name, count = n, tags = type(it.tags) == "table" and tagSet(it.tags) or nil }
                end
            end
        end
        return out
    end
    -- A bridge beside the turtle: find the compass direction from the
    -- bridge to the turtle by sending out one item each way until it
    -- lands in the turtle. An item that lands somewhere else next to the
    -- bridge is taken straight back. Infusion crystals never go out.
    function findDir()
        local cell
        for i = 1, 16 do
            if turtle.getItemCount(i) == 0 then cell = i break end
        end
        local probe
        for _, it in ipairs(bridgeItems()) do
            if not isCrystal(it.name) then probe = it.name break end
        end
        if not cell or not probe then return false end
        turtle.select(cell)
        for _, d in ipairs({ "north", "south", "east", "west" }) do
            L.dir = d
            local moved = bmove("exportItem", probe, 1, cell, true)
            local got = turtle.getItemCount(cell)
            if got > 0 then
                bmove("importItem", probe, got, cell, true)
                ctx.log("RS Bridge " .. (BRIDGE_AT[L.bridge] or L.bridge) .. " reaches the turtle " .. d)
                lost = nil
                return true
            end
            if moved > 0 then bmove("importItem", probe, moved, nil, true) end
        end
        L.dir = nil
        return false
    end
    local function list()
        if bridge then return bridgeItems() end
        return input.list()
    end

    -- Empty the buffer chest into `dest`. True if it ended up empty.
    local function flush(dest)
        if not buffer then return true end
        for slot in pairs(buffer.list()) do buffer.pushItems(dest, slot) end
        return next(buffer.list()) == nil
    end

    -- Put turtle `slot` into `dest`: dropped straight in when the turtle
    -- touches it (front, top, bottom), else through the buffer.
    -- True if it all went.
    local function put(slot, dest)
        turtle.select(slot)
        if bridge then
            local d = turtle.getItemDetail(slot)
            if d then bmove("importItem", d.name, d.count, slot) end
            return turtle.getItemCount(slot) == 0
        end
        if NEAR[dest] and dest ~= L.buffer then
            act("drop", dest)()
            return turtle.getItemCount(slot) == 0
        end
        act("drop", L.buffer)()
        return flush(dest) and turtle.getItemCount(slot) == 0
    end

    local function send(slot, dest)
        while not put(slot, dest) and not ctx.stopping() do
            ctx.wait(wait, (dest == L.output and dest ~= L.input and "Output" or "Input") .. " chest is full")
        end
    end

    -- Take up to `n` from input `slot` into turtle `cell`. Returns how many.
    local function take(slot, n, cell, items)
        local before = turtle.getItemCount(cell)
        turtle.select(cell)
        if bridge then
            local want = items[slot]
            if want then bmove("exportItem", want.name, n, cell) end
        elseif buffer then
            local moved = input.pushItems(L.buffer, slot, n) or 0
            if moved > 0 then act("suck", L.buffer)(moved) end
        else
            -- No buffer: bring the stack to the chest's first slot, where
            -- suck() takes from, moving whatever was there out of the way.
            if slot ~= 1 then
                items = input.list()
                local first, want = items[1], items[slot]
                if not want then return 0 end
                if first and first.name ~= want.name then
                    local free
                    for i = 2, input.size() do
                        if not items[i] then free = i break end
                    end
                    if not free then return 0 end
                    input.pushItems(L.input, 1, nil, free)
                end
                input.pushItems(L.input, slot, n, 1)
            end
            act("suck", L.input)(n)
        end
        return turtle.getItemCount(cell) - before
    end

    -- Everything in the turtle and the buffer back to the input chest.
    function self.tidy()
        flush(L.input)
        for slot = 1, 16 do
            if turtle.getItemCount(slot) > 0 then put(slot, L.input) end
        end
        turtle.select(1)
    end

    -- Is this item an ingredient of any pattern? Then results go back.
    local function needed(name, tags)
        for _, r in ipairs(recipes) do
            for letter, spec in pairs(r.key) do
                if not kept(r, letter) and fits(spec, name, tags) then return true end
            end
        end
        return false
    end

    -- Slots in the input chest that fit a key entry, and their total.
    local function slotsFor(spec, items, tagCache)
        local out, total = {}, 0
        for slot, item in pairs(items) do
            local tags = function()
                if not tagCache[slot] then
                    if bridge then
                        tagCache[slot] = item.tags or tagsOf(item.name)
                    else
                        local d = item.tags and item or input.getItemDetail(slot)
                        tagCache[slot] = d and d.tags or {}
                    end
                end
                return tagCache[slot]
            end
            if fits(spec, item.name, tags) then
                out[#out + 1] = slot
                total = total + item.count
            end
        end
        table.sort(out)
        return out, total
    end

    -- How many of an item are in the system: the network, or the chests.
    local function stocked(name, items)
        local n = 0
        for _, it in pairs(items) do
            if it.name == name then n = n + it.count end
        end
        if output then
            for _, it in pairs(output.list()) do
                if it.name == name then n = n + it.count end
            end
        end
        return n
    end

    -- How many crafts of each "part" recipe the goals still need, working
    -- backwards from the goal and using up what storage has first.
    local function wanted(items)
        local spare, crafts = {}, {}
        local function want(spec, n, depth)
            if type(spec) ~= "string" or depth > 12 then return end
            spare[spec] = spare[spec] or stocked(spec, items)
            local used = math.min(spare[spec], n)
            spare[spec], n = spare[spec] - used, n - used
            if n <= 0 then return end
            for _, r in ipairs(recipes) do
                if r.part and r.makes == spec then
                    local times = math.ceil(n / r.yields)
                    spare[spec] = spare[spec] + times * r.yields - n
                    crafts[r] = (crafts[r] or 0) + times
                    for _, c in ipairs(r.cells) do
                        if not kept(r, c.key) then want(r.key[c.key], times, depth + 1) end
                    end
                    return
                end
            end
        end
        for _, r in ipairs(recipes) do
            if r.goal then
                local times = math.ceil(math.max(0, r.stock - stocked(r.makes, items)) / r.yields)
                if times > 0 then
                    for _, c in ipairs(r.cells) do
                        if not kept(r, c.key) then want(r.key[c.key], times, 1) end
                    end
                end
            end
        end
        return crafts
    end

    -- How many crafts the input chest has room for right now.
    local function possible(r, items, tagCache)
        local limit = math.huge
        if r.part then
            limit = wanted(items)[r] or 0
            if limit <= 0 then return 0 end
        end
        if r.stock then
            local short = r.stock - stocked(r.makes, items)
            if short <= 0 then return 0 end
            limit = math.ceil(short / r.yields)
        end
        local uses = {}
        for _, c in ipairs(r.cells) do uses[c.key] = (uses[c.key] or 0) + 1 end
        local n = math.huge
        for letter, count in pairs(uses) do
            local _, total = slotsFor(r.key[letter], items, tagCache)
            if bridge and r.keepIn then total = math.max(0, total - keep) end
            if r.leave and not kept(r, letter) then total = math.max(0, total - r.leave) end
            if kept(r, letter) then
                if total < count then return 0 end
            else
                n = math.min(n, math.floor(total / count))
            end
        end
        return n == math.huge and 0 or math.min(n, limit)
    end

    -- Why nothing can be made: the first recipe's first short item.
    function missing(items)
        local parts = wanted(items)
        for _, r in ipairs(recipes) do
            if not r.broken and not (r.part and not parts[r]) and not (r.stock and stocked(r.makes, items) >= r.stock) then
                local uses = {}
                for _, c in ipairs(r.cells) do uses[c.key] = (uses[c.key] or 0) + 1 end
                for letter, count in pairs(uses) do
                    local _, total = slotsFor(r.key[letter], items, {})
                    local held = 0
                    if bridge and r.keepIn then held = keep end
                    if r.leave and not kept(r, letter) then held = held + r.leave end
                    if total - held < count then
                        local spec = r.key[letter]
                        spec = type(spec) == "table" and tostring(spec[1]) or tostring(spec)
                        spec = spec:gsub("^#", ""):gsub("^[%w_]+:", ""):gsub("_", " ")
                        if held > 0 then
                            return ("%s needs %d %s over the %d it keeps, has %d"):format(r.name, count, spec, held, total)
                        end
                        return ("%s needs %d %s, has %d"):format(r.name, count, spec, total)
                    end
                end
            end
        end
    end

    -- Fill the grid for `n` crafts. Returns how many every cell has.
    local function fill(r, n)
        local tagCache = {}
        local filled = n
        for _, c in ipairs(r.cells) do
            local tool = kept(r, c.key)
            local need = tool and 1 or n
            local items = list()
            for _, slot in ipairs((slotsFor(r.key[c.key], items, tagCache))) do
                if need <= 0 then break end
                need = need - take(slot, need, c.slot, items)
            end
            local have = turtle.getItemCount(c.slot)
            if have == 0 then return nil, "couldn't get the items for it" end
            if not tool then filled = math.min(filled, have) end
        end
        for slot = 1, 16 do
            if not IN_GRID[slot] and turtle.getItemCount(slot) > 0 then
                return nil, "picked up something it didn't ask for"
            end
        end
        return filled
    end

    -- One try at a recipe. True if it crafted.
    local function try(r, items)
        local n = math.min(batch, possible(r, items, {}))
        if n <= 0 then return false end
        ctx.status("Crafting " .. r.name)
        local got, why = fill(r, n)
        local crafted = false
        if not got then
            ctx.log(r.name .. ": " .. why)
        elseif turtle.craft(got) then
            crafted = true
            ctx.count(r.name, got)
            for slot = 1, 16 do
                local d = turtle.getItemDetail(slot, true)
                if d then
                    local tags = function() return d.tags or {} end
                    local home = isCrystal(d.name) or needed(d.name, tags)
                    send(slot, home and L.input or L.output)
                end
            end
        else
            ctx.log(r.name .. " didn't craft. Check its pattern in JEI.")
            r.broken = true
        end
        self.tidy()
        return crafted
    end

    -- One pass over every pattern. Returns crafted?, patterns still working.
    function self.round()
        local crafted, working = false, 0
        if buffer and next(buffer.list()) and not flush(L.input) then
            ctx.wait(wait, "Input chest is full")
            return false, #recipes
        end
        for _, r in ipairs(recipes) do
            if ctx.stopping() then break end
            if not r.broken then
                working = working + 1
                if try(r, list()) then crafted = true end
            end
        end
        if not crafted then self.missing = missing(list()) end
        return crafted, working
    end

    self.wait = wait
    return self
end

-- Every recipe in the config, and the problems found.
local function recipesOf(cfg)
    local out, problems = {}, {}
    for i, p in ipairs(cfg.patterns) do
        local list, err = expand(p)
        if type(p) == "table" and p.off then
            list = nil -- turned off in the menu: skipped, but still checked
            if err then problems[#problems + 1] = "#" .. i .. " " .. err end
        elseif list then
            for _, r in ipairs(list) do out[#out + 1] = r end
        else
            problems[#problems + 1] = "#" .. i .. " " .. err
        end
    end
    return out, problems
end

local function run(ctx, opts)
    local pick = opts and opts.config and configNamed(opts.config)
    if pick then
        local cfg = loadConfig()
        if cfg.config ~= pick.key then
            applyConfig(pick.key)
            ctx.log("Set up as " .. pick.title)
        end
    end
    local cfg, fileErr = loadConfig()
    if fileErr then error(fileErr .. ". Fix it with: edit " .. CONFIG, 0) end
    local L, why = layout(cfg)
    if not L then error(why, 0) end
    ctx.log(describe(L))
    local recipes, problems = recipesOf(cfg)
    for _, p in ipairs(problems) do ctx.log(p) end
    if #recipes == 0 then
        if #cfg.patterns > 0 then error("Every recipe is off. Turn some on: press M for the menu", 0) end
        error("No recipes. Add some: press M for the menu", 0)
    end
    local crafter = newCrafter(L, cfg, recipes, ctx)
    crafter.tidy()
    local said
    while not ctx.stopping() do
        local crafted, working = crafter.round()
        if working == 0 and not ctx.stopping() then
            error("No pattern crafted. Check them with: autocraft list", 0)
        end
        if not crafted and not ctx.stopping() then
            if crafter.missing and crafter.missing ~= said then
                said = crafter.missing
                ctx.log(said)
            end
            ctx.wait(crafter.wait, "Waiting for items")
        end
    end
    crafter.tidy()
    return "Stopped"
end

local job = {
    title = "Autocrafter",
    summary = "Crafts any saved pattern when it can",
    description = "Needs a Crafting Turtle. Watches a chest, and whenever it holds enough for one of the turtle's patterns, crafts it. Patterns live in /autocraft.json. Ready-made sets: essence tier-ups, obsidian, Mystical Agriculture essence and All The Compressed blocks. Add your own by pasting JSON (autocraft add) or by showing it once (autocraft learn).",
    setup = {
        "1. Craft a turtle with a crafting table. It needs no fuel and never moves.",
        "2. Put a chest next to it, on any side. That's all it needs: it turns to face the chest, takes ingredients from it and puts results back.",
        "3. Optional: an OUTPUT chest below (or beside) gets the results instead.",
        "4. Optional: an EMPTY chest on top, connected to nothing, helps with big chests that don't keep their slot order.",
        "5. Pick what it makes: COMPRESSOR, ESSENCE, ESSENCE TIER-UPS or OBSIDIAN, or Saved patterns for your own.",
        "To see recipes, turn them on and off, or add your own: exit to the shell and run autocraft menu (or press M while it runs on its own).",
    },
    options = {
        { key = "config", label = "Makes", type = "choice", default = "Saved patterns",
          choices = { "Saved patterns", "COMPRESSOR", "ESSENCE", "ESSENCE TIER-UPS", "OBSIDIAN" } },
    },
    repeats = true,
    run = function(opts, ctx) return run(ctx, opts) end,
}

-- Loaded by TurtleOS (require passes the module name): be a job.
local MODULE = ...
if type(MODULE) == "string" and MODULE:find("strategies", 1, true) then return job end

---------------------------------------------------------------- program

local W, H = term.getSize()

local function show(title, lines, color)
    term.setBackgroundColor(colors.black)
    term.clear()
    term.setCursorPos(1, 1)
    term.setBackgroundColor(color or colors.blue)
    term.setTextColor(colors.white)
    term.clearLine()
    term.write(" " .. title)
    term.setBackgroundColor(colors.black)
    local y = 3
    for _, l in ipairs(lines) do
        local text, c = l, colors.white
        if type(l) == "table" then text, c = l[1], l[2] end
        term.setTextColor(c)
        for part in tostring(text):gmatch("[^\n]+") do
            while #part > 0 and y <= H do
                term.setCursorPos(2, y)
                term.write(part:sub(1, W - 2))
                part = part:sub(W - 1)
                y = y + 1
            end
        end
    end
    term.setTextColor(colors.white)
    term.setCursorPos(1, math.min(y + 1, H))
end

local function say(text, color)
    term.setTextColor(color or colors.white)
    print(text)
    term.setTextColor(colors.white)
end

local function ask(question)
    say(question, colors.yellow)
    term.write("> ")
    return read()
end

local function listCmd()
    local cfg, err = loadConfig()
    if err then say(err, colors.red) end
    say(("%d patterns. Chests: %s"):format(#cfg.patterns,
        cfg.fixed and describe(cfg) or "found by itself"), colors.yellow)
    local _, problems = recipesOf(cfg)
    local lines = {}
    for i, p in ipairs(cfg.patterns) do
        local extra = p.compress and (" 1x-" .. (p.tiers or 4) .. "x")
            or (tonumber(p.stock) and (" (until " .. p.stock .. ")"))
            or (tonumber(p.goal) and (" (GOAL: " .. p.goal .. ")")) or ""
        if p.off then extra = extra .. " (OFF)" end
        lines[#lines + 1] = ("%2d %s%s"):format(i, tostring(p.name or "?"), extra)
    end
    textutils.pagedPrint(table.concat(lines, "\n"))
    for _, p in ipairs(problems) do say(p, colors.red) end
end

-- Add patterns to the config. Returns how many.
local function addAll(list)
    local cfg = loadConfig()
    local n = 0
    for _, p in ipairs(list) do
        local ok, err = expand(p)
        if ok then
            -- Same name replaces the old one.
            local at = #cfg.patterns + 1
            for i, q in ipairs(cfg.patterns) do
                if q.name == p.name then at = i end
            end
            cfg.patterns[at] = p
            n = n + 1
        else
            say(err, colors.red)
        end
    end
    if n > 0 then saveConfig(cfg) end
    return n
end

local function addCmd()
    show("AUTOCRAFT: ADD", {
        "Paste one line of JSON:",
        { "a pattern, a [list], or a whole", colors.lightGray },
        { "/autocraft.json to copy a turtle.", colors.lightGray },
    })
    local v, err = decode(read())
    if type(v) ~= "table" then say("That isn't JSON: " .. tostring(err), colors.red) return end
    if v.patterns then
        local cfg = loadConfig()
        local yes = ask(("Replace all %d patterns and the sides? y/n"):format(#cfg.patterns))
        if yes:lower():sub(1, 1) ~= "y" then say("Nothing changed.") return end
        local new = { patterns = {}, fixed = v.fixed, input = v.input, output = v.output, buffer = v.buffer, wait = v.wait, batch = v.batch }
        for k, val in pairs(new) do cfg[k] = val end
        saveConfig(cfg)
        say(("Saved. %d patterns now."):format(addAll(v.patterns)), colors.lime)
        return
    end
    local list = v[1] and v or { v }
    say(("Added %d. See them: autocraft list"):format(addAll(list)), colors.lime)
end

local function learnCmd()
    if not (turtle and turtle.craft) then say("This needs a Crafting Turtle.", colors.red) return end
    local letters, used, key, count, lines = "ABCDEFGHI", {}, {}, 0, {}
    for r = 1, 3 do
        local line = ""
        for c = 1, 3 do
            local d = turtle.getItemDetail((r - 1) * 4 + c)
            if d then
                if not used[d.name] then
                    count = count + 1
                    used[d.name] = letters:sub(count, count)
                    key[used[d.name]] = d.name
                end
                line = line .. used[d.name]
            else
                line = line .. " "
            end
        end
        lines[r] = line
    end
    local pattern = table.concat(lines, "|")
    if count == 0 then
        show("AUTOCRAFT: LEARN", {
            "Put ONE of each ingredient in the",
            "turtle's grid, in the recipe's shape:",
            { "the left 3x3 of its inventory.", colors.yellow },
            "Then run: autocraft learn",
        })
        return
    end
    for s = 1, 16 do
        if not IN_GRID[s] and turtle.getItemCount(s) > 0 then
            say("Empty the slots outside the 3x3 grid first.", colors.red)
            return
        end
    end
    turtle.select(16)
    if not turtle.craft(1) then say("That isn't a recipe. Check it in JEI.", colors.red) return end
    local made = turtle.getItemDetail(16, true)
    local default = made and (made.displayName or made.name) or "My recipe"
    local name = ask("Name it (Enter for " .. default .. "):")
    if name == "" then name = default end
    local p = { name = name, pattern = pattern, key = key }
    -- A tool still in the grid (an Infusion Crystal) is kept.
    for l, item in pairs(key) do
        if isCrystal(item) then p.keep = (p.keep or "") .. l end
    end
    addAll({ p })
    say("Saved " .. name .. ": " .. pattern, colors.lime)
    say("Take the crafted item from slot 16.", colors.lightGray)
end

local function loadCmd(args)
    local sets = presets()
    local set = args[2]
    if not set or not sets[set] then
        local lines = { { "autocraft load SET [words] [4x]", colors.yellow } }
        for _, k in ipairs({ "tiers", "obsidian", "essence", "compress", "storage", "induction", "provider" }) do
            if sets[k] then lines[#lines + 1] = { k .. ": " .. sets[k].about, colors.white } end
        end
        show("AUTOCRAFT: LOAD", lines)
        return
    end
    local words, tiers = {}, nil
    for i = 3, #args do
        local t = args[i]:match("^([1-9])x$")
        if t then tiers = tonumber(t) else words[args[i]:lower()] = true end
    end
    local list = {}
    for _, p in ipairs(sets[set].patterns) do
        local name = tostring(p.name):lower():gsub(" ", "_")
        local pick
        if next(words) then
            pick = words[name] or (words[p["for"] or ""] and not p.extra)
        else
            pick = not p.extra
        end
        if pick then
            local copy = clean(p)
            if tiers and copy.compress then copy.tiers = tiers end
            list[#list + 1] = copy
        end
    end
    if #list == 0 then say("Nothing in " .. set .. " matches those words.", colors.red) return end
    say(("Added %d patterns from %s."):format(addAll(list), set), colors.lime)
end

local function removeCmd(args)
    local cfg = loadConfig()
    local n = tonumber(args[2])
    if not n then
        listCmd()
        n = tonumber(ask("Number to remove (Enter to cancel):"))
    end
    if not n or not cfg.patterns[n] then say("Nothing removed.") return end
    local p = table.remove(cfg.patterns, n)
    saveConfig(cfg)
    say("Removed " .. tostring(p.name), colors.lime)
end

local function sidesCmd(args)
    local cfg = loadConfig()
    if args[2] == "auto" then
        cfg.fixed, cfg.input, cfg.output, cfg.buffer = nil, nil, nil, nil
        saveConfig(cfg)
        say("It finds its chests by itself again.", colors.lime)
        return
    end
    local i, o, b = args[2], args[3], args[4]
    if not (SIDES[i or ""] and SIDES[o or ""] and (b == nil or NEAR[b] or b == "none")) then
        say("autocraft sides INPUT OUTPUT [BUFFER]", colors.yellow)
        say("Sides: front back left right top bottom. Buffer: top, front, bottom or none.")
        say("autocraft sides auto: find the chests by itself.")
        return
    end
    cfg.fixed, cfg.input, cfg.output, cfg.buffer = true, i, o, (b ~= "none" and b or nil)
    saveConfig(cfg)
    say(describe(cfg) .. ".", colors.lime)
end

-- A full-screen menu of coloured bands. Tap one or type its number.
local function pickConfig()
    while true do
        term.setBackgroundColor(colors.black)
        term.clear()
        term.setCursorPos(1, 1)
        term.setBackgroundColor(colors.yellow)
        term.setTextColor(colors.black)
        term.clearLine()
        term.write(" WHAT DOES THIS TURTLE MAKE?")
        local each = math.max(1, math.min(2, math.floor((H - 3) / #CONFIGS)))
        local BACK = { colors.orange, colors.green, colors.lightBlue, colors.purple, colors.gray }
        local spots = {}
        for n, c in ipairs(CONFIGS) do
            local y = 2 + (n - 1) * each + 1
            term.setBackgroundColor(BACK[n])
            term.setTextColor(colors.white)
            term.setCursorPos(1, y) term.clearLine() term.write(" " .. n .. "  " .. c.title)
            if each >= 2 then term.setCursorPos(1, y + 1) term.clearLine() term.write("    " .. c.line) end
            spots[#spots + 1] = { y, y + each - 1, c.key }
        end
        term.setBackgroundColor(colors.black)
        term.setTextColor(colors.white)
        while true do
            local e, a, _, yy = os.pullEvent()
            if e == "mouse_click" then
                for _, sp in ipairs(spots) do
                    if yy >= sp[1] and yy <= sp[2] then return sp[3] end
                end
            elseif e == "char" and CONFIGS[tonumber(a) or 0] then
                return CONFIGS[tonumber(a)].key
            elseif e == "term_resize" then
                W, H = term.getSize()
                break
            end
        end
    end
end

local function setupCmd()
    local key = pickConfig()
    local list = applyConfig(key)
    show("AUTOCRAFTER", {
        { "Set up as " .. configNamed(key).title, colors.lime },
        ("%d patterns."):format(#list),
        "",
        { "Add more: autocraft add", colors.lightGray },
        { "See them: autocraft list", colors.lightGray },
    })
end

---------------------------------------------------------------- menu
-- Every screen is a stack of full-width coloured bands with the words
-- in them (ON/OFF is written, never only a colour). Tap a band, type
-- its number, or move with the arrow keys and press Enter. Backspace
-- or Q goes back. Returns the chosen band's index and item, or nil.
local function bands(title, items, opts)
    opts = opts or {}
    local sel = math.max(1, math.min(#items, opts.sel or 1))
    while true do
        W, H = term.getSize()
        term.setBackgroundColor(colors.black)
        term.clear()
        term.setCursorPos(1, 1)
        term.setBackgroundColor(opts.titleBack or colors.yellow)
        term.setTextColor(opts.titleFore or colors.black)
        term.clearLine()
        term.write((" " .. title):sub(1, W))
        local room = H - 2
        local each = math.max(1, math.min(2, math.floor(room / math.max(1, #items))))
        local spots = {}
        for n, it in ipairs(items) do
            local y = 2 + (n - 1) * each
            if y > H - 1 then break end
            term.setBackgroundColor(it.back or colors.gray)
            term.setTextColor(it.fore or colors.white)
            for line = 0, each - 1 do
                term.setCursorPos(1, y + line)
                term.clearLine()
            end
            local mark = n == sel and ">" or " "
            term.setCursorPos(1, y + math.floor((each - 1) / 2))
            term.write((mark .. (n <= 9 and (n .. " ") or "  ") .. it.label):sub(1, W))
            spots[n] = { y, y + each - 1 }
        end
        term.setBackgroundColor(colors.black)
        term.setTextColor(colors.white)
        term.setCursorPos(1, H)
        term.clearLine()
        term.write((opts.hint or "Tap, or type a number. Q: back"):sub(1, W))
        while true do
            local e, a, _, yy = os.pullEvent()
            if e == "mouse_click" or e == "monitor_touch" then
                for n, sp in pairs(spots) do
                    if yy >= sp[1] and yy <= sp[2] then return n, items[n] end
                end
            elseif e == "char" and tonumber(a) and items[tonumber(a)] and tonumber(a) >= 1 then
                return tonumber(a), items[tonumber(a)]
            elseif e == "char" and (a == "q" or a == "Q") then
                return nil
            elseif e == "key" then
                if a == keys.up then sel = sel > 1 and sel - 1 or #items break
                elseif a == keys.down then sel = sel < #items and sel + 1 or 1 break
                elseif a == keys.enter or a == keys.space then return sel, items[sel]
                elseif a == keys.backspace then return nil end
            elseif e == "term_resize" then
                break
            end
        end
    end
end

-- A long list on pages: `rows()` gives the bands, `tap(i)` handles one.
-- NEXT PAGE and BACK sit at the bottom.
local function pages(title, titleBack, rows, tap)
    local page, sel = 1, 1
    while true do
        local all = rows()
        local per = math.max(1, H - 4)
        local count = math.max(1, math.ceil(#all / per))
        page = math.min(page, count)
        local items = {}
        for i = (page - 1) * per + 1, math.min(#all, page * per) do
            all[i].index = i
            items[#items + 1] = all[i]
        end
        if #all == 0 then items[#items + 1] = { label = "(none yet)", back = colors.black, fore = colors.white, nav = "none" } end
        if count > 1 then
            items[#items + 1] = { label = ("NEXT PAGE (%d of %d)"):format(page, count), back = colors.blue, nav = "next" }
        end
        items[#items + 1] = { label = "BACK", back = colors.white, fore = colors.black, nav = "back" }
        local n, it = bands(title, items, { titleBack = titleBack, sel = sel })
        if not it or it.nav == "back" then return end
        sel = n
        if it.nav == "next" then
            page, sel = page % count + 1, 1
        elseif not it.nav then
            if tap(it.index) then return end
        end
    end
end

local function patternLabel(p)
    local extra = p.compress and (" 1x-" .. (p.tiers or 4) .. "x")
        or (tonumber(p.stock) and (" until " .. p.stock))
        or (tonumber(p.goal) and (" GOAL " .. p.goal)) or ""
    return tostring(p.name or "?") .. extra
end

-- RECIPES: tap one to turn it on or off.
local function recipesScreen()
    pages("RECIPES: TAP TO TURN ON/OFF", colors.yellow, function()
        local rows = {}
        for _, p in ipairs(loadConfig().patterns) do
            if p.off then
                rows[#rows + 1] = { label = "OFF  " .. patternLabel(p), back = colors.gray, fore = colors.white }
            else
                rows[#rows + 1] = { label = "ON   " .. patternLabel(p), back = colors.lime, fore = colors.black }
            end
        end
        return rows
    end, function(i)
        local cfg = loadConfig()
        local p = cfg.patterns[i]
        if p then
            p.off = (not p.off) or nil
            saveConfig(cfg)
        end
    end)
end

local function confirm(question, yes, no)
    local _, it = bands(question, {
        { label = yes, back = colors.red, go = true },
        { label = no, back = colors.gray },
    }, { titleBack = colors.red, titleFore = colors.white })
    return it and it.go
end

-- REMOVE: tap one, then say yes.
local function removeScreen()
    pages("REMOVE: TAP THE ONE TO REMOVE", colors.red, function()
        local rows = {}
        for _, p in ipairs(loadConfig().patterns) do
            rows[#rows + 1] = { label = patternLabel(p), back = colors.gray, fore = colors.white }
        end
        return rows
    end, function(i)
        local cfg = loadConfig()
        local p = cfg.patterns[i]
        if p and confirm("REMOVE " .. tostring(p.name):upper() .. "?", "YES, REMOVE IT", "NO, KEEP IT") then
            table.remove(cfg.patterns, i)
            saveConfig(cfg)
        end
    end)
end

local SET_TITLES = {
    { "essence", "ESSENCE INTO ITEMS" },
    { "tiers", "ESSENCE TIER-UPS" },
    { "obsidian", "OBSIDIAN" },
    { "compress", "ALL THE COMPRESSED" },
    { "storage", "STORAGE PARTS" },
    { "induction", "ULTIMATE INDUCTION CELL" },
    { "provider", "ULTIMATE INDUCTION PROVIDER" },
}

-- One ready-made set: tap a recipe to add it (or take it out again).
local function setScreen(key, title)
    local set = presets()[key]
    if not set then return end
    local function has(cfg, name)
        for i, q in ipairs(cfg.patterns) do
            if q.name == name then return i end
        end
    end
    pages(title .. ": TAP TO ADD", colors.yellow, function()
        local cfg, rows = loadConfig(), {}
        for _, p in ipairs(set.patterns) do
            if has(cfg, p.name) then
                rows[#rows + 1] = { label = "ADDED  " .. patternLabel(p), back = colors.lime, fore = colors.black }
            else
                rows[#rows + 1] = { label = "ADD    " .. patternLabel(p), back = colors.gray, fore = colors.white }
            end
        end
        return rows
    end, function(i)
        local p = set.patterns[i]
        local cfg = loadConfig()
        local at = has(cfg, p.name)
        if at then
            table.remove(cfg.patterns, at)
            saveConfig(cfg)
        else
            addAll({ clean(p) })
        end
    end)
end

-- Run a shell-style command, then wait for a key before going back.
local function thenBack(fn)
    term.setBackgroundColor(colors.black)
    term.clear()
    term.setCursorPos(1, 1)
    fn()
    say("")
    say("Press any key to go back.", colors.yellow)
    os.pullEvent("key")
end

-- ADD: from a ready-made set, by showing it in the grid, or pasted JSON.
local function addScreen()
    while true do
        local _, it = bands("ADD RECIPES", {
            { label = "FROM A READY-MADE SET", back = colors.purple, go = "set" },
            { label = "SHOW IT IN THE GRID", back = colors.blue, go = "learn" },
            { label = "PASTE JSON", back = colors.cyan, fore = colors.black, go = "paste" },
            { label = "BACK", back = colors.white, fore = colors.black },
        })
        if not it or not it.go then return end
        if it.go == "set" then
            local sets, items = presets(), {}
            for _, st in ipairs(SET_TITLES) do
                if sets[st[1]] then
                    items[#items + 1] = { label = st[2], back = colors.purple, key = st[1] }
                end
            end
            items[#items + 1] = { label = "BACK", back = colors.white, fore = colors.black }
            local _, s = bands("WHICH SET?", items)
            if s and s.key then setScreen(s.key, s.label) end
        elseif it.go == "learn" then
            thenBack(function()
                say("Put ONE of each ingredient in the turtle's left 3x3, in the recipe's shape.", colors.yellow)
                if ask("Ready? y/n"):lower():sub(1, 1) == "y" then learnCmd() end
            end)
        else
            thenBack(addCmd)
        end
    end
end

---------------------------------------------------------------- focus

-- What a recipe does, as text, so two recipes with the same name (the
-- Obsidian from essence, and the compressed Obsidian) stay apart.
local function sig(p)
    local keys, parts = {}, {}
    for k in pairs(type(p.key) == "table" and p.key or {}) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local v = p.key[k]
        parts[#parts + 1] = k .. "=" .. (type(v) == "table" and table.concat(v, "/") or tostring(v))
    end
    return table.concat({ tostring(p.compress or ""), tostring(p.into or ""), tostring(p.pattern or ""),
        table.concat(parts, ",") }, "|")
end

-- Which ready-made set each recipe comes from, by sig.
local function groupOf()
    local by, sets = {}, presets()
    for _, st in ipairs(SET_TITLES) do
        for _, q in ipairs(sets[st[1]] and sets[st[1]].patterns or {}) do
            local k = sig(q)
            if not by[k] then by[k] = st[1] end
        end
    end
    return by
end

-- The recipes in one ready-made set, by sig.
local function setSigs(key)
    local out, set = {}, presets()[key]
    for _, q in ipairs(set and set.patterns or {}) do out[sig(q)] = true end
    return out
end

-- The recipe in a ready-made set that has a goal, as this turtle has it.
local function goalOf(cfg, key)
    local set = presets()[key]
    for _, q in ipairs(set and set.patterns or {}) do
        if q.goal then
            for _, p in ipairs(cfg.patterns) do
                if sig(p) == sig(q) then return p end
            end
            return q
        end
    end
end

-- Turn on only the recipes `keep(p)` says yes to; the rest go OFF and
-- stay saved. A ready-made set's missing recipes are added first.
-- `count` changes how many the set's goal recipe makes.
local function focusOn(keep, addSet, count)
    local cfg = loadConfig()
    if addSet then
        local have = {}
        for _, q in ipairs(cfg.patterns) do have[sig(q)] = true end
        local set = presets()[addSet]
        for _, q in ipairs(set and set.patterns or {}) do
            if not q.extra and not have[sig(q)] then cfg.patterns[#cfg.patterns + 1] = clean(q) end
        end
    end
    for _, p in ipairs(cfg.patterns) do p.off = (not keep(p)) or nil end
    local goal = addSet and count and goalOf(cfg, addSet)
    if goal then goal.goal = count end
    saveConfig(cfg)
end

-- What the turtle works on now, in a few words.
local function focusName(cfg)
    local on, n, by, last = 0, #cfg.patterns, groupOf(), nil
    local sigs, mine = {}, true
    for _, p in ipairs(cfg.patterns) do
        if not p.off then
            on, last = on + 1, p
            sigs[on] = sig(p)
            if by[sigs[on]] then mine = false end
        end
    end
    if on == 0 then return "NOTHING" end
    if on == n then return "EVERYTHING" end
    if on == 1 then return patternLabel(last):upper() end
    if mine then return "MY OWN RECIPES" end
    -- A recipe can be in two sets, so look for one set that has them all.
    for _, st in ipairs(SET_TITLES) do
        local in_, all = setSigs(st[1]), true
        for _, s in ipairs(sigs) do all = all and in_[s] end
        if all then return st[2] end
    end
    return ("%d OF %d RECIPES"):format(on, n)
end

-- FOCUS: pick what the turtle works on, then it carries on crafting.
-- Nothing is deleted: the other recipes are only turned OFF.
-- Returns true if a focus was picked.
local function focusScreen()
    local cfg = loadConfig()
    local now = focusName(cfg)
    local by, mine = groupOf(), false
    for _, p in ipairs(cfg.patterns) do
        if not by[sig(p)] then mine = true end
    end
    local function item(label, back, fore, go)
        local is = label == now
        return { label = (is and "NOW  " or "") .. label, back = back, fore = fore, go = go }
    end
    local items = { item("EVERYTHING", colors.green, colors.white, { all = true }) }
    local sets = presets()
    for _, st in ipairs(SET_TITLES) do
        if sets[st[1]] then items[#items + 1] = item(st[2], colors.purple, colors.white, { set = st[1] }) end
    end
    if mine then items[#items + 1] = item("MY OWN RECIPES", colors.blue, colors.white, { own = true }) end
    items[#items + 1] = { label = "ONE RECIPE ONLY...", back = colors.orange, fore = colors.black, go = { one = true } }
    items[#items + 1] = { label = "BACK", back = colors.white, fore = colors.black }
    local _, it = bands("FOCUS: WHAT SHOULD IT MAKE?", items,
        { hint = "Tap, or type a number. Q: back" })
    local go = it and it.go
    if not go then return false end
    if go.all then
        focusOn(function() return true end)
    elseif go.set then
        local in_, count = setSigs(go.set), nil
        local goal = goalOf(cfg, go.set)
        if goal then
            local rows = {}
            for i = 1, 8 do rows[i] = { label = "MAKE " .. i, back = colors.purple } end
            count = bands("HOW MANY IN STORAGE?", rows, { sel = tonumber(goal.goal), hint = "Tap, or type a number. Q: back" })
            if not count then return false end
        end
        focusOn(function(p) return in_[sig(p)] end, go.set, count)
    elseif go.own then
        focusOn(function(p) return not by[sig(p)] end)
    elseif go.one then
        local picked = false
        pages("ONE RECIPE: TAP IT", colors.orange, function()
            local rows = {}
            for _, p in ipairs(loadConfig().patterns) do
                rows[#rows + 1] = { label = patternLabel(p), back = colors.gray, fore = colors.white }
            end
            return rows
        end, function(i)
            local c = loadConfig()
            for k, p in ipairs(c.patterns) do p.off = (k ~= i) or nil end
            saveConfig(c)
            picked = true
            return true
        end)
        if not picked then return false end
    end
    return true
end

-- The main menu. Returns "start" or "exit".
local function menu()
    local sel = 1
    while true do
        local cfg = loadConfig()
        local on = 0
        for _, p in ipairs(cfg.patterns) do
            if not p.off then on = on + 1 end
        end
        local n, it = bands("AUTOCRAFTER MENU", {
            { label = "START CRAFTING", back = colors.green, go = "start" },
            { label = "FOCUS: " .. focusName(cfg), back = colors.cyan, fore = colors.black, go = "focus" },
            { label = ("RECIPES: %d ON, %d OFF"):format(on, #cfg.patterns - on), back = colors.blue, go = "recipes" },
            { label = "ADD RECIPES", back = colors.purple, go = "add" },
            { label = "REMOVE A RECIPE", back = colors.red, go = "remove" },
            { label = "START OVER AS...", back = colors.orange, fore = colors.black, go = "config" },
            { label = "EXIT TO SHELL", back = colors.gray, go = "exit" },
        }, { sel = sel, hint = "Tap, or type a number." })
        sel = n or sel
        local go = it and it.go
        if go == "start" or go == "exit" then return go
        elseif go == "focus" then
            if focusScreen() then return "start" end
        elseif go == "recipes" then recipesScreen()
        elseif go == "add" then addScreen()
        elseif go == "remove" then removeScreen()
        elseif go == "config" then
            local key = pickConfig()
            if #cfg.patterns == 0 or confirm(("REPLACE ALL %d RECIPES?"):format(#cfg.patterns),
                "YES, START OVER AS " .. configNamed(key).title, "NO, KEEP THEM") then
                applyConfig(key)
            end
        end
    end
end

-- The crafting screen: big, plain words, refreshed as it works.
-- Returns "menu" when M was pressed.
local function runProgram()
    local made, total, now, last = {}, 0, "Starting", "-"
    local stopping, wantMenu = false, false
    -- M: menu, F: focus. Seen even mid-craft (see listen below).
    local function onKey(k)
        if k == keys.m then stopping, wantMenu = true, "menu" return true end
        if k == keys.f then stopping, wantMenu = true, "focus" return true end
    end
    -- Sleep, but Ctrl+T stops cleanly (the turtle puts items back first).
    local function pause(seconds)
        local timer = os.startTimer(seconds)
        while true do
            local ev = { os.pullEventRaw() }
            if ev[1] == "terminate" then stopping = true return end
            if ev[1] == "timer" and ev[2] == timer then return end
            if ev[1] == "key" and onKey(ev[2]) then return end
        end
    end
    local where, focus = "", "-"
    local function draw()
        show("AUTOCRAFTER", {
            { now, colors.yellow },
            "",
            { "Made: " .. total, colors.lime },
            "Last: " .. last,
            "",
            { where, colors.lightGray },
            { "F: change focus.  M: menu.", colors.white },
            { "Making: " .. focus, colors.cyan },
        })
    end
    local ctx = {
        status = function(t) now = t draw() end,
        log = function(t) last = t draw() end,
        count = function(name, n)
            made[name] = (made[name] or 0) + n
            total = total + n
            last = name .. " x" .. n
            draw()
        end,
        stopping = function() return stopping end,
        wait = function(seconds, label)
            now = label
            draw()
            pause(seconds)
        end,
    }
    -- First start: ask what this turtle makes.
    if not fs.exists(CONFIG) then applyConfig(pickConfig()) end
    -- Not set up yet: say what's missing, look again every 5 seconds.
    while true do
        local cfg, err = loadConfig()
        local why = err and (err .. ". Fix it: edit " .. CONFIG)
        if not why then
            local L
            L, why = layout(cfg)
            if L then where, focus = describe(L), focusName(cfg) break end
        end
        local lines = {
            { why, colors.red },
            "Put a chest or an RS Bridge touching",
            "the turtle, on any side.",
            { "It sees:", colors.yellow },
        }
        for _, l in ipairs(seen()) do lines[#lines + 1] = l:sub(1, W - 2) end
        lines[#lines + 1] = { "M: menu.  Hold Ctrl+T: stop.", colors.white }
        show("AUTOCRAFTER: SET UP", lines)
        pause(5)
        if wantMenu then return wantMenu end
        if stopping then return end
    end
    draw()
    -- Turtle moves swallow key presses, so listen alongside the crafting.
    local ok, result
    local function listen()
        while not stopping do
            local ev = { os.pullEventRaw() }
            if ev[1] == "terminate" then stopping = true
            elseif ev[1] == "key" then onKey(ev[2]) end
        end
        while true do os.pullEventRaw() end
    end
    parallel.waitForAny(function() ok, result = pcall(run, ctx) end, listen)
    if wantMenu then return wantMenu end
    show(ok and "AUTOCRAFTER: STOPPED" or "AUTOCRAFTER: PROBLEM", {
        { tostring(result), ok and colors.white or colors.red },
        { "Made: " .. total, colors.lime },
        "",
        { ok and "" or "M: menu.  Any other key: shell.", colors.white },
    }, ok and colors.blue or colors.red)
    if not ok then
        local _, k = os.pullEvent("key")
        if k == keys.m then return "menu" end
    end
end

-- Craft, and open the menu whenever M is pressed. `first`: "menu" to
-- start in the menu.
local function main(first)
    local go = first
    while true do
        if go == "menu" then
            if menu() == "exit" then
                term.setBackgroundColor(colors.black)
                term.clear()
                term.setCursorPos(1, 1)
                return
            end
        end
        go = runProgram()
        -- F: pick a focus, then straight back to crafting.
        while go == "focus" do
            focusScreen()
            go = runProgram()
        end
        if go ~= "menu" then return end
    end
end

local args = { ... }
local cmd = args[1]
if cmd == nil or cmd == "run" then
    main()
elseif cmd == "menu" then
    if not fs.exists(CONFIG) then applyConfig(pickConfig()) end
    main("menu")
elseif cmd == "focus" and args[2] then
    -- autocraft focus all | essence | tiers | obsidian | compress | storage | own | N
    -- autocraft focus induction | provider [how many]
    local what, by = args[2]:lower(), groupOf()
    local n = tonumber(what)
    if what == "all" or what == "everything" then
        focusOn(function() return true end)
    elseif what == "own" then
        focusOn(function(p) return not by[sig(p)] end)
    elseif n and loadConfig().patterns[n] then
        local c = loadConfig()
        for k, p in ipairs(c.patterns) do p.off = (k ~= n) or nil end
        saveConfig(c)
    elseif presets()[what] then
        local in_ = setSigs(what)
        local count = tonumber(args[3])
        focusOn(function(p) return in_[sig(p)] end, what, count and count >= 1 and math.floor(count) or nil)
    else
        say("autocraft focus all | essence | tiers | obsidian | compress | storage | induction | provider | own | N", colors.yellow)
        return
    end
    say("Now making: " .. focusName(loadConfig()), colors.lime)
    local goal = goalOf(loadConfig(), what)
    if goal then say(("Until there are %d in storage."):format(goal.goal), colors.lime) end
elseif cmd == "focus" then
    if focusScreen() then main() end
elseif cmd == "on" or cmd == "off" then
    local cfg = loadConfig()
    local p = cfg.patterns[tonumber(args[2]) or 0]
    if not p then say("autocraft " .. cmd .. " N  (numbers from autocraft list)", colors.yellow) return end
    p.off = cmd == "off" or nil
    saveConfig(cfg)
    say(tostring(p.name) .. " is " .. cmd:upper(), colors.lime)
elseif cmd == "list" then
    listCmd()
elseif cmd == "add" then
    addCmd()
elseif cmd == "learn" then
    learnCmd()
elseif cmd == "load" then
    loadCmd(args)
elseif cmd == "remove" then
    removeCmd(args)
elseif cmd == "setup" then
    setupCmd()
elseif cmd == "sides" then
    sidesCmd(args)
else
    say("autocraft [menu | focus | setup | list | on N | off N | add | learn | load | remove | sides]", colors.yellow)
end
