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
--
-- Two-input machines get each input from its own pattern: iron ingots AND
-- redstone into infusing makes infused alloy; the factory takes what it needs.
--
-- The factories send their results back into storage themselves (auto-eject into
-- pipes or an RS Importer). This program only feeds them, from the RS Bridge,
-- straight into each factory by its wired-modem name. A factory that is full, busy
-- with something else, or has no recipe for the item takes nothing, and the bridge
-- reports 0 moved, so feeding is safe to repeat.
local M = {}

-- The nine factories, in the order the menu shows them. Each also matches the
-- single machine that does the same job, so a lone Crusher works too.
M.PROCESSES = {
    { key = "smelting", label = "SMELT", machine = "Smelting Factory", match = { "smeltingfactory", "energizedsmelter" } },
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
M.BY_KEY = BY_KEY
-- Words from the first version (PR #111), so saved patterns keep working.
local OLD = { enrichment = "enriching", crusher = "crushing", smelter = "smelting", compressor = "compressing",
    combiner = "combining", infuser = "infusing", purifier = "purifying", injector = "injecting", sawmill = "sawing" }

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

-- Looks at every peripheral (sides and wired modems). P is the peripheral API (or a
-- fake one). Returns { bridge = name or nil, factories = { process = {names} }, count }.
function M.discover(P)
    local found = { factories = {}, count = 0 }
    local names = P.getNames()
    table.sort(names)
    for _, name in ipairs(names) do
        local types = { P.getType(name) }
        if types[1] ~= "monitor" and types[1] ~= "modem" then
            if M.isBridge(types, P.wrap(name)) then
                found.bridge = found.bridge or name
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

---------------------------------------------------------------- patterns

-- Checks a pattern; returns it tidied, or nil and why. Also reads the first
-- version's { machine, in = {...} } patterns.
function M.check(pat)
    if type(pat) ~= "table" then return nil, "A pattern is { ... }" end
    local proc = pat.process or pat.machine
    proc = type(proc) == "string" and proc:lower() or nil
    proc = proc and (OLD[proc] or proc)
    if not BY_KEY[proc] then
        return nil, "\"process\" is one of: smelting, enriching, crushing, compressing, combining, purifying, injecting, infusing, sawing"
    end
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

---------------------------------------------------------------- one round

-- One round of feeding. state = { patterns, factories, mover, snap, batch }.
-- Sets pat.status (WORKING, NOTHING, FULL, NO FACTORY, OFF) and pat.moved, and
-- returns the total sent.
function M.round(state)
    local snap, total = state.snap, 0
    local batch = math.max(1, tonumber(state.batch) or 16)
    state.turn = state.turn or {}
    for i, pat in ipairs(state.patterns) do
        pat.moved = 0
        local names = state.factories[pat.process] or {}
        local keep = pat.keep or 0
        if pat.off then
            pat.status = "OFF"
        elseif #names == 0 then
            pat.status = "NO FACTORY"
        else
            local items = pat.item and { pat.item } or M.tagged(snap, pat.tag)
            local ready = {}
            for _, name in ipairs(items) do
                if (snap.counts[name] or 0) > keep then ready[#ready + 1] = name end
            end
            if #ready == 0 then
                pat.status = "NOTHING"
            else
                local start = state.turn[i] or 0
                for step = 1, #names do
                    local target = names[(start + step - 1) % #names + 1]
                    -- For a tag, try the three biggest piles: a factory refuses
                    -- items it has no recipe for.
                    for c = 1, math.min(#ready, 3) do
                        local name = ready[c]
                        local spare = (snap.counts[name] or 0) - keep
                        if spare > 0 then
                            local moved = state.mover.send(name, math.min(batch, spare), target)
                            if moved > 0 then
                                snap.counts[name] = snap.counts[name] - moved
                                pat.moved = pat.moved + moved
                                total = total + moved
                                break
                            end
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

return M
