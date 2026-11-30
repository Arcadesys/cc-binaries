-- Essence crafter check with a mock chest, tube and crafting turtle.
-- turtlesim has no turtle.craft, so this runs in plain Lua 5.3+ from
-- cc-turtleos/:   lua tests/essence_mock.lua
-- Like CC:Tweaked, the mock craft fails if any item sits outside the 3x3
-- block, results that don't fit fall on the floor, and the turtle only
-- reaches the block it faces (or up/down), so it has to turn.
local MAX = 64
local MA = "mysticalagriculture:"
local function E(s) return MA .. s .. "_essence" end
local INF, PRU, TER, IMP, SUP = E("inferium"), E("prudentium"), E("tertium"), E("imperium"), E("supremium")
local FERT = E("fertilized")
local MASTER, CRYSTAL = MA .. "master_infusion_crystal", MA .. "infusion_crystal"
local DIAMOND, IRON = "minecraft:diamond", "minecraft:iron_ingot"
local GLASS = "minecraft:glass"

-- The game's recipes, written out by hand (not read from the job).
-- Each: grid rows (after trimming), key, result, count.
local GAME = {
    { { "E", "E", "E", "E", "E", "E", "E", "E", "E" }, 3, { E = E("diamond") }, DIAMOND, 1 },
    { { "E", "E", "E", "E", " ", "E", "E", "E", "E" }, 3, { E = E("iron") }, IRON, 6 },
    { { "E", "E", "E", "E", " ", "E", "E", "E", "E" }, 3, { E = "test:foo_essence" }, "test:foo", 2 },
    { { "E", "E", "E", "E", " ", "E", "E", "E", "E" }, 3, { E = E("refined_obsidian") }, "mekanism:ingot_refined_obsidian", 2 },
    { { "E", "E", "E", "E", " ", "E", "E", "E", "E" }, 3, { E = E("end") }, "minecraft:end_stone", 24 },
    { { " ", "E", " ", "E", " ", "E", " ", "E", " " }, 3, { E = E("end") }, "minecraft:purpur_block", 8 },
}
for i = 1, 4 do
    GAME[#GAME + 1] = { { " ", "E", " ", "E", "C", "E", " ", "E", " " }, 3,
        { E = E(({ "inferium", "prudentium", "tertium", "imperium" })[i]), C = "crystal" },
        E(({ "prudentium", "tertium", "imperium", "supremium" })[i]), 1 }
end

local DIRS = 4 -- absolute: 0 north, 1 east, 2 south, 3 west
local SIDE = { front = 0, right = 1, back = 2, left = 3 }
local world, tslots, sel, facing, floor, crystalUses, drops, ground, brokenPush

