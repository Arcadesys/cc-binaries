-- Mekanism Processing: the part that decides and moves. No screen, no keys.
--
-- A pattern says what to put into which kind of machine:
--   { "name": "Infused alloy", "machine": "infuser",
--     "in": { "minecraft:iron_ingot": 1, "minecraft:redstone": 1 },
--     "out": "mekanism:alloy_infused", "stock": 256, "keep": 64 }
-- or, for "anything with this tag" (one item at a time):
--   { "name": "Raw ores to dust", "machine": "enrichment", "tag": "c:raw_materials" }
--
--   machine  a kind from KINDS below (enrichment, crusher, smelter, ...), or any part of
--            a peripheral name ("mekanism:crusher", "furnace") for other machines.
--   in       item -> how many per operation. The first one is the main item; the
--            others follow it in that ratio. A list of names means 1 of each.
--   tag      instead of "in": any item in storage carrying this tag.
--   out      optional; with "stock" it stops once storage holds that many.
--   keep     leave this many of each input in storage (default 0).
--   off      true = saved but not running.
--
-- The machines send their results back into storage themselves (Mekanism's
-- auto-eject, pipes, an RS Importer, ...). This program only feeds them, from the
-- RS Bridge, straight into each machine by its wired-modem name. A machine that is
-- full, busy with something else, or has no recipe for the item takes nothing, and
-- the bridge reports 0 moved, so feeding is safe to repeat.
local M = {}

-- Kinds of machine. Each matches peripheral names and types once they are
-- lowercased with the mod name, tier words, "_", spaces and numbers removed:
-- "mekanism:elite_enriching_factory_3" and "enrichmentChamber_0" both become
-- words that match "enrichment".
M.KINDS = {
    { key = "enrichment", label = "Enrichment Chamber", match = { "enrichmentchamber", "enrichingfactory" } },
    { key = "crusher", label = "Crusher", match = { "crusher", "crushingfactory" } },
    { key = "smelter", label = "Energized Smelter", match = { "energizedsmelter", "smeltingfactory" } },
    { key = "compressor", label = "Osmium Compressor", match = { "osmiumcompressor", "compressingfactory" } },
    { key = "combiner", label = "Combiner", match = { "combiner", "combiningfactory" } },
    { key = "infuser", label = "Metallurgic Infuser", match = { "metallurgicinfuser", "infusingfactory" } },
    { key = "purifier", label = "Purification Chamber", match = { "purificationchamber", "purifyingfactory" } },
    { key = "injector", label = "Chemical Injection Chamber", match = { "chemicalinjectionchamber", "injectingfactory" } },
    { key = "sawmill", label = "Precision Sawmill", match = { "precisionsawmill", "sawingfactory" } },
    { key = "pigment", label = "Pigment Extractor", match = { "pigmentextractor" } },
    { key = "dissolution", label = "Chemical Dissolution Chamber", match = { "chemicaldissolutionchamber" } },
    { key = "oxidizer", label = "Chemical Oxidizer", match = { "chemicaloxidizer" } },
}
local KIND = {}
for _, k in ipairs(M.KINDS) do KIND[k.key] = k end
M.KIND = KIND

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

