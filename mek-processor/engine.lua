-- Mekanism Processing: the part that decides and moves. No screen, no keys.
--
-- The network always has at least one of each Mekanism factory, so a pattern is
-- just an item and what to do with it:
--   { "item": "minecraft:raw_iron", "process": "enriching", "keep": 64 }
--   { "tag": "c:raw_materials", "process": "enriching" }    -- anything with the tag
--
--   process  smelting, enriching, crushing, compressing, combining, purifying,
--            injecting, infusing or sawing (the nine Mekanism factories).
--   keep     leave this many in storage (default 0); the rest is processed.
--   name     what the screen calls it (default: the item's name).
--   off      true = saved but not running.
--   max      stop once storage has this many of the result (optional).
--   makes    the result that max counts, e.g. minecraft:iron_ingot. Guessed for the
--            usual ores and dusts when left out (raw iron -> iron ingot).
--
-- The vanilla Crafter (optional) crafts grid recipes, in the turtle Autocrafter's format:
--   { "process": "crafting", "pattern": "AAA|AAA|AAA", "key": { "A": "minecraft:iron_ingot" } }
--   { "process": "crafting", "item": "minecraft:iron_block", "shape": "1" }   -- "3x3", "2x2", "1"
-- The computer fills the Crafter's nine slots from storage and pulses it with
-- redstone: from the computer's own side when the Crafter touches the computer,
-- otherwise through a Redstone Relay on the network that touches the Crafter. The
-- Crafter drops what it makes into whatever it faces (a chest or hopper that leads
-- back into storage). Anything it can't craft goes back into storage.
--
-- Smelting is built in: every furnace on the network smelts too, alongside the
-- Smelting Factories, and items are spread across all of them. A furnace (also a
-- Blast Furnace or Smoker) needs no setup beyond a wired modem: each round the
-- computer takes what it made back into storage, keeps its fuel topped up with
-- coal or charcoal from storage, and gives back anything it won't smelt (a Smoker
-- only cooks food, a Blast Furnace only ores).
--
-- The dust smelter (S on the screen) is the smelting pattern with the tag c:dusts:
-- every dust a furnace can smelt becomes ingots, whichever mod it is from. It takes
-- turns between the dusts, never touches redstone and friends (M.wontSmelt), and
-- leaves alone what another pattern keeps or a BUILD order is using (state.hold).
--
-- Two-input machines get each input from its own pattern: iron ingots AND
-- redstone into infusing makes infused alloy; the factory takes what it needs.
--
-- Factories are filled and emptied by the RS Bridge, straight into and out of the
-- right slot, by their wired-modem name. A factory that is full, busy
-- with something else, or has no recipe for the item takes nothing, and the bridge
-- reports 0 moved, so feeding is safe to repeat.
local M = {}