local function newChest(size) return { size = size or 108, items = {} } end
-- `merge`: like a Sophisticated Storage chest, fill matching stacks
-- anywhere before empty slots.
local function addTo(list, size, name, n, first, slotMax, merge)
    local order = {}
    if first then order[#order + 1] = first end
    if merge then
        for i = 1, size do if i ~= first and list[i] and list[i].name == name then order[#order + 1] = i end end
        for i = 1, size do if i ~= first and not list[i] then order[#order + 1] = i end end
    else
        for i = 1, size do if i ~= first then order[#order + 1] = i end end
    end
    local cap = (name == MASTER or name == CRYSTAL) and 1 or (slotMax or MAX)
    for _, i in ipairs(order) do
        if n == 0 then break end
        local s = list[i]
        if not s then
            local k = math.min(n, cap); list[i] = { name = name, count = k }; n = n - k
        elseif s.name == name and s.count < cap then
            local k = math.min(n, cap - s.count); s.count = s.count + k; n = n - k
        end
    end
    return n
end
local function count(list, name)
    local n = 0
    for _, s in pairs(list) do if s.name == name then n = n + s.count end end
    return n
end

local function at(side)
    if side == "top" or side == "up" then return world.up end
    if side == "bottom" or side == "down" then return world.down end
    return world[(facing + SIDE[side]) % DIRS]
end

local function wrapChest(side)
    local c = at(side)
    if not c or c.tube then return nil end
    return {
        size = function() return c.size end,
        list = function()
            local o = {}
            for k, v in pairs(c.items) do o[k] = { name = v.name, count = v.count } end
            return o
        end,
        pushItems = function(to, from, limit, toSlot)
            if brokenPush then return 0 end
            local dest = at(to)
            if not dest or dest.tube then error("Target '" .. to .. "' is not an inventory") end
            local s = c.items[from]
            if not s then return 0 end
            -- One stack per call, like a real item handler.
            local k = math.min(limit or MAX, MAX, s.count)
            if toSlot and not dest.merge then
                local d = dest.items[toSlot]
                if d and d.name ~= s.name then return 0 end
                local cap = (s.name == MASTER or s.name == CRYSTAL) and 1 or (dest.slotMax or MAX)
                k = math.min(k, cap - (d and d.count or 0))
                if k <= 0 then return 0 end
                if not d then dest.items[toSlot] = { name = s.name, count = 0 }; d = dest.items[toSlot] end
                d.count = d.count + k
            else
                -- A merging chest ignores the slot asked for.
                k = k - addTo(dest.items, dest.size, s.name, k, nil, dest.slotMax, dest.merge)
                if k <= 0 then return 0 end
            end
            s = c.items[from] -- may be the same table we just added to
            s.count = s.count - k
            if s.count <= 0 then c.items[from] = nil end
            return k
        end,
    }
end
peripheral = { wrap = wrapChest }

local function suck(side, limit)
    local c = at(side); if not c or c.tube then return false end
    for i = 1, c.size do
        local s = c.items[i]
        if s then
            local take = math.min(limit or MAX, s.count)
            local left = addTo(tslots, 16, s.name, take, sel)
            local moved = take - left
            s.count = s.count - moved; if s.count == 0 then c.items[i] = nil end
            return moved > 0
        end
    end
    return false
end
local function drop(side)
    local s = tslots[sel]; local c = at(side)
    if not s then return false end
    if not c then -- like CC: with no block there, the item falls in the world
        ground[s.name] = (ground[s.name] or 0) + s.count
        tslots[sel] = nil
        return true
    end
    if c.tube then
        drops[s.name] = (drops[s.name] or 0) + s.count
        tslots[sel] = nil
        return true
    end
    local left = addTo(c.items, c.size, s.name, s.count, nil, c.slotMax, c.merge)
    local moved = s.count - left
    s.count = left; if s.count == 0 then tslots[sel] = nil end
    return moved > 0
end

local function isCrystal(name) return name == MASTER or name == CRYSTAL end

local function craft(limit)
    local minR, maxR, minC, maxC = 9, 0, 9, 0
    for i = 1, 16 do
        if tslots[i] then
            local r, c = (i - 1) // 4, (i - 1) % 4
            minR, maxR = math.min(minR, r), math.max(maxR, r)
            minC, maxC = math.min(minC, c), math.max(maxC, c)
        end
    end
    if maxR - minR > 2 or maxC - minC > 2 then return false end
    for _, g in ipairs(GAME) do
        local size = g[2]
        local ok = true
        local cells = {}
        -- Try the recipe with its top-left at (minR, minC), trimmed like vanilla.
        local gr, gc = 9, 9
        for idx, ch in ipairs(g[1]) do
            if ch ~= " " then gr = math.min(gr, (idx - 1) // size); gc = math.min(gc, (idx - 1) % size) end
        end
        local want = {}
        for idx, ch in ipairs(g[1]) do
            if ch ~= " " then
                local r, c = (idx - 1) // size - gr + minR, (idx - 1) % size - gc + minC
                want[r * 4 + c + 1] = ch
            end
        end
        for i = 1, 16 do
            local s, ch = tslots[i], want[i]
            if (s == nil) ~= (ch == nil) then ok = false break end
            if s then
                local k = g[3][ch]
                if k == "crystal" then
                    if not isCrystal(s.name) then ok = false break end
                elseif s.name ~= k then ok = false break end
                cells[#cells + 1] = i
            end
        end
        if ok then
            local n = limit or 64
            for _, i in ipairs(cells) do
                if not isCrystal(tslots[i].name) then n = math.min(n, tslots[i].count) end
            end
            local done = 0
            for _ = 1, n do
                local broke = false
                for _, i in ipairs(cells) do
                    local s = tslots[i]
                    if not s then broke = true end
                end
                if broke then break end
                for _, i in ipairs(cells) do
                    local s = tslots[i]
                    if isCrystal(s.name) then
                        if s.name == CRYSTAL then
                            crystalUses = crystalUses - 1
                            if crystalUses <= 0 then tslots[i] = nil end
                        end
                    else
                        s.count = s.count - 1
                        if s.count == 0 then tslots[i] = nil end
                    end
                end
                done = done + 1
            end
            if done == 0 then return false end
            floor = floor + addTo(tslots, 16, g[4], done * g[5], sel)
            return true
        end
    end
    return false
end

turtle = {
    craft = craft,
    select = function(i) sel = i return true end,
    getItemCount = function(i) return tslots[i] and tslots[i].count or 0 end,
    getItemSpace = function(i)
        local s = tslots[i]
        if not s then return MAX end
        return (isCrystal(s.name) and 1 or MAX) - s.count
    end,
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
    suck = function(n) return suck("front", n) end,
    suckUp = function(n) return suck("up", n) end,
    suckDown = function(n) return suck("down", n) end,
    drop = function() return drop("front") end,
    dropUp = function() return drop("up") end,
    dropDown = function() return drop("down") end,
    detect = function() return at("front") ~= nil end,
    detectUp = function() return at("up") ~= nil end,
    detectDown = function() return at("down") ~= nil end,
    turnLeft = function() facing = (facing + 3) % DIRS return true end,
    turnRight = function() facing = (facing + 1) % DIRS return true end,
}
-- textutils, as CC has it (enough for flat tables of strings).
textutils = {
    serialize = function(t)
        local parts = {}
        for k, v in pairs(t) do parts[#parts + 1] = ("[%q]=%q"):format(k, v) end
        table.sort(parts)
        return "{" .. table.concat(parts, ",") .. "}"
    end,
    unserialize = function(s)
        local fn = load("return " .. s, "u", "t", {})
        local ok, v = pcall(fn)
        return ok and v or nil
    end,
}
local USER
local files = {}
fs = {
    exists = function(p)
        if p == "/essence_recipes.lua" then return USER ~= nil end
        return files[p] ~= nil or p == "/.turtleos"
    end,
    makeDir = function() end,
    open = function(p, mode)
        if mode == "r" then
            return { readAll = function() return files[p] end, close = function() end }
        end
        local buf = ""
        return { write = function(t) buf = buf .. t end, close = function() files[p] = buf end }
    end,
}
local realLoadfile = loadfile
loadfile = function(_, m, env) return load(USER, "essence_recipes", m, env) end

local JOB_FILE = "turtleos/strategies/crafter/essence.lua"
local function loadJob() return assert(realLoadfile(JOB_FILE))("turtleos.strategies.crafter.essence") end

local pass, fail = 0, 0
local function expect(label, ok)
    if ok then pass = pass + 1 else fail = fail + 1 print("  FAIL: " .. label) end
end

-- Absolute layout: turtle faces north (0). Chest WEST = turtle's left,
-- tube EAST = turtle's right, like Austen's setup.
local function newWorld(startFacing)
    -- The empty buffer chest sits on top (the default).
    world = { [3] = newChest(108), [1] = { tube = true }, up = newChest(9) }
    world.buffer = world.up
    tslots, sel, facing, floor, crystalUses, drops, ground, brokenPush = {}, 1, startFacing or 0, 0, 100, {}, {}, false
    files = {}
end
local function put(slot, name, n) world[3].items[slot] = { name = name, count = n } end
local function fill(name, n) return addTo(world[3].items, world[3].size, name, n) end
local function chestHas(name) return count(world[3].items, name) end

local stopAt -- status text that makes the player press stop
local function run(label, opts, waits, keepTurtle)
    local job = loadJob()
    local stop, waited, logs = false, 0, {}
    local masterBefore = count(world[3].items, MASTER) + count(tslots, MASTER)
    local ctx = {
        status = function(t) if stopAt and t:find(stopAt, 1, true) then stop = true end end,
        log = function(t) logs[#logs + 1] = t print("  log: " .. t) end,
        count = function() end,
        stopping = function() return stop end,
        wait = function() waited = waited + 1; if waited >= (waits or 1) then stop = true end end,
    }
    local o = {}
    for _, opt in ipairs(job.options) do o[opt.key] = opt.default end
    for k, v in pairs(opts or {}) do o[k] = v end
    print("== " .. label)
    local ok, res = pcall(job.run, o, ctx)
    print("  result: " .. tostring(ok) .. " " .. tostring(res))
    expect(label .. ": nothing on the floor", floor == 0)
    if not keepTurtle then expect(label .. ": turtle empty", next(tslots) == nil) end
    -- The crystal rule: never sent out, never on the ground, never in
    -- the turtle when the job ends. Only a worn-out one may disappear.
    expect(label .. ": buffer left empty", not world.buffer or next(world.buffer.items) == nil)
    for _, c in ipairs({ MASTER, CRYSTAL }) do
        expect(label .. ": no crystal sent out", not drops[c])
        expect(label .. ": no crystal on the ground", not ground[c])
        expect(label .. ": no crystal left in the turtle", count(tslots, c) == 0)
    end
    expect(label .. ": master crystal back in the chest", chestHas(MASTER) == masterBefore)
    return ok, res, logs, job
end
-- Inferium counted in inferium, wherever it is.
local function inferiumWorth()
    local n = 0
    for i, name in ipairs({ INF, PRU, TER, IMP, SUP }) do
        n = n + (chestHas(name) + count(tslots, name) + (drops[name] or 0)) * 4 ^ (i - 1)
    end
    return n
end

-- 1. The chest from the screenshot, roughly.
newWorld()
put(1, E("diamond"), 64); put(2, INF, 64); put(3, FERT, 13); put(4, E("diamond"), 64)
put(5, E("iron"), 69 - 64); put(6, INF, 64); put(7, E("diamond"), 58); put(8, INF, 64)
put(9, GLASS, 15); put(10, INF, 64); put(11, INF, 64); put(12, INF, 19); put(13, E("iron"), 64)
put(14, MASTER, 1); put(15, INF, 64) -- 403 inferium in all
run("screenshot chest")
expect("13 fertilized in tube", drops[FERT] == 13 and chestHas(FERT) == 0)
expect("1 supremium in tube", drops[SUP] == 1)
expect("147 inferium left", chestHas(INF) == 403 - 256)
expect("20 diamonds out, 6 essence left", drops[DIAMOND] == 20 and chestHas(E("diamond")) == 6)
expect("48 iron out, 5 essence left", drops[IRON] == 48 and chestHas(E("iron")) == 5)
expect("crystal back in chest", chestHas(MASTER) == 1)
expect("glass untouched", chestHas(GLASS) == 15 and not drops[GLASS])
expect("no middle tiers left over", chestHas(PRU) + chestHas(TER) + chestHas(IMP) == 0)
expect("faces the chest", facing == 3)

-- 2. Turtle starts turned around (facing the tube, e.g. after a reboot).
newWorld(1)
fill(INF, 256); fill(MASTER, 1); fill(FERT, 5)
run("starts facing the tube")
expect("supremium made", drops[SUP] == 1 and chestHas(INF) == 0)
expect("fertilized sent", drops[FERT] == 5)

-- 3. Regular crystal wears out in the second supremium; nothing is lost.
newWorld()
fill(INF, 600); fill(CRYSTAL, 1)
crystalUses = 100
local _, _, logs3 = run("crystal wears out", nil, 2)
expect("first supremium made", drops[SUP] == 1)
expect("says it wore out", table.concat(logs3, "|"):find("wore out", 1, true) ~= nil)
expect("inferium all accounted", inferiumWorth() == 600)
expect("crystal gone", chestHas(CRYSTAL) == 0)

-- 4. No crystal: waits and says so once, makes nothing.
newWorld()
fill(INF, 300)
local _, _, logs4 = run("no crystal", nil, 3)
expect("no supremium", (drops[SUP] or 0) == 0 and chestHas(INF) == 300)
local asked = 0
for _, l in ipairs(logs4) do if l:find("Infusion Crystal", 1, true) then asked = asked + 1 end end
expect("asked for a crystal once", asked == 1)

-- 5. An essence the game has no recipe for (crop turned off): logged, kept.
newWorld()
fill(E("aluminum"), 40); fill(E("diamond"), 9)
local _, _, logs5 = run("crop turned off", nil, 2)
expect("aluminum kept", chestHas(E("aluminum")) == 40)
local alu = 0
for _, l in ipairs(logs5) do if l:find("Aluminum didn't craft", 1, true) then alu = alu + 1 end end
expect("logged once", alu == 1)
expect("diamond still made", drops[DIAMOND] == 1)

-- 6. Full chest with no empty slot: still works through the buffer.
newWorld()
world[3].size = 3
put(1, GLASS, 64); put(2, GLASS, 64); put(3, E("diamond"), 9)
run("full chest")
expect("full chest: diamond made", drops[DIAMOND] == 1 and chestHas(GLASS) == 128)

-- 7. Other outputs: supremium up into a chest, crafted items back in the chest.
newWorld()
world.up, world[2] = newChest(27), newChest(9)
world.buffer = world[2]
fill(INF, 256); fill(MASTER, 1); fill(E("diamond"), 18)
run("outputs up and chest", { supremiumTo = "up", craftedTo = "chest", buffer = "back" })
expect("supremium in the top chest", count(world.up.items, SUP) == 1)
expect("diamonds back in the chest", chestHas(DIAMOND) == 2 and not drops[DIAMOND])

-- 8. User recipes, and a broken user file.
USER = [[return { { "test:foo_essence", "EEE|E E|EEE", 2, "test:foo" }, { "bad" } }]]
newWorld()
fill("test:foo_essence", 17)
local _, _, logs8 = run("user recipe")
expect("foo crafted", drops["test:foo"] == 4 and chestHas("test:foo_essence") == 1)
expect("bad line logged", logs8[1] and logs8[1]:find("pattern", 1, true) ~= nil)
USER = "return {"
newWorld()
fill(E("diamond"), 9)
local _, _, logs8b = run("syntax error in essence_recipes.lua")
expect("logs file error", logs8b[1] and logs8b[1]:find("essence_recipes.lua", 1, true) ~= nil)
expect("still crafts", drops[DIAMOND] == 1)
USER = nil

-- 9. Switches off: only fertilized.
newWorld()
fill(INF, 256); fill(MASTER, 1); fill(FERT, 64); fill(E("diamond"), 9)
run("only fertilized", { supremium = false, essence = false })
expect("fertilized only", drops[FERT] == 64 and not drops[SUP] and not drops[DIAMOND])

-- 10. Layout errors.
newWorld()
local ok10, res10 = run("same side", { tube = "left" })
expect("same side errors", not ok10 and res10:find("same side", 1, true) ~= nil)
world = { [1] = { tube = true } }
local ok11, res11 = pcall(loadJob().run, { chest = "left", tube = "right", wait = 5, fertilized = true }, {
    log = print, status = function() end, count = function() end, stopping = function() return false end,
    wait = function() end })
expect("no chest errors", not ok11 and res11:find("No chest", 1, true) ~= nil)

-- 13. The chest won't push anything (pushItems moves 0): nothing is
-- taken, nothing goes out, the crystal stays put.
newWorld()
put(1, MASTER, 1); put(2, GLASS, 3); put(3, E("diamond"), 9); put(4, INF, 300); put(5, FERT, 10)
brokenPush = true
run("chest won't push")
expect("nothing sent", next(drops) == nil and chestHas(INF) == 300 and chestHas(MASTER) == 1)

-- 13b. Something was left in the buffer: it goes to the main chest first.
newWorld()
world.up.items[1] = { name = GLASS, count = 5 }
files["/.turtleos/essence_buffer"] = "top" -- found on an earlier run
fill(E("diamond"), 9)
run("junk in the buffer")
expect("junk moved to the main chest", chestHas(GLASS) == 5 and drops[DIAMOND] == 1)

-- 13c. No buffer chest: says what to do, takes nothing.
newWorld()
world.up, world.buffer = nil, nil
fill(E("diamond"), 9); fill(MASTER, 1)
local ok13c, res13c = run("no buffer")
expect("asks for an empty chest beside", not ok13c and res13c:find("EMPTY chest beside the turtle", 1, true) ~= nil)
expect("nothing taken", chestHas(E("diamond")) == 9 and chestHas(MASTER) == 1)

-- 14. Tube side is empty air: error, nothing thrown on the ground.
newWorld()
world[1] = nil
fill(INF, 256); fill(MASTER, 1); fill(E("diamond"), 9)
local ok14, res14 = run("no tube")
expect("says nothing is there", not ok14 and res14:find("Nothing on", 1, true) ~= nil)
expect("nothing on the ground", next(ground) == nil)
expect("supremium back in the chest", chestHas(SUP) == 1)

-- 15. Player stops in the middle of each step: everything goes home.
for _, at in ipairs({ "Making Supremium", "Crafting Diamond", "Sending Fertilized" }) do
    newWorld()
    fill(INF, 512); fill(MASTER, 1); fill(E("diamond"), 90); fill(FERT, 70)
    stopAt = at
    run("stop during " .. at, nil, 1)
    stopAt = nil
    expect("inferium accounted (" .. at .. ")", inferiumWorth() == 512)
end

-- 16. Crafted output to up and down chests, and back to the chest.
for _, where in ipairs({ "up", "down", "chest" }) do
    newWorld()
    world.up, world.down, world[2] = newChest(27), newChest(27), newChest(9)
    world.buffer = world[2]
    fill(INF, 256); fill(MASTER, 1); fill(E("diamond"), 9); fill(FERT, 2)
    run("outputs to " .. where, { supremiumTo = where, craftedTo = where, buffer = "back" })
    local box = where == "chest" and world[3] or world[where]
    expect("supremium in " .. where, count(box.items, SUP) == 1)
    expect("no crystal in " .. where, where == "chest" or count(box.items, MASTER) == 0)
end

-- 17. Normal crystal plus master in the chest: both stay home.
newWorld()
fill(INF, 512); fill(MASTER, 1); fill(CRYSTAL, 1); fill(E("iron"), 16)
run("two crystals", nil, 1)
expect("2 supremium", drops[SUP] == 2)
expect("normal crystal still in chest", chestHas(CRYSTAL) == 1)

-- 18. Essence spread over several chests: main (left), front, top, bottom.
newWorld()
world[0], world.up, world.down, world[2] = newChest(27), newChest(27), newChest(27), newChest(9)
world.buffer = world[2]
fill(INF, 128); fill(E("diamond"), 4)
addTo(world[0].items, 27, INF, 128); addTo(world[0].items, 27, MASTER, 1)
addTo(world.up.items, 27, E("diamond"), 14)
addTo(world.down.items, 27, E("refined_obsidian"), 17)
run("every chest beside", { buffer = "back" })
expect("supremium from two chests", drops[SUP] == 1 and chestHas(INF) + count(world[0].items, INF) == 0)
expect("master crystal back in the front chest", count(world[0].items, MASTER) == 1)
expect("2 diamonds from main + top", drops[DIAMOND] == 2)
expect("diamond leftovers stay in a chest", chestHas(E("diamond")) + count(world.up.items, E("diamond")) == 0)
expect("refined obsidian: 4 ingots from the bottom chest", drops["mekanism:ingot_refined_obsidian"] == 4)
expect("1 refined obsidian essence left below", count(world.down.items, E("refined_obsidian")) == 1)

-- 19. Main chest only: the other chests are left alone.
newWorld()
world[0] = newChest(27)
fill(E("diamond"), 9)
addTo(world[0].items, 27, E("diamond"), 18)
run("main chest only", { extra = "main chest only" })
expect("only the main chest used", drops[DIAMOND] == 1 and count(world[0].items, E("diamond")) == 18)

-- 20. A chest used for output is never a source.
newWorld()
world.up, world[2] = newChest(27), newChest(9)
world.buffer = world[2]
addTo(world.up.items, 27, INF, 256); addTo(world.up.items, 27, MASTER, 1)
fill(E("diamond"), 9)
run("output chest is not a source", { supremiumTo = "up", buffer = "back" })
expect("inferium on top untouched", count(world.up.items, INF) == 256 and not drops[SUP])
expect("crystal on top untouched", count(world.up.items, MASTER) == 1)

-- 21. Reboot after the turtle turned: the saved facing puts it right.
newWorld()
world[0] = newChest(27)
addTo(world[0].items, 27, E("diamond"), 9)
fill(E("diamond"), 9); fill(MASTER, 1)
run("first run")
facing = 1 -- the player (or a crash) left it facing the tube
files["/.turtleos/essence_facing"] = "1"
addTo(world[0].items, 27, E("diamond"), 9)
drops = {}
run("after a reboot facing the tube")
expect("crafts again from the front chest", drops[DIAMOND] == 1 and count(world[0].items, E("diamond")) == 0)
expect("faces the main chest", facing == 3)

-- 22. Austen's chest: Sophisticated Storage with stack upgrades. Up to
-- 1,024 in a slot, one stack moves per call, and anything put in merges
-- into a matching stack first (so slot 1 can never be emptied: the old
-- "Couldn't clear the first slot" bug).
newWorld()
world[3].slotMax, world[3].merge = 1024, true
put(1, E("redstone"), 56); put(2, E("diamond"), 136); put(3, E("emerald"), 49)
put(9, INF, 1024); put(10, INF, 1024); put(12, E("quartz"), 694)
put(13, E("coal"), 448); put(19, INF, 324); put(20, GLASS, 30); put(21, MASTER, 1)
put(22, FERT, 54)
run("stack-upgraded merging chest", nil, 1)
expect("SS: fertilized sent", drops[FERT] == 54)
expect("SS: 9 supremium", drops[SUP] == 9 and chestHas(INF) == 2372 - 9 * 256)
expect("SS: 15 diamonds, 1 essence left", drops[DIAMOND] == 15 and chestHas(E("diamond")) == 1)
expect("SS: red essence untouched", chestHas(E("redstone")) == 56)
expect("SS: glass untouched", chestHas(GLASS) == 30)

-- 24. Austen's layout: the buffer is BESIDE the turtle (behind it), not
-- on top. The turtle finds it and saves the side.
newWorld()
world.up = nil
world[2] = newChest(27)
world.buffer = world[2]
fill(E("diamond"), 18); fill(MASTER, 1); fill(INF, 256)
local _, _, logs24 = run("finds the buffer behind")
expect("found and logged", table.concat(logs24, "|"):find("Buffer chest: back", 1, true) ~= nil)
expect("saved to config", files["/.turtleos/essence_buffer"] == "back")
expect("works through it", drops[DIAMOND] == 2 and drops[SUP] == 1)
-- Next start: an empty chest also appears in front, but the saved one wins.
world[0] = newChest(27)
addTo(world[3].items, 108, E("diamond"), 9)
drops = {}
local _, _, logs24b = run("uses the saved buffer")
expect("no new search", not table.concat(logs24b, "|"):find("Buffer chest", 1, true))
expect("front chest unused", next(world[0].items) == nil and drops[DIAMOND] == 1)

-- 25. A buffer side set in the options wins over the search.
newWorld()
world[0], world[2] = newChest(27), newChest(27)
world.buffer = world[0]
fill(E("diamond"), 9)
run("buffer side from options", { buffer = "front" })
expect("used the front chest", drops[DIAMOND] == 1 and files["/.turtleos/essence_buffer"] == nil)

-- 26. Choose what an essence makes: End essence -> Purpur blocks.
-- The menu is driven like a player would: read the screen, type a number.
local screen = {}
local answers
term = {
    isColor = function() return true end, setTextColor = function() end,
    setBackgroundColor = function() end, getSize = function() return 39, 13 end,
    clear = function() screen = {} end, setCursorPos = function() end,
}
colors = { white = 1, yellow = 2, lime = 3, orange = 4, black = 5 }
local realPrint2 = print
local function runMenu(script)
    answers = script
    local widest = 0
    print = function(t) screen[#screen + 1] = t widest = math.max(widest, #t) end
    write = function(t) widest = math.max(widest, #t) end
    read = function()
        local step = table.remove(answers, 1)
        if type(step) == "string" then return step end
        return step(screen)
    end
    local ok, err = pcall(assert(realLoadfile(JOB_FILE)), "choose")
    print = realPrint2
    return ok, err, widest
end
-- Find "<n> <text>" on the screen; returns n, or "n" for the next page.
local function find(text)
    return function(lines)
        for _, l in ipairs(lines) do
            local n, rest = l:match("^(%d+) (.*)$")
            if n and rest:find(text, 1, true) == 1 then return n end
        end
        table.insert(answers, 1, find(text))
        return "n"
    end
end
newWorld()
local okM, errM, widest = runMenu({ find("End: End stone"), find("Purpur block"), "q" })
expect("menu ran", okM)
if not okM then print("  " .. tostring(errM)) end
expect("menu fits 39 columns", widest <= 39)
expect("choice saved", files["/.turtleos/essence_choices"] and files["/.turtleos/essence_choices"]:find("purpur_block", 1, true) ~= nil)
fill(E("end"), 20)
local savedChoices = files["/.turtleos/essence_choices"]
run("end essence makes purpur")
expect("purpur made, not end stone", drops["minecraft:purpur_block"] == 40 and not drops["minecraft:end_stone"] and chestHas(E("end")) == 0)

-- 27. Without a choice the default (End stone) is used.
newWorld()
fill(E("end"), 16)
run("end essence default")
expect("end stone by default", drops["minecraft:end_stone"] == 48 and not drops["minecraft:purpur_block"])

-- 28. Turn an essence off: it stays in the chest.
newWorld()
files["/.turtleos/essence_choices"] = savedChoices
local okO = runMenu({ find("End: Purpur block"), find("Off"), "q" })
expect("menu ran (off)", okO)
fill(E("end"), 16)
run("end essence off")
expect("end essence left alone", chestHas(E("end")) == 16 and next(drops) == nil)

-- 29. Essences with many choices page through (Dye has 16).
newWorld()
local okD = runMenu({ find("Dye: OFF"), find("Lime dye"), "q" })
expect("paged menu ran", okD and files["/.turtleos/essence_choices"]:find("lime_dye", 1, true) ~= nil)

-- 11. Run as a program (no TurtleOS): sleep stops it.
newWorld()
fill(E("diamond"), 27)
local naps, realPrint = 0, print
sleep = function() naps = naps + 1; if naps > 1 then error("stop", 0) end end
term = { isColor = function() return true end, setTextColor = function() end }
colors = { white = 1, yellow = 2, lime = 3, orange = 4 }
local shown = {}
print = function(t) shown[#shown + 1] = t end
local okP, resP = pcall(assert(realLoadfile(JOB_FILE)))
print = realPrint
expect("program ran until stopped", not okP and resP == "stop")
expect("program made 3 diamonds", drops[DIAMOND] == 3)
local longest = 0
for _, t in ipairs(shown) do longest = math.max(longest, #t) end
expect("program lines fit the 39-wide screen", longest <= 39)

-- 12. No crafting table.
turtle.craft = nil
local ok12, res12 = pcall(loadJob().run, {}, {})
expect("no crafting table errors", not ok12 and res12:find("crafting table", 1, true) ~= nil)

print(("%d passed, %d failed"):format(pass, fail))
if fail > 0 then error("failures", 0) end
