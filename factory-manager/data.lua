-- Factory Manager: reads the peripherals on this computer (sides and wired
-- modems) and turns them into a plain summary: storage, power, machines, alerts.
--
-- Only documented methods are called, and each is checked with getMethods
-- first, so a missing mod or an older Advanced Peripherals version just means
-- that part of the dashboard says "not found":
--   * RS Bridge (Advanced Peripherals): getItems / listItems, isOnline,
--     getUsedItemStorage, getTotalItemStorage (getMaxItemStorage in AP 0.8, ATM10). Items carry `count` (1.21) or
--     `amount` (older versions).
--   * CC:Tweaked generic energy_storage: getEnergy, getEnergyCapacity (FE).
--   * Mekanism: getEnergy, getMaxEnergy, getEnergyFilledPercentage,
--     getEnergyUsage (energy used last tick, so above 0 means working).
--
-- collect(P, cfg) takes a peripheral-like table so tests can pass a fake one.
local M = {}

local BRIDGE_TYPES = { rs_bridge = true, rsBridge = true, me_bridge = true, meBridge = true }
local SKIP_TYPES = {
    monitor = true, modem = true, computer = true, turtle = true, drive = true,
    printer = true, speaker = true, command = true, pocket = true,
}
-- Peripheral types that store energy rather than use it.
local STORAGE_HINTS = { "induction", "energy_cube", "energycube", "battery", "energy_cell",
    "energycell", "capacitor", "accumulator", "flux_storage" }
local MACHINE_METHODS = { "getEnergyUsage", "getRecipeProgress", "getTicksRequired" }

local function methodSet(P, name)
    local set = {}
    local ok, list = pcall(P.getMethods, name)
    if ok and type(list) == "table" then
        for _, m in ipairs(list) do set[m] = true end
    end
    return set
end

local function types(P, name)
    local ok, a, b, c = pcall(P.getType, name)
    if not ok then return {} end
    return { a, b, c }
end

local function hasType(list, set)
    for _, t in ipairs(list) do if t and set[t] then return t end end
    return nil
end

-- RS Bridge type names vary between Advanced Peripherals versions (rs_bridge,
-- rsBridge); anything called "...bridge" that can list items counts too.
local function isBridge(list, ms)
    if hasType(list, BRIDGE_TYPES) then return true end
    if not (ms.getItems or ms.listItems) then return false end
    for _, t in ipairs(list) do
        if type(t) == "string" and t:lower():find("bridge", 1, true) then return true end
    end
    return false
end

local function call(P, name, method, ...)
    local ok, v = pcall(P.call, name, method, ...)
    if ok then return v end
    return nil
end

local function num(v)
    if type(v) == "number" and v == v then return v end
    return nil
end

-- "mekanism:enrichment_chamber_2" or "enrichmentChamber_2" -> "Enrichment Chamber 2"
function M.prettyName(name)
    local s = tostring(name):gsub("^[%w_]+:", "")
    s = s:gsub("(%l)(%u)", "%1 %2"):gsub("_", " ")
    s = s:gsub("(%a)([%w]*)", function(a, rest) return a:upper() .. rest end)
    return s
end

local function isStorageType(list)
    for _, t in ipairs(list) do
        if t then
            local lower = t:lower()
            for _, hint in ipairs(STORAGE_HINTS) do
                if lower:find(hint, 1, true) then return true end
            end
        end
    end
    return false
end

