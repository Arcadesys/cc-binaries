-- Compressor check with mock chests and a mock crafting turtle. turtlesim
-- has no turtle.craft, so this runs in plain Lua 5.3+ from cc-turtleos/:
--   lua tests/compress_mock.lua
-- The mock turtle can turn, so chests on all four sides work. Like
-- CC:Tweaked, a craft fails if any item sits outside the recipe's block,
-- results that don't fit fall on the floor, and dropping with no chest
-- there drops on the floor. Every run checks that nothing lands on the
-- floor, nothing is lost, and the turtle ends empty and facing home.
local MAX = 64
local COBBLE, DEEP = "minecraft:cobblestone", "minecraft:cobbled_deepslate"
local C1, DEEP1 = "allthecompressed:cobblestone_1x", "allthecompressed:cobbled_deepslate_1x"
local C2 = "allthecompressed:cobblestone_2x"
local C3, C4 = "allthecompressed:cobblestone_3x", "allthecompressed:cobblestone_4x"
local DEEP2, DEEP3 = "allthecompressed:cobbled_deepslate_2x", "allthecompressed:cobbled_deepslate_3x"
local DEEP4 = "allthecompressed:cobbled_deepslate_4x"
local DARK, DARK1, DARK2 = "forbidden_arcanus:darkstone", "allthecompressed:darkstone_1x", "allthecompressed:darkstone_2x"
local SOIL, SOIL1 = "minecraft:dirt", "allthecompressed:dirt_1x"
local SAND, SAND1 = "minecraft:sand", "allthecompressed:sand_1x"
local QUARTZ, QBLOCK = "minecraft:quartz", "minecraft:quartz_block"
local NUGGET = "mekanism:nugget_refined_obsidian"
local INGOT = "mekanism:ingot_refined_obsidian"
local OBLOCK = "mekanism:block_refined_obsidian"
local DIAMOND, DIRT = "minecraft:diamond", "minecraft:stick" -- DIRT: an item nothing compresses
local STICK = DIRT
local GAME = { -- input -> { size, result }
    [COBBLE] = { 3, C1 }, [DEEP] = { 3, DEEP1 }, [C1] = { 3, C2 }, [C2] = { 3, C3 }, [C3] = { 3, C4 },
    [DEEP1] = { 3, DEEP2 }, [DEEP2] = { 3, DEEP3 }, [DEEP3] = { 3, DEEP4 },
    [QUARTZ] = { 2, QBLOCK },
    [DARK] = { 3, DARK1 }, [DARK1] = { 3, DARK2 }, [SOIL] = { 3, SOIL1 }, [SAND] = { 3, SAND1 }, [NUGGET] = { 3, INGOT }, [INGOT] = { 3, OBLOCK },
}
-- How many of the base item each item is worth, for "nothing lost".
local WORTH = {
    [COBBLE] = { COBBLE, 1 }, [C1] = { COBBLE, 9 }, [C2] = { COBBLE, 81 },
    [C3] = { COBBLE, 729 }, [C4] = { COBBLE, 6561 },
    [DEEP] = { DEEP, 1 }, [DEEP1] = { DEEP, 9 }, [DEEP2] = { DEEP, 81 },
    [DEEP3] = { DEEP, 729 }, [DEEP4] = { DEEP, 6561 },
    [QUARTZ] = { QUARTZ, 1 }, [QBLOCK] = { QUARTZ, 4 },
    [DARK] = { DARK, 1 }, [DARK1] = { DARK, 9 }, [DARK2] = { DARK, 81 },
    [SOIL] = { SOIL, 1 }, [SOIL1] = { SOIL, 9 }, [SAND] = { SAND, 1 }, [SAND1] = { SAND, 9 },
    [NUGGET] = { NUGGET, 1 }, [INGOT] = { NUGGET, 9 }, [OBLOCK] = { NUGGET, 81 },
}

