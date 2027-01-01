-- Every item into the right slot, run with plain Lua from the mek-processor folder:
--   lua5.4 tests/slots.lua
-- A stricter pretend world than build.lua's, after the source of what All the Mods 10
-- ships (Mekanism 10.7.19, Advanced Peripherals 0.8.2a):
--   * the bridge opens a Mekanism machine from the inside: an item with no slot number
--     goes into the first slot that takes it, and OUTPUT slots take anything
--   * a machine has ONE chemical tank; the wrong chemical, or ingredients that don't go
--     with what is in it, are refused
--   * a slot stops while its output slot holds something else
--   * every item takes 10 seconds in one of a basic factory's three slots
-- Then it makes a whole Ultimate Induction Cell, with a crafting turtle (that knows
-- only the Autocrafter's induction set) doing the grid recipes, and two Ultimate
-- Induction Providers the same way.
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

local AIR = { name = 'minecraft:air', count = 0 }

local function world(store)
    local w = { store = store, P = {}, machines = {}, dumps = 0, wrong = 0 }
    function w.add(process, opts)
        opts = opts or {}
        local m = { process = process, slots = { {}, {}, {} }, chem = { amount = 0 }, extra = {}, public = not opts.private }
        m.recipes = {}
        for _, r in ipairs(book.recipes) do if r.v == process then m.recipes[#m.recipes + 1] = r end end
        local function recipe(item)
            for _, r in ipairs(m.recipes) do
                if allows(r.i[1][1], item) and (m.chem.amount == 0 or not r.ch or r.ch == m.chem.name) then return r end
            end
        end
        -- Slots from 1: input, output, input, output, input, output, chemical, energy.
        local function put(slot, item, n)
            local s = m.slots[math.ceil(slot / 2)]
            if slot <= 6 and slot % 2 == 1 then
                if not recipe(item) or (s.out and s.out ~= recipe(item).o) or (s.name and s.name ~= item) then return 0 end
                local k = math.min(n, 64 - (s.count or 0))
                if k > 0 then s.name, s.count = item, (s.count or 0) + k end
                return k
            elseif slot <= 6 then
                if s.out and s.out ~= item then return 0 end
                local k = math.min(n, 64 - (s.made or 0))
                if k > 0 then s.out, s.made = item, (s.made or 0) + k; w.wrong = w.wrong + k end
                return k
            elseif slot == 7 and process == 'infusing' then
                local ch, used = chemOf(item), false
                for _, r in ipairs(m.recipes) do if r.ch == ch then used = true end end
                if not ch or not used or (m.chem.amount > 0 and m.chem.name ~= ch) then return 0 end
                if m.extra.name and m.extra.name ~= item then return 0 end
                local k = math.min(n, 64 - (m.extra.count or 0))
                m.extra = { name = item, count = (m.extra.count or 0) + k }
                return k
            end
            return 0
        end
        function m.insert(item, n, slot)
            if slot then return put(slot, item, n) end
            local moved = 0
            for i = 1, 8 do moved = moved + put(i, item, n - moved) end
            return moved
        end
        function m.extract(item, n, slot)
            local got = 0
            for i = slot or 1, slot or 6 do
                local s = m.slots[math.ceil(i / 2)]
                local what, many = 'name', 'count'
                if i % 2 == 0 then what, many = 'out', 'made' end
                if s and s[what] == item then
                    local k = math.min(n - got, s[many]); s[many], got = s[many] - k, got + k
                    if s[many] == 0 then s[what], s[many] = nil, nil end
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
        return m
    end
    local bridge = {}
    function bridge.getItems()
        local list = {}
        for name, n in pairs(w.store) do if n > 0 then list[#list + 1] = { name = name, count = n, displayName = name } end end
        return list
    end
    function bridge.exportItem(target, f)
        if type(target) ~= 'string' then error('bad argument #1 (string expected, got table)', 0) end
        local m = w.P[target]
        if not m then return nil, 'INVENTORY_NOT_FOUND' end
        local n = m.insert(f.name, math.min(f.count, w.store[f.name] or 0), f.toSlot)
        w.store[f.name] = (w.store[f.name] or 0) - n
        return n
    end
    function bridge.importItem(target, f)
        if type(target) ~= 'string' then error('bad argument #1 (string expected, got table)', 0) end
        local m = w.P[target]
        if not m then return nil, 'INVENTORY_NOT_FOUND' end
        local n = m.extract(f.name, f.count, f.fromSlot)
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

-- Slot numbers, against Mekanism's own order.
do
    local s = engine.slots('smelting', 'basicSmeltingFactory_0')
    eq(table.concat(s.input, ' '), '1 3 5', 'Inputs'); eq(table.concat(s.output, ' '), '2 4 6', 'Outputs'); eq(s.extra, nil, 'No chemical')
    s = engine.slots('infusing', 'mekanism:ultimate_infusing_factory_3')
    eq(#s.input, 9, 'Nine processes'); eq(s.input[9], 17, 'Last input'); eq(s.extra, 19, 'Chemical slot')
    s = engine.slots('sawing', 'eliteSawingFactory_1')
    eq(table.concat(s.input, ' '), '1 4 7 10 13 16 19', 'Saw inputs'); eq(s.second[1], 3, 'Second output')
    s = engine.slots('infusing', 'metallurgicInfuser_0')
    eq(s.extra, 1, 'Infuser: chemical first'); eq(s.input[1], 2, 'then the ingredient'); eq(s.output[1], 3, 'then the output')
end

-- What Austen saw: iron ingots in the output slots. A smelter won't take an iron
-- ingot, so without a slot number the bridge drops it into the output.
do
    local w = world({ ['minecraft:iron_ingot'] = 100, ['minecraft:sand'] = 40 })
    local m = w.add('smelting')
    engine.mover(w.bridge).send('minecraft:iron_ingot', 16, m.name)
    eq(m.slots[1].out, 'minecraft:iron_ingot', 'The old way: iron in the output'); eq(w.wrong, 16, 'all of it')
    local found = engine.discover(w.api)
    local mover = engine.mover(w.bridge, nil, engine.layouts(found, w.api))
    check(m.sort, 'Auto-sort on')
    local function round(patterns)
        engine.round({ patterns = patterns, factories = found.factories, mover = mover, snap = engine.snapshot(w.bridge), batch = 16, wrap = w.api.wrap })
    end
    local iron = engine.check({ item = 'minecraft:iron_ingot', process = 'smelting' })
    local sand = engine.check({ item = 'minecraft:sand', process = 'smelting' })
    round({ iron })
    eq(w.wrong, 16, 'Now nothing goes into the output'); eq(iron.moved, 0, 'the smelter just refuses it')
    eq(w.store['minecraft:iron_ingot'], 100, 'and what was stuck there is back in storage')
    round({ sand }); eq(sand.moved, 16, 'Sand still goes in'); eq(w.wrong, 16, 'only into the inputs')
    -- Taking results leaves the same item in an input alone.
    m.slots = { { name = 'minecraft:iron_ingot', count = 5, out = 'minecraft:iron_ingot', made = 7 }, {}, {} }
    round({}); eq(m.slots[1].count, 5, 'Input left alone'); eq(m.slots[1].out, nil, 'Output emptied')
end

-- The Autocrafter's induction sets, as recipes a turtle can craft.
local function turtleRecipes(name)
    local turtleSet = {}
    local f = assert(io.open('../cc-turtleos/turtleos/autocraft_presets.json')); local text = f:read('a'); f:close()
    local set = text:match('"' .. name .. '": (%b{})')
    for line in set:gmatch('\n%s*({"name".-})%s*,?%f[\n]') do turtleSet[line:match('"makes":"([^"]+)"')] = true end
    local n = 0; for _ in pairs(turtleSet) do n = n + 1 end
    eq(n, 10, 'Ten turtle recipes')
    return turtleSet
end

local function run(w, seconds, target, craft, want)
    local found = engine.discover(w.api)
    local mover = engine.mover(w.bridge, nil, engine.layouts(found, w.api))
    local minIn, mem, memory, feeds = build.minIn(book), {}, { refuse = {}, seen = {} }, {}
    local orders = { { item = target, target = want or 1 } }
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

local function turtle(turtleSet, target, want, made)
    -- A turtle making only what the goal still needs (autocraft.lua does this sum
    -- itself; tests/autocraft_mock.lua checks it).
    return function(world_)
        local snap = engine.snapshot(world_.bridge)
        local plan = build.plan({ book = book, snap = snap }, target, want)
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
end

-- The whole cell, from raw materials, on four basic factories.
local need = { ['minecraft:redstone'] = 3000, ['minecraft:gold_ingot'] = 1702, ['minecraft:copper_ingot'] = 1300,
    ['minecraft:iron_ingot'] = 540, ['minecraft:sand'] = 360, ['mekanism:ingot_osmium'] = 127, ['mekanism:dust_lithium'] = 256,
    ['minecraft:coal'] = 128, ['minecraft:diamond'] = 16, ['minecraft:obsidian'] = 4 }
do
    local w = world({})
    for k, v in pairs(need) do w.store[k] = v end
    w.add('infusing'); w.add('enriching'); w.add('smelting'); w.add('crushing')
    local made = {}
    local craft = turtle(turtleRecipes('induction'), 'mekanism:ultimate_induction_cell', 1, made)
    local t, order = run(w, 6 * 3600, 'mekanism:ultimate_induction_cell', craft)
    if not t then
        for k, v in pairs(w.store) do if v > 0 then print(k, v) end end
        for _, m in ipairs(w.machines) do print(m.name, m.chem.name, m.chem.amount, m.extra.name, m.slots[1].name, m.slots[1].count, m.slots[1].out) end
        for _, m in ipairs(order.missing) do print('missing', m[1], m[2]) end
    end
    check(t, 'The Ultimate Induction Cell gets made: ' .. tostring(order.status) .. ' ' .. tostring(order.why))
    eq(made['mekanism:basic_induction_cell'], 64, '64 basic cells'); eq(made['mekanism:energy_tablet'], 564, '564 energy tablets')
    eq(w.store['mekanism:dust_lithium'], 0, 'All 256 lithium used')
    eq(w.wrong, 0, 'Nothing was ever put into an output slot')
    check(w.dumps > 0, 'Left-over chemicals were cleared for the next one')
    print(('ultimate induction cell: %d minutes on basic factories, %d dumps'):format(math.floor(t / 60), w.dumps))
    for k, v in pairs(need) do print(('  used %d of %d %s'):format(math.floor(v - w.store[k]), v, k)) end
end

-- Two Ultimate Induction Providers (one creative flight unit), circuits and all.
do
    local w = world({})
    for _, n in ipairs({ 'minecraft:redstone', 'minecraft:gold_ingot', 'minecraft:copper_ingot', 'minecraft:iron_ingot', 'minecraft:sand',
        'mekanism:ingot_osmium', 'minecraft:coal', 'minecraft:diamond', 'minecraft:obsidian' }) do w.store[n] = 10000 end
    w.store['mekanism:dust_lithium'] = 512
    w.add('infusing'); w.add('enriching'); w.add('smelting'); w.add('crushing')
    local made, target = {}, 'mekanism:ultimate_induction_provider'
    local t, order = run(w, 24 * 3600, target, turtle(turtleRecipes('provider'), target, 2, made), 2)
    check(t, 'Two Ultimate Induction Providers get made: ' .. tostring(order.status) .. ' ' .. tostring(order.why))
    eq(w.store[target], 2, 'Two of them'); eq(made['mekanism:basic_induction_provider'], 128, '128 basic providers')
    eq(w.store['mekanism:dust_lithium'], 0, 'All 512 lithium used'); eq(w.wrong, 0, 'Nothing was ever put into an output slot')
    print(('two ultimate induction providers: %d minutes on basic factories'):format(math.floor(t / 60)))
    for k, v in pairs(w.store) do if v > 5000 then print(('  used %d %s'):format(math.floor(10000 - v), k)) end end
end

-- A private machine with the wrong chemical in it: it says what to do.
do
    local w = world({ ['minecraft:iron_ingot'] = 64, ['minecraft:redstone'] = 64, ['mekanism:enriched_redstone'] = 8, ['minecraft:copper_ingot'] = 64 })
    local inf = w.add('infusing', { private = true })
    inf.chem = { name = 'mekanism:carbon', amount = 10 }
    local found = engine.discover(w.api)
    local s = { book = book, orders = { { item = 'mekanism:alloy_infused', target = 8 } }, memory = {}, snap = engine.snapshot(w.bridge),
        factories = found.factories, furnaces = {}, mover = engine.mover(w.bridge, nil, engine.layouts(found, w.api)), crafters = {}, wrap = w.api.wrap, reserve = {}, feeds = {} }
    build.round(s)
    eq(s.orders[1].status, 'STUCK', 'Stuck'); eq(s.orders[1].why, 'SET THE MACHINES TO PUBLIC', 'and why')
end

-- Raw ore enriches 3 at a time: no single one may be left in an Enriching Factory.
-- opts.item, opts.store, opts.tags (what storage says about it), opts.start (piles
-- already in the slots), opts.sort (the factory's auto-sort works), opts.rounds.
local function enrich(opts)
    local item = opts.item
    -- The pretend factory knows the recipe; the program's book doesn't list the item.
    tagged['#c:raw_materials/osmium'] = nil
    local tag = book.tags['c:raw_materials/osmium']
    book.tags['c:raw_materials/osmium'] = { 'mekanism:raw_osmium', item }
    local w = world({ [item] = opts.store })
    local m = w.add('enriching', { private = not opts.sort })
    eq(allows('#c:raw_materials/osmium', item), true, 'The factory takes it')
    book.tags['c:raw_materials/osmium'] = tag
    for i, n in pairs(opts.start or {}) do m.slots[i] = { name = item, count = n } end
    local found = engine.discover(w.api)
    local layouts = engine.layouts(found, w.api)
    local pat = engine.check({ item = item, process = 'enriching' })
    local minIn, memory, single = build.minIn(book), {}, 0
    for round = 1, opts.rounds or 400 do
        local snap = engine.snapshot(w.bridge)
        if opts.tags and snap.counts[item] then for _, t in ipairs(opts.tags) do snap.tags[t] = { item } end end
        engine.round({ patterns = { pat }, factories = found.factories, wrap = w.api.wrap, memory = memory, batch = opts.batch,
            mover = engine.mover(w.bridge, nil, layouts), snap = snap, minIn = minIn })
        single = 0
        for _, s in ipairs(m.slots) do if (s.count or 0) % 3 > 0 then single = single + 1 end end
        if opts.each then opts.each(m, single, round) end
        for _ = 1, 5 do m.tick() end
    end
    local inside = 0
    for _, s in ipairs(m.slots) do inside = inside + (s.count or 0) end
    return w, inside, single
end
do
    -- Slots fill up while storage has plenty: 63, never 64.
    enrich({ item = 'mekanism:raw_osmium', store = 5000, rounds = 60, batch = 64, each = function(m, single, round)
        eq(single, 0, 'Whole recipes only, round ' .. round)
        for _, s in ipairs(m.slots) do check((s.count or 0) <= 63, 'Not to the brim') end
    end })
    -- Leftovers from before are finished as soon as there is more.
    local w, inside, single = enrich({ item = 'mekanism:raw_osmium', store = 300, start = { 1, 2, 64 }, rounds = 12 })
    eq(single, 0, 'Old leftovers topped up')
    w, inside = enrich({ item = 'mekanism:raw_osmium', store = 2, start = { 1 } })
    eq(inside, 0, 'A single one waiting for 2 gets them')
    eq(w.store['mekanism:raw_osmium'], 0, 'from the last 2 in storage')
    eq(w.store['mekanism:dust_osmium'], 4, 'and is enriched')
    -- Another mod's raw ore: known by its tag, or only by its name.
    for _, tags in ipairs({ { 'c:raw_materials', 'c:raw_materials/osmium' }, {} }) do
        for _, sort in ipairs({ true, false }) do
            w, inside = enrich({ item = 'alltheores:raw_osmium', store = 100, tags = tags, sort = sort })
            eq(inside, 0, 'Nothing left in the factory')
            eq(w.store['alltheores:raw_osmium'], 1, 'The odd one stays in storage')
            eq(w.store['mekanism:dust_osmium'], 132, '33 recipes')
        end
    end
    local minIn = build.minIn(book)
    eq(minIn('enriching', 'alltheores:raw_osmium_block'), nil, 'A block of raw ore is not raw ore')
    eq(minIn('purifying', 'alltheores:raw_osmium'), 1, 'Purifying takes them one at a time')
    -- A tag is remembered after the last one left storage.
    local snap = { counts = { ['x:odd'] = 1 }, tags = { ['minecraft:item/c:raw_materials/tin'] = { 'x:odd' } } }
    eq(minIn('enriching', 'x:odd', snap), 3, 'By tag'); eq(minIn('enriching', 'x:odd', { counts = {}, tags = {} }), 3, 'Remembered')
end

print(count .. ' checks passed')
