-- Compressor check with mock chests and a mock crafting turtle. turtlesim
-- has no turtle.craft, so this runs in plain Lua 5.2+ from cc-turtleos/:
--   lua tests/compress_mock.lua
-- Like CC:Tweaked, the mock craft fails if any item sits outside the 3x3
-- (or 2x2) block of the recipe, and results that don't fit fall on the
-- floor. An "exporter" can push items into the turtle at any moment.
local MAX = 64
local COBBLE, DEEP = "minecraft:cobblestone", "minecraft:cobbled_deepslate"
local C1, DEEP1 = "allthecompressed:cobblestone_1x", "allthecompressed:cobbled_deepslate_1x"
local C2 = "allthecompressed:cobblestone_2x"
local QUARTZ = "minecraft:quartz"
local GAME = { -- input -> { size, result }
    [COBBLE] = { 3, C1 }, [DEEP] = { 3, DEEP1 }, [C1] = { 3, C2 },
    [QUARTZ] = { 2, "minecraft:quartz_block" },
}

local function newChest(size) return { size = size or 27, items = {} } end
local chests, tslots, sel, floor, exporter, failures
local function addTo(list, size, name, n, first)
    local order = {}
    if first then order[#order + 1] = first end
    for i = 1, size do if i ~= first then order[#order + 1] = i end end
    for _, i in ipairs(order) do
        if n == 0 then break end
        local s = list[i]
        if not s then
            local k = math.min(n, MAX); list[i] = { name = name, count = k }; n = n - k
        elseif s.name == name and s.count < MAX then
            local k = math.min(n, MAX - s.count); s.count = s.count + k; n = n - k
        end
    end
    return n
end
local function tick() if exporter then exporter() end end
local function wrapChest(side)
    local c = chests[side]
    if not c then return nil end
    return { list = function()
        local o = {}
        for k, v in pairs(c.items) do o[k] = { name = v.name, count = v.count } end
        return o
    end }
end
peripheral = { wrap = wrapChest }
local function suck(side)
    local c = chests[side]; if not c then return false end
    for i = 1, c.size do
        local s = c.items[i]
        if s then
            local left = addTo(tslots, 16, s.name, s.count, sel)
            local moved = s.count - left
            s.count = left; if s.count == 0 then c.items[i] = nil end
            return moved > 0
        end
    end
    return false
end
local function drop(side)
    tick()
    local s = tslots[sel]; local c = chests[side]
    if not s or not c then return false end
    local left = addTo(c.items, c.size, s.name, s.count)
    local moved = s.count - left
    s.count = left; if s.count == 0 then tslots[sel] = nil end
    return moved > 0
end
local function craft(limit)
    tick()
    local minR, maxR, minC, maxC, name = 9, 0, 9, 0, nil
    for i = 1, 16 do
        local s = tslots[i]
        if s then
            local r, c = (i - 1) // 4, (i - 1) % 4
            minR, maxR = math.min(minR, r), math.max(maxR, r)
            minC, maxC = math.min(minC, c), math.max(maxC, c)
            if name and name ~= s.name then failures = failures + 1 return false end
            name = s.name
        end
    end
    local g = name and GAME[name]
    if not g then failures = failures + 1 return false end
    local size = g[1]
    if maxR - minR + 1 ~= size or maxC - minC + 1 ~= size then failures = failures + 1 return false end
    local cells, n = {}, limit or 64
    for r = minR, maxR do for c = minC, maxC do
        local i = r * 4 + c + 1
        if not tslots[i] then failures = failures + 1 return false end
        cells[#cells + 1] = i
        n = math.min(n, tslots[i].count)
    end end
    for _, i in ipairs(cells) do
        tslots[i].count = tslots[i].count - n
        if tslots[i].count == 0 then tslots[i] = nil end
    end
    floor = floor + addTo(tslots, 16, g[2], n, sel)
    return true
end
turtle = {
    craft = craft,
    select = function(i) sel = i return true end,
    getItemCount = function(i) return tslots[i] and tslots[i].count or 0 end,
    getItemSpace = function(i) return MAX - (tslots[i] and tslots[i].count or 0) end,
    getItemDetail = function(i) local s = tslots[i]; return s and { name = s.name, count = s.count } end,
    transferTo = function(to, n)
        local s = tslots[sel]; if not s then return false end
        local d = tslots[to]
        if d and d.name ~= s.name then return false end
        local k = math.min(n or s.count, s.count, MAX - (d and d.count or 0))
        if k <= 0 then return false end
        if not d then tslots[to] = { name = s.name, count = 0 }; d = tslots[to] end
        d.count = d.count + k; s.count = s.count - k
        if s.count == 0 then tslots[sel] = nil end
        return true
    end,
    suck = function() return suck("front") end,
    suckUp = function() return suck("top") end,
    dropUp = function() return drop("top") end,
    dropDown = function() return drop("bottom") end,
}
local USER
fs = { exists = function(p) return p == "/compress_recipes.lua" and USER ~= nil end }
local realLoadfile = loadfile
loadfile = function(_, m, env) return load(USER, "compress_recipes", m, env) end

local function count(list, name)
    local n = 0
    for _, s in pairs(list) do if s.name == name then n = n + s.count end end
    return n
end
local function everywhere(name)
    local n = count(tslots, name) + count(chests.bottom.items, name)
    if chests.top then n = n + count(chests.top.items, name) end
    if chests.front then n = n + count(chests.front.items, name) end
    return n
end

local JOB_FILE = "turtleos/strategies/crafter/compress.lua"
-- TurtleOS loads jobs with require, which passes the module name.
local function loadJob() return assert(realLoadfile(JOB_FILE))("turtleos.strategies.crafter.compress") end

local pass, fail = 0, 0
local function expect(label, ok)
    if ok then pass = pass + 1 else fail = fail + 1 print("  FAIL: " .. label) end
end

-- setup(give) fills the world; give(name, n) puts items in the turtle.
local function run(label, sides, setup, opts, waits)
    chests = { bottom = newChest() }
    for _, s in ipairs(sides) do chests[s] = newChest() end
    tslots, sel, floor, exporter, failures = {}, 1, 0, nil, 0
    local function give(name, n) return addTo(tslots, 16, name, n) end
    setup(give)
    local job = loadJob()
    local stop, waited, logs = false, 0, {}
    local ctx = {
        status = function() end,
        log = function(t) logs[#logs + 1] = t print("  log: " .. t) end,
        count = function() end,
        stopping = function() return stop end,
        wait = function() waited = waited + 1; if waited >= (waits or 1) then stop = true end end,
    }
    local o = { recipe = "Every recipe", wait = 5 }
    for k, v in pairs(opts or {}) do o[k] = v end
    print("== " .. label)
    local ok, res = pcall(job.run, o, ctx)
    print("  result: " .. tostring(ok) .. " " .. tostring(res))
    expect(label .. ": nothing on the floor", floor == 0)
    return ok, res, logs, job
end

-- 1. 100 cobble in the turtle -> 11 compressed out, 1 cobble left.
run("100 cobble in turtle", { "top" }, function(give) give(COBBLE, 100) end)
expect("11 compressed out", count(chests.bottom.items, C1) == 11)
expect("1 cobble left", everywhere(COBBLE) == 1)

-- 2. Mixed cobble and deepslate, with a spare chest on top.
run("mixed, spare chest", { "top" }, function(give) give(COBBLE, 40); give(DEEP, 30); give(COBBLE, 30); give("minecraft:dirt", 3) end)
expect("7 cobble compressed", count(chests.bottom.items, C1) == 7)
expect("3 deepslate compressed", count(chests.bottom.items, DEEP1) == 3)
expect("dirt sent out", count(chests.bottom.items, "minecraft:dirt") == 3)
expect("7 cobble + 3 deepslate left", everywhere(COBBLE) == 7 and everywhere(DEEP) == 3)

-- 3. Mixed, no spare chest: extras go out the bottom, nothing is lost.
run("mixed, no spare", {}, function(give) give(COBBLE, 20); give(DEEP, 20) end)
expect("cobble all accounted", everywhere(COBBLE) + 9 * count(chests.bottom.items, C1) == 20)
expect("deepslate all accounted", everywhere(DEEP) + 9 * count(chests.bottom.items, DEEP1) == 20)
expect("at least one craft", count(chests.bottom.items, C1) + count(chests.bottom.items, DEEP1) >= 1)

-- 4. A full turtle: 16 stacks of cobble (1024).
run("full turtle", { "top" }, function(give) give(COBBLE, 1024) end, nil, 2)
expect("113 compressed", count(chests.bottom.items, C1) == 113)
expect("7 cobble left", everywhere(COBBLE) == 7)

-- 5. Exporter keeps pushing cobble into the turtle during the work.
local pushed = 0
run("exporter racing", { "top" }, function(give)
    give(COBBLE, 64)
    exporter = function()
        if pushed < 300 then pushed = pushed + (8 - give(COBBLE, 8)) end
    end
end, nil, 40)
expect("all cobble accounted", everywhere(COBBLE) + 9 * count(chests.bottom.items, C1) == 64 + pushed)
expect("crafted most of it", count(chests.bottom.items, C1) >= math.floor((64 + pushed) / 9) - 1)

-- 6. Input from a chest in front.
run("front chest", { "front", "top" }, function()
    chests.front.items[3] = { name = COBBLE, count = 64 }
    chests.front.items[5] = { name = COBBLE, count = 26 }
end)
expect("10 compressed from front chest", count(chests.bottom.items, C1) == 10)

-- 7. User recipes: chain 1x -> 2x, and a 2x2 recipe.
USER = [[return {
  { name = "Cobble 2x", input = "allthecompressed:cobblestone_1x" },
  { name = "Quartz block", input = "minecraft:quartz", size = 2 },
}]]
run("user chain + 2x2", { "top" }, function(give) give(COBBLE, 81); give(QUARTZ, 9) end, nil, 2)
expect("1 cobble 2x out", count(chests.bottom.items, C2) == 1)
expect("no 1x out", count(chests.bottom.items, C1) == 0)
expect("2 quartz blocks", count(chests.bottom.items, "minecraft:quartz_block") == 2)
expect("1 quartz left", everywhere(QUARTZ) == 1)

-- 8. A recipe the game doesn't have: logged and skipped, then error.
USER = [[return { { name = "Dirt", input = "minecraft:dirt" } }]]
local ok, res, logs = run("unknown recipe", { "top" }, function(give) give("minecraft:dirt", 9) end, { recipe = "Dirt" })
expect("job errors", not ok and res:find("No recipe crafted", 1, true) ~= nil)
expect("logs didn't craft", logs[1] and logs[1]:find("didn't craft", 1, true) ~= nil)
expect("dirt not lost", everywhere("minecraft:dirt") == 9)

-- 9. Bad user file.
USER = "return {"
local _, _, logs2, job = run("syntax error in compress_recipes.lua", { "top" }, function(give) give(COBBLE, 9) end)
expect("logs file error", logs2[1] and logs2[1]:find("compress_recipes.lua", 1, true) ~= nil)
expect("still compresses", count(chests.bottom.items, C1) == 1)
expect("choices", table.concat(job.options[1].choices, "|") == "Every recipe|Cobblestone|Cobbled deepslate")
USER = nil

-- 10. Run as a program (no TurtleOS): sleep stops it after a few waits.
chests = { bottom = newChest(), top = newChest() }
tslots, sel, floor, exporter, failures = {}, 1, 0, nil, 0
addTo(tslots, 16, COBBLE, 50)
local naps, realPrint = 0, print
sleep = function() naps = naps + 1; if naps > 2 then error("stop", 0) end end
print = function() end
local okP, resP = pcall(assert(realLoadfile(JOB_FILE)))
print = realPrint
expect("program ran until stopped", not okP and resP == "stop")
expect("program compressed 5", count(chests.bottom.items, C1) == 5)

-- 11. No chest below / no crafting table.
chests = {}
local ok3, res3 = pcall(loadJob().run, { recipe = "Every recipe", wait = 5 }, {})
expect("no chest below errors", not ok3 and res3:find("below", 1, true) ~= nil)
turtle.craft = nil
local ok4, res4 = pcall(loadJob().run, { recipe = "Every recipe", wait = 5 }, {})
expect("no crafting table errors", not ok4 and res4:find("crafting table", 1, true) ~= nil)

print(("%d passed, %d failed"):format(pass, fail))
if fail > 0 then error("failures", 0) end