-- Returns fraction 0..1, stored, capacity, unit (unit is "FE" only when the
-- source documents FE; Mekanism's own methods are left unlabeled).
local function readEnergy(P, name, ms)
    if ms.getEnergyFilledPercentage then
        local pct = num(call(P, name, "getEnergyFilledPercentage"))
        if pct then
            local stored = ms.getEnergy and num(call(P, name, "getEnergy"))
            local cap = ms.getMaxEnergy and num(call(P, name, "getMaxEnergy"))
            return pct, stored, cap, nil
        end
    end
    if ms.getEnergy and ms.getEnergyCapacity then
        local e, c = num(call(P, name, "getEnergy")), num(call(P, name, "getEnergyCapacity"))
        if e and c and c > 0 then return e / c, e, c, "FE" end
    end
    if ms.getEnergy and ms.getMaxEnergy then
        local e, c = num(call(P, name, "getEnergy")), num(call(P, name, "getMaxEnergy"))
        if e and c and c > 0 then return e / c, e, c, nil end
    end
    return nil
end

local function readBridge(P, name, ms, out)
    local s = out.storage
    s.found, s.name = true, name
    local saysOffline = ms.isOnline and call(P, name, "isOnline") == false
    local items
    if ms.getItems then items = call(P, name, "getItems", {})
        if type(items) ~= "table" then items = call(P, name, "getItems") end
    elseif ms.listItems then items = call(P, name, "listItems") end
    if type(items) == "table" then
        for _, it in ipairs(items) do
            local count = num(it.count) or num(it.amount) or 0
            local id = it.name or "?"
            local prev = s.byName[id]
            if prev then
                prev.count = prev.count + count
            else
                local entry = { name = id, label = it.displayName or M.prettyName(id), count = count }
                s.byName[id] = entry
                s.items[#s.items + 1] = entry
            end
            s.total = s.total + count
        end
        table.sort(s.items, function(a, b)
            if a.count ~= b.count then return a.count > b.count end
            return a.label < b.label
        end)
    else
        s.readError = true
    end
    -- On Advanced Peripherals 0.8 (ATM10) isOnline only means "this bridge's
    -- network has stored energy". A bridge that lists items can see the
    -- storage, so trust that. Otherwise say why: no energy capacity at all
    -- means the bridge isn't touching the RS cables ("link"); capacity but no
    -- energy means the controller has no power ("power").
    if saysOffline and #s.items == 0 then
        s.online = false
        local cap = ms.getEnergyCapacity and num(call(P, name, "getEnergyCapacity"))
        if cap == 0 then s.why = "link" elseif cap and cap > 0 then s.why = "power" end
    end
    -- Advanced Peripherals 0.8 (ATM10) names the total getMaxItemStorage.
    local maxMethod = (ms.getTotalItemStorage and "getTotalItemStorage") or (ms.getMaxItemStorage and "getMaxItemStorage")
    if ms.getUsedItemStorage and maxMethod then
        local used, total = num(call(P, name, "getUsedItemStorage")), num(call(P, name, maxMethod))
        if used and total and total > 0 then s.used, s.capacity, s.fill = used, total, used / total end
    end
end

function M.collect(P, cfg)
    cfg = cfg or {}
    local ignore, labels = {}, cfg.labels or {}
    for _, n in ipairs(cfg.ignore or {}) do ignore[n] = true end

    local out = {
        storage = { found = false, online = true, items = {}, byName = {}, total = 0 },
        power = { sources = {} },
        machines = { list = {}, working = 0 },
        alerts = {},
    }

    local ok, names = pcall(P.getNames)
    if not ok or type(names) ~= "table" then names = {} end
    table.sort(names)

    for _, name in ipairs(names) do
        if not ignore[name] then
            local tl = types(P, name)
            local ms = methodSet(P, name)
            local label = labels[name]
            if isBridge(tl, ms) then
                -- Read every bridge; keep the one that sees the most, so an
                -- unconnected spare can't hide the working one.
                local trial = { storage = { found = false, online = true, items = {}, byName = {}, total = 0 } }
                readBridge(P, name, ms, trial)
                local function score(st) return (st.online and 1e15 or 0) + st.total end
                if not out.storage.found or score(trial.storage) > score(out.storage) then
                    out.storage = trial.storage
                end
            elseif not hasType(tl, SKIP_TYPES) then
                local isMachine = false
                for _, m in ipairs(MACHINE_METHODS) do if ms[m] then isMachine = true end end
                if isMachine and not isStorageType(tl) then
                    local usage = ms.getEnergyUsage and num(call(P, name, "getEnergyUsage"))
                    local state = "UNKNOWN"
                    if usage then state = usage > 0 and "WORKING" or "IDLE" end
                    if state == "WORKING" then out.machines.working = out.machines.working + 1 end
                    out.machines.list[#out.machines.list + 1] = {
                        name = name, label = label or M.prettyName(name), state = state,
                    }
                else
                    local frac, stored, cap, unit = readEnergy(P, name, ms)
                    if frac then
                        out.power.sources[#out.power.sources + 1] = {
                            name = name, label = label or M.prettyName(name),
                            fill = math.max(0, math.min(1, frac)), stored = stored, capacity = cap, unit = unit,
                        }
                    end
                end
            end
        end
    end

    -- Power total: average of the fill fractions (units differ between mods,
    -- so adding raw numbers together would mislead).
    local sources = out.power.sources
    if #sources > 0 then
        local sum = 0
        for _, s in ipairs(sources) do sum = sum + s.fill end
        out.power.fill = sum / #sources
    end

    local A = out.alerts
    local lowPower = cfg.lowPower or 0.2
    if out.power.fill and out.power.fill < lowPower then
        A[#A + 1] = { level = "WARN", text = ("Power low: %d%%"):format(math.floor(out.power.fill * 100)) }
    end
    local st = out.storage
    if st.found and st.online == false then
        local text = "Storage network offline"
        if st.why == "link" then text = "RS Bridge not touching RS cable"
        elseif st.why == "power" then text = "RS controller has no power" end
        A[#A + 1] = { level = "WARN", text = text }
    end
    if st.fill and st.fill >= (cfg.fullStorage or 0.9) then
        A[#A + 1] = { level = "WARN", text = ("Storage almost full: %d%%"):format(math.floor(st.fill * 100)) }
    end
    out.watch = {}
    for _, w in ipairs(cfg.watch or {}) do
        local have = st.byName[w.name] and st.byName[w.name].count or 0
        local low = have < (w.min or 0)
        out.watch[#out.watch + 1] = {
            name = w.name, label = (st.byName[w.name] and st.byName[w.name].label) or M.prettyName(w.name),
            count = have, min = w.min or 0, low = low,
        }
        if low and st.found then
            A[#A + 1] = { level = "WARN", text = ("Low: %s %s of %s"):format(
                out.watch[#out.watch].label, M.short(have), M.short(w.min or 0)) }
        end
    end
    return out
end

-- 1234 -> "1.2K", 5600000 -> "5.6M"
function M.short(n)
    n = tonumber(n) or 0
    local units = { { 1e12, "T" }, { 1e9, "G" }, { 1e6, "M" }, { 1e3, "K" } }
    for _, u in ipairs(units) do
        if math.abs(n) >= u[1] then
            local v = n / u[1]
            if v >= 100 then return ("%d%s"):format(math.floor(v), u[2]) end
            return (("%.1f"):format(math.floor(v * 10) / 10):gsub("%.0$", "")) .. u[2]
        end
    end
    return tostring(math.floor(n))
end

return M