-- The nine factories, in the order the menu shows them. Each also matches the
-- single machine that does the same job, so a lone Crusher works too.
M.PROCESSES = {
    { key = "smelting", label = "SMELT", machine = "Furnace or Smelting Factory", match = { "smeltingfactory", "energizedsmelter" } },
    { key = "enriching", label = "ENRICH", machine = "Enriching Factory", match = { "enrichingfactory", "enrichmentchamber" } },
    { key = "crushing", label = "CRUSH", machine = "Crushing Factory", match = { "crushingfactory", "crusher" } },
    { key = "compressing", label = "COMPRESS", machine = "Compressing Factory", match = { "compressingfactory", "osmiumcompressor" } },
    { key = "combining", label = "COMBINE", machine = "Combining Factory", match = { "combiningfactory", "combiner" } },
    { key = "purifying", label = "PURIFY", machine = "Purifying Factory", match = { "purifyingfactory", "purificationchamber" } },
    { key = "injecting", label = "INJECT", machine = "Injecting Factory", match = { "injectingfactory", "chemicalinjectionchamber" } },
    { key = "infusing", label = "INFUSE", machine = "Infusing Factory", match = { "infusingfactory", "metallurgicinfuser" } },
    { key = "sawing", label = "SAW", machine = "Sawing Factory", match = { "sawingfactory", "precisionsawmill" } },
}
local BY_KEY = {}
for _, p in ipairs(M.PROCESSES) do BY_KEY[p.key] = p end
-- The Crafter is not one of the nine factories: it is optional, and only patterns
-- that use it need it.
M.CRAFT = { key = "crafting", label = "CRAFT", machine = "Crafter" }
BY_KEY.crafting = M.CRAFT
M.BY_KEY = BY_KEY
-- Words from the first version (PR #111), so saved patterns keep working.
local OLD = { enrichment = "enriching", crusher = "crushing", smelter = "smelting", compressor = "compressing",
    combiner = "combining", infuser = "infusing", purifier = "purifying", injector = "injecting", sawmill = "sawing",
    craft = "crafting", crafter = "crafting" }

local TIERS = { "basic", "advanced", "elite", "ultimate" }

-- "mekanism:elite_enriching_factory_3" -> "enrichingfactory"
function M.squash(s)
    s = tostring(s or ""):lower():gsub("^[%w_%.%-]+:", "")
    s = s:gsub("_%d+$", ""):gsub("[^%a]", "")
    for _, t in ipairs(TIERS) do
        if s:sub(1, #t) == t and #s > #t then s = s:sub(#t + 1) end
    end
    return s
end

-- Which process a peripheral does, from its name and types. nil if none.
function M.processOf(name, types)
    local words = { M.squash(name) }
    for _, t in ipairs(types or {}) do words[#words + 1] = M.squash(t) end
    for _, p in ipairs(M.PROCESSES) do
        for _, m in ipairs(p.match) do
            for _, w in ipairs(words) do
                if w:find(m, 1, true) then return p.key end
            end
        end
    end
    return nil
end

-- "furnace", "blastfurnace" or "smoker" if one of the squashed words is a vanilla
-- furnace (Mekanism's own furnace-like blocks are matched as factories first).
local FURNACES = { furnace = "furnace", blastfurnace = "blast furnace", smoker = "smoker" }
function M.furnaceKind(squashed)
    for w, kind in pairs(FURNACES) do
        if squashed[w] then return kind end
    end
    return nil
end

local function has(p, m) return type(p) == "table" and type(p[m]) == "function" end

-- An inventory's slots ({ [slot] = { name, count } }), or {} if it can't be read.
local function contents(inv)
    local ok, list = pcall(inv.list)
    return ok and type(list) == "table" and list or {}
end

local BRIDGE_TYPES = { rs_bridge = true, rsbridge = true, me_bridge = true, mebridge = true }
function M.isBridge(types, p)
    for _, t in ipairs(types or {}) do
        if type(t) == "string" and BRIDGE_TYPES[t:lower()] then return true end
    end
    for _, t in ipairs(types or {}) do
        if type(t) == "string" and t:lower():find("bridge", 1, true)
            and (has(p, "getItems") or has(p, "listItems")) then return true end
    end
    return false
end

-- Looks at every peripheral (sides and wired modems). P is the peripheral API (or a
-- fake one). Returns { bridge = name or nil, factories = { process = {names} }, count }.
function M.discover(P)
    local found = { factories = {}, count = 0, crafters = {}, relays = {}, furnaces = {}, bridges = {} }
    local names = P.getNames()
    table.sort(names)
    for _, name in ipairs(names) do
        local types = { P.getType(name) }
        if types[1] ~= "monitor" and types[1] ~= "modem" then
            local squashed = { [M.squash(name)] = true }
            for _, t in ipairs(types) do squashed[M.squash(t)] = true end
            if M.isBridge(types, P.wrap(name)) then
                found.bridge = found.bridge or name
                found.bridges[#found.bridges + 1] = name
            elseif squashed.crafter then
                found.crafters[#found.crafters + 1] = name
            elseif squashed.redstonerelay or squashed.redstoneintegrator then
                found.relays[#found.relays + 1] = name
            elseif M.furnaceKind(squashed) then
                -- Furnaces smelt too: they join the Smelting Factories.
                found.furnaces[name] = M.furnaceKind(squashed)
                local list = found.factories.smelting or {}
                found.factories.smelting = list
                list[#list + 1] = name
                found.count = found.count + 1
            else
                local key = M.processOf(name, types)
                if key then
                    local list = found.factories[key] or {}
                    found.factories[key] = list
                    list[#list + 1] = name
                    found.count = found.count + 1
                end
            end
        end
    end
    return found
end

---------------------------------------------------------------- a machine's slots

-- The RS Bridge (Advanced Peripherals) opens a Mekanism machine from the inside: it
-- may put anything into ANY slot. Without a slot number, an item the machine won't
-- take as an ingredient lands in its OUTPUT slots. So everything goes to an exact
-- slot. The order is Mekanism's own (each machine's addSlots / getInitialInventory):
--   factory:  input, output (a Sawing Factory: input, output, output 2) for every
--             process, then the chemical (or second ingredient) slot, then energy
--   single machines: below
local ALONE = {
    smelting = { input = { 1 }, output = { 2 } }, enriching = { input = { 1 }, output = { 2 } },
    crushing = { input = { 1 }, output = { 2 } }, sawing = { input = { 1 }, output = { 2 }, second = { 3 } },
    combining = { input = { 1 }, extra = 2, output = { 3 } }, compressing = { input = { 1 }, extra = 2, output = { 3 } },
    purifying = { input = { 1 }, extra = 2, output = { 3 } }, injecting = { input = { 1 }, extra = 2, output = { 3 } },
    infusing = { extra = 1, input = { 2 }, output = { 3 } },
}
local EXTRA = { combining = true, compressing = true, purifying = true, injecting = true, infusing = true }
-- Processes in a factory of each tier.
local PROCESSES_OF = { basic = 3, advanced = 5, elite = 7, ultimate = 9 }

-- Slot numbers (from 1) of a machine: { input = {..}, output = {..}, second = {..},
-- extra = n }.
function M.slots(process, name, types)
    local tier, factory
    local words = { name }
    for _, t in ipairs(types or {}) do words[#words + 1] = t end
    for _, w in ipairs(words) do
        w = tostring(w):lower():gsub("^[%w_%.%-]+:", "")
        if w:find("factory", 1, true) then factory = true end
        for t in pairs(PROCESSES_OF) do if w:sub(1, #t) == t then tier = t end end
    end
    if not factory then return ALONE[process] end
    local each = process == "sawing" and 3 or 2
    local l = { input = {}, output = {}, second = each == 3 and {} or nil }
    -- An unknown tier gets the smallest, so nothing goes past the inputs.
    local n = PROCESSES_OF[tier or "basic"]
    for i = 1, n do
        local first = (i - 1) * each + 1
        l.input[i], l.output[i] = first, first + 1
        if l.second then l.second[i] = first + 2 end
    end
    if EXTRA[process] and tier then l.extra = n * each + 1 end
    return l
end

-- The slots of every Mekanism machine found: { [name] = slots }. A machine whose
-- slots the network shows (list) is an ordinary inventory and isn't in here.
-- Also turns on each factory's auto-sort, which spreads items over its processes
-- (only allowed when the machine's security is public; it works without too).
function M.layouts(found, P)
    local all = {}
    for process, names in pairs(found.factories) do
        for _, name in ipairs(names) do
            local inv = not found.furnaces[name] and P.wrap(name) or nil
            if inv and not has(inv, "list") then
                all[name] = M.slots(process, name, { P.getType(name) })
                if has(inv, "setAutoSort") then pcall(inv.setAutoSort, true) end
            end
        end
    end
    return all
end

-- What waits in a machine: { total, slots, items = { {name, count} }, ticks per item }.
-- nil if it can't say.
function M.queue(inv)
    if not has(inv, "getInput") then return nil end
    local q = { total = 0, slots = 0, items = {}, ticks = 200 }
    local function add(it)
        q.slots = q.slots + 1
        local n = type(it) == "table" and tonumber(it.count) or 0
        if n > 0 and it.name and it.name ~= "minecraft:air" then
            q.total = q.total + n
            q.items[#q.items + 1] = { name = it.name, count = n }
        end
    end
    local ok, one = pcall(inv.getInput)
    if ok then add(one) else
        for process = 0, 8 do
            local good, it = pcall(inv.getInput, process)
            if not good then break end
            add(it)
        end
    end
    if has(inv, "getTicksRequired") then
        local good, t = pcall(inv.getTicksRequired)
        if good and tonumber(t) and t > 0 then q.ticks = t end
    end
    return q
end

-- What is in each input slot now: { [slot] = { name, count } } (nothing for an empty
-- slot), for topping up to whole recipes. nil if the machine can't say.
function M.holding(inv, layout)
    if not layout or not has(inv, "getInput") then return nil end
    local all = {}
    for i, slot in ipairs(layout.input) do
        local ok, it = pcall(inv.getInput, i - 1)
        -- A single machine has one input and takes no number.
        if not ok and #layout.input == 1 then ok, it = pcall(inv.getInput) end
        if not ok then return nil end
        local n = type(it) == "table" and tonumber(it.count) or 0
        if n > 0 and it.name and it.name ~= "minecraft:air" then all[slot] = { name = it.name, count = n } end
    end
    return all
end

-- A machine's chemical: { name, amount, item, count, dump = function } or nil if it
-- can't say. item/count: what waits in its chemical slot. An Infusing Factory and a
-- Metallurgic Infuser use different names for the same methods.
function M.chemical(inv)
    local get = has(inv, "getChemical") and "getChemical" or has(inv, "getInfuseType") and "getInfuseType"
    if not get then return nil end
    local ok, c = pcall(inv[get])
    if not ok or type(c) ~= "table" then return nil end
    local out = { name = c.name, amount = tonumber(c.amount) or 0, count = 0 }
    if has(inv, get .. "Item") then
        local good, it = pcall(inv[get .. "Item"])
        if good and type(it) == "table" and it.name ~= "minecraft:air" then
            out.item, out.count = it.name, tonumber(it.count) or 0
        end
    end
    out.dump = function()
        local dump = inv[get == "getChemical" and "dumpChemical" or "dumpInfuseType"]
        return dump ~= nil and (pcall(dump))
    end
    return out
end

---------------------------------------------------------------- patterns

-- Checks a pattern; returns it tidied, or nil and why. Also reads the first
-- version's { machine, in = {...} } patterns.
function M.check(pat)
    if type(pat) ~= "table" then return nil, "A pattern is { ... }" end
    local proc = pat.process or pat.machine
    proc = type(proc) == "string" and proc:lower() or nil
    proc = proc and (OLD[proc] or proc)
    if not BY_KEY[proc] then
        return nil, "\"process\" is one of: smelting, enriching, crushing, compressing, combining, purifying, injecting, infusing, sawing, crafting"
    end
    if proc == "crafting" then return M.checkCraft(pat) end
    local item = pat.item
    if not item and pat["in"] ~= nil then
        local inn = pat["in"]
        if type(inn) == "string" then item = inn
        elseif type(inn) == "table" then
            local first = inn[1]
            if type(first) == "table" then item = first.name else item = first end
            if not item then item = next(inn) end
        end
    end
    if item ~= nil and type(item) ~= "string" then return nil, "\"item\" is an item ID like minecraft:raw_iron" end
    if pat.tag ~= nil and type(pat.tag) ~= "string" then return nil, "\"tag\" is text like c:raw_materials" end
    if not item and not pat.tag then return nil, "Pattern needs \"item\" or \"tag\"" end
    if pat.keep ~= nil and not tonumber(pat.keep) then return nil, "\"keep\" is a number" end
    local clean = { process = proc, item = item, tag = (not item) and pat.tag or nil,
        keep = math.max(0, math.floor(tonumber(pat.keep) or 0)), off = pat.off and true or nil }
    clean.name = type(pat.name) == "string" and pat.name or M.pretty(item or pat.tag)
    clean.dusts = proc == "smelting" and clean.tag ~= nil and clean.tag:gsub("^#", "") == "c:dusts" or nil
    if pat.max ~= nil and not tonumber(pat.max) then return nil, "\"max\" is a number" end
    if pat.makes ~= nil and type(pat.makes) ~= "string" then return nil, "\"makes\" is an item ID like minecraft:iron_ingot" end
    local max = tonumber(pat.max)
    if max and max > 0 then
        clean.max = math.floor(max)
        clean.makes = pat.makes or (item and M.guessResult(item, proc)) or nil
    end
    return clean
end

-- Shapes for a one-item Crafter pattern.
M.SHAPES = {
    { key = "3x3", label = "ALL 9 SLOTS (3 x 3)", about = "9 ingots -> 1 block", pattern = "AAA|AAA|AAA" },
    { key = "2x2", label = "4 SLOTS (2 x 2)", about = "4 -> 1, like quartz or clay blocks", pattern = "AA|AA" },
    { key = "1", label = "ONE SLOT", about = "1 block -> 9 ingots, 1 log -> 4 planks", pattern = "A" },
}

-- "EF |FE " -> { [1] = "E", [2] = "F", [4] = "F", [5] = "E" }: Crafter slots 1-9,
-- left to right, top to bottom.
function M.grid(pattern)
    local cells, row = {}, 0
    for line in (tostring(pattern) .. "|"):gmatch("([^|]*)|") do
        row = row + 1
        if row > 3 or #line > 3 then return nil end
        for col = 1, #line do
            local ch = line:sub(col, col)
            if ch ~= " " then cells[(row - 1) * 3 + col] = ch end
        end
    end
    if next(cells) == nil then return nil end
    return cells
end

-- A Crafter pattern: the Autocrafter's { pattern, key }, or one item and a shape.
function M.checkCraft(pat)
    local pattern, key = pat.pattern, pat.key
    if pat.item and not pattern then
        if type(pat.item) ~= "string" then return nil, "\"item\" is an item ID like minecraft:iron_ingot" end
        local shape
        for _, sh in ipairs(M.SHAPES) do if sh.key == tostring(pat.shape or "3x3") then shape = sh end end
        if not shape then return nil, "\"shape\" is 3x3, 2x2 or 1" end
        pattern, key = shape.pattern, { A = pat.item }
    end
    if type(pattern) ~= "string" or type(key) ~= "table" then
        return nil, "A Crafter pattern needs \"pattern\" and \"key\", or \"item\" and \"shape\""
    end
    if pat.keep ~= nil and not tonumber(pat.keep) then
        return nil, "This recipe keeps an item in the grid: the Crafter can't do that"
    end
    local cells = M.grid(pattern)
    if not cells then return nil, "\"pattern\" is up to 3 rows of up to 3, like AAA|A A|AAA" end
    local first
    for slot = 1, 9 do
        local ch = cells[slot]
        if ch then
            if type(key[ch]) ~= "string" then return nil, "\"key\" has no item for " .. ch end
            first = first or key[ch]
        end
    end
    local clean = { process = "crafting", pattern = pattern, key = {}, cells = cells,
        keep = math.max(0, math.floor(tonumber(pat.keep) or 0)), off = pat.off and true or nil }
    for ch, item in pairs(key) do if type(item) == "string" then clean.key[ch] = item end end
    clean.name = type(pat.name) == "string" and pat.name or M.pretty(first)
    return clean
end

-- "minecraft:raw_iron" -> "Raw Iron"
function M.pretty(id)
    local s = tostring(id):gsub("^#", ""):gsub("^[%w_%.%-]+:", ""):gsub("_", " ")
    return (s:gsub("(%a)([%w]*)", function(a, rest) return a:upper() .. rest end))
end

---------------------------------------------------------------- storage

-- One look at the whole RS network:
-- { counts = {name = n}, labels = {name = display name}, tags = {tag = {names}} }.
function M.snapshot(bridge)
    local items
    if has(bridge, "getItems") then
        local ok, v = pcall(bridge.getItems, {})
        if ok and type(v) == "table" then items = v
        else
            ok, v = pcall(bridge.getItems)
            if ok and type(v) == "table" then items = v end
        end
    end
    if not items and has(bridge, "listItems") then
        local ok, v = pcall(bridge.listItems)
        if ok and type(v) == "table" then items = v end
    end
    if not items then return nil end
    local snap = { counts = {}, labels = {}, tags = {} }
    for _, it in ipairs(items) do
        local name = it.name
        if name then
            local n = tonumber(it.count) or tonumber(it.amount) or 0
            snap.counts[name] = (snap.counts[name] or 0) + n
            if type(it.displayName) == "string" then snap.labels[name] = it.displayName:gsub("^%[(.*)%]$", "%1") end
            if type(it.tags) == "table" then
                for k, v in pairs(it.tags) do
                    local tag = type(k) == "string" and k or v
                    if type(tag) == "string" then
                        local list = snap.tags[tag] or {}
                        snap.tags[tag] = list
                        if list[#list] ~= name then list[#list + 1] = name end
                    end
                end
            end
        end
    end
    return snap
end

-- Names of items in storage carrying a tag ("c:raw_materials" also matches
-- "#c:raw_materials" and "minecraft:item/c:raw_materials" spellings), most first.
function M.tagged(snap, tag)
    tag = tostring(tag):gsub("^#", "")
    local seen, list = {}, {}
    for t, names in pairs(snap.tags) do
        local clean = t:gsub("^#", "")
        if clean == tag or clean:sub(-#tag - 1) == "/" .. tag then
            for _, n in ipairs(names) do
                if not seen[n] then seen[n] = true; list[#list + 1] = n end
            end
        end
    end
    table.sort(list, function(a, b)
        local ca, cb = snap.counts[a] or 0, snap.counts[b] or 0
        if ca ~= cb then return ca > cb end
        return a < b
    end)
    return list
end

-- true for an ID that names a dust: mekanism:dust_tin, alltheores:tin_dust.
function M.isDust(item)
    local id = tostring(item):match("^[%w_%.%-]+:(.+)$") or tostring(item)
    return id:match("^dusts?_") ~= nil or id:match("_dusts?$") ~= nil
end

-- Every dust in storage a furnace may smelt, from any mod: tagged c:dusts or only
-- c:dusts/tin, or named like a dust.
function M.dusts(snap)
    local seen, list = {}, {}
    local function add(name)
        if not seen[name] and not M.wontSmelt(name) then seen[name] = true; list[#list + 1] = name end
    end
    for t, names in pairs(snap.tags) do
        local tag = "/" .. t:gsub("^#", "")
        if tag:find("/c:dusts$") or tag:find("/c:dusts/") then
            for _, n in ipairs(names) do add(n) end
        end
    end
    for name in pairs(snap.counts) do if M.isDust(name) then add(name) end end
    return list
end

-- The items in storage a pattern is about.
local function itemsOf(snap, pat)
    if pat.item then return { pat.item } end
    if pat.dusts then return M.dusts(snap) end
    return M.tagged(snap, pat.tag)
end

-- Items in storage whose ID or display name contains text, most first (for the menu).
function M.search(snap, text, limit)
    text = tostring(text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local list = {}
    for name, n in pairs(snap.counts) do
        local label = (snap.labels[name] or M.pretty(name)):lower()
        if n > 0 and (text == "" or name:lower():find(text, 1, true) or label:find(text, 1, true)) then
            list[#list + 1] = name
        end
    end
    table.sort(list, function(a, b)
        if snap.counts[a] ~= snap.counts[b] then return snap.counts[a] > snap.counts[b] end
        return a < b
    end)
    while limit and #list > limit do table.remove(list) end
    return list
end

-- Moves count of item from the bridge into the peripheral called target. Returns
-- how many moved. Advanced Peripherals spells this three ways:
--   0.8 / 1.21.1: exportItem({name=, count=}, "peripheral_name")
--   some 0.8 builds: exportItem("peripheral_name", {name=, count=})
--   0.7:          exportItemToPeripheral({name=, count=}, "peripheral_name")
-- The first that works is remembered on the mover.
-- layouts (from M.layouts): the Mekanism machines, which are filled and emptied slot
-- by slot.
function M.mover(bridge, log, layouts)
    local self = { form = nil, layouts = layouts or {}, turn = 0 }
    local FORMS = {
        { "exportItem", function(f, t) return bridge.exportItem(f, t) end },
        { "exportItem", function(f, t) return bridge.exportItem(t, f) end },
        { "exportItemToPeripheral", function(f, t) return bridge.exportItemToPeripheral(f, t) end },
    }
    -- The same three spellings for importItem (storage <- a peripheral).
    local TAKE = {
        { "importItem", function(f, t) return bridge.importItem(f, t) end },
        { "importItem", function(f, t) return bridge.importItem(t, f) end },
        { "importItemFromPeripheral", function(f, t) return bridge.importItemFromPeripheral(f, t) end },
    }
    local function count(ok, a, b)
        if not ok then return nil, tostring(a) end
        if type(a) == "number" then return a end
        if type(a) == "table" then return tonumber(a.count or a.amount or a.moved) or 0 end
        if a == nil and b ~= nil then return 0, tostring(b) end
        return 0
    end
    local function call(forms, which, filter, target)
        if self[which] then
            local moved, why = count(pcall(forms[self[which]][2], filter, target))
            if moved == nil and log then log("RS Bridge: " .. why) end
            return moved or 0
        end
        local lastWhy
        for i, form in ipairs(forms) do
            if has(bridge, form[1]) then
                local moved, why = count(pcall(form[2], filter, target))
                if moved ~= nil then
                    self[which] = i
                    return moved
                end
                lastWhy = why
            end
        end
        if log and lastWhy then log("RS Bridge: " .. lastWhy) end
        return 0
    end
    -- slot (optional): the target's slot, from 1 (Advanced Peripherals 0.8's toSlot).
    -- per (optional): how many one recipe takes; a slot gets whole recipes.
    -- holding (optional, from M.holding): what the slots hold already. Each slot is
    -- then filled up to whole recipes, so a leftover joins in, and never to the brim:
    -- 64 raw ore is 21 recipes and 1 left over, so it stops at 63.
    function self.send(name, n, target, slot, per, holding)
        if n <= 0 then return 0 end
        local layout = not slot and self.layouts[target]
        if not layout then
            return call(FORMS, "form", { name = name, count = n, toSlot = slot }, target)
        end
        -- Ingredients go into the input slots only, shared out, starting at the next
        -- slot each time.
        per = math.max(1, per or 1)
        local slots, moved = layout.input, 0
        local share = math.max(8, math.ceil(n / #slots))
        share = math.ceil(share / per) * per
        for i = 1, #slots do
            if moved >= n then break end
            local to = slots[(self.turn + i - 1) % #slots + 1]
            local k = math.min(share, n - moved)
            if per > 1 and holding then
                local h = holding[to]
                local have = h and h.count or 0
                local short = (per - have % per) % per
                local most = math.min(k, 64 - 64 % per - have)
                if (h and h.name ~= name) or most < short then k = 0
                else k = short + math.floor((most - short) / per) * per end
            end
            if k > 0 then moved = moved + call(FORMS, "form", { name = name, count = k, toSlot = to }, target) end
        end
        self.turn = self.turn + 1
        return moved
    end
    -- Into a machine's chemical slot (or a combiner's second ingredient).
    function self.sendChemical(name, n, target)
        local layout = self.layouts[target]
        if not layout then return self.send(name, n, target) end
        if not layout.extra then return 0 end
        return self.send(name, n, target, layout.extra)
    end
    -- An ingredient, or (when the machine won't take it as one) its chemical item:
    -- redstone for an infuser.
    function self.feed(name, n, target, slot, per, holding)
        local moved = self.send(name, n, target, slot, per, holding)
        if moved == 0 and self.layouts[target] then moved = self.sendChemical(name, n, target) end
        return moved
    end
    -- Back into storage from a peripheral.
    function self.take(name, n, source, slot)
        if n <= 0 then return 0 end
        return call(TAKE, "takeForm", { name = name, count = n, fromSlot = slot }, source)
    end
    return self
end

---------------------------------------------------------------- maximums

local VANILLA_METALS = { iron = true, gold = true, copper = true }

-- Dusts and powders no furnace smelts. The "Dusts" pattern (c:dusts) also matches
-- redstone, glowstone and Mekanism's non-metal dusts: those stay in storage.
local NO_SMELT = {
    ["minecraft:redstone"] = true, ["minecraft:glowstone_dust"] = true, ["minecraft:gunpowder"] = true,
    ["minecraft:sugar"] = true, ["minecraft:bone_meal"] = true, ["minecraft:blaze_powder"] = true,
}
local NO_SMELT_STUFF = {
    redstone = true, glowstone = true, lithium = true, sulfur = true, obsidian = true,
    refined_obsidian = true, diamond = true, emerald = true, lapis = true, lapis_lazuli = true,
    quartz = true, nether_quartz = true, certus_quartz = true, fluix = true, sky_stone = true,
    coal = true, charcoal = true, fluorite = true, saltpeter = true, salt = true, sawdust = true,
    wood = true, ender = true, ender_pearl = true, flour = true, sugar = true, niter = true,
}

-- true for an item a furnace won't smelt (redstone dust and friends).
function M.wontSmelt(item)
    item = tostring(item)
    if NO_SMELT[item] then return true end
    local id = item:match("^[%w_%.%-]+:(.+)$") or item
    local stuff = id:match("^dusts?_(.+)$") or id:match("^(.+)_dusts?$") or id:match("^(.+)_powder$") or id
    return NO_SMELT_STUFF[stuff] == true
end

-- What an item usually turns into, for maximums. nil when it can't tell.
--   smelting:  raw iron, iron ore or iron dust -> iron ingot
--   enriching: raw iron or iron ore -> iron dust;  crushing: iron ingot -> iron dust
function M.guessResult(item, process)
    local id = tostring(item):match("^[%w_%.%-]+:(.+)$")
    if not id then return nil end
    if process == "smelting" and M.wontSmelt(item) then return nil end
    local metal = id:match("^raw_(%a+)$") or id:match("^deepslate_(%a+)_ore$") or id:match("^(%a+)_ore$")
        or id:match("^dust_(%a+)$") or id:match("^(%a+)_dust$") or id:match("^ingot_(%a+)$") or id:match("^(%a+)_ingot$")
    if not metal then return nil end
    local isIngot = id:match("ingot") ~= nil
    local ingot = VANILLA_METALS[metal] and ("minecraft:" .. metal .. "_ingot") or ("mekanism:ingot_" .. metal)
    if process == "smelting" and not isIngot then return ingot end
    if process == "enriching" and (id:match("^raw_") or id:match("_ore$")) then return "mekanism:dust_" .. metal end
    if process == "crushing" and isIngot then return "mekanism:dust_" .. metal end
    return nil
end

-- What this pattern's item makes, for its maximum: the pattern's own makes, a
-- guess, or what a furnace was seen making from it.
local function resultOf(state, pat, item)
    if pat.item and pat.makes then return pat.makes end
    local mem = state.memory
    return M.guessResult(item, pat.process)
        or (pat.process == "smelting" and mem and mem.makes and mem.makes[item]) or nil
end

-- How many more may be processed before the maximum: math.huge without one, 0 at
-- the maximum (or when there is a maximum but the result is unknown: never more
-- than asked).
local function room(state, pat, item)
    if not pat.max then return math.huge end
    local result = resultOf(state, pat, item)
    if not result then return 0 end
    return math.max(0, pat.max - (state.snap.counts[result] or 0))
end
M.room = room

---------------------------------------------------------------- one round

-- What storage keeps of name when pat runs. The dust smelter also respects what the
-- other patterns keep.
local function keepOf(state, pat, name)
    local keep = pat.keep or 0
    if pat.dusts then
        for _, other in ipairs(state.patterns) do
            if other.item == name and not other.off then keep = math.max(keep, other.keep or 0) end
        end
    end
    return keep
end

-- A tag's items, the one that has waited longest first (then the biggest pile), so
-- a few big piles the factories refuse can't hold up the rest. An item a factory
-- refused while it took another one waits longer each time.
local TRIES = 3 -- items offered to one factory per round
local function inTurn(pat, ready, snap)
    local due = pat.due or {}
    pat.due = due
    table.sort(ready, function(a, b)
        local da, db = due[a] or 0, due[b] or 0
        if da ~= db then return da < db end
        local ca, cb = snap.counts[a] or 0, snap.counts[b] or 0
        if ca ~= cb then return ca > cb end
        return a < b
    end)
end
local function tried(pat, name, n)
    pat.clock = (pat.clock or 0) + 1
    pat.due[name] = pat.clock + math.min(5, (pat.no and pat.no[name] or 0)) * n
end

-- One round of feeding. state = { patterns, factories, mover, snap, batch }, plus
-- furnaces = { name = kind }, wrap and memory (a table kept between rounds) when
-- there are furnaces.
-- Sets pat.status (WORKING, NOTHING, FULL, NO FACTORY, OFF) and pat.moved, and
-- returns the total sent.
function M.round(state)
    local snap, total = state.snap, 0
    local batch = math.max(1, tonumber(state.batch) or 16)
    state.turn = state.turn or {}
    local furnaces = state.furnaces or {}
    if next(furnaces) then M.tend(state) end
    M.collect(state)
    M.unclog(state)
    for i, pat in ipairs(state.patterns) do
        pat.moved = 0
        local names = state.factories[pat.process] or {}
        if pat.off then
            pat.status = "OFF"
        elseif pat.process == "crafting" then
            M.craft(state, pat)
            total = total + pat.moved
        elseif #names == 0 then
            pat.status = "NO FACTORY"
        else
            local items = itemsOf(snap, pat)
            local ready, capped = {}, false
            for _, name in ipairs(items) do
                if pat.process == "smelting" and M.wontSmelt(name) then
                    -- Redstone dust and the like: never taken out of storage to smelt.
                elseif pat.dusts and state.hold and (state.hold == true or state.hold[name]) then
                    -- A BUILD order is using this dust.
                elseif (snap.counts[name] or 0) > keepOf(state, pat, name) then
                    if room(state, pat, name) > 0 then ready[#ready + 1] = name else capped = true end
                end
            end
            if #ready == 0 then
                pat.status = capped and "AT MAX" or "NOTHING"
            else
                local start = state.turn[i] or 0
                for step = 1, #names do
                    local target = names[(start + step - 1) % #names + 1]
                    -- A furnace takes items in its top slot only.
                    local slot = furnaces[target] and 1 or nil
                    -- For a tag, offer a few items in turn: a factory refuses
                    -- items it has no recipe for.
                    local tries, refused = 0, {}
                    inTurn(pat, ready, snap)
                    for _, name in ipairs(ready) do
                        if tries >= TRIES then break end
                        local spare = math.min((snap.counts[name] or 0) - keepOf(state, pat, name), room(state, pat, name))
                        -- Whole recipes only: raw ore enriches 3 at a time, so 16 would
                        -- leave 1 sitting in the factory for ever.
                        local per = state.minIn and state.minIn(pat.process, name, snap) or 1
                        local layout = per > 1 and state.mover.layouts and state.mover.layouts[target]
                        local holding = layout and state.wrap and M.holding(state.wrap(target), layout) or nil
                        -- A leftover in there can be finished with less than a whole recipe.
                        local least = per
                        for _, h in pairs(holding or {}) do
                            if h.name == name and h.count % per > 0 then least = math.min(least, per - h.count % per) end
                        end
                        local send = math.min(batch, spare)
                        if per > 1 then send = math.max(send - send % per, math.min(spare, per)) end
                        if send > 0 and spare >= least and not M.refuses(state, target, name) then
                            local moved = state.mover.feed(name, send, target, slot, per, holding)
                            tries = tries + 1
                            pat.no = pat.no or {}
                            if moved > 0 then
                                pat.no[name] = nil
                                for _, r in ipairs(refused) do pat.no[r] = (pat.no[r] or 0) + 1 end
                                tried(pat, name, #ready)
                                pat.fed = pat.fed or {}
                                pat.fed[name] = true
                                snap.counts[name] = snap.counts[name] - moved
                                pat.moved = pat.moved + moved
                                total = total + moved
                                break
                            end
                            refused[#refused + 1] = name
                            tried(pat, name, #ready)
                        end
                    end
                end
                state.turn[i] = (start + 1) % #names
                pat.status = pat.moved > 0 and "WORKING" or "FULL"
            end
        end
    end
    return total
end

---------------------------------------------------------------- furnaces

-- Burns in a furnace, best first. Tags are fine too.
M.FUELS = { "minecraft:coal_block", "minecraft:charcoal", "minecraft:coal", "minecraft:blaze_rod" }
local FUEL_LOW, FUEL_TOP = 8, 16
local STUCK = 3 -- rounds an item may sit unsmelted, with fuel, before it is sent back

function M.refuses(state, furnace, item)
    local no = state.memory and state.memory.refuse and state.memory.refuse[furnace]
    return no ~= nil and no[item] == true
end

-- Before each round: every furnace's results go back into storage, its fuel is
-- topped up, and an item it won't smelt is sent back (and not offered to it again).
-- Remembers between rounds in state.memory. Sets state.fuel = false when a furnace
-- has no fuel and storage has none either.
function M.tend(state)
    local snap, mem = state.snap, state.memory or { refuse = {}, seen = {} }
    state.memory = mem
    state.fuel = true
    local names = {}
    for name in pairs(state.furnaces) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local inv = state.wrap(name)
        local list = inv and contents(inv) or {}
        -- 3 = what it made: back into storage.
        local out = list[3]
        if out and list[1] then
            mem.makes = mem.makes or {}
            mem.makes[list[1].name] = out.name
        end
        if out then
            local moved = state.mover.take(out.name, out.count, name, 3)
            snap.counts[out.name] = (snap.counts[out.name] or 0) + moved
        end
        -- 2 = fuel: top it up.
        local fuel = list[2]
        local have = fuel and fuel.count or 0
        if have < FUEL_LOW then
            local choices = fuel and { fuel.name } or M.FUELS
            for _, f in ipairs(choices) do
                local spare = snap.counts[f] or 0
                if spare > 0 then
                    local moved = state.mover.send(f, math.min(spare, FUEL_TOP - have), name, 2)
                    snap.counts[f] = spare - moved
                    have = have + moved
                    if moved > 0 then break end
                end
            end
        end
        if have == 0 and not (list[1] == nil) then state.fuel = false end
        -- 1 = what it is smelting. The same pile, untouched for a few rounds while
        -- it has fuel and nothing came out: it won't smelt that. Send it back.
        local input = list[1]
        local key = input and (input.name .. "*" .. input.count) or nil
        local seen = mem.seen[name]
        if input and M.wontSmelt(input.name) then
            -- Redstone dust and the like: straight back into storage.
            local moved = state.mover.take(input.name, input.count, name, 1)
            snap.counts[input.name] = (snap.counts[input.name] or 0) + moved
            mem.seen[name] = nil
        elseif input and have > 0 and not out and seen and seen.key == key then
            seen.rounds = seen.rounds + 1
            if seen.rounds >= STUCK then
                local moved = state.mover.take(input.name, input.count, name, 1)
                snap.counts[input.name] = (snap.counts[input.name] or 0) + moved
                mem.refuse[name] = mem.refuse[name] or {}
                mem.refuse[name][input.name] = true
                mem.seen[name] = nil
            end
        else
            mem.seen[name] = key and { key = key, rounds = 0 } or nil
        end
    end
end

-- Things in a factory that stay put: batteries and tablets in its energy slot.
local function keepInFactory(item)
    return tostring(item):find("energy", 1, true) or tostring(item):find("battery", 1, true)
end

-- What sits in a factory, two ways:
--   its slots, when the modem shows them (list): { name, count, slot }
--   Mekanism's own getOutput() / getOutput(process): { name, count, output = true },
--   with its slot when the layout (M.slots) is given
function M.inside(inv, layout)
    local items, named = {}, {}
    if has(inv, "list") then
        for slot, it in pairs(contents(inv)) do
            if type(it) == "table" and it.name then
                items[#items + 1] = { name = it.name, count = it.count or 1, slot = slot }
            end
        end
    end
    local function read(method, slots)
        if not has(inv, method) then return end
        local outs = {}
        local ok, one = pcall(inv[method])
        if ok then outs[1] = one else
            for process = 0, 8 do
                local good, it = pcall(inv[method], process)
                if not good then break end
                outs[process + 1] = it
            end
        end
        for i, it in ipairs(outs) do
            local name = type(it) == "table" and it.name
            local n = type(it) == "table" and tonumber(it.count) or 0
            if name and name ~= "minecraft:air" and n > 0 then
                local slot = slots and slots[i]
                if not slot and named[name] then
                    named[name].count = named[name].count + n
                else
                    local item = { name = name, count = n, output = true, slot = slot }
                    if not slot then named[name] = item end
                    items[#items + 1] = item
                end
            end
        end
    end
    read("getOutput", layout and layout.output)
    read("getSecondaryOutput", layout and layout.second)
    return items
end

-- Every factory (not furnaces: M.tend does those): what it made goes back into
-- storage, so its own auto-eject isn't needed. Taken back: whatever Mekanism says
-- is in an output slot, and anything else in it that no pattern for that factory
-- feeds it (old redstone in a smelter). Returns how many items came back, and a
-- line per factory for "process empty".
function M.collect(state)
    if not (state.factories and state.wrap) then return 0, {} end
    local furnaces, snap = state.furnaces or {}, state.snap
    local back, report = 0, {}
    local keys = {}
    for key in pairs(state.factories) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local feeds = nil
        for _, name in ipairs(state.factories[key]) do
            local inv = not furnaces[name] and state.wrap(name) or nil
            if inv then
                if not feeds then
                    feeds = {}
                    for _, pat in ipairs(state.patterns or {}) do
                        if pat.process == key and not pat.off and (pat.item or pat.tag) then
                            for _, it in ipairs(itemsOf(snap, pat)) do
                                if not (key == "smelting" and M.wontSmelt(it)) then feeds[it] = true end
                            end
                            -- The last of a pile: in the factory, none left in storage.
                            for it in pairs(pat.fed or {}) do feeds[it] = true end
                            if pat.dusts then feeds.dusts = true end
                        end
                    end
                    -- What BUILD gave this kind of factory stays in it too.
                    for it in pairs(state.feeds and state.feeds[key] or {}) do feeds[it] = true end
                end
                local got, seen = 0, M.inside(inv, state.mover.layouts and state.mover.layouts[name])
                for _, it in ipairs(seen) do
                    local fed = feeds[it.name] or (feeds.dusts and M.isDust(it.name) and not M.wontSmelt(it.name))
                    if not keepInFactory(it.name) and (it.output or not fed) then
                        local moved = state.mover.take(it.name, it.count, name, it.slot)
                        snap.counts[it.name] = (snap.counts[it.name] or 0) + moved
                        got = got + moved
                    end
                end
                back = back + got
                report[#report + 1] = { name = name, sees = #seen, back = got,
                    slots = has(inv, "list"), mekanism = has(inv, "getOutput") }
            end
        end
    end
    return back, report
end

---------------------------------------------------------------- the Crafter

local SIDES = { top = true, bottom = true, left = true, right = true, front = true, back = true }

-- Pulses a Crafter n times. Returns false if nothing can reach it with redstone.
-- deps = { redstone, relays = {names}, wrap, sleep }.
function M.pulser(deps)
    return function(crafter, n)
        local outs = {}
        if SIDES[crafter] and deps.redstone then
            outs[1] = function(on) deps.redstone.setOutput(crafter, on) end
        else
            for _, name in ipairs(deps.relays or {}) do
                local r = deps.wrap(name)
                if has(r, "setOutput") then
                    outs[#outs + 1] = function(on)
                        for side in pairs(SIDES) do pcall(r.setOutput, side, on) end
                    end
                end
            end
        end
        if #outs == 0 then return false end
        for _ = 1, n do
            for _, o in ipairs(outs) do o(true) end
            deps.sleep(0.1)
            for _, o in ipairs(outs) do o(false) end
            deps.sleep(0.2)
        end
        return true
    end
end

-- Which item goes in each Crafter slot, with tags ("#c:ingots/iron") picked from
-- storage (the biggest pile). nil if a tag has nothing in storage.
local function resolve(pat, snap)
    local cells = {}
    for slot, ch in pairs(pat.cells) do
        local item = pat.key[ch]
        if item:sub(1, 1) == "#" then item = M.tagged(snap, item)[1] end
        if not item then return nil end
        cells[slot] = item
    end
    return cells
end

-- Everything in the Crafter back into storage.
local function clear(state, crafter, inv)
    for _, it in pairs(contents(inv)) do state.mover.take(it.name, it.count, crafter) end
end

-- One round for a Crafter pattern: fill the grid from storage, pulse, check it crafted.
-- Statuses: WORKING, NOTHING, NO CRAFTER, NO REDSTONE, CANT (no recipe: items sent
-- back), CLEARED (other items were in the grid: sent back).
function M.craft(state, pat)
    local snap, batch = state.snap, math.max(1, tonumber(state.batch) or 16)
    local crafters = state.crafters or {}
    pat.moved = 0
    if #crafters == 0 then pat.status = "NO CRAFTER"; return end
    local cells = resolve(pat, snap)
    if not cells then pat.status = "NOTHING"; return end
    local per = {}
    for _, item in pairs(cells) do per[item] = (per[item] or 0) + 1 end
    pat.status = "NOTHING"
    for _, crafter in ipairs(crafters) do
        -- Can redstone reach it? (A pulse of 0 only asks.) Don't fill a Crafter
        -- that can't be made to craft.
        if not state.pulse(crafter, 0) then pat.status = "NO REDSTONE"; return end
        local inv = state.wrap(crafter)
        local list = contents(inv)
        local foreign = false
        for slot, it in pairs(list) do
            if cells[slot] ~= it.name then foreign = true end
        end
        if foreign then
            clear(state, crafter, inv)
            pat.status = "CLEARED"
        else
            -- Top every slot up to the same count: no more than storage can spare,
            -- one batch, and a stack.
            local most = 0
            for slot in pairs(cells) do most = math.max(most, list[slot] and list[slot].count or 0) end
            local sets = math.min(batch, pat.limit or batch)
            for item, n in pairs(per) do
                sets = math.min(sets, math.floor(((snap.counts[item] or 0) - pat.keep) / n))
            end
            local goal = math.min(64, most + math.max(0, sets))
            for slot, item in pairs(cells) do
                local have = list[slot] and list[slot].count or 0
                if goal > have then
                    local moved = state.mover.send(item, goal - have, crafter, slot)
                    snap.counts[item] = (snap.counts[item] or 0) - moved
                end
            end
            list = contents(inv)
            local ready = 64
            for slot in pairs(cells) do ready = math.min(ready, list[slot] and list[slot].count or 0) end
            if ready > 0 then
                if not state.pulse(crafter, ready) then pat.status = "NO REDSTONE"; return end
                local after = contents(inv)
                local left = 64
                for slot in pairs(cells) do left = math.min(left, after[slot] and after[slot].count or 0) end
                local made = ready - left
                if made <= 0 then
                    clear(state, crafter, inv)
                    pat.status = "CANT"
                    return
                end
                pat.moved = pat.moved + made
                pat.status = "WORKING"
            end
        end
    end
end

---------------------------------------------------------------- unclogging

-- How many factory input slots each tier has.
local SLOTS = { basic = 3, advanced = 5, elite = 7, ultimate = 9 }
M.UNCLOG_ROUNDS = 3 -- rounds a short pile must sit unchanged before it comes out

-- What waits in a factory's input slots: { {name, count, slot or process} }. From
-- Mekanism's own getInput(process) when it has it, else the modem's slots that
-- aren't outputs.
function M.inputs(inv, name)
    local items = {}
    if has(inv, "getInput") then
        local tier = tostring(name):lower():match("(%a+)_%a+_factory")
        local n = SLOTS[tier] or 9
        local ok, one = pcall(inv.getInput)
        if ok and type(one) == "table" and one.name then
            if one.name ~= "minecraft:air" and (tonumber(one.count) or 0) > 0 then
                items[1] = { name = one.name, count = tonumber(one.count), process = 0 }
            end
            return items
        end
        local any = false
        for process = 0, n - 1 do
            local good, it = pcall(inv.getInput, process)
            if not good then break end
            any = true
            if type(it) == "table" and it.name and it.name ~= "minecraft:air" and (tonumber(it.count) or 0) > 0 then
                items[#items + 1] = { name = it.name, count = tonumber(it.count), process = process }
            end
        end
        if any then return items end
    end
    if has(inv, "list") then
        local outs = {}
        for _, it in ipairs(M.inside({ getOutput = inv.getOutput })) do outs[it.name] = true end
        for slot, it in pairs(contents(inv)) do
            if type(it) == "table" and it.name and not outs[it.name] and not keepInFactory(it.name) then
                items[#items + 1] = { name = it.name, count = it.count or 1, slot = slot }
            end
        end
    end
    return items
end

-- Unclogging: a pile in a factory's input that is too small for any recipe (2 raw
-- iron in an Enriching Factory, which takes 3 at a time) never finishes. When one
-- sits unchanged for a few rounds it goes back into storage, where it joins the
-- rest and goes in again as whole recipes. state.minIn(process, item) gives the
-- smallest pile a recipe takes (from the recipe book). Returns how many came back
-- and a report { {name, item, n, had, per} }. state.unclogNow = don't wait.
function M.unclog(state)
    if not (state.factories and state.wrap and state.minIn) then return 0, {} end
    local mem = state.memory or {}
    state.memory = mem
    mem.clog = mem.clog or {}
    local furnaces = state.furnaces or {}
    local back, report, seenNow = 0, {}, {}
    local keys = {}
    for key in pairs(state.factories) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        for _, name in ipairs(state.factories[key]) do
            local inv = not furnaces[name] and state.wrap(name) or nil
            for _, it in ipairs(inv and M.inputs(inv, name) or {}) do
                local per = state.minIn(key, it.name, state.snap)
                if per and it.count < per then
                    local id = name .. "|" .. it.name .. "|" .. tostring(it.slot or it.process)
                    seenNow[id] = true
                    local c = mem.clog[id]
                    if c and c.count == it.count then c.rounds = c.rounds + 1
                    else c = { count = it.count, rounds = 1 }; mem.clog[id] = c end
                    if c.rounds >= M.UNCLOG_ROUNDS or state.unclogNow then
                        local layout = state.mover.layouts and state.mover.layouts[name]
                        local slot = it.slot or (layout and layout.input[it.process + 1])
                        local moved = state.mover.take(it.name, it.count, name, slot)
                        if state.snap then state.snap.counts[it.name] = (state.snap.counts[it.name] or 0) + moved end
                        back = back + moved
                        report[#report + 1] = { name = name, item = it.name, n = moved, had = it.count, per = per }
                        mem.clog[id] = nil
                    end
                end
            end
        end
    end
    for id in pairs(mem.clog) do if not seenNow[id] then mem.clog[id] = nil end end
    return back, report
end

return M