-- Which kind of machine a peripheral is, from its name and types. nil if none.
function M.kindOf(name, types)
    local words = { M.squash(name) }
    for _, t in ipairs(types or {}) do words[#words + 1] = M.squash(t) end
    for _, k in ipairs(M.KINDS) do
        for _, m in ipairs(k.match) do
            for _, w in ipairs(words) do
                if w:find(m, 1, true) then return k.key end
            end
        end
    end
    return nil
end

local function has(p, m) return type(p) == "table" and type(p[m]) == "function" end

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

local SKIP = { monitor = true, modem = true, computer = true, turtle = true, speaker = true,
    printer = true, drive = true, command = true }

-- Looks at every peripheral (sides and wired modems). P is the peripheral API (or a
-- fake one). Returns { bridge = name or nil, count = Mekanism machines,
-- machines = { {name, kind}, ... } } (kind nil for peripherals of other mods).
function M.discover(P)
    local found = { machines = {}, count = 0 }
    local names = P.getNames()
    table.sort(names)
    for _, name in ipairs(names) do
        local types = { P.getType(name) }
        local skip = false
        for _, t in ipairs(types) do if SKIP[t] then skip = true end end
        if not skip then
            local p = P.wrap(name)
            if M.isBridge(types, p) then
                found.bridge = found.bridge or name
            else
                -- Unknown peripherals are kept too (kind nil), so a pattern can name
                -- another mod's machine; only Mekanism ones count as machines.
                local kind = M.kindOf(name, types)
                found.machines[#found.machines + 1] = { name = name, kind = kind }
                if kind then found.count = found.count + 1 end
            end
        end
    end
    return found
end

---------------------------------------------------------------- patterns

-- Inputs of a pattern as an ordered list { {name, count}, ... }.
function M.inputs(pat)
    local list = {}
    local inn = pat["in"]
    if type(inn) == "string" then
        list[1] = { name = inn, count = 1 }
    elseif type(inn) == "table" then
        if #inn > 0 then
            for _, v in ipairs(inn) do
                if type(v) == "string" then list[#list + 1] = { name = v, count = 1 }
                elseif type(v) == "table" and v.name then
                    list[#list + 1] = { name = v.name, count = math.max(1, tonumber(v.count) or 1) }
                end
            end
        else
            -- An object has no order, so the main item is the one with the smallest
            -- count, then by name. Use a list ([{"name":..,"count":..}, ...]) to choose.
            for k, v in pairs(inn) do list[#list + 1] = { name = k, count = math.max(1, tonumber(v) or 1) } end
            table.sort(list, function(a, b)
                if a.count ~= b.count then return a.count < b.count end
                return a.name < b.name
            end)
        end
    end
    return list
end

-- Checks a pattern; returns it tidied, or nil and why.
function M.check(pat)
    if type(pat) ~= "table" then return nil, "A pattern is { ... }" end
    if type(pat.machine) ~= "string" or pat.machine == "" then
        return nil, "Pattern needs \"machine\" (enrichment, crusher, smelter, ...)"
    end
    if pat.tag == nil and #M.inputs(pat) == 0 then
        return nil, "Pattern needs \"in\" (items) or \"tag\""
    end
    if pat.tag ~= nil and type(pat.tag) ~= "string" then return nil, "\"tag\" is text like c:raw_materials" end
    if pat.stock ~= nil and not tonumber(pat.stock) then return nil, "\"stock\" is a number" end
    if pat.stock ~= nil and type(pat.out) ~= "string" then return nil, "\"stock\" needs \"out\" (the item to count)" end
    if not pat.name then
        local first = M.inputs(pat)[1]
        pat.name = pat.tag or (first and first.name:gsub("^.-:", ""):gsub("_", " ")) or pat.machine
    end
    return pat
end

-- Machines a pattern can use.
function M.machinesFor(pat, machines)
    local want = tostring(pat.machine):lower()
    local list = {}
    for _, m in ipairs(machines) do
        if m.kind == want or (not KIND[want] and (m.name:lower():find(want, 1, true)
            or M.squash(m.name):find(M.squash(want), 1, true))) then
            list[#list + 1] = m
        end
    end
    return list
end

---------------------------------------------------------------- storage

-- One look at the whole RS network: { counts = {name = n}, tags = {tag = {names}} }.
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
    local snap = { counts = {}, tags = {} }
    for _, it in ipairs(items) do
        local name = it.name
        if name then
            local n = tonumber(it.count) or tonumber(it.amount) or 0
            snap.counts[name] = (snap.counts[name] or 0) + n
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
-- "#c:raw_materials" and "minecraft:item/c:raw_materials" spellings).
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

-- Moves count of item from the bridge into the peripheral called target. Returns
-- how many moved. Advanced Peripherals spells this three ways:
--   0.8 / 1.21.1: exportItem({name=, count=}, "peripheral_name")
--   some 0.8 builds: exportItem("peripheral_name", {name=, count=})
--   0.7:          exportItemToPeripheral({name=, count=}, "peripheral_name")
-- The first that works is remembered on the mover.
function M.mover(bridge, log)
    local self = { form = nil }
    local FORMS = {
        { "exportItem", function(f, t) return bridge.exportItem(f, t) end },
        { "exportItem", function(f, t) return bridge.exportItem(t, f) end },
        { "exportItemToPeripheral", function(f, t) return bridge.exportItemToPeripheral(f, t) end },
    }
    local function count(ok, a, b)
        if not ok then return nil, tostring(a) end
        if type(a) == "number" then return a end
        if type(a) == "table" then return tonumber(a.count or a.amount or a.moved) or 0 end
        if a == nil and b ~= nil then return 0, tostring(b) end
        return 0
    end
    function self.send(name, n, target)
        if n <= 0 then return 0 end
        local filter = { name = name, count = n }
        if self.form then
            local moved, why = count(pcall(FORMS[self.form][2], filter, target))
            if moved == nil and log then log("RS Bridge: " .. why) end
            return moved or 0
        end
        local lastWhy
        for i, form in ipairs(FORMS) do
            if has(bridge, form[1]) then
                local moved, why = count(pcall(form[2], filter, target))
                if moved ~= nil then
                    self.form = i
                    return moved
                end
                lastWhy = why
            end
        end
        if log and lastWhy then log("RS Bridge: " .. lastWhy) end
        return 0
    end
    return self
end

-- How many of an item a machine already holds in its input, when the machine
-- says (Mekanism's getInput). nil = it doesn't say.
function M.inputCount(P, name)
    local p = P.wrap(name)
    if not has(p, "getInput") then return nil end
    local ok, v = pcall(p.getInput)
    if ok and type(v) == "table" then return tonumber(v.count or v.amount) or 0 end
    return nil
end

---------------------------------------------------------------- one round

-- One round of feeding. state = { patterns, machines, P, mover, snap, batch }.
-- Sets pat.status (WORKING, STOCKED, NO INPUT, NO MACHINE, BUSY, OFF) and
-- pat.moved (items sent this round), and returns the total sent.
function M.round(state)
    local snap, total = state.snap, 0
    local batch = math.max(1, tonumber(state.batch) or 16)
    state.turn = state.turn or {}
    for i, pat in ipairs(state.patterns) do
        pat.moved, pat.machineCount = 0, 0
        local machines = M.machinesFor(pat, state.machines)
        pat.machineCount = #machines
        local keep = math.max(0, tonumber(pat.keep) or 0)
        if pat.off then
            pat.status = "OFF"
        elseif #machines == 0 then
            pat.status = "NO MACHINE"
        elseif pat.stock and pat.out and (snap.counts[pat.out] or 0) >= tonumber(pat.stock) then
            pat.status = "STOCKED"
        else
            -- What to feed: the inputs, or for a tag the tagged items in storage.
            local choices = {}
            if pat.tag then
                for _, name in ipairs(M.tagged(snap, pat.tag)) do
                    if (snap.counts[name] or 0) > keep then choices[#choices + 1] = { { name = name, count = 1 } } end
                end
            else
                local ins = M.inputs(pat)
                local ok = true
                for _, it in ipairs(ins) do
                    if (snap.counts[it.name] or 0) - keep < it.count then ok = false end
                end
                if ok then choices[1] = ins end
            end
            if #choices == 0 then
                pat.status = "NO INPUT"
            else
                -- Round robin over this pattern's machines.
                local start = state.turn[i] or 0
                for step = 1, #machines do
                    local m = machines[(start + step - 1) % #machines + 1]
                    local held = M.inputCount(state.P, m.name)
                    if held == nil or held < batch then
                        for c = 1, math.min(#choices, 3) do
                            local ins = choices[c]
                            local main = ins[1]
                            local sets = math.floor(((snap.counts[main.name] or 0) - keep) / main.count)
                            for k = 2, #ins do
                                sets = math.min(sets, math.floor(((snap.counts[ins[k].name] or 0) - keep) / ins[k].count))
                            end
                            -- Room left before the stock target.
                            if pat.stock and pat.out then
                                local per = tonumber(pat.makes) or 1
                                local short = tonumber(pat.stock) - (snap.counts[pat.out] or 0)
                                sets = math.min(sets, math.ceil(short / per))
                            end
                            sets = math.min(sets, math.max(1, math.floor(batch / main.count)))
                            if sets > 0 then
                                local moved = state.mover.send(main.name, sets * main.count, m.name)
                                if moved > 0 then
                                    snap.counts[main.name] = (snap.counts[main.name] or 0) - moved
                                    local done = math.floor(moved / main.count)
                                    for k = 2, #ins do
                                        local want = math.max(0, done * ins[k].count)
                                        local extra = state.mover.send(ins[k].name, want, m.name)
                                        snap.counts[ins[k].name] = (snap.counts[ins[k].name] or 0) - extra
                                        moved = moved + extra
                                    end
                                    if pat.out then
                                        snap.counts[pat.out] = (snap.counts[pat.out] or 0) + done * (tonumber(pat.makes) or 1)
                                    end
                                    pat.moved = pat.moved + moved
                                    total = total + moved
                                    break
                                end
                            end
                        end
                    end
                end
                state.turn[i] = (start + 1) % #machines
                pat.status = pat.moved > 0 and "WORKING" or "BUSY"
            end
        end
        pat.lastMoved = (pat.lastMoved or 0) + pat.moved
    end
    return total
end

return M
