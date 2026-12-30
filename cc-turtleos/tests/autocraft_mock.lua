-- Autocrafter check with mock chests, a mock crafting turtle and a mock
-- file system. turtlesim has no turtle.craft, so this runs in plain Lua
-- (5.2 or newer) from cc-turtleos/:
--   lua tests/autocraft_mock.lua
local JOB = "turtleos/strategies/crafter/autocraft.lua"
local MAX = 64
local MA = "mysticalagriculture:"
local CRYSTAL = MA .. "infusion_crystal"
local ATC = "allthecompressed:"

---------------------------------------------------------------- tiny JSON
local function encode(v)
    local t = type(v)
    if t == "string" then return '"' .. v:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"' end
    if t == "number" or t == "boolean" then return tostring(v) end
    if t == "table" then
        if v[1] ~= nil then
            local out = {}
            for _, x in ipairs(v) do out[#out + 1] = encode(x) end
            return "[" .. table.concat(out, ",") .. "]"
        end
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys)
        local out = {}
        for _, k in ipairs(keys) do out[#out + 1] = encode(tostring(k)) .. ":" .. encode(v[k]) end
        return "{" .. table.concat(out, ",") .. "}"
    end
    error("can't encode " .. t)
end
local function decode(s)
    local i = 1
    local function ws() i = s:find("[^%s]", i) or #s + 1 end
    local value
    local function str()
        local out = {}
        i = i + 1
        while true do
            local c = s:sub(i, i)
            if c == "" then error("unterminated string") end
            if c == '"' then i = i + 1 break end
            if c == "\\" then
                local n = s:sub(i + 1, i + 1)
                if n == "u" then out[#out + 1] = string.char(tonumber(s:sub(i + 2, i + 5), 16)) i = i + 6
                else out[#out + 1] = ({ n = "\n", t = "\t" })[n] or n i = i + 2 end
            else out[#out + 1] = c i = i + 1 end
        end
        return table.concat(out)
    end
    function value()
        ws()
        local c = s:sub(i, i)
        if c == "{" then
            local o = {}
            i = i + 1 ws()
            if s:sub(i, i) == "}" then i = i + 1 return o end
            while true do
                ws() local k = str() ws()
                assert(s:sub(i, i) == ":", "expected :") i = i + 1
                o[k] = value() ws()
                local d = s:sub(i, i) i = i + 1
                if d == "}" then return o end
                assert(d == ",", "expected , in object")
            end
        elseif c == "[" then
            local a = {}
            i = i + 1 ws()
            -- Like CC: an empty list is textutils.empty_json_array, read-only.
            if s:sub(i, i) == "]" then i = i + 1 return setmetatable({}, { __newindex = function() error("attempt to mutate textutils.empty_json_array", 2) end }) end
            while true do
                a[#a + 1] = value() ws()
                local d = s:sub(i, i) i = i + 1
                if d == "]" then return a end
                assert(d == ",", "expected , in list")
            end
        elseif c == '"' then return str()
        elseif s:sub(i, i + 3) == "true" then i = i + 4 return true
        elseif s:sub(i, i + 4) == "false" then i = i + 5 return false
        else
            local n = s:match("^-?[%d%.eE+-]+", i)
            assert(n, "bad JSON at " .. i)
            i = i + #n
            return tonumber(n)
        end
    end
    local v = value()
    ws()
    assert(i > #s, "trailing text")
    return v
end
textutils = {
    serializeJSON = encode,
    unserializeJSON = function(s) local ok, v = pcall(decode, s) if ok then return v end return nil end,
    pagedPrint = function() end,
}

---------------------------------------------------------------- files
local files = {}
local function realFile(path)
    local h = io.open(path:sub(2), "r") -- /turtleos/... -> turtleos/...
    if not h then return nil end
    local t = h:read("*a")
    h:close()
    return t
end
fs = {
    exists = function(p) return files[p] ~= nil or (p:sub(1, 9) == "/turtleos" and realFile(p) ~= nil) end,
    open = function(p, mode)
        if mode == "r" then
            local t = files[p] or realFile(p)
            if not t then return nil end
            return { readAll = function() return t end, close = function() end }
        end
        local buf = {}
        return { write = function(s) buf[#buf + 1] = s end, close = function() files[p] = table.concat(buf) end }
    end,
}

---------------------------------------------------------------- chests
local function newChest(size) return { size = size or 27, items = {} } end
local chests
local function reset()
    chests = { front = newChest(), top = newChest(5), bottom = newChest(), left = newChest() }
end
reset()
local tslots, sel = {}, 1
local function addTo(list, size, name, n, first)
    local order = {}
    if first then order[#order + 1] = first end
    for i = 1, size do if i ~= first then order[#order + 1] = i end end
    for _, i in ipairs(order) do
        if n == 0 then break end
        local s = list[i]
        if not s then local k = math.min(n, MAX) list[i] = { name = name, count = k } n = n - k
        elseif s.name == name and s.count < MAX then local k = math.min(n, MAX - s.count) s.count = s.count + k n = n - k end
    end
    return n
end
local function tagsOf(name)
    return { ["mysticalagriculture:infusion_crystals"] = name == CRYSTAL or nil }
end
local function wrapChest(side)
    local c = chests[side]
    local p = {}
    function p.list() local o = {} for k, v in pairs(c.items) do o[k] = { name = v.name, count = v.count } end return o end
    function p.getItemDetail(slot) local s = c.items[slot] return s and { name = s.name, count = s.count, tags = tagsOf(s.name) } end
    function p.size() return c.size end
    function p.pushItems(to, slot, limit, toSlot)
        local dst = chests[to] assert(dst, "bad target " .. tostring(to))
        local s = c.items[slot] if not s then return 0 end
        local n = math.min(limit or s.count, s.count, MAX)
        local left
        if toSlot then
            local d = dst.items[toSlot]
            if d and d.name ~= s.name then return 0 end
            if dst == c and toSlot == slot then return 0 end
            local k = math.min(n, MAX - (d and d.count or 0))
            dst.items[toSlot] = { name = s.name, count = (d and d.count or 0) + k }
            left = n - k
        else
            left = addTo(dst.items, dst.size, s.name, n)
        end
        local moved = n - left s.count = s.count - moved if s.count == 0 then c.items[slot] = nil end
        return moved
    end
    return p
end
-- A mock RS Bridge (Advanced Peripherals 0.8, as in ATM10): network = { name = count }.
local network, bridgeSide = nil, nil
-- The way from the bridge to the turtle, and what sits on the bridge's
-- other sides ({ ["@north"] = { name = count } }); anything else is air.
local bridgeWay, bridgeNext = "@up", {}
local workbenchSide = nil
local bridgeNoTags = false
local function wrapBridge()
    local b = {}
    function b.getItems()
        local out = {}
        for name, n in pairs(network) do
            if n > 0 then
                out[#out + 1] = { name = name, count = n,
                    tags = not bridgeNoTags and ((name == CRYSTAL) and { "#mysticalagriculture:infusion_crystals" } or {}) or nil }
            end
        end
        return out
    end
    local function check(target, f)
        if type(target) ~= "string" or type(f) ~= "table" then error("bad argument #1 (string expected, got table)", 0) end
    end
    function b.exportItem(target, f)
        check(target, f)
        if target ~= bridgeWay then
            local inv = bridgeNext[target]
            if not inv then error("no inventory at " .. target, 0) end
            local n = math.min(f.count or 64, network[f.name] or 0)
            network[f.name] = (network[f.name] or 0) - n
            inv[f.name] = (inv[f.name] or 0) + n
            return n
        end
        local have = network[f.name] or 0
        local n = math.min(f.count or 64, have, 64)
        assert(f.toSlot and f.toSlot >= 1 and f.toSlot <= 16, "toSlot from 1")
        local left = addTo(tslots, 16, f.name, n, f.toSlot)
        local moved = n - left
        network[f.name] = have - moved
        return moved
    end
    function b.importItem(target, f)
        check(target, f)
        if target ~= bridgeWay then
            local inv = bridgeNext[target]
            if not inv then error("no inventory at " .. target, 0) end
            local n = math.min(f.count or 64, inv[f.name] or 0)
            inv[f.name] = (inv[f.name] or 0) - n
            network[f.name] = (network[f.name] or 0) + n
            return n
        end
        local s = tslots[f.fromSlot]
        if not s or s.name ~= f.name then return 0 end
        local n = math.min(f.count or s.count, s.count)
        s.count = s.count - n if s.count == 0 then tslots[f.fromSlot] = nil end
        network[f.name] = (network[f.name] or 0) + n
        return n
    end
    return b
end
peripheral = {
    wrap = function(side)
        if side == bridgeSide then return wrapBridge() end
        if side == workbenchSide then return { craft = function() end } end
        if chests[side] then return wrapChest(side) end
    end,
    getType = function(side)
        if side == bridgeSide then return "rs_bridge", "storage_bridge" end
        if side == workbenchSide then return "workbench" end
        if chests[side] then return "minecraft:chest", "inventory" end
    end,
}
local function firstItem(c) for i = 1, c.size do if c.items[i] then return i end end end
local function suck(side, n)
    local c = chests[side] local i = firstItem(c) if not i then return false end
    local s = c.items[i] local k = math.min(n or MAX, s.count)
    local left = addTo(tslots, 16, s.name, k, sel)
    s.count = s.count - (k - left) if s.count == 0 then c.items[i] = nil end
    return k - left > 0
end
local function drop(side, n)
    local s = tslots[sel] if not s then return false end
    local c = chests[side] local k = math.min(n or s.count, s.count)
    local left = addTo(c.items, c.size, s.name, k)
    s.count = s.count - (k - left) if s.count == 0 then tslots[sel] = nil end
    return k - left > 0
end

---------------------------------------------------------------- the "game"
-- Recipes the mock game knows: cells = { slot = item }, out, count, tool.
local GAME = {}
local function ring(item, out, count)
    local g = { cells = {}, out = out, count = count }
    for _, s in ipairs({ 1, 2, 3, 5, 7, 9, 10, 11 }) do g.cells[s] = item end
    GAME[#GAME + 1] = g
end
local function nine(item, out)
    local g = { cells = {}, out = out, count = 1 }
    for _, s in ipairs({ 1, 2, 3, 5, 6, 7, 9, 10, 11 }) do g.cells[s] = item end
    GAME[#GAME + 1] = g
end
ring(MA .. "obsidian_essence", "minecraft:obsidian", 8)
ring(MA .. "coal_essence", "minecraft:coal", 12)
local TIERS = { "inferium", "prudentium", "tertium", "imperium", "supremium" }
for i = 1, 4 do
    local e = MA .. TIERS[i] .. "_essence"
    GAME[#GAME + 1] = { cells = { [2] = e, [5] = e, [7] = e, [10] = e, [6] = CRYSTAL },
        out = MA .. TIERS[i + 1] .. "_essence", count = 1, tool = 6 }
end
nine("minecraft:cobblestone", ATC .. "cobblestone_1x")
nine(ATC .. "cobblestone_1x", ATC .. "cobblestone_2x")
GAME[#GAME + 1] = { cells = { [1] = "minecraft:stick", [5] = "minecraft:coal" }, out = "minecraft:torch", count = 4 }
GAME[#GAME + 1] = { cells = { [1] = MA .. "water_essence", [2] = MA .. "dirt_essence", [5] = MA .. "dirt_essence",
    [6] = MA .. "water_essence" }, out = "minecraft:clay_ball", count = 24 }
GAME[#GAME + 1] = { cells = { [1] = MA .. "fire_essence", [2] = MA .. "dirt_essence", [5] = MA .. "dirt_essence",
    [6] = MA .. "fire_essence" }, out = "minecraft:sand", count = 16 }
do -- Refined Storage 64k storage part: PEP / SRS / PSP
    local RS = "refinedstorage:"
    local P, E, S = RS .. "advanced_processor", RS .. "quartz_enriched_iron", RS .. "16k_storage_part"
    GAME[#GAME + 1] = { cells = { [1] = P, [2] = E, [3] = P, [5] = S, [6] = "minecraft:redstone", [7] = S,
        [9] = P, [10] = S, [11] = P }, out = RS .. "64k_storage_part", count = 1 }
end

local crafts = 0
local function craft(limit)
    for _, g in ipairs(GAME) do
        local ok = true
        for i = 1, 16 do
            local s = tslots[i]
            if g.cells[i] then if not s or s.name ~= g.cells[i] then ok = false end
            elseif s then ok = false end
        end
        if ok then
            local n = limit or 64
            for i in pairs(g.cells) do if i ~= g.tool then n = math.min(n, tslots[i].count) end end
            for i in pairs(g.cells) do
                if i ~= g.tool then tslots[i].count = tslots[i].count - n if tslots[i].count == 0 then tslots[i] = nil end end
            end
            addTo(tslots, 16, g.out, n * g.count, sel)
            crafts = crafts + 1
            return true
        end
    end
    return false
end
turtle = {
    select = function(i) sel = i return true end,
    getItemCount = function(i) return tslots[i or sel] and tslots[i or sel].count or 0 end,
    getItemDetail = function(i)
        local s = tslots[i or sel]
        return s and { name = s.name, count = s.count, displayName = s.name, tags = tagsOf(s.name) }
    end,
    suckUp = function(n) return suck("top", n) end, suck = function(n) return suck("front", n) end,
    suckDown = function(n) return suck("bottom", n) end,
    dropUp = function(n) return drop("top", n) end, drop = function(n) return drop("front", n) end,
    dropDown = function(n) return drop("bottom", n) end,
    craft = craft,
    -- Turning moves the world around the turtle.
    turnLeft = function()
        chests.front, chests.right, chests.back, chests.left = chests.left, chests.front, chests.right, chests.back
        return true
    end,
    turnRight = function()
        chests.front, chests.right, chests.back, chests.left = chests.right, chests.back, chests.left, chests.front
        return true
    end,
}

---------------------------------------------------------------- helpers
local function total(side, name)
    local n = 0
    for _, s in pairs(chests[side].items) do if s.name == name then n = n + s.count end end
    return n
end
local function put(side, name, n) addTo(chests[side].items, chests[side].size, name, n) end
local function turtleEmpty() return next(tslots) == nil end
local fails = 0
local function check(ok, what)
    print((ok and "ok   " or "FAIL ") .. what)
    if not ok then fails = fails + 1 end
end
local function job()
    local fn = assert(loadfile(JOB))
    return fn("turtleos.strategies.crafter.autocraft")
end
-- Run the job for `rounds` waits, then stop.
local function runJob(rounds)
    local waits, logs = 0, {}
    local ctx = {
        status = function() end,
        log = function(t) logs[#logs + 1] = t end,
        count = function() end,
        stopping = function() return waits >= rounds end,
        wait = function() waits = waits + 1 end,
    }
    local ok, err = pcall(job().run, {}, ctx)
    return ok, err, logs
end
-- Run the program with a command line; `answers` feeds read().
os = os or {}
local function command(answers, ...)
    local q = answers or {}
    read = function() return table.remove(q, 1) or "" end
    term = setmetatable({ getSize = function() return 39, 13 end }, { __index = function() return function() end end })
    colors = setmetatable({}, { __index = function() return 1 end })
    local out = {}
    print, _print = function(...) out[#out + 1] = table.concat({ ... }, " ") end, print
    local fn = assert(loadfile(JOB))
    local ok, err = pcall(fn, ...)
    print = _print
    if not ok then error(err, 0) end
    return table.concat(out, "\n")
end
local function config() return decode(files["/autocraft.json"] or "{}") end

---------------------------------------------------------------- tests
-- 1. No /autocraft.json: starter patterns (tier-ups and obsidian).
put("front", MA .. "obsidian_essence", 16)
local ok, err = runJob(1)
check(ok, "runs with the starter patterns " .. tostring(err))
check(total("bottom", "minecraft:obsidian") == 16, "16 obsidian essence -> 16 obsidian in the output")
check(next(chests.top.items) == nil and turtleEmpty(), "buffer and turtle are empty after")

-- 2. Combining essence leaves a full stack behind (Austen's rule): 64
-- of every essence stays, only what's above it is used. A chain:
-- 64 + 256 inferium -> 64 + 0 prudentium... -> results back in the input.
reset() tslots = {}
put("front", MA .. "inferium_essence", 64 + 256)
put("front", CRYSTAL, 1)
ok, err = runJob(3)
check(ok, "tier-ups run " .. tostring(err))
check(total("front", MA .. "inferium_essence") == 64, "a full stack of inferium left behind: " .. total("front", MA .. "inferium_essence"))
check(total("front", MA .. "prudentium_essence") == 64, "64 prudentium made, all kept as its own full stack: " .. total("front", MA .. "prudentium_essence"))
check(total("bottom", MA .. "tertium_essence") == 0 and total("front", MA .. "tertium_essence") == 0,
    "no tertium: prudentium never went over a stack")
check(total("front", CRYSTAL) == 1 and total("bottom", CRYSTAL) == 0, "the Infusion Crystal is back in the input")
-- Under a stack: nothing is combined at all.
reset() tslots = {}
put("front", MA .. "inferium_essence", 60)
put("front", CRYSTAL, 1)
ok, err = runJob(1)
check(total("front", MA .. "inferium_essence") == 60 and total("bottom", MA .. "prudentium_essence") == 0,
    "60 inferium: none combined")

-- 3. load compress cobblestone 2x: a compressing chain.
reset() tslots = {} files = {}
local said = command(nil, "load", "compress", "cobblestone", "2x")
check(said:find("Added 1 patterns"), "load compress cobblestone 2x adds one line: " .. said)
local cfg = config()
check(#cfg.patterns == 6 and cfg.patterns[6].tiers == 2, "saved after the 5 starter patterns: " .. #cfg.patterns)
put("front", "minecraft:cobblestone", 81 + 5)
ok, err = runJob(3)
check(ok, "compress runs " .. tostring(err))
check(total("bottom", ATC .. "cobblestone_2x") == 1, "81 cobblestone -> 1 cobblestone 2x")
check(total("front", "minecraft:cobblestone") == 5, "5 spare cobblestone stay in the input")
check(total("bottom", ATC .. "cobblestone_1x") == 0, "1x went back in to be pressed again")

-- 4. add: paste a pattern with a tag-free key and two items.
local paste = '{"name":"Torch","pattern":"S  |C  ","key":{"S":"minecraft:stick","C":"minecraft:coal"}}'
said = command({ paste }, "add")
check(said:find("Added 1"), "add takes a pasted pattern")
check(config().patterns[#config().patterns].name == "Torch", "Torch saved last")
reset() tslots = {}
put("front", "minecraft:stick", 3) put("front", "minecraft:coal", 5)
ok, err = runJob(1)
check(ok and total("bottom", "minecraft:torch") == 12, "3 sticks + coal -> 12 torches " .. tostring(err))
check(total("front", "minecraft:coal") == 2, "spare coal stays")

-- 5. add a whole config: replaces patterns and sides.
paste = '{"fixed":true,"input":"left","output":"bottom","buffer":"top","patterns":[{"name":"Coal","pattern":"EEE|E E|EEE","key":{"E":"mysticalagriculture:coal_essence"}}]}'
said = command({ paste, "y" }, "add")
cfg = config()
check(#cfg.patterns == 1 and cfg.input == "left", "a pasted config replaces the turtle's")
reset() tslots = {}
put("left", MA .. "coal_essence", 8)
put("front", MA .. "obsidian_essence", 8)
ok, err = runJob(1)
check(ok and total("bottom", "minecraft:coal") == 12, "crafts from the left chest " .. tostring(err))
check(total("front", MA .. "obsidian_essence") == 8, "ignores patterns and chests it wasn't given")

-- 6. A bad pattern is reported, the good ones still work.
files["/autocraft.json"] = '{"patterns":[{"name":"Oops","pattern":"AB","key":{"A":"x"}},' ..
    '{"name":"Obsidian","pattern":"EEE|E E|EEE","key":{"E":"mysticalagriculture:obsidian_essence"}}]}'
reset() tslots = {}
put("front", MA .. "obsidian_essence", 8)
local logs
ok, err, logs = runJob(1)
check(ok and total("bottom", "minecraft:obsidian") == 8, "good pattern still crafts " .. tostring(err))
check(logs[2] and logs[2]:find("no key for 'B'"), "bad pattern logged: " .. tostring(logs[2]))

-- 7. Broken JSON stops with a clear message.
files["/autocraft.json"] = "{ nope"
ok, err = runJob(1)
check(not ok and tostring(err):find("edit /autocraft.json"), "broken JSON: " .. tostring(err))

-- 8. learn: a recipe laid out in the grid.
files = {} reset()
tslots = { [1] = { name = "minecraft:stick", count = 1 }, [5] = { name = "minecraft:coal", count = 1 } }
said = command({ "" }, "learn")
cfg = config()
local p = cfg.patterns[#cfg.patterns]
check(p.name == "minecraft:torch" and p.pattern == "A  |B  |   ", "learn saved the torch: " .. encode(p))
check(p.key.A == "minecraft:stick" and p.key.B == "minecraft:coal", "learn keyed stick and coal")

-- 9. remove.
local before = #config().patterns
command({}, "remove", "1")
check(#config().patterns == before - 1, "remove 1 deletes one")

-- 10. load essence picks the default output for essences with several.
files = {}
command(nil, "load", "essence", "chicken")
cfg = config()
check(cfg.patterns[#cfg.patterns].name == "Feather", "chicken loads the default (Feather)")
command(nil, "load", "essence", "egg")
check(config().patterns[#config().patterns].name == "Egg", "a result word picks that one")

-- 10b. MY OWN saves an empty list; adding to it afterwards still works.
files = {}
os.pullEvent = function() return "char", "5" end
command({}, "setup")
said = command(nil, "load", "compress", "cobblestone", "2x")
check(said:find("Added 1 patterns") and #config().patterns == 1, "MY OWN, then load: " .. said)

-- 11. Ready-made configurations: the job's "Makes" option and autocraft setup.
files = {} reset() tslots = {}
local function runWith(opts)
    local waits = 0
    local ctx = { status = function() end, log = function() end, count = function() end,
        stopping = function() return waits >= 1 end, wait = function() waits = waits + 1 end }
    return pcall(job().run, opts, ctx)
end
put("front", MA .. "coal_essence", 8)
ok, err = runWith({ config = "ESSENCE" })
cfg = config()
check(ok and cfg.config == "essence" and #cfg.patterns == 127, "Makes ESSENCE sets up 123 essence + 4 tier-ups: " .. #cfg.patterns .. " " .. tostring(err))
check(total("bottom", "minecraft:coal") == 12, "and crafts coal essence into coal")
command({ paste and '{"name":"Torch","pattern":"S|C","key":{"S":"minecraft:stick","C":"minecraft:coal"}}' }, "add")
ok = runWith({ config = "ESSENCE" })
check(#config().patterns == 128, "the same choice again keeps patterns added since")
ok = runWith({ config = "Saved patterns" })
check(#config().patterns == 128, "Saved patterns changes nothing")
os.pullEvent = function() return "char", "1" end
command({}, "setup")
cfg = config()
check(cfg.config == "compressor" and #cfg.patterns == 200 and cfg.patterns[1].compress, "autocraft setup, 1 = COMPRESSOR")
reset() tslots = {}
put("front", "minecraft:cobblestone", 81)
ok, err = runWith({})
check(ok and total("bottom", ATC .. "cobblestone_2x") == 0 and total("front", ATC .. "cobblestone_2x") == 1,
    "COMPRESSOR presses 81 cobblestone to 2x (kept in the input for 3x) " .. tostring(err))

-- 12. Austen's turtle: ONE chest beside it, nothing else. It turns to
-- face the chest, picks items to the chest's first slot and sucks them,
-- and puts results back in the same chest.
files = {} tslots = {}
chests = { left = newChest() }
put("left", "minecraft:cobblestone", 5)          -- slot 1: something else
put("left", MA .. "obsidian_essence", 16)        -- slot 2
files["/autocraft.json"] = '{"input":"front","output":"bottom","buffer":"top","patterns":[' ..
    '{"name":"Obsidian","pattern":"EEE|E E|EEE","key":{"E":"mysticalagriculture:obsidian_essence"}}]}'
local logs
ok, err, logs = runJob(1)
check(ok, "one chest beside: runs " .. tostring(err))
check(chests.front and not chests.left, "turned to face the chest")
check(total("front", "minecraft:obsidian") == 16 and total("front", MA .. "obsidian_essence") == 0,
    "16 obsidian essence -> 16 obsidian, back in the same chest")
check(total("front", "minecraft:cobblestone") == 5, "the cobblestone it moved aside is still there")
check(turtleEmpty(), "turtle empty after")
check(logs[1] == "In front, out same chest", "says where: " .. tostring(logs[1]))

-- 13. Chest in front, output below, no buffer: results drop straight down.
files["/autocraft.json"] = '{"patterns":[{"name":"Obsidian","pattern":"EEE|E E|EEE","key":{"E":"mysticalagriculture:obsidian_essence"}}]}'
chests = { front = newChest(), bottom = newChest() } tslots = {}
put("front", MA .. "obsidian_essence", 8)
ok, err = runJob(1)
check(ok and total("bottom", "minecraft:obsidian") == 8, "front in, bottom out, no buffer " .. tostring(err))

-- 15. Clay ball from water and dirt essence (ESSENCE, or load essence clay).
files = {} tslots = {}
command(nil, "load", "essence", "clay")
check(#config().patterns == 6 and config().patterns[6].name == "Clay ball", "load essence clay adds Clay ball")
chests = { front = newChest(), bottom = newChest() }
put("front", MA .. "water_essence", 4) put("front", MA .. "dirt_essence", 4)
ok, err = runJob(1)
check(ok and total("bottom", "minecraft:clay_ball") == 48, "2 water + 2 dirt essence each -> 48 clay balls " .. tostring(err))

-- 16. Austen's turtle: an RS Bridge right below it (and a chest beside,
-- which it leaves alone). Ingredients come out of the network, results
-- go back in. Compress chains keep 64 of the plain item in the network.
files = {} tslots = {}
chests = { left = newChest() }
put("left", MA .. "obsidian_essence", 8)
bridgeSide = "bottom"
network = { [MA .. "obsidian_essence"] = 16, [MA .. "inferium_essence"] = 64 + 4, [CRYSTAL] = 1,
    ["minecraft:cobblestone"] = 64 + 81 + 5 }
files["/autocraft.json"] = '{"patterns":[' ..
    '{"name":"Obsidian","pattern":"EEE|E E|EEE","key":{"E":"mysticalagriculture:obsidian_essence"}},' ..
    '{"name":"Prudentium","pattern":" E |EXE| E ","key":{"E":"mysticalagriculture:inferium_essence","X":"#mysticalagriculture:infusion_crystals"},"keep":"X"},' ..
    '{"name":"Cobble","compress":"minecraft:cobblestone","into":"allthecompressed:cobblestone","tiers":2}]}'
ok, err, logs = runJob(3)
check(ok, "bridge below: runs " .. tostring(err))
check(logs[1] == "RS Bridge below: in and out", "says it uses the bridge: " .. tostring(logs[1]))
check(not chests.front and chests.left, "didn't turn to the chest")
check(network["minecraft:obsidian"] == 16 and network[MA .. "obsidian_essence"] == 0, "obsidian made from the network, back in it")
check(network[MA .. "prudentium_essence"] == 1 and network[CRYSTAL] == 1, "tier-up via the crystal tag; crystal back in the network")
check(network[ATC .. "cobblestone_2x"] == 1 and network["minecraft:cobblestone"] == 64 + 5,
    "compressed 81 cobblestone to 2x, kept 64 singles: " .. tostring(network["minecraft:cobblestone"]))
check(turtleEmpty(), "turtle empty after")
check(total("left", MA .. "obsidian_essence") == 8, "the chest beside wasn't touched")
bridgeSide, network = nil, nil

-- 17. 64k storage parts until there are 7 in the network (load storage).
files = {} tslots = {}
command(nil, "load", "storage")
check(config().patterns[#config().patterns].stock == 7, "load storage adds the 64k part, stock 7")
local RS = "refinedstorage:"
files["/autocraft.json"] = '{"patterns":[' ..
    textutils.serializeJSON(config().patterns[#config().patterns]) .. ']}'
chests = { left = newChest() }
bridgeSide = "bottom"
network = { [RS .. "advanced_processor"] = 100, [RS .. "quartz_enriched_iron"] = 100,
    [RS .. "16k_storage_part"] = 100, ["minecraft:redstone"] = 100, [RS .. "64k_storage_part"] = 4 }
ok, err = runJob(3)
check(ok, "storage parts: runs " .. tostring(err))
check(network[RS .. "64k_storage_part"] == 7, "made 64k parts up to 7: " .. tostring(network[RS .. "64k_storage_part"]))
check(network[RS .. "16k_storage_part"] == 100 - 3 * 3, "used 3 crafts' worth of 16k parts")
network[RS .. "64k_storage_part"] = 7
ok, err = runJob(2)
check(ok and network[RS .. "64k_storage_part"] == 7 and network[RS .. "16k_storage_part"] == 91, "7 already: makes none")
check(turtleEmpty(), "turtle empty after")
bridgeSide, network = nil, nil

-- 18. Sand from fire and dirt essence; dirt essence never becomes dirt.
files = {} tslots = {}
files["/autocraft.json"] = '{"patterns":[{"name":"Dirt","pattern":"EEE|E E|EEE","key":{"E":"mysticalagriculture:dirt_essence"}}]}'
command(nil, "load", "essence", "sand")
check(#config().patterns == 1 and config().patterns[1].name == "Sand", "load essence sand adds Sand; the old Dirt pattern is gone")
command(nil, "load", "essence", "dirt")
check(#config().patterns == 1, "there's no dirt-essence-to-dirt pattern to load")
chests = { front = newChest(), bottom = newChest() }
put("front", MA .. "fire_essence", 4) put("front", MA .. "dirt_essence", 12)
ok, err = runJob(1)
check(ok and total("bottom", "minecraft:sand") == 32, "2 fire + 2 dirt essence each -> 32 sand " .. tostring(err))
check(total("bottom", "minecraft:dirt") == 0 and total("front", MA .. "dirt_essence") == 8, "leftover dirt essence stays essence")

-- 19. Turning recipes off: an OFF recipe is kept but not crafted.
files = {} tslots = {}
files["/autocraft.json"] = '{"patterns":[{"name":"Obsidian","pattern":"EEE|E E|EEE","key":{"E":"mysticalagriculture:obsidian_essence"}}]}'
command(nil, "off", "1")
check(config().patterns[1].off == true, "autocraft off 1 turns it off")
chests = { front = newChest(), bottom = newChest() }
put("front", MA .. "obsidian_essence", 8)
ok, err = runJob(1)
check(not ok and tostring(err):find("Every recipe is off"), "all off: says so " .. tostring(err))
check(total("front", MA .. "obsidian_essence") == 8, "nothing crafted while off")
command(nil, "on", "1")
check(config().patterns[1].off == nil, "autocraft on 1 turns it back on")
ok, err = runJob(1)
check(ok and total("bottom", "minecraft:obsidian") == 8, "crafts again once on " .. tostring(err))

-- 20. The menu: RECIPES, tap the first to turn it off, back, then add
-- one from a ready-made set (tier-ups), then EXIT. Events are fed in order.
files = {} tslots = {}
files["/autocraft.json"] = '{"patterns":[{"name":"Obsidian","pattern":"EEE|E E|EEE","key":{"E":"mysticalagriculture:obsidian_essence"}}]}'
keys = { up = 200, down = 208, enter = 28, space = 57, backspace = 14, m = 50 }
local feed = { {"char", "3"}, {"char", "1"}, {"char", "q"},
    {"char", "4"}, {"char", "1"}, {"char", "2"}, {"char", "1"}, {"char", "q"}, {"char", "q"},
    {"char", "2"}, {"char", "q"},
    {"char", "7"} }
local savedPull = os.pullEvent
os.pullEvent = function() local e = table.remove(feed, 1) or {"char", "q"} return e[1], e[2] end
local okMenu, menuErr = pcall(command, nil, "menu")
os.pullEvent = savedPull
check(okMenu, "menu runs " .. tostring(menuErr))
check(#feed == 0, "menu used every key press (" .. #feed .. " left)")
check(config().patterns[1].off == true, "RECIPES: tapping 1 turned Obsidian off")
check(config().patterns[2] and config().patterns[2].name == "Prudentium" or false, "ADD > set > ESSENCE TIER-UPS > 1 added Prudentium")

-- 23. FOCUS: switch what it makes without losing any recipe.
files = {} tslots = {}
files["/autocraft.json"] = '{"patterns":[{"name":"Obsidian","pattern":"EEE|E E|EEE","key":{"E":"mysticalagriculture:obsidian_essence"}}]}'
command(nil, "focus", "compress")
local cfg23 = config()
local on23, obs23 = 0, nil
for _, p in ipairs(cfg23.patterns) do
    if not p.off then on23 = on23 + 1 end
    if p.name == "Obsidian" and not obs23 then obs23 = p end
end
check(#cfg23.patterns > 1 and on23 == #cfg23.patterns - 1, "focus compress: adds the set, turns only it on (" .. on23 .. "/" .. #cfg23.patterns .. ")")
check(obs23 and obs23.off == true, "focus compress: Obsidian kept, but OFF")
command(nil, "focus", "1")
cfg23 = config()
check(not cfg23.patterns[1].off and cfg23.patterns[2].off, "focus 1: only recipe 1 on")
command(nil, "focus", "all")
on23 = 0
for _, p in ipairs(config().patterns) do if not p.off then on23 = on23 + 1 end end
check(on23 == #config().patterns, "focus all: everything on")
local n23 = #config().patterns
command(nil, "focus", "compress")
check(#config().patterns == n23, "focus a set twice adds nothing twice")
files = {}

-- 24. Austen's essence turtle: the bridge on the left lists no tags (as
-- Advanced Peripherals 0.8 does), so the crystal is found by its name.
-- With nothing to make, it says what's missing.
files = {} tslots = {}
chests = {}
bridgeSide, bridgeWay, bridgeNoTags = "left", "@south", true
network = { [MA .. "inferium_essence"] = 64 + 8, [CRYSTAL] = 1 }
files["/autocraft.json"] = '{"patterns":[{"name":"Prudentium","pattern":" E |EXE| E ","key":{"E":"mysticalagriculture:inferium_essence","X":"#mysticalagriculture:infusion_crystals"},"keep":"X"}]}'
ok, err, logs = runJob(2)
check(ok, "no tags: runs " .. tostring(err))
check(network[MA .. "prudentium_essence"] == 2 and network[CRYSTAL] == 1, "no tags: tier-up made through a bridge on the left, crystal back: " .. tostring(network[MA .. "prudentium_essence"]))
check(turtleEmpty(), "turtle empty after")
network = { [MA .. "inferium_essence"] = 64 + 2, [CRYSTAL] = 1 }
ok, err, logs = runJob(2)
local said24 = false
for _, l in ipairs(logs) do if l:find("Prudentium needs 4 inferium essence over the 64 it keeps, has 66", 1, true) then said24 = true end end
check(said24, "says what's missing: " .. table.concat(logs, " / "))
bridgeSide, network, bridgeWay, bridgeNext, bridgeNoTags = nil, nil, "@up", {}, false

-- 21. Austen's Turtle 3: the RS Bridge in FRONT, no chest. It finds the
-- way from the bridge to the turtle (east here) by trying; an item that
-- went north into another chest comes straight back.
files = {} tslots = {}
chests = {}
bridgeSide, bridgeWay = "front", "@east"
local beside = { ["minecraft:dirt"] = 3 }
bridgeNext = { ["@north"] = beside }
network = { [MA .. "obsidian_essence"] = 16, [CRYSTAL] = 1 }
files["/autocraft.json"] = '{"patterns":[{"name":"Obsidian","pattern":"EEE|E E|EEE","key":{"E":"mysticalagriculture:obsidian_essence"}}]}'
ok, err, logs = runJob(2)
check(ok, "bridge in front: runs " .. tostring(err))
check(logs[1] == "RS Bridge in front: in and out", "says it uses the bridge in front: " .. tostring(logs[1]))
check(network["minecraft:obsidian"] == 16 and network[MA .. "obsidian_essence"] == 0, "obsidian made through a bridge in front")
check(beside["minecraft:dirt"] == 3 and (beside[MA .. "obsidian_essence"] or 0) == 0, "the item that went north came back")
check(network[CRYSTAL] == 1, "the crystal never left the network")
check(turtleEmpty(), "turtle empty after")
bridgeSide, network, bridgeWay, bridgeNext = nil, nil, "@up", {}

-- 22. A chest on the crafting table's side is hidden (it shows as
-- "workbench"): the turtle turns to face it.
files = {} tslots = {}
files["/autocraft.json"] = '{"patterns":[{"name":"Obsidian","pattern":"EEE|E E|EEE","key":{"E":"mysticalagriculture:obsidian_essence"}}]}'
chests = { right = newChest() }
put("right", MA .. "obsidian_essence", 8)
workbenchSide = "right"
local realWrap = peripheral.wrap
peripheral.wrap = function(side)
    if side == workbenchSide then return { craft = function() end } end
    return realWrap(side)
end
ok, err = runJob(1)
peripheral.wrap = realWrap
workbenchSide = nil
check(ok and total("front", "minecraft:obsidian") == 8, "turned to the chest behind the crafting table " .. tostring(err))

-- 14. No chest at all: a plain message.
chests = {} tslots = {}
ok, err = runJob(1)
check(not ok and tostring(err):find("No chest next to the turtle"), "no chest: " .. tostring(err))

-- 24. ULTIMATE INDUCTION CELL: a goal and its parts through an RS Bridge below.
-- Exactly what one cell takes is used, nothing extra is made, then it stops.
do
    local M = "mekanism:"
    local SET = decode(realFile("/turtleos/autocraft_presets.json")).induction.patterns
    for _, p in ipairs(SET) do
        local g, i = { cells = {}, out = p.makes, count = 1 }, 0
        for line in (p.pattern .. "|"):gmatch("([^|]*)|") do
            for c = 1, #line do
                local item = p.key[line:sub(c, c)]
                g.cells[i * 4 + c] = type(item) == "table" and item[1] or item
            end
            i = i + 1
        end
        GAME[#GAME + 1] = g
    end
    files, tslots, chests = {}, {}, {}
    files["/autocraft.json"] = '{"patterns":[{"name":"Obsidian","pattern":"EEE|E E|EEE","key":{"E":"mysticalagriculture:obsidian_essence"}}]}'
    command(nil, "focus", "induction")
    check(#config().patterns == 11 and config().patterns[1].off == true, "focus induction adds its 10 recipes, the old one is only OFF")
    command(nil, "focus", "induction")
    check(#config().patterns == 11, "asking twice adds nothing twice")
    local exact = { ["minecraft:redstone"] = 564 * 4 + 64 * 4 + 21 * 4, ["minecraft:gold_ingot"] = 1702, [M .. "alloy_infused"] = 564 * 2 + 21 * 4,
        [M .. "alloy_reinforced"] = 20, [M .. "alloy_atomic"] = 4, ["minecraft:iron_ingot"] = 170, ["minecraft:diamond"] = 2,
        [M .. "ingot_osmium"] = 85 + 42, [M .. "ingot_steel"] = 340, ["minecraft:glass"] = 340, [M .. "dust_lithium"] = 256 }
    local function stockUp(spare)
        network = {}
        for k, v in pairs(exact) do network[k] = v + spare end
    end
    bridgeSide, bridgeWay = "bottom", "@up"
    -- basic cubes also go into advanced ones: 85 of them, 4 redstone each
    exact["minecraft:redstone"] = 564 * 4 + 85 * 4
    stockUp(100)
    network[M .. "dust_lithium"] = 0
    local ok1, _, logs = runJob(3)
    check(ok1 and (network[M .. "ultimate_induction_cell"] or 0) == 0, "no lithium: no cell yet")
    local told = false
    for _, l in ipairs(logs) do if l:find("dust lithium", 1, true) then told = true end end
    check(told, "and it says lithium is what's missing: " .. tostring(logs[#logs]))
    network[M .. "dust_lithium"] = 356
    local ok2, err2 = runJob(3)
    check(ok2 and network[M .. "ultimate_induction_cell"] == 1, "one Ultimate Induction Cell " .. tostring(err2))
    local right = true
    for k in pairs(exact) do if network[k] ~= 100 then right = false print("  left over: " .. k .. " " .. network[k]) end end
    check(right, "exactly the shopping list was used")
    for _, p in ipairs(SET) do
        if p.part and (network[p.makes] or 0) ~= 0 then check(false, "spare " .. p.makes .. ": " .. network[p.makes]) end
    end
    local before = crafts
    runJob(3)
    check(crafts == before, "then it stops")
    check(turtleEmpty(), "turtle empty after")
    bridgeSide, network = nil, nil
end

-- 25. ULTIMATE INDUCTION PROVIDER: two of them (a creative flight unit) from
-- exactly the shopping list, with the control circuits from the network.
do
    local M = "mekanism:"
    local SETS = decode(realFile("/turtleos/autocraft_presets.json"))
    local SET = SETS.provider.patterns
    -- Mekanism's own recipes for the four providers, row by row.
    local function recipe(lines, key, out)
        local g = { cells = {}, out = out, count = 1 }
        for i, line in ipairs(lines) do
            for c = 1, 3 do g.cells[(i - 1) * 4 + c] = key[line:sub(c, c)] end
        end
        GAME[#GAME + 1] = g
    end
    recipe({ "LCL", "C#C", "LCL" }, { L = M .. "dust_lithium", C = M .. "basic_control_circuit", ["#"] = M .. "basic_energy_cube" }, M .. "basic_induction_provider")
    for _, t in ipairs({ { "advanced", "basic" }, { "elite", "advanced" }, { "ultimate", "elite" } }) do
        recipe({ "CPC", "P#P", "CPC" }, { C = M .. t[1] .. "_control_circuit", P = M .. t[2] .. "_induction_provider",
            ["#"] = M .. t[1] .. "_energy_cube" }, M .. t[1] .. "_induction_provider")
    end
    local function goals()
        local out = {}
        for _, p in ipairs(config().patterns) do
            if p.goal then out[#out + 1] = p.name:match("%a+$") .. p.goal .. (p.off and " off" or " on") end
        end
        return table.concat(out, ", ")
    end
    files, tslots, chests = {}, {}, {}
    files["/autocraft.json"] = '{"patterns":[]}'
    command(nil, "focus", "induction")
    local said = command(nil, "focus", "provider")
    check(#config().patterns == 14, "the cell's shared recipes are not added twice (" .. #config().patterns .. ")")
    check(goals() == "cell1 off, provider2 on", "provider: two, and the cell is OFF: " .. goals())
    check(said:find("ULTIMATE INDUCTION PROVIDER", 1, true) and said:find("2 in storage", 1, true), "it says so: " .. said)
    said = command(nil, "focus", "induction")
    check(goals() == "cell1 on, provider2 off" and said:find("INDUCTION CELL", 1, true), "and back to the cell: " .. goals())
    command(nil, "focus", "provider", "5")
    check(goals() == "cell1 off, provider5 on", "focus provider 5: " .. goals())
    -- From the menu: FOCUS, the provider set, then 3.
    local feed = { { "char", "2" }, { "char", "8" }, { "char", "3" } }
    local savedPull = os.pullEvent
    os.pullEvent = function()
        local e = table.remove(feed, 1)
        if not e then error("menu done", 0) end
        return e[1], e[2]
    end
    pcall(command, nil, "menu")
    os.pullEvent = savedPull
    check(#feed == 0 and goals() == "cell1 off, provider3 on", "menu: FOCUS, PROVIDER, 3: " .. goals())

    command(nil, "focus", "provider", "2")
    -- Two providers: 2 ultimate, 8 elite, 32 advanced, 128 basic; so 170 steel
    -- casings, 170 + 42 + 10 + 2 = 224 cubes, 448 tablets.
    local exact = { ["minecraft:redstone"] = 448 * 4 + 170 * 4, ["minecraft:gold_ingot"] = 448 * 3 + 10 * 2,
        [M .. "alloy_infused"] = 448 * 2 + 42 * 4, [M .. "alloy_reinforced"] = 40, [M .. "alloy_atomic"] = 8,
        ["minecraft:iron_ingot"] = 340, ["minecraft:diamond"] = 4, [M .. "ingot_osmium"] = 170 + 84,
        [M .. "ingot_steel"] = 680, ["minecraft:glass"] = 680, [M .. "dust_lithium"] = 512,
        [M .. "basic_control_circuit"] = 512, [M .. "advanced_control_circuit"] = 128,
        [M .. "elite_control_circuit"] = 32, [M .. "ultimate_control_circuit"] = 8 }
    network = {}
    for k, v in pairs(exact) do network[k] = v + 100 end
    network[M .. "ultimate_control_circuit"] = 0
    bridgeSide, bridgeWay = "bottom", "@up"
    local ok1, _, logs = runJob(3)
    local told = false
    for _, l in ipairs(logs) do if l:find("ultimate control circuit", 1, true) then told = true end end
    check(ok1 and told and (network[M .. "ultimate_induction_provider"] or 0) == 0, "no ultimate circuits: it says so: " .. tostring(logs[#logs]))
    network[M .. "ultimate_control_circuit"] = 108
    local ok2, err2 = runJob(3)
    check(ok2 and network[M .. "ultimate_induction_provider"] == 2, "two Ultimate Induction Providers " .. tostring(err2))
    local right = true
    for k in pairs(exact) do if network[k] ~= 100 then right = false print("  left over: " .. k .. " " .. network[k]) end end
    check(right, "exactly the shopping list was used")
    for _, p in ipairs(SET) do
        if p.part and (network[p.makes] or 0) ~= 0 then check(false, "spare " .. p.makes .. ": " .. network[p.makes]) end
    end
    local before = crafts
    runJob(3)
    check(crafts == before and turtleEmpty(), "then it stops, turtle empty")
    bridgeSide, network = nil, nil
end

print(fails == 0 and "All passed" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