-- World: chests by direction (0 = the turtle's home front, then clockwise),
-- plus "top" and "bottom".
local world, tslots, sel, facing, floor, exporter, files
-- `limit` is how many fit in one slot (stack upgrades raise it). Moves
-- between slots carry at most 64 at a time, like such chests.
local function newChest(size, limit) return { size = size or 27, items = {}, limit = limit or 64 } end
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
local REL = { front = 0, right = 1, back = 2, left = 3 }
local function chestAt(side)
    if side == "top" or side == "bottom" then return world[side] end
    local r = REL[side]
    if not r then return nil end
    return world[(facing + r) % 4]
end
local function tick() if exporter then exporter() end end
-- An RS Interface: 9 slots, each with an optional filter. Every update
-- sends anything that doesn't match its slot's filter to the network,
-- and tops filtered slots up to 64 from the network.
local function newInterface(filter, network)
    return { size = 9, items = {}, limit = 64, iface = true, filter = filter or {}, network = network or {} }
end
local function ifaceUpdate(c)
    if not (c and c.iface) then return end
    for k = 1, 9 do
        local item, want = c.items[k], c.filter[k]
        if item and item.name ~= want then
            c.network[item.name] = (c.network[item.name] or 0) + item.count
            c.items[k] = nil
            item = nil
        end
        if want then
            local have = item and item.count or 0
            local take = math.min(64 - have, c.network[want] or 0)
            if take > 0 then
                c.network[want] = c.network[want] - take
                c.items[k] = { name = want, count = have + take }
            end
        end
    end
end
peripheral = {
    getType = function(side)
        local c = chestAt(side)
        if not c then return nil end
        if c.iface then return "refinedstorage:interface", "inventory" end
        if c.bridge then return "rs_bridge" end
        return "minecraft:chest", "inventory"
    end,
    wrap = function(side)
        local c = chestAt(side)
        if not c then return nil end
        ifaceUpdate(c)
        local p = {}
        if c.bridge then
            -- Advanced Peripherals RS Bridge: no inventory of its own.
            -- Targets are side names, as the computer sees them now.
            local net = c.network
            function p.isConnected() return true end
            -- Argument checks, as CC:Tweaked reports them for the real
            -- Java methods. AP_VERSION picks the shape (see compress.lua).
            local function bad(n, want, v)
                error(("bad argument #%d (%s expected, got %s)"):format(n, want, type(v)), 0)
            end
            local new = AP_VERSION ~= "0.7"
            local function checkFilter(n, f, optional)
                if f == nil and optional then return end
                if type(f) ~= "table" then bad(n, "table", f) end
                for k, v in pairs(f) do
                    if k == "name" and type(v) ~= "string" then error("bad field 'name' (string expected, got " .. type(v) .. ")", 0) end
                    if (k == "count" or k == "toSlot" or k == "fromSlot") and (type(v) ~= "number" or v % 1 ~= 0) then
                        error("bad field '" .. k .. "' (number expected, got " .. type(v) .. ")", 0)
                    end
                end
                -- A slot past the turtle's 16 is a bug in the caller
                -- (0.8 counts from 1, 0.7 from 0).
                for _, k in ipairs({ "toSlot", "fromSlot" }) do
                    local v = f[k]
                    if v and (new and (v < 1 or v > 16) or (not new and (v < 0 or v > 15))) then
                        error("slot out of range: " .. k .. "=" .. v .. " for AP " .. (AP_VERSION or "0.8"), 0)
                    end
                end
            end
            c.calls = c.calls or {}
            function p.getItem(f)
                checkFilter(1, f)
                local n = net[f.name] or 0
                if n == 0 then return nil, "NOT_FOUND" end
                return { name = f.name, count = n }
            end
            function p.getItems(f)
                checkFilter(1, f, true)
                local o = {}
                for name, n in pairs(net) do
                    if n > 0 then o[#o + 1] = { name = name, count = n } end
                end
                return o
            end
            -- The bridge reads "up"/"down" as a direction from itself.
            -- A bridge beside the turtle reaches it by compass direction
            -- (c.toTurtle); other compass sides may hold other chests.
            local function target(dir)
                if (dir == "up" and world.bottom == c) or (dir == "down" and world.top == c) then return "turtle" end
                if c.toTurtle and c.toTurtle == dir then return "turtle" end
                return c.neighbors and c.neighbors[dir] or nil
            end
            -- Both versions: returns the filter (slots from 1) and the
            -- direction, or nil if the target isn't a direction.
            local function args(method, x, y)
                c.calls[#c.calls + 1] = { method, x, y }
                if c.fail then error(c.fail, 0) end
                local f, dir
                if new then
                    if type(x) ~= "string" then bad(1, "string", x) end
                    checkFilter(2, y, true)
                    f, dir = y or {}, x:match("^@(.+)$")
                else
                    checkFilter(1, x)
                    if type(y) ~= "string" then bad(2, "string", y) end
                    f, dir = x, y
                end
                local g = { name = f.name, count = f.count }
                local off = new and 0 or 1
                if f.toSlot then g.toSlot = f.toSlot + off end
                if f.fromSlot then g.fromSlot = f.fromSlot + off end
                return g, dir
            end
            local MISS = new and nil or 0
            function p.exportItem(x, y)
                local f, dir = args("exportItem", x, y)
                c.exports = (c.exports or 0) + 1
                c.dirs = c.dirs or {}
                if dir then c.dirs[dir] = (c.dirs[dir] or 0) + 1 end
                local t = dir and target(dir)
                if type(t) == "table" then
                    local want = math.min(f.count or 64, net[f.name] or 0)
                    local moved = want - addTo(t.items, t.size, f.name, want)
                    net[f.name] = (net[f.name] or 0) - moved
                    return moved
                end
                if t ~= "turtle" then return MISS, "INVENTORY_NOT_FOUND" end
                local want = math.min(f.count or 64, net[f.name] or 0)
                local slot = f.toSlot
                local moved
                if slot then
                    local t = tslots[slot]
                    if t and t.name ~= f.name then return 0 end
                    moved = math.min(want, MAX - (t and t.count or 0))
                    if moved > 0 then tslots[slot] = { name = f.name, count = (t and t.count or 0) + moved } end
                else
                    moved = want - addTo(tslots, 16, f.name, want)
                end
                net[f.name] = (net[f.name] or 0) - moved
                return moved
            end
            function p.importItem(x, y)
                local f, dir = args("importItem", x, y)
                local t = dir and target(dir)
                if type(t) == "table" then
                    local left = f.count or 64
                    for k, v in pairs(t.items) do
                        if left > 0 and v.name == f.name then
                            local k2 = math.min(left, v.count)
                            v.count = v.count - k2; left = left - k2
                            if v.count == 0 then t.items[k] = nil end
                            net[f.name] = (net[f.name] or 0) + k2
                        end
                    end
                    return (f.count or 64) - left
                end
                if t ~= "turtle" then return MISS, "INVENTORY_NOT_FOUND" end
                local left = f.count or 64
                for i = 1, 16 do
                    local v = tslots[i]
                    if left == 0 then break end
                    if v and v.name == f.name and (not f.fromSlot or f.fromSlot == i) then
                        local k = math.min(left, v.count)
                        v.count = v.count - k; left = left - k
                        if v.count == 0 then tslots[i] = nil end
                        net[f.name] = (net[f.name] or 0) + k
                    end
                end
                return (f.count or 64) - left
            end
            return p
        end
        function p.size() return c.size end
        function p.list()
            ifaceUpdate(c)
            local o = {}
            for k, v in pairs(c.items) do o[k] = { name = v.name, count = v.count } end
            return o
        end
        function p.pushItems(to, from, limit, toSlot)
            local d = chestAt(to); assert(d, "no inventory " .. tostring(to))
            local s = c.items[from]; if not s then return 0 end
            local n = math.min(limit or 64, s.count, 64)
            local moved
            if toSlot then
                local t = d.items[toSlot]
                if t and t.name ~= s.name then return 0 end
                local k = math.min(n, d.limit - (t and t.count or 0))
                if not t then d.items[toSlot] = { name = s.name, count = 0 }; t = d.items[toSlot] end
                t.count = t.count + k
                moved = k
            else
                moved = n - addTo(d.items, d.size, s.name, n)
            end
            s.count = s.count - moved; if s.count == 0 then c.items[from] = nil end
            return moved
        end
        return p
    end,
}
local function suck(side, n)
    tick()
    local c = chestAt(side); if not c then return false end
    ifaceUpdate(c)
    local from, to, by = 1, c.size, 1
    if c.weird then from, to, by = c.size, 1, -1 end -- takes the last slot
    for i = from, to, by do
        local s = c.items[i]
        if s then
            local k = math.min(n or MAX, s.count)
            local left = addTo(tslots, 16, s.name, k, sel)
            s.count = s.count - (k - left); if s.count == 0 then c.items[i] = nil end
            return k - left > 0
        end
    end
    return false
end
local function drop(side, n)
    tick()
    local s = tslots[sel]; if not s then return false end
    local k = math.min(n or s.count, s.count)
    local c = chestAt(side)
    local moved
    if c then moved = k - addTo(c.items, c.size, s.name, k); ifaceUpdate(c)
    else floor = floor + k; moved = k end -- CC drops it in the world
    s.count = s.count - moved; if s.count == 0 then tslots[sel] = nil end
    return moved > 0
end
-- All The Compressed's shapeless uncraft: 1 block -> 9 of the tier below.
local UNCRAFT = {}
for input, g in pairs(GAME) do
    if g[2]:find("allthecompressed:", 1, true) then UNCRAFT[g[2]] = input end
end
local function craft(limit)
    tick()
    local only, filled = nil, 0
    for i = 1, 16 do
        if tslots[i] then filled = filled + 1; only = i end
    end
    if filled == 1 and UNCRAFT[tslots[only].name] then
        local r, c = (only - 1) // 4, (only - 1) % 4
        if r > 2 or c > 2 then return false end
        local s = tslots[only]
        local n = math.min(limit or 64, s.count)
        s.count = s.count - n
        if s.count == 0 then tslots[only] = nil end
        floor = floor + addTo(tslots, 16, UNCRAFT[s.name], 9 * n, sel)
        uncrafts = (uncrafts or 0) + n
        return true
    end
    local minR, maxR, minC, maxC, name = 9, 0, 9, 0, nil
    for i = 1, 16 do
        local s = tslots[i]
        if s then
            local r, c = (i - 1) // 4, (i - 1) % 4
            minR, maxR = math.min(minR, r), math.max(maxR, r)
            minC, maxC = math.min(minC, c), math.max(maxC, c)
            if name and name ~= s.name then return false end
            name = s.name
        end
    end
    local g = name and GAME[name]
    if not g then return false end
    local size = g[1]
    if maxR - minR + 1 ~= size or maxC - minC + 1 ~= size then return false end
    local cells, n = {}, limit or 64
    for r = minR, maxR do for c = minC, maxC do
        local i = r * 4 + c + 1
        if not tslots[i] then return false end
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
    turnLeft = function() facing = (facing + 3) % 4 return true end,
    turnRight = function() facing = (facing + 1) % 4 return true end,
    suck = function(n) return suck("front", n) end,
    suckUp = function(n) return suck("top", n) end,
    drop = function(n) return drop("front", n) end,
    dropUp = function(n) return drop("top", n) end,
    dropDown = function(n) return drop("bottom", n) end,
}
fs = {
    exists = function(p) return files[p] ~= nil end,
    delete = function(p) files[p] = nil end,
    open = function(p, mode)
        if mode == "w" then
            local buf = {}
            return { write = function(t) buf[#buf + 1] = t end,
                     close = function() files[p] = table.concat(buf) end }
        end
        if not files[p] then return nil end
        return { readAll = function() return files[p] end, close = function() end }
    end,
}
local realLoadfile = loadfile
loadfile = function(p, m, env) return load(files[p], "compress_recipes", m, env) end

local JOB_FILE = "turtleos/strategies/crafter/compress.lua"
-- TurtleOS loads jobs with require, which passes the module name.
local function loadJob() return assert(realLoadfile(JOB_FILE))("turtleos.strategies.crafter.compress") end

local function count(list, name)
    local n = 0
    for _, s in pairs(list) do if s.name == name then n = n + s.count end end
    return n
end
local function everywhere(name)
    local n, nets = count(tslots, name), {}
    for _, c in pairs(world) do
        n = n + count(c.items, name)
        -- An Interface and a bridge can share one network: count it once.
        if c.network and not nets[c.network] then
            nets[c.network] = true
            n = n + (c.network[name] or 0)
        end
    end
    return n
end
local function out(name) return world.bottom and count(world.bottom.items, name) or 0 end
local function worth(base)
    local n = 0
    for item, w in pairs(WORTH) do
        if w[1] == base then n = n + w[2] * everywhere(item) end
    end
    return n
end

local pass, fail = 0, 0
local function expect(label, ok)
    if ok then pass = pass + 1 else fail = fail + 1 print("  FAIL: " .. label) end
end

-- sides: e.g. { [0] = true, [3] = true, top = true }. bottom always.
local function reset(sides)
    world = { bottom = newChest() }
    for k in pairs(sides) do world[k] = newChest() end
    tslots, sel, facing, floor, exporter = {}, 1, 0, 0, nil
    files = files or {}
    files["/.compress_facing"] = nil
    files["/.compress_output"] = nil
    files["/.compress_bridge_dir"] = nil
end
local function give(name, n) return addTo(tslots, 16, name, n) end

local function run(label, sides, setup, opts, waits)
    reset(sides)
    setup()
    local start = {}
    for base in pairs({ [COBBLE] = 1, [DEEP] = 1, [QUARTZ] = 1, [NUGGET] = 1, [DARK] = 1, [SOIL] = 1, [SAND] = 1 }) do start[base] = worth(base) end
    local strangers = { [DIAMOND] = everywhere(DIAMOND), [DIRT] = everywhere(DIRT) }
    local job = loadJob()
    local stop, waited, logs = false, 0, {}
    local ctx = {
        status = function() end,
        log = function(t) logs[#logs + 1] = t print("  log: " .. t) end,
        count = function() end,
        stopping = function() return stop end,
        wait = function() waited = waited + 1; if waited >= (waits or 1) then stop = true end end,
    }
    -- Older runs check single compression; tier runs pass upTo.
    local o = { recipe = "Every recipe", wait = 5, upTo = "1x", keep = 0 }
    for k, v in pairs(opts or {}) do o[k] = v end
    print("== " .. label)
    local ok, res = pcall(job.run, o, ctx)
    print("  result: " .. tostring(ok) .. " " .. tostring(res))
    expect(label .. ": nothing on the floor", floor == 0)
    expect(label .. ": facing home", facing == 0)
    expect(label .. ": facing file cleared", files["/.compress_facing"] == nil)
    for base, n in pairs(start) do
        expect(label .. ": no " .. base .. " lost (exporter adds)", worth(base) >= n)
    end
    for name, n in pairs(strangers) do
        expect(label .. ": " .. name .. " never sent out", out(name) == 0)
        expect(label .. ": " .. name .. " not lost", everywhere(name) == n)
    end
    return ok, res, logs, job
end

-- 1. Cobble in the front chest, a diamond in its slot 1.
run("front chest with a diamond in slot 1", { [0] = true, top = true }, function()
    world[0].items[1] = { name = DIAMOND, count = 3 }
    world[0].items[2] = { name = COBBLE, count = 64 }
    world[0].items[5] = { name = COBBLE, count = 26 }
end)
expect("10 compressed", out(C1) == 10)
expect("diamond still in front chest", count(world[0].items, DIAMOND) == 3)
expect("turtle empty", next(tslots) == nil)

-- 2. Chests on all four sides, mixed inputs, spare on top.
run("four chests", { [0] = true, [1] = true, [2] = true, [3] = true, top = true }, function()
    world[0].items[1] = { name = COBBLE, count = 20 }
    world[1].items[1] = { name = COBBLE, count = 25 }
    world[2].items[3] = { name = DEEP, count = 40 }
    world[3].items[1] = { name = DIRT, count = 5 }
    world[3].items[2] = { name = COBBLE, count = 9 }
end, nil, 2)
expect("6 cobble compressed", out(C1) == 6)
expect("4 deepslate compressed", out(DEEP1) == 4)
expect("leftovers kept", everywhere(COBBLE) == 0 and everywhere(DEEP) == 4)
expect("dirt untouched in its chest", count(world[3].items, DIRT) == 5)
expect("turtle empty", next(tslots) == nil)

-- 3. A side switched off is left alone.
run("left switched off", { [0] = true, [3] = true, top = true }, function()
    world[0].items[1] = { name = COBBLE, count = 18 }
    world[3].items[1] = { name = COBBLE, count = 64 }
end, { left = false })
expect("2 compressed from front only", out(C1) == 2)
expect("left chest untouched", count(world[3].items, COBBLE) == 64)

-- 4. A chest with no empty slot and something else in slot 1.
local _, _, logs4 = run("full chest", { [0] = true, top = true }, function()
    world[0].size = 2
    world[0].items[1] = { name = DIAMOND, count = 1 }
    world[0].items[2] = { name = COBBLE, count = 64 }
end)
local saidEmpty4 = false
for _, l in ipairs(logs4) do if l:find("Empty a few slots", 1, true) then saidEmpty4 = true end end
expect("logs empty slots", saidEmpty4)
expect("nothing taken", count(world[0].items, COBBLE) == 64 and out(C1) == 0)

-- 4b. A chest with stack upgrades: 403 dirt in slot 1, which moves 64
-- at a time; cobble further down.
run("403 in slot 1", { [3] = true, top = true }, function()
    world[3] = newChest(27, 1024)
    world[3].items[1] = { name = DIRT, count = 403 }
    world[3].items[9] = { name = COBBLE, count = 300 }
end, nil, 3)
expect("slot 1 cleared 64 at a time", count(world[3].items, DIRT) == 403 and
    (not world[3].items[1] or world[3].items[1].name ~= DIRT))
expect("cobble compressed from big chest", out(C1) >= 33)

-- 4c. Same chest without enough empty slots: takes nothing.
local _, _, logs4c = run("403 in slot 1, chest too full", { [3] = true, top = true }, function()
    world[3] = newChest(4, 1024)
    world[3].items[1] = { name = DIRT, count = 403 }
    world[3].items[2] = { name = DIAMOND, count = 1 }
    world[3].items[4] = { name = COBBLE, count = 300 }
end)
local saidFull = false
for _, l in ipairs(logs4c) do if l:find("Empty a few slots", 1, true) then saidFull = true end end
expect("says empty a few slots", saidFull)
expect("took no cobble", count(world[3].items, COBBLE) == 300 and out(C1) == 0)

-- 4d. A chest whose suck() takes the wrong slot: the wrong item goes
-- straight back, and nothing else is taken.
run("suck takes the wrong slot", { [1] = true, top = true }, function()
    world[1].weird = true
    world[1].items[2] = { name = COBBLE, count = 64 }
    world[1].items[20] = { name = DIAMOND, count = 2 }
end)
expect("diamond back in its chest", count(world[1].items, DIAMOND) == 2)
expect("turtle empty", next(tslots) == nil)

-- I1. An RS Interface on the left hands out cobblestone, then deepslate.
local net = { [COBBLE] = 200, [DEEP] = 100 }
run("interface input", { [3] = true, top = true }, function()
    world[3] = newInterface({ [1] = COBBLE, [2] = DEEP }, net)
end, { resultsTo = "Chest below" }, 3)
expect("22 cobble compressed", out(C1) == 22)
expect("11 deepslate compressed", out(DEEP1) == 11)

-- I2. Results go back into the Interface; no chest below.
local net2 = { [COBBLE] = 100 }
run("results into interface", { [1] = true, top = true }, function()
    world[1] = newInterface({ [1] = COBBLE }, net2)
    world.bottom = nil
end, { resultsTo = "Interface" }, 2)
expect("11 compressed into the network", net2[C1] == 11)

-- I3. An Interface set to hand out something else: nothing taken.
local net3 = { [DIRT] = 100 }
local _, _, logsI3 = run("interface hands out dirt", { [0] = true, top = true }, function()
    world[0] = newInterface({ [1] = DIRT }, net3)
end)
local saidFilter = false
for _, l in ipairs(logsI3) do if l:find("Set its filter", 1, true) then saidFilter = true end end
expect("says set the filter", saidFilter)
expect("no dirt taken", next(tslots) == nil and everywhere(DIRT) == 100)

-- I4. Results into a full Interface with no chest below: waits, keeps them.
local net4 = { [COBBLE] = 9 }
local filt = {}
for k = 1, 9 do filt[k] = STICK end
net4[STICK] = 1000
local _, _, logsI4 = run("interface full", { [2] = true, top = true }, function()
    world[2] = newInterface(filt, net4)
    world.bottom = nil
    give(COBBLE, 9)
end, { resultsTo = "Interface" })
expect("compressed block kept in the spare chest", count(world.top.items, C1) == 1 and next(tslots) == nil)

-- I5. "Results go to: Interface" with no Interface: clear error.
local okI5, resI5 = run("no interface", { top = true }, function() end, { resultsTo = "Interface" })
expect("errors without an interface", not okI5 and resI5:find("no RS Interface", 1, true) ~= nil)

-- I6. Austen's layout: the turtle right under an Interface; chest below.
local net6 = { [COBBLE] = 300, [NUGGET] = 50 }
run("interface above, chest below", { top = true }, function()
    world.top = newInterface({ [1] = COBBLE, [2] = NUGGET }, net6)
end, { resultsTo = "Chest below" }, 3)
expect("33 cobble compressed", out(C1) == 33)
expect("5 ingots made", out(INGOT) == 5)
expect("leftovers back in the network", next(tslots) == nil and net6[COBBLE] + count(world.top.items, COBBLE) == 3)

-- I7. Under an Interface, results back into it, nothing else around.
local net7 = { [COBBLE] = 100, [DEEP] = 20 }
run("interface above, results into it", { top = true }, function()
    world.top = newInterface({ [1] = COBBLE, [2] = DEEP }, net7)
    world.bottom = nil
end, { resultsTo = "Interface" }, 3)
expect("11 cobble compressed into the network", net7[C1] == 11)
expect("2 deepslate compressed into the network", net7[DEEP1] == 2)
expect("turtle empty", next(tslots) == nil)

-- I8. Under an Interface, an exporter pushes dirt in: it is never sent
-- into the network or dropped; it waits in the turtle.
local net8 = { [COBBLE] = 18 }
local _, _, logsI8 = run("interface above, unknown item", { top = true }, function()
    world.top = newInterface({ [1] = COBBLE }, net8)
    give(DIRT, 3)
end)
expect("dirt not in the network", (net8[DIRT] or 0) == 0 and count(tslots, DIRT) == 3)
local saidStuck = false
for _, l in ipairs(logsI8) do if l:find(DIRT, 1, true) then saidStuck = true end end
expect("says the dirt is stuck", saidStuck)

-- A1. Austen's layout: Interface above, a plain chest beside, nothing
-- below. Inputs come from the network, so Auto treats the chest beside
-- as the output an RS Importer drains.
local netA1 = { [COBBLE] = 90 }
local _, _, logsA1 = run("auto: interface above, chest beside", { [3] = true }, function()
    world.top = newInterface({ [1] = COBBLE }, netA1)
    world.bottom = nil
    world[3].items[1] = { name = DIAMOND, count = 2 }
end, nil, 2)
expect("10 compressed into the chest beside", count(world[3].items, C1) == 10 and (netA1[C1] or 0) == 0)
expect("no cobble put in the output chest", count(world[3].items, COBBLE) == 0)
expect("says where results go", logsA1[1] == "Results go to the chest on the left")
expect("output saved", files["/.compress_output"] == "v2:side:left")

-- A2. Only a chest beside (left), nothing below, no Interface: it could
-- be input or results, so the turtle asks for "compressor setup".
local okA2, resA2 = run("auto: chest beside only", { [3] = true, top = true }, function()
    world.bottom = nil
    give(COBBLE, 18)
end)
expect("one chest: asks for setup", not okA2 and resA2:find("ONLY ONE CHEST", 1, true) ~= nil
    and resA2:find("compressor setup", 1, true) ~= nil)
expect("one chest: nothing put in it", next(world[3].items) == nil)

-- A2b. Same, with the chest an RS Importer drains: the exporter feeds the
-- turtle, and "Output chest side" says where results go.
local _, _, logsA2b = run("output side set, exporter feeds", { [3] = true, top = true }, function()
    world.bottom = nil
    give(COBBLE, 18)
end, { outputSide = "Left" })
expect("2 compressed into the chest beside", count(world[3].items, C1) == 2)
expect("says chest on the left", logsA2b[1] == "Results go to the chest on the left")
expect("side saved", files["/.compress_output"] == "v2:side:left")

-- A3. The output chest beside isn't an input: cobble in it stays put.
run("auto: output chest beside is not an input", { [1] = true, top = true }, function()
    world.bottom = nil
    world[1].items[1] = { name = COBBLE, count = 64 }
end)
expect("cobble in the output chest untouched", count(world[1].items, COBBLE) == 64 and count(world[1].items, C1) == 0)

-- A4. The saved side wins over a new chest below.
run("auto: saved side kept", { [0] = true, [2] = true, top = true }, function()
    files["/.compress_output"] = "v2:side:back"
    give(COBBLE, 9)
end)
expect("result went to the saved chest behind", count(world[2].items, C1) == 1 and out(C1) == 0)

-- A5. Nowhere for results: a clear message, nothing moved.
local okA5, resA5 = run("auto: nowhere for results", { top = true }, function()
    world.bottom = nil
    give(COBBLE, 9)
end)
expect("explains where to put a chest", not okA5 and resA5:find("NOWHERE FOR RESULTS", 1, true) ~= nil)
expect("cobble still safe", everywhere(COBBLE) == 9)

-- 5. Exporter only: no chests, no spare. Leftovers go back to storage.
local _, _, logsEx = run("exporter only", {}, function() give(COBBLE, 100) end)
local saidNoInput = false
for _, l in ipairs(logsEx) do if l == "NO INPUT FOUND." then saidNoInput = true end end
expect("says no input found", saidNoInput)
expect("11 compressed", out(C1) == 11)
expect("leftover cobble back down", out(COBBLE) == 1)

-- 6. The exporter pushes something unknown into the turtle.
run("unknown item from exporter", { top = true }, function()
    give(COBBLE, 30)
    give(DIRT, 4)
end)
expect("dirt in the spare chest", count(world.top.items, DIRT) == 4)
expect("3 compressed", out(C1) == 3)

-- 7. Exporter racing the crafts, with a full turtle to start.
local pushed = 0
run("exporter racing", { top = true }, function()
    give(COBBLE, 1024)
    exporter = function()
        if pushed < 300 then pushed = pushed + (8 - give(COBBLE, 8)) end
    end
end, nil, 40)
expect("crafted almost everything", out(C1) >= math.floor((1024 + pushed) / 9) - 1)

-- 8. Refined obsidian: nuggets to ingots; ingots left alone by default.
run("refined obsidian", { [1] = true, top = true }, function()
    world[1].items[4] = { name = NUGGET, count = 64 }
    world[1].items[5] = { name = NUGGET, count = 26 }
    world[1].items[6] = { name = INGOT, count = 20 }
end)
expect("10 ingots out", out(INGOT) == 10)
expect("chest ingots untouched", count(world[1].items, INGOT) == 20)
expect("no blocks", out(OBLOCK) == 0)

run("refined obsidian blocks on", { [1] = true, top = true }, function()
    world[1].items[4] = { name = NUGGET, count = 64 }
    world[1].items[5] = { name = NUGGET, count = 26 }
    world[1].items[6] = { name = INGOT, count = 20 }
end, { obsidianBlocks = true }, 3)
expect("3 blocks out", out(OBLOCK) == 3)
expect("ingots left over, none out", out(INGOT) == 0 and everywhere(INGOT) == 3)

-- 9. An error mid-run (Ctrl+T during a craft): items go back.
local realCraft = turtle.craft
local ok9, res9 = run("error during craft", { [0] = true, top = true }, function()
    world[0].items[1] = { name = COBBLE, count = 50 }
    turtle.craft = function() error("Terminated", 0) end
end)
turtle.craft = realCraft
expect("error passed on", not ok9 and res9 == "Terminated")
expect("turtle empty after error", next(tslots) == nil)
expect("cobble all back", everywhere(COBBLE) == 50)

-- 10. Restart while turned around: it turns home first.
run("restart turned around", { [0] = true, [2] = true, top = true }, function()
    world[2].items[1] = { name = COBBLE, count = 9 }
    world[0].items[1] = { name = DEEP, count = 9 }
    -- The turtle stopped facing its home back.
    facing = 2
    files["/.compress_facing"] = "2"
end)
expect("both compressed", out(C1) == 1 and out(DEEP1) == 1)

-- 11. User recipes: chain 1x -> 2x, and a 2x2 recipe.
files["/compress_recipes.lua"] = [[return {
  { name = "Cobble 2x", input = "allthecompressed:cobblestone_1x" },
  { name = "Quartz block", input = "minecraft:quartz", size = 2 },
}]]
run("user chain + 2x2", { top = true }, function() give(COBBLE, 81); give(QUARTZ, 9) end, nil, 2)
expect("1 cobble 2x out", out(C2) == 1)
expect("no 1x out", out(C1) == 0)
expect("2 quartz blocks", out(QBLOCK) == 2)

-- 12. A recipe the game doesn't have: logged, skipped, items kept.
files["/compress_recipes.lua"] = [[return { { name = "Sticks", input = "minecraft:stick" } }]]
local ok12, res12, logs12 = run("unknown recipe", { top = true }, function() give(DIRT, 9) end, { recipe = "Sticks" })
expect("job errors", not ok12 and res12:find("No recipe crafted", 1, true) ~= nil)
local saidIt = false
for _, l in ipairs(logs12) do if l:find("didn't craft", 1, true) then saidIt = true end end
expect("logs didn't craft", saidIt)

-- 13. Bad user file.
files["/compress_recipes.lua"] = "return {"
local _, _, logs13, job = run("syntax error in compress_recipes.lua", { top = true }, function() give(COBBLE, 9) end)
expect("logs file error", logs13[1] and logs13[1]:find("compress_recipes.lua", 1, true) ~= nil)
expect("still compresses", out(C1) == 1)
-- One choice per block: every All The Compressed block, then Refined
-- obsidian. Darkstone (Forbidden & Arcanus) is in.
local ch = job.options[1].choices
local chSet = {}
for _, c in ipairs(ch) do chSet[c] = true end
expect("choices: every recipe first", ch[1] == "Every recipe")
expect("choices: one per block", #ch == 1 + 199 + 1)
expect("choices: darkstone, cobble, deepslate, obsidian",
    chSet["Darkstone"] and chSet["Cobblestone"] and chSet["Cobbled deepslate"] and chSet["Refined obsidian"])
expect("choices: no per-tier entries", not chSet["Cobblestone 2x"])
files["/compress_recipes.lua"] = nil

-- 14. Run as a program with sides given; Ctrl+T while waiting stops it.
reset({ [0] = true, [3] = true, top = true })
world[0].items[1] = { name = COBBLE, count = 50 }
world[3].items[1] = { name = COBBLE, count = 64 }
local realPrint = print
os = os or {}
os.startTimer = function() return 1 end
os.pullEventRaw = function() return "terminate" end
print = function() end
local okP = pcall(assert(realLoadfile(JOB_FILE)), "front", "1x")
print = realPrint
expect("program stopped cleanly", okP)
expect("program compressed 5 from front only", out(C1) == 5 and count(world[3].items, COBBLE) == 64)
expect("program left turtle empty", next(tslots) == nil and floor == 0)

-- 16. Tiers with plain chests: 729 cobble -> 1 cobblestone 3x.
run("tiers to 3x from a chest", { [0] = true, top = true }, function()
    for i = 1, 12 do world[0].items[i] = { name = COBBLE, count = i < 12 and 64 or 25 } end
end, { upTo = "3x" })
expect("one 3x out", out(C3) == 1)
expect("no 1x or 2x out", out(C1) == 0 and out(C2) == 0)

-- 17. The simplest layout: an RS Bridge right below the turtle, nothing
-- else. Inputs come straight into the turtle; results and leftovers go
-- straight back into the network.
local NET
local function bridgeLayout(net, iface)
    NET = net
    world.bottom = { bridge = true, items = {}, size = 0, network = NET }
    world.top = iface and newInterface({}, NET) or nil
end
local _, _, logs17 = run("rs bridge below, nothing else", {}, function()
    bridgeLayout({ [COBBLE] = 6561 + 100, [DEEP] = 20, [STICK] = 7, [DIAMOND] = 3 })
end, { upTo = "4x" })
expect("bridge: 4x in the network", NET[C4] == 1)
expect("bridge: leftovers back in the network", NET[C2] == 1 and NET[C1] == 2 and NET[COBBLE] == 1)
expect("bridge: deepslate pressed too", NET[DEEP1] == 2 and NET[DEEP] == 2)
expect("bridge: other items left alone", NET[DIAMOND] == 3 and NET[STICK] == 7)
expect("bridge: turtle empty", next(tslots) == nil)
expect("bridge: says results go through the bridge", logs17[1] == "Results go to the network, through the RS Bridge")

-- 18. Austen's layout (2026-11-30): the RS Bridge BESIDE the turtle (on
-- its right). The bridge reads "left"/"right" as its own sides, so the
-- turtle tests north, east, south, west with 1 item. Here the turtle is
-- west of the bridge, and a chest north of the bridge gets the test item
-- first: it is taken straight back.
local north18 = newChest()
local _, _, logs18 = run("rs bridge beside the turtle", {}, function()
    NET = { [COBBLE] = 18 + 4 }
    world[1] = { bridge = true, items = {}, size = 0, network = NET, toTurtle = "west", neighbors = { north = north18 } }
    world.bottom = nil
end)
local said18 = false
for _, l in ipairs(logs18) do if l == "RS Bridge reaches the turtle (west)." then said18 = true end end
expect("side bridge: finds the turtle", said18)
expect("side bridge: saved the way", files["/.compress_bridge_dir"] == "west")
expect("side bridge: compressed", NET[C1] == 2 and NET[COBBLE] == 4)
expect("side bridge: test item taken back from the other chest", next(north18.items) == nil)
local said18r = false
for _, l in ipairs(logs18) do if l == "Results go to the network, through the RS Bridge" then said18r = true end end
expect("side bridge: says results go through it", said18r)

-- 18b. Next start: the saved way is used, no testing.
local bridge18
run("rs bridge beside, saved way", {}, function()
    files["/.compress_bridge_dir"] = "west"
    NET = { [COBBLE] = 9 }
    bridge18 = { bridge = true, items = {}, size = 0, network = NET, toTurtle = "west", neighbors = { north = newChest() } }
    world[1] = bridge18
    world.bottom = nil
end)
expect("saved way: compressed", NET[C1] == 1)
expect("saved way: no test sends", not (bridge18.dirs.north or bridge18.dirs.east or bridge18.dirs.south))

-- 18c. A side bridge that can't reach the turtle at all: says so, and
-- falls back to the Interface on top.
local _, _, logs18c = run("rs bridge beside, out of reach", {}, function()
    files["/.compress_bridge_dir"] = nil
    NET = { [COBBLE] = 18 }
    world[1] = { bridge = true, items = {}, size = 0, network = NET }
    world.top = newInterface({ COBBLE }, NET)
    world.bottom = nil
end, { resultsTo = "Interface" })
local said18c = false
for _, l in ipairs(logs18c) do if l == "RS Bridge can't reach the turtle." then said18c = true end end
expect("out of reach: says so", said18c)
expect("out of reach: Interface still works", NET[C1] == 2)
files["/.compress_bridge_dir"] = nil

-- 19. Bridge, stopped holding inputs: they go back into the network.
run("rs bridge: leftovers on stop", {}, function()
    bridgeLayout({})
    give(COBBLE, 5); give(C1, 3)
end, { upTo = "4x" })
expect("stop: inputs back in the network", NET[COBBLE] == 5 and NET[C1] == 3)
expect("stop: turtle empty", next(tslots) == nil)

-- 19b. Bridge argument shapes. ATM10 ships Advanced Peripherals 0.8:
-- exportItem("@up", {name, count, toSlot from 1}). The mock above
-- throws "bad argument" for any other shape, like the real bridge.
local function callsOK(c, want)
    for _, call in ipairs(c.calls or {}) do
        local x, y = call[2], call[3]
        if want == "0.8" then
            if not (type(x) == "string" and x:sub(1, 1) == "@" and type(y) == "table") then return false end
        else
            if not (type(x) == "table" and type(y) == "string") then return false end
        end
    end
    return #(c.calls or {}) > 0
end
local b19
run("ap 0.8: bridge below", {}, function()
    bridgeLayout({ [COBBLE] = 27 })
    b19 = world.bottom
end)
expect("ap 0.8: 3 made", NET[C1] == 3 and NET[COBBLE] == 0)
expect("ap 0.8: every call is (\"@dir\", filter)", callsOK(b19, "0.8"))
expect("ap 0.8: way is @up", b19.calls[1][2] == "@up")

AP_VERSION = "0.7"
run("ap 0.7: bridge below", {}, function()
    bridgeLayout({ [COBBLE] = 6561 + 100, [DEEP] = 20, [STICK] = 7 })
    b19 = world.bottom
end, { upTo = "4x" })
expect("ap 0.7: 4x made", NET[C4] == 1 and NET[DEEP1] == 2)
expect("ap 0.7: other items left alone", NET[STICK] == 7)
-- The first call tries 0.8, gets "bad argument", then all are 0.7.
table.remove(b19.calls, 1)
expect("ap 0.7: every later call is (filter, dir)", callsOK(b19, "0.7"))
run("ap 0.7: bridge beside", {}, function()
    NET = { [COBBLE] = 18 }
    b19 = { bridge = true, items = {}, size = 0, network = NET, toTurtle = "east", neighbors = { north = newChest() } }
    world[3] = b19
    world.bottom = nil
end)
expect("ap 0.7: side bridge found the way", files["/.compress_bridge_dir"] == "east")
expect("ap 0.7: side bridge compressed", NET[C1] == 2)
AP_VERSION = nil

-- 19c. Austen's layout (2026-11-30): bridge on the LEFT, AP 0.8.
local north19 = newChest()
local _, _, logs19c = run("ap 0.8: bridge on the left", {}, function()
    NET = { [COBBLE] = 27, [DARK] = 9 }
    b19 = { bridge = true, items = {}, size = 0, network = NET, toTurtle = "east", neighbors = { north = north19 } }
    world[3] = b19
    world.bottom = nil
end)
expect("left bridge: found the way", files["/.compress_bridge_dir"] == "east")
expect("left bridge: compressed", NET[C1] == 3 and NET[DARK .. ""] == 0)
expect("left bridge: test item taken back", next(north19.items) == nil)
expect("left bridge: every call is 0.8 shape", callsOK(b19, "0.8"))
files["/.compress_bridge_dir"] = nil

-- 19d. A bridge error shows the call in short lines.
local _, _, logs19d = run("bridge error shown", {}, function()
    bridgeLayout({ [COBBLE] = 9 })
    world.bottom.fail = "Something broke"
end)
local text19 = table.concat(logs19d, "\n")
expect("error: names the call", text19:find(" call: exportItem", 1, true) ~= nil)
expect("error: names the way", text19:find(" way: up", 1, true) ~= nil)
expect("error: names the item", text19:find(" item: " .. COBBLE, 1, true) ~= nil)
expect("error: says why", text19:find(" says: Something broke", 1, true) ~= nil)
local long = false
for _, l in ipairs(logs19d) do if l:sub(1, 1) == " " and #l > 39 then long = true end end
expect("error: lines fit the screen", not long)

-- 19e. Austen (2026-12-01): always keep 64 singles in the network.
-- Only what's above 64 gets compressed.
local _, _, logs19e = run("keep 64: compress above it", {}, function()
    bridgeLayout({ [COBBLE] = 100, [DEEP] = 60 })
end, { keep = 64 }, 3)
expect("keep: 64 cobble left", NET[COBBLE] == 64 and NET[C1] == 4)
expect("keep: deepslate under 64 untouched", NET[DEEP] == 60 and (NET[DEEP1] or 0) == 0)
expect("keep: turtle empty", next(tslots) == nil)
local said19e = false
for _, l in ipairs(logs19e) do if l == "Keeps 64 singles in storage." then said19e = true end end
expect("keep: says so on start", said19e)

-- Singles run low: uncraft 1x blocks to refill to 64, no more.
uncrafts = 0
run("keep 64: refill from 1x", {}, function()
    bridgeLayout({ [COBBLE] = 10, [C1] = 10 })
end, { keep = 64 }, 3)
expect("refill: back to 64 cobble", NET[COBBLE] == 64)
expect("refill: used 6 of the 1x", NET[C1] == 4 and uncrafts == 6)
expect("refill: turtle empty", next(tslots) == nil)

-- No 1x left: a 2x becomes 9 1x, then 8 of those become cobble.
-- What's left (1 1x) is under 9, so nothing gets pressed back.
uncrafts = 0
local _, _, logs19f = run("keep 64: refill from 2x", {}, function()
    bridgeLayout({ [C2] = 1, [DEEP] = 64 })
end, { keep = 64, upTo = "4x" }, 4)
expect("refill 2x: 72 cobble", NET[COBBLE] == 72)
expect("refill 2x: 1 1x left, no 2x", NET[C1] == 1 and (NET[C2] or 0) == 0)
expect("refill 2x: 9 uncrafts, no loop", uncrafts == 9)
expect("refill 2x: full deepslate stack untouched", NET[DEEP] == 64)
local said19f = false
for _, l in ipairs(logs19f) do if l == "Refilling Cobblestone to 64." then said19f = true end end
expect("refill 2x: says so", said19f)

-- Nothing compressed to refill from: just waits, moves nothing.
run("keep 64: nothing to refill from", {}, function()
    bridgeLayout({ [COBBLE] = 20, [STICK] = 5 })
end, { keep = 64 }, 2)
expect("no refill: cobble untouched", NET[COBBLE] == 20 and NET[STICK] == 5)

-- keep=0 turns it off.
run("keep 0", {}, function() bridgeLayout({ [COBBLE] = 100 }) end, { keep = 0 })
expect("keep 0: all compressed", NET[C1] == 11 and NET[COBBLE] == 1)

-- 20. Austen's new layout: Interface above, a chest on the left that an
-- RS Importer drains, nothing below. The old saved choice ("interface",
-- from before Importer chests) is ignored.
local function importer(side, net, seen)
    return function()
        for k, v in pairs(world[side].items) do
            seen[v.name] = true
            net[v.name] = (net[v.name] or 0) + v.count
            world[side].items[k] = nil
        end
    end
end
local net20, seen20 = { [COBBLE] = 200 }, {}
local _, _, logs20 = run("importer chest beside, interface above", { [3] = true }, function()
    world.top = newInterface({ [1] = COBBLE }, net20)
    world.bottom = nil
    files["/.compress_output"] = "interface"
    exporter = importer(3, net20, seen20)
end, nil, 2)
expect("importer: 22 compressed into the network", net20[C1] == 22)
expect("importer: only results went to its chest", seen20[C1] and not seen20[COBBLE])
expect("importer: says chest on the left", logs20[1] == "Results go to the chest on the left")

-- 21. Bridge below plus a chest an RS Importer drains on the left: the
-- chest gets the results, the bridge brings the inputs.
local net21, seen21 = { [COBBLE] = 90 }, {}
run("bridge below, importer chest left", { [3] = true }, function()
    bridgeLayout(net21)
    exporter = importer(3, net21, seen21)
end)
expect("bridge + importer: 10 made", (net21[C1] or 0) + count(world[3].items, C1) == 10)
expect("bridge + importer: no inputs in its chest", not seen21[COBBLE] and count(world[3].items, COBBLE) == 0)

-- 22. Output chest side set: with a bridge below and two chests beside,
-- the named one gets results.
local net22 = { [COBBLE] = 18 }
run("output chest side set", { [1] = true, [3] = true }, function()
    world.bottom = { bridge = true, items = {}, size = 0, network = net22 }
end, { outputSide = "Left" })
expect("side set: results in the left chest", count(world[3].items, C1) == 2)
expect("side set: other chest untouched", next(world[1].items) == nil)
expect("side set: bridge fed it", (net22[COBBLE] or 0) == 0)

-- 23. Output chest side set to a side with no chest: clear error.
local ok23, res23 = run("output side with no chest", { top = true }, function() end, { outputSide = "Back" })
expect("no chest there errors", not ok23 and res23:find("no chest there", 1, true) ~= nil)

-- 24. Austen's screen (2026-11-30): only a chest in front, no Interface
-- seen, and "results in front" saved from the last run. The turtle no
-- longer guesses: it says what's missing and moves nothing.
local ok24, res24 = run("only a chest in front, old saved choice", { [0] = true }, function()
    world.bottom = nil
    files["/.compress_output"] = "v2:side:front"
    world[0].items[1] = { name = COBBLE, count = 20 }
end)
expect("front only: asks", not ok24 and res24:find("ONLY ONE CHEST: in front", 1, true) ~= nil)
expect("front only: cobble untouched", count(world[0].items, COBBLE) == 20)

-- 25. Saved setup: input top (an RS Interface), results left (a chest an
-- RS Importer drains). Used as saved, with no guessing.
local net25, seen25 = { [COBBLE] = 100 }, {}
local _, _, logs25 = run("saved setup: interface top, importer chest left", { [3] = true, [1] = true }, function()
    world.top = newInterface({ [1] = COBBLE }, net25)
    world.bottom = nil
    files["/.compress_setup"] = "input=top\noutput=left\n"
    exporter = importer(3, net25, seen25)
end, nil, 2)
expect("setup: 11 compressed", (net25[C1] or 0) + count(world[3].items, C1) == 11)
expect("setup: only results in the importer chest", seen25[C1] and not seen25[COBBLE])
expect("setup: right chest left alone", next(world[1].items) == nil)
local said25 = { using = false, top = false }
for _, l in ipairs(logs25) do
    if l == "Using your saved setup." then said25.using = true end
    if l == "Top: RS Interface" then said25.top = true end
end
expect("setup: says it uses the saved setup", said25.using)
expect("setup: lists what it sees", said25.top)

-- 26. Saved setup, but the Interface on top is gone: a plain message.
local ok26, res26 = run("saved setup, nothing on top", { [3] = true }, function()
    world.bottom = nil
    files["/.compress_setup"] = "input=top\noutput=left\n"
end)
expect("setup: says no input on top", not ok26 and res26:find("NO INPUT ON TOP", 1, true) ~= nil)
files["/.compress_setup"] = nil

-- 27. "compressor setup" asks and saves. Wrong answers are asked again.
reset({ [3] = true })
world.top = newInterface({}, {})
world.bottom = nil
local answers = { "bottom", "top", "top", "dirt", "left" }
local shown = {}
read = function() return table.remove(answers, 1) end
write = function() end
local realPrint2 = print
print = function(t) shown[#shown + 1] = tostring(t) end
local okS = pcall(assert(realLoadfile(JOB_FILE)), "setup")
print = realPrint2
expect("setup ran", okS)
expect("setup saved", files["/.compress_setup"] == "input=top\noutput=left\n")
expect("setup used every answer", #answers == 0)
local sawTop = false
for _, l in ipairs(shown) do if l == "  Top: RS Interface" then sawTop = true end end
expect("setup lists the sides", sawTop)
local okA = pcall(assert(realLoadfile(JOB_FILE)), "auto")
expect("auto clears setup", okA and files["/.compress_setup"] == nil)

-- 28. Darkstone (Forbidden & Arcanus) through the bridge, up to 2x.
run("darkstone via bridge", {}, function()
    bridgeLayout({ [DARK] = 81 + 5 })
end, { upTo = "2x" })
expect("darkstone: one 2x", NET[DARK2] == 1 and (NET[DARK1] or 0) == 0 and NET[DARK] == 5)

-- 29. Many kinds in one chest: each is compressed, nothing mixes up or
-- gets lost, and the strangers stay put.
run("many kinds from one chest", { [0] = true, top = true }, function()
    local kinds = { COBBLE, DEEP, DARK, SOIL, SAND }
    for i, k in ipairs(kinds) do world[0].items[i] = { name = k, count = 18 } end
    world[0].items[6] = { name = STICK, count = 5 }
    world[0].items[7] = { name = DIAMOND, count = 2 }
end, nil, 2)
expect("many: all five compressed twice",
    out(C1) == 2 and out(DEEP1) == 2 and out(DARK1) == 2 and out(SOIL1) == 2 and out(SAND1) == 2)
expect("many: strangers stay in the chest", count(world[0].items, STICK) == 5 and count(world[0].items, DIAMOND) == 2)

-- 30. "compressor choose": only cobble. Darkstone in the network is left.
reset({})
answers = { "cobble" }
print = function() end
local okC = pcall(assert(realLoadfile(JOB_FILE)), "choose")
print = realPrint2
expect("choose ran", okC and files["/.compress_blocks"] == "cobble")
local _, _, logs30 = run("only cobble chosen", {}, function()
    bridgeLayout({ [COBBLE] = 18, [DEEP] = 18, [DARK] = 18 })
end)
expect("choose: cobble and cobbled deepslate done", NET[C1] == 2 and NET[DEEP1] == 2)
expect("choose: darkstone left alone", NET[DARK] == 18 and (NET[DARK1] or 0) == 0)
expect("choose: says what's picked", logs30[1] == "Only: cobble")
answers = { "all" }
print = function() end
pcall(assert(realLoadfile(JOB_FILE)), "choose")
print = realPrint2
expect("choose all clears it", files["/.compress_blocks"] == nil)

-- 31. Setup with an RS Bridge below: one answer, then it uses the bridge.
reset({})
bridgeLayout({ [COBBLE] = 27 })
answers = { "y" }
print = function() end
local okB = pcall(assert(realLoadfile(JOB_FILE)), "setup")
print = realPrint2
expect("setup bridge saved", okB and files["/.compress_setup"] == "input=bridge\noutput=bridge\n")
run("saved setup: bridge", {}, function() bridgeLayout({ [COBBLE] = 27 }) end)
expect("setup bridge: 3 made", NET[C1] == 3)
local ok31, res31 = run("saved bridge setup, bridge gone", {}, function() world.bottom = newChest() end)
expect("setup bridge gone: says so", not ok31 and res31:find("NO RS BRIDGE.", 1, true) ~= nil)
files["/.compress_setup"] = nil

-- 15. No chest below / no crafting table.
reset({})
world.bottom = nil
local ok15, res15 = pcall(loadJob().run, { recipe = "Every recipe", wait = 5 }, {})
expect("no chest anywhere errors", not ok15 and res15:find("NOWHERE FOR RESULTS", 1, true) ~= nil)
turtle.craft = nil
local ok16, res16 = pcall(loadJob().run, { recipe = "Every recipe", wait = 5 }, {})
expect("no crafting table errors", not ok16 and res16:find("crafting table", 1, true) ~= nil)

print(("%d passed, %d failed"):format(pass, fail))
if fail > 0 then error("failures", 0) end
