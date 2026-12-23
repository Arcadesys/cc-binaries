-- Machines that touch the RS Bridge, run with plain Lua from the mek-processor folder:
--   lua5.4 tests/touch.lua
-- A stricter pretend world than build.lua's, after the source of what All the Mods 10
-- ships (Mekanism 10.7.19, Advanced Peripherals 0.8.2a):
--   * a Mekanism machine reached by its network name is read-only: nothing moves
--   * "@east" reaches the machine on that side of the bridge, through the face it
--     touches, and only as that face is set (INPUT_OUTPUT, EXTRA, NONE...)
--   * a machine has ONE chemical tank; the wrong chemical, or ingredients that don't go
--     with what is in it, are refused; ingredients can't be taken back out
--   * every item takes 10 seconds in one of a basic factory's three slots
-- Then it makes a whole Ultimate Induction Cell, with a crafting turtle (that knows
-- only the Autocrafter's induction set) doing the grid recipes.
package.path = './?.lua;' .. package.path
local engine = require('engine')
local build = require('build')
build.setup(engine)
local count = 0
local function check(v, msg) count = count + 1; assert(v, msg) end
local function eq(a, b, msg) check(a == b, (msg or '') .. ': expected ' .. tostring(b) .. ', got ' .. tostring(a)) end
local book = build.load('recipes.lua')

local tagged = {}
local function allows(ing, item)
    if ing:sub(1, 1) ~= '#' then return ing == item end
    local set = tagged[ing]
    if not set then
        set = {}
        for _, n in ipairs(book.tags[ing:sub(2)] or {}) do set[n] = true end
        tagged[ing] = set
    end
    return set[item] == true
end
local function chemOf(item)
    for ch, list in pairs(book.chem) do
        for _, pv in ipairs(list) do if allows(pv[1], item) then return ch, pv[2] end end
    end
end

local OPP = { north = 'SOUTH', south = 'NORTH', east = 'WEST', west = 'EAST', up = 'DOWN', down = 'UP' }
local AIR = { name = 'minecraft:air', count = 0 }

local function world(store)
    local w = { store = store, at = {}, P = {}, machines = {}, dumps = 0 }
    -- process, the way it faces, and where on the bridge it sits (nil: not touching).
    function w.add(process, facing, dir, opts)
        opts = opts or {}
        local m = { process = process, facing = facing, sides = {}, slots = { {}, {}, {} }, chem = { amount = 0 }, extra = {}, public = not opts.private }
        for _, s in ipairs({ 'FRONT', 'LEFT', 'BACK', 'RIGHT', 'TOP', 'BOTTOM' }) do m.sides[s] = 'INPUT' end
        m.sides.RIGHT, m.sides.BOTTOM, m.sides.BACK = 'OUTPUT', 'EXTRA', 'ENERGY'
        m.recipes = {}
        for _, r in ipairs(book.recipes) do if r.v == process then m.recipes[#m.recipes + 1] = r end end
        local function recipe(item)
            for _, r in ipairs(m.recipes) do
                if allows(r.i[1][1], item) and (m.chem.amount == 0 or not r.ch or r.ch == m.chem.name) then return r end
            end
        end
        function m.insert(item, n, mode)
            local moved = 0
            if mode == 'INPUT' or mode == 'INPUT_OUTPUT' then
                if not recipe(item) then return 0 end
                for _, s in ipairs(m.slots) do
                    if not s.name or s.name == item then
                        local k = math.min(n - moved, 64 - (s.count or 0))
                        if k > 0 then s.name, s.count, moved = item, (s.count or 0) + k, moved + k end
                    end
                end
            elseif mode == 'EXTRA' then
                local ch = chemOf(item)
                local used = false
                for _, r in ipairs(m.recipes) do if r.ch == ch then used = true end end
                if not ch or not used or (m.chem.amount > 0 and m.chem.name ~= ch) then return 0 end
                if m.extra.name and m.extra.name ~= item then return 0 end
                moved = math.min(n, 64 - (m.extra.count or 0))
                m.extra = { name = item, count = (m.extra.count or 0) + moved }
            end
            return moved
        end
        function m.extract(item, n, mode)
            local got = 0
            if mode ~= 'OUTPUT' and mode ~= 'INPUT_OUTPUT' then return 0 end
            for _, s in ipairs(m.slots) do
                if s.out == item then
                    local k = math.min(n - got, s.made); s.made, got = s.made - k, got + k
                    if s.made == 0 then s.out = nil end
                end
            end
            return got
        end
        function m.tick() -- one second
            if m.extra.name then
                local ch, per = chemOf(m.extra.name)
                while m.extra.count > 0 and (m.chem.amount == 0 or m.chem.name == ch) and m.chem.amount + per <= 3000 do
                    m.chem = { name = ch, amount = m.chem.amount + per }; m.extra.count = m.extra.count - 1
                end
                if m.extra.count == 0 then m.extra = {} end
            end
            if m.sort then
                -- Auto-sort: the same item spread evenly over the slots.
                local item, total, same = nil, 0, true
                for _, s in ipairs(m.slots) do
                    if s.name then if item and item ~= s.name then same = false end; item = item or s.name; total = total + s.count end
                end
                if item and same then
                    for i, s in ipairs(m.slots) do
                        local k = math.floor(total / #m.slots) + (i <= total % #m.slots and 1 or 0)
                        s.name, s.count = k > 0 and item or nil, k > 0 and k or nil
                    end
                end
            end
            for _, s in ipairs(m.slots) do
                local r = s.name and recipe(s.name)
                if r and s.count >= r.i[1][2] and (not r.ch or m.chem.amount >= r.ca) and (not s.out or s.out == r.o) then
                    s.t = (s.t or 0) + 1
                    if s.t >= 10 then
                        s.t, s.count = 0, s.count - r.i[1][2]
                        if s.count == 0 then s.name, s.count = nil, nil end
                        if r.ch then m.chem.amount = m.chem.amount - r.ca end
                        s.out, s.made = r.o, (s.made or 0) + r.n
                    end
                else s.t = 0 end
            end
        end
        local function setter() if not m.public then error('Setter not available due to machine security not being public.', 0) end end
        m.p = {
            getDirection = function() return m.facing end,
            getMode = function(t, s) assert(t == 'ITEM' and m.sides[s]); return m.sides[s] end,
            setMode = function(t, s, mode) setter(); assert(t == 'ITEM' and m.sides[s]); m.sides[s] = mode end,
            setAutoSort = function(on) setter(); m.sort = on end,
            getTicksRequired = function() return 200 end,
            getInput = function(i)
                if type(i) ~= 'number' or not m.slots[i + 1] then error('Process index out of bounds', 0) end
                local s = m.slots[i + 1]; return s.name and { name = s.name, count = s.count } or AIR
            end,
            getOutput = function(i)
                if type(i) ~= 'number' or not m.slots[i + 1] then error('Process index out of bounds', 0) end
                local s = m.slots[i + 1]; return s.out and { name = s.out, count = s.made } or AIR
            end,
        }
        if process == 'infusing' then
            m.p.getChemical = function() return { name = m.chem.amount > 0 and m.chem.name or 'mekanism:empty', amount = m.chem.amount } end
            m.p.getChemicalItem = function() return m.extra.name and { name = m.extra.name, count = m.extra.count } or AIR end
            m.p.dumpChemical = function() setter(); w.dumps = w.dumps + 1; m.chem = { amount = 0 } end
        end
        local name = 'basic' .. process:gsub('^%l', string.upper) .. 'Factory_' .. #w.machines
        m.name = name
        w.machines[#w.machines + 1], w.P[name] = m, m
        if dir then w.at[dir] = m end
        return m
    end
    local function face(target)
        if target:sub(1, 1) ~= '@' then return nil end
        local m = w.at[target:sub(2)]
        if not m then return nil end
        local side = engine.relativeSide(m.facing, OPP[target:sub(2)])
        if m.sides[side] == 'NONE' then return nil end
        return m, m.sides[side]
    end
    local bridge = {}
    function bridge.getItems()
        local list = {}
        for name, n in pairs(w.store) do if n > 0 then list[#list + 1] = { name = name, count = n, displayName = name } end end
        return list
    end
    function bridge.exportItem(target, f)
        if type(target) ~= 'string' then error('bad argument #1 (string expected, got table)', 0) end
        if w.P[target] then return 0 end -- by name: Mekanism is read-only from no side
        local m, mode = face(target)
        if not m then return nil, 'INVENTORY_NOT_FOUND' end
        local n = m.insert(f.name, math.min(f.count, w.store[f.name] or 0), mode)
        w.store[f.name] = (w.store[f.name] or 0) - n
        return n
    end
    function bridge.importItem(target, f)
        if type(target) ~= 'string' then error('bad argument #1 (string expected, got table)', 0) end
        if w.P[target] then return 0 end
        local m, mode = face(target)
        if not m then return nil, 'INVENTORY_NOT_FOUND' end
        local n = m.extract(f.name, f.count, mode)
        w.store[f.name] = (w.store[f.name] or 0) + n
        return n
    end
    w.bridge = bridge
    w.api = {
        getNames = function() local l = { 'rs_bridge_0' }; for k in pairs(w.P) do l[#l + 1] = k end; return l end,
        getType = function(n) if n == 'rs_bridge_0' then return 'rs_bridge' end return (n:gsub('_%d+$', '')) end,
        wrap = function(n) if n == 'rs_bridge_0' then return bridge end return w.P[n] and w.P[n].p end,
    }
    return w
end

-- Which side is which, against Mekanism's RelativeSide.fromDirections.
eq(engine.relativeSide('NORTH', 'NORTH'), 'FRONT'); eq(engine.relativeSide('NORTH', 'SOUTH'), 'BACK')
eq(engine.relativeSide('NORTH', 'EAST'), 'LEFT'); eq(engine.relativeSide('NORTH', 'WEST'), 'RIGHT')
eq(engine.relativeSide('EAST', 'NORTH'), 'RIGHT'); eq(engine.relativeSide('WEST', 'DOWN'), 'BOTTOM')

-- Finding what touches the bridge, whichever way each machine faces.
do
    local w = world({})
    local a, b = w.add('infusing', 'NORTH', 'east'), w.add('enriching', 'WEST', 'up')
    local c, d = w.add('smelting', 'SOUTH', nil), w.add('crushing', 'EAST', 'south')
    local found = engine.discover(w.api)
    local links, locked = engine.link(found, w.api.wrap)
    eq(links[a.name].dir, 'east', 'Infuser east'); eq(links[b.name].dir, 'up', 'Enricher above')
    eq(links[d.name].dir, 'south', 'Crusher south'); eq(links[c.name], nil, 'Smelter is only wired')
    eq(next(locked), nil, 'All public'); eq(a.sides[links[a.name].side], 'INPUT_OUTPUT', 'Its face is open both ways')
    eq(a.sides.TOP, 'INPUT', 'Other faces untouched'); check(a.sort, 'Auto-sort on')
    local mover = engine.mover(w.bridge, nil, links)
    local un = engine.unreached(found, mover, w.api.wrap)
    eq(#un, 1, 'One can not be reached'); eq(un[1].label, 'SMELT', 'and it is named')
    -- Kept between looks, dropped when the machine goes.
    w.P[b.name] = nil
    local again = engine.link(engine.discover(w.api), w.api.wrap, links)
    eq(again[a.name], links[a.name], 'Same link kept'); eq(again[b.name], nil, 'Gone machine forgotten')
    local p = world({}); local l = p.add('infusing', 'NORTH', 'east', { private = true })
    local _, lock = engine.link(engine.discover(p.api), p.api.wrap)
    check(lock[l.name], 'A private machine is named')
end

-- The Autocrafter's induction set, as recipes a turtle can craft.
local turtleSet = {}
do
    local f = assert(io.open('../cc-turtleos/turtleos/autocraft_presets.json')); local text = f:read('a'); f:close()
    local set = text:match('"induction": (%b{})')
    for line in set:gmatch('\n%s*({"name".-})%s*,?%f[\n]') do turtleSet[line:match('"makes":"([^"]+)"')] = true end
    local n = 0; for _ in pairs(turtleSet) do n = n + 1 end
    eq(n, 10, 'Ten turtle recipes')
end

local function run(w, seconds, target, craft)
    local found = engine.discover(w.api)
    local mover = engine.mover(w.bridge, nil, (engine.link(found, w.api.wrap)))
    local minIn, mem, memory, feeds = build.minIn(book), {}, { refuse = {}, seen = {} }, {}
    local orders = { { item = target, target = 1 } }
    for t = 0, seconds, 5 do
        local snap = engine.snapshot(w.bridge)
        engine.round({ patterns = {}, factories = found.factories, mover = mover, snap = snap, batch = 16, wrap = w.api.wrap,
            minIn = minIn, feeds = feeds, memory = memory })
        local s = { book = book, orders = orders, memory = mem, snap = snap, factories = found.factories, furnaces = {},
            mover = mover, batch = 16, crafters = {}, wrap = w.api.wrap, clock = function() return t end, reserve = {}, feeds = {} }
        build.round(s)
        feeds = s.feeds
        if orders[1].done then return t, orders[1] end
        if craft then craft(w) end
        for _, m in ipairs(w.machines) do for _ = 1, 5 do m.tick() end end
    end
    return nil, orders[1]
end

-- The whole cell, from raw materials, on four basic factories round one bridge.
local need = { ['minecraft:redstone'] = 3000, ['minecraft:gold_ingot'] = 1702, ['minecraft:copper_ingot'] = 1300,
    ['minecraft:iron_ingot'] = 540, ['minecraft:sand'] = 360, ['mekanism:ingot_osmium'] = 127, ['mekanism:dust_lithium'] = 256,
    ['minecraft:coal'] = 128, ['minecraft:diamond'] = 16, ['minecraft:obsidian'] = 4 }
do
    local w = world({})
    for k, v in pairs(need) do w.store[k] = v end
    w.add('infusing', 'NORTH', 'east'); w.add('enriching', 'SOUTH', 'west'); w.add('smelting', 'EAST', 'south'); w.add('crushing', 'WEST', 'up')
    local made = {}
    -- A turtle making only what the goal still needs (autocraft.lua does this sum
    -- itself; tests/autocraft_mock.lua checks it).
    local function craft(world_)
        local snap = engine.snapshot(world_.bridge)
        local plan = build.plan({ book = book, snap = snap }, 'mekanism:ultimate_induction_cell', 1)
        for _, s in ipairs(plan.steps) do
            if turtleSet[s.item] and s.recipe.v == 'crafting' then
                local runs = math.min(8, s.runs)
                local list = build.perRun(s)
                for _, p in ipairs(list) do runs = math.min(runs, math.floor((world_.store[p[1]] or 0) / p[2])) end
                if runs > 0 then
                    for _, p in ipairs(list) do world_.store[p[1]] = world_.store[p[1]] - runs * p[2] end
                    world_.store[s.item] = (world_.store[s.item] or 0) + runs * s.recipe.n
                    made[s.item] = (made[s.item] or 0) + runs * s.recipe.n
                end
            end
        end
    end
    local t, order = run(w, 6 * 3600, 'mekanism:ultimate_induction_cell', craft)
    if not t then
        for k, v in pairs(w.store) do if v > 0 then print(k, v) end end
        for _, m in ipairs(w.machines) do print(m.name, m.chem.name, m.chem.amount, m.extra.name, m.slots[1].name, m.slots[1].count, m.slots[1].out) end
        for _, m in ipairs(order.missing) do print('missing', m[1], m[2]) end
    end
    check(t, 'The Ultimate Induction Cell gets made: ' .. tostring(order.status) .. ' ' .. tostring(order.why))
    eq(made['mekanism:basic_induction_cell'], 64, '64 basic cells'); eq(made['mekanism:energy_tablet'], 564, '564 energy tablets')
    eq(w.store['mekanism:dust_lithium'], 0, 'All 256 lithium used')
    check(w.dumps > 0, 'Left-over chemicals were cleared for the next one')
    print(('ultimate induction cell: %d minutes on basic factories, %d dumps'):format(math.floor(t / 60), w.dumps))
    for k, v in pairs(need) do print(('  used %d of %d %s'):format(math.floor(v - w.store[k]), v, k)) end
end

-- Only wired, not touching: it says so instead of waiting for ever.
do
    local w = world({ ['minecraft:copper_ingot'] = 64, ['minecraft:redstone'] = 64, ['mekanism:enriched_redstone'] = 8 })
    local inf = w.add('infusing', 'NORTH', nil)
    local found = engine.discover(w.api)
    local mover = engine.mover(w.bridge, nil, {})
    local s = { book = book, orders = { { item = 'mekanism:alloy_infused', target = 8 } }, memory = {}, snap = engine.snapshot(w.bridge),
        factories = found.factories, furnaces = {}, mover = mover, crafters = {}, wrap = w.api.wrap, reserve = {}, feeds = {}, unreached = { [inf.name] = true } }
    build.round(s)
    eq(s.orders[1].status, 'STUCK', 'Stuck'); eq(s.orders[1].why, 'PUT INFUSE AGAINST THE RS BRIDGE', 'and why')
end

print(count .. ' checks passed')
