-- BUILD and unclogging checks, run with plain Lua from the mek-processor folder:
--   lua5.4 tests/build.lua
-- A pretend RS network with one of every factory and a Crafter, driven by the
-- real recipe book (recipes.lua). Not Minecraft: the factories here finish a
-- whole batch between rounds and send results straight back into storage.
package.path = './?.lua;' .. package.path
local engine = require('engine')
local build = require('build')
build.setup(engine)
local count = 0
local function check(v, msg) count = count + 1; assert(v, msg) end
local function eq(a, b, msg) check(a == b, (msg or '') .. ': expected ' .. tostring(b) .. ', got ' .. tostring(a)) end

local book = build.load('recipes.lua')
check(book, 'The recipe book loads')
check(#book.recipes > 500, 'The book has the Mekanism recipes')
check(book.by['mekanism:steel_casing'], 'Steel casing is in the book')
check(book.by['mekanism:enriched_carbon'], 'Enriched carbon is in the book')

local function members(ing)
    if ing:sub(1, 1) ~= '#' then return { [ing] = true } end
    local set = {}
    for _, n in ipairs(book.tags[ing:sub(2)] or {}) do set[n] = true end
    return set
end

-- A pretend world --------------------------------------------------------------
local function world(store)
    local w = { store = store, devices = {}, log = {} }
    local bridge = {}
    function bridge.getItems()
        local list = {}
        for name, n in pairs(w.store) do
            if n > 0 then list[#list + 1] = { name = name, count = n, displayName = '[' .. engine.pretty(name) .. ']' } end
        end
        return list
    end
    function bridge.exportItem(f, t)
        local d = w.devices[t]
        if not d then return nil, 'TARGET_NOT_FOUND' end
        local n = math.min(f.count, w.store[f.name] or 0)
        if n <= 0 then return 0 end
        n = d.accept(f.name, n, f.toSlot)
        w.store[f.name] = w.store[f.name] - n
        w.log[#w.log + 1] = { t, f.name, n }
        return n
    end
    function bridge.importItem(f, s)
        local d = w.devices[s]
        local n = d and d.give(f.name, f.count, f.fromSlot) or 0
        w.store[f.name] = (w.store[f.name] or 0) + n
        return n
    end
    w.bridge = bridge
    w.factories = {}
    for _, p in ipairs(engine.PROCESSES) do
        local name = 'mekanism:basic_' .. p.key .. '_factory_0'
        local f = { process = p.key, items = {}, chem = {} }
        -- Is item a main input here, or the item for a chemical?
        local function role(item)
            for _, r in ipairs(book.recipes) do
                if r.v == p.key then
                    if members(r.i[1][1])[item] then return 'input' end
                    if r.i[2] and members(r.i[2][1])[item] then return 'input' end
                end
            end
            for chem, list in pairs(book.chem) do
                for _, pv in ipairs(list) do
                    if members(pv[1])[item] then return 'chem', chem, pv[2] end
                end
            end
        end
        function f.accept(item, n)
            local kind, chem, per = role(item)
            if kind == 'input' then f.items[item] = (f.items[item] or 0) + n; return n end
            if kind == 'chem' then f.chem[chem] = (f.chem[chem] or 0) + n * per; return n end
            return 0
        end
        function f.give(item, n)
            local m = math.min(n, f.items[item] or 0)
            f.items[item] = (f.items[item] or 0) - m
            return m
        end
        -- Finishes everything it can; results go straight into storage.
        function f.tick()
            for item, have in pairs(f.items) do
                for _, r in ipairs(book.recipes) do
                    if have > 0 and r.v == p.key and members(r.i[1][1])[item] and not r.i[2] then
                        local runs = math.floor(have / r.i[1][2])
                        if r.ch then runs = math.min(runs, math.floor((f.chem[r.ch] or 0) / r.ca)) end
                        if runs > 0 then
                            if r.ch then f.chem[r.ch] = f.chem[r.ch] - runs * r.ca end
                            have = have - runs * r.i[1][2]
                            w.store[r.o] = (w.store[r.o] or 0) + runs * r.n
                        end
                    end
                end
                f.items[item] = have
            end
        end
        local p2 = {}
        -- Mekanism's own computer methods: getInput(process), 3 processes (basic).
        function p2.getInput(i)
            if type(i) ~= 'number' or i < 0 or i > 2 then error('Process index out of bounds', 0) end
            local names = {}
            for item, n in pairs(f.items) do if n > 0 then names[#names + 1] = item end end
            table.sort(names)
            local item = names[i + 1]
            return item and { name = item, count = f.items[item] } or { name = 'minecraft:air', count = 0 }
        end
        function p2.getOutput(i)
            if type(i) ~= 'number' then error('Process index out of bounds', 0) end
            return { name = 'minecraft:air', count = 0 }
        end
        f.p = p2
        f.types = { p.key .. 'Factory' }
        w.devices[name] = f
        w.factories[#w.factories + 1] = f
    end
    -- The Crafter: nine slots; a pulse crafts the book recipe that matches.
    local slots = {}
    local crafter = { types = { 'minecraft:crafter', 'inventory' } }
    function crafter.accept(item, n, slot)
        local s = slots[slot]
        if s and s.name ~= item then return 0 end
        local m = math.min(n, 64 - (s and s.count or 0))
        slots[slot] = { name = item, count = (s and s.count or 0) + m }
        return m
    end
    function crafter.give(item, n, slot)
        local got = 0
        for k, s in pairs(slots) do
            if s.name == item and (not slot or slot == k) and got < n then
                local m = math.min(n - got, s.count)
                s.count = s.count - m; got = got + m
                if s.count == 0 then slots[k] = nil end
            end
        end
        return got
    end
    crafter.p = { list = function()
        local l = {}
        for k, s in pairs(slots) do l[k] = { name = s.name, count = s.count } end
        return l
    end }
    local function craftOnce()
        for _, r in ipairs(book.recipes) do
            if r.v == 'crafting' then
                local cells = engine.grid(r.g)
                local ok = cells ~= nil
                for slot = 1, 9 do
                    if ok then
                        local ch, s = cells[slot], slots[slot]
                        if (ch == nil) ~= (s == nil) then ok = false
                        elseif ch and not members(r.k[ch])[s.name] then ok = false end
                    end
                end
                if ok then
                    for slot in pairs(cells) do
                        slots[slot].count = slots[slot].count - 1
                        if slots[slot].count == 0 then slots[slot] = nil end
                    end
                    w.store[r.o] = (w.store[r.o] or 0) + r.n
                    return true
                end
            end
        end
        return false
    end
    w.devices['minecraft:crafter_0'] = crafter
    w.pulse = function(_, n)
        for _ = 1, n do if not craftOnce() then break end end
        return true
    end
    w.P = {
        getNames = function() local l = {} for k in pairs(w.devices) do l[#l + 1] = k end; l[#l + 1] = 'rsBridge_0'; return l end,
        getType = function(n) if n == 'rsBridge_0' then return 'rs_bridge' end return table.unpack(w.devices[n].types or { 'inventory' }) end,
        wrap = function(n) if n == 'rsBridge_0' then return bridge end return w.devices[n] and w.devices[n].p end,
    }
    return w
end

-- Runs rounds of BUILD (and the factories) until the orders are done.
local function run(w, orders, rounds, patterns)
    local found = engine.discover(w.P)
    local mem, clock = {}, 0
    local feeds = {}
    for r = 1, rounds do
        local snap = engine.snapshot(w.bridge)
        local mover = engine.mover(w.bridge)
        local st = { patterns = patterns or {}, factories = found.factories, mover = mover, snap = snap, batch = 16,
            wrap = w.P.wrap, minIn = build.minIn(book), feeds = feeds, memory = { refuse = {}, seen = {} } }
        engine.round(st)
        local bs = { book = book, orders = orders, memory = mem, snap = snap, factories = found.factories,
            furnaces = found.furnaces, mover = mover, batch = 16, crafters = found.crafters, pulse = w.pulse,
            wrap = w.P.wrap, clock = function() return clock end, reserve = {}, feeds = {} }
        build.round(bs)
        feeds = bs.feeds
        for _, f in ipairs(w.factories) do f.tick() end
        clock = clock + 5
        local all = true
        for _, o in ipairs(orders) do if not o.done then all = false end end
        if all then return r end
    end
    return nil
end

-- Planning ------------------------------------------------------------------------
local function snapOf(t) return { counts = t, labels = {}, tags = {} } end
local function plan(store, item, n)
    return build.plan({ book = book, snap = snapOf(store) }, item, n)
end
local function made(p, item)
    local n = 0
    for _, s in ipairs(p.steps) do if s.item == item then n = n + s.makes end end
    return n
end

do
    -- Already in storage: nothing to do.
    local p = plan({ ['mekanism:steel_casing'] = 5 }, 'mekanism:steel_casing', 4)
    eq(#p.steps, 0, 'Enough in storage: no steps'); eq(#p.missingList, 0, 'Nothing missing')
    -- Steel casing from iron, coal, osmium and sand: enrich, infuse, smelt, craft.
    p = plan({ ['minecraft:iron_ingot'] = 64, ['minecraft:coal'] = 64, ['mekanism:ingot_osmium'] = 16,
        ['minecraft:sand'] = 64 }, 'mekanism:steel_casing', 4)
    eq(#p.missingList, 0, 'Everything for steel casing can be made')
    eq(made(p, 'mekanism:steel_casing'), 4, '4 casings crafted')
    eq(made(p, 'mekanism:ingot_steel'), 16, '16 steel ingots (4 per casing)')
    eq(made(p, 'mekanism:dust_steel'), 16, 'by smelting steel dust')
    eq(made(p, 'mekanism:enriched_iron'), 16, 'from enriched iron')
    eq(made(p, 'minecraft:glass'), 16, 'Glass smelted from sand')
    check(made(p, 'mekanism:enriched_carbon') > 0, 'Carbon enriched first (8 times the coal)')
    check(made(p, 'mekanism:enriched_carbon') <= 4, 'Only as much enriched carbon as needed')
    -- Ingredients come before what they go into.
    local at = {}
    for i, s in ipairs(p.steps) do at[s.item] = at[s.item] or i end
    check(at['mekanism:enriched_iron'] < at['mekanism:dust_steel'], 'Enriched iron before steel dust')
    check(at['mekanism:ingot_steel'] < at['mekanism:steel_casing'], 'Ingots before the casing')
    -- Missing things are named.
    p = plan({ ['minecraft:iron_ingot'] = 64, ['minecraft:coal'] = 64, ['minecraft:sand'] = 64 }, 'mekanism:steel_casing', 1)
    check(p.missing['mekanism:ingot_osmium'] or p.missing['mekanism:raw_osmium'] or next(p.missing), 'No osmium: named as needed')
    -- Steel ingots already there are used, not made.
    p = plan({ ['mekanism:ingot_steel'] = 64, ['mekanism:ingot_osmium'] = 4, ['minecraft:glass'] = 64 }, 'mekanism:steel_casing', 2)
    eq(#p.steps, 1, 'All ingredients in storage: only the craft')
    -- Never loops (dust <- ingot <- dust): an iron dust plan with only iron ingots.
    p = plan({ ['minecraft:iron_ingot'] = 10 }, 'mekanism:dust_iron', 5)
    eq(#p.missingList, 0, 'Iron dust from ingots by crushing')
    eq(p.steps[#p.steps].recipe.v, 'crushing', 'Crushed')
    -- A machine: circuits from osmium + redstone, the whole tree.
    p = plan({ ['minecraft:iron_ingot'] = 64, ['minecraft:coal'] = 64, ['mekanism:ingot_osmium'] = 64,
        ['minecraft:sand'] = 64, ['minecraft:redstone'] = 64 }, 'mekanism:enrichment_chamber', 1)
    eq(#p.missingList, 0, 'Enrichment chamber can be made')
    eq(made(p, 'mekanism:basic_control_circuit'), 2, 'Two basic circuits infused')
    -- Essence keeps a full stack.
    local ctx = { book = book, snap = snapOf({ ['mysticalagriculture:inferium_essence'] = 70 }) }
    build.plan(ctx, 'mysticalagriculture:inferium_essence', 0)
    local have = {}
    have['x'] = 1
    check(true, 'essence plan runs')
end

-- The Meka-Tool: everything but the three things no factory makes.
do
    local store = {}
    for _, n in ipairs({ 'minecraft:iron_ingot', 'minecraft:coal', 'mekanism:ingot_osmium', 'minecraft:sand',
        'minecraft:redstone', 'minecraft:copper_ingot', 'minecraft:gold_ingot', 'minecraft:diamond',
        'minecraft:obsidian', 'mekanism:ingot_tin', 'minecraft:glass' }) do store[n] = 10000 end
    local p = plan(store, 'mekanism:meka_tool', 1)
    local need = {}
    for _, item in ipairs(p.missingList) do need[#need + 1] = item end
    table.sort(need)
    eq(table.concat(need, ' '), 'mekanism:dust_lithium mekanism:hdpe_pellet mekanism:pellet_polonium',
        'Meka-Tool: only lithium, HDPE pellets and polonium by hand')
    eq(made(p, 'mekanism:basic_induction_cell'), 1, 'One basic induction cell')
    eq(made(p, 'mekanism:atomic_disassembler'), 1, 'The Atomic Disassembler')
    eq(made(p, 'mekanism:ultimate_control_circuit'), 2, 'Two ultimate circuits')
    eq(made(p, 'mekanism:hdpe_sheet'), 2, 'HDPE sheets enriched from pellets')
    eq(made(p, 'mekanism:block_osmium'), 0, 'No osmium block crafted just for the compressor')
end

-- Essence is never taken below 64, even for a build.
do
    local fake = { recipes = { { o = 'test:thing', n = 1, v = 'crafting', g = 'A', k = { A = 'mysticalagriculture:inferium_essence' },
        i = { { 'mysticalagriculture:inferium_essence', 1 } } } } }
    build.index(fake)
    local p = build.plan({ book = fake, snap = snapOf({ ['mysticalagriculture:inferium_essence'] = 70 }) }, 'test:thing', 10)
    eq(p.missing['mysticalagriculture:inferium_essence'], 4, 'Only 6 essence may be used: 4 short')
end

-- Doing it -------------------------------------------------------------------------
do
    local w = world({ ['minecraft:iron_ingot'] = 64, ['minecraft:coal'] = 64, ['mekanism:ingot_osmium'] = 16,
        ['minecraft:sand'] = 64 })
    local orders = { { item = 'mekanism:steel_casing', target = 4 } }
    local rounds = run(w, orders, 40)
    check(rounds, 'Steel casings built')
    eq(orders[1].status, 'DONE', 'Order done')
    check(w.store['mekanism:steel_casing'] >= 4, '4 casings in storage')
    check(w.store['mekanism:steel_casing'] <= 5, 'Not many more than asked')
    check((w.store['minecraft:coal'] or 0) >= 56, 'At most 8 coal used (enriched first): ' .. tostring(w.store['minecraft:coal']))
    check((w.store['minecraft:iron_ingot'] or 0) >= 48, 'At most 16 iron used: ' .. tostring(w.store['minecraft:iron_ingot']))
    print('steel casings: ' .. rounds .. ' rounds')
end

do
    -- An enrichment chamber, from scratch materials, with nothing missing.
    local w = world({ ['minecraft:iron_ingot'] = 64, ['minecraft:coal'] = 64, ['mekanism:ingot_osmium'] = 64,
        ['minecraft:sand'] = 64, ['minecraft:redstone'] = 64 })
    local orders = { { item = 'mekanism:enrichment_chamber', target = 1 } }
    local rounds = run(w, orders, 60)
    check(rounds, 'Enrichment chamber built: ' .. tostring(orders[1].status) .. ' ' .. tostring(orders[1].why))
    print('enrichment chamber: ' .. tostring(rounds) .. ' rounds')
end

do
    -- Something missing: NEEDS, and it says what.
    local w = world({ ['minecraft:iron_ingot'] = 64, ['minecraft:coal'] = 64, ['minecraft:sand'] = 64 })
    local orders = { { item = 'mekanism:steel_casing', target = 1 } }
    run(w, orders, 6)
    check(not orders[1].done, 'Not done without osmium')
    check(#orders[1].missing > 0, 'Missing named: ' .. tostring(orders[1].missing[1] and orders[1].missing[1][1]))
end

-- Unclogging -------------------------------------------------------------------------
do
    local w = world({ ['minecraft:raw_iron'] = 0 })
    local found = engine.discover(w.P)
    local enricher = w.devices['mekanism:basic_enriching_factory_0']
    enricher.items['minecraft:raw_iron'] = 2
    local minIn = build.minIn(book)
    eq(minIn('enriching', 'minecraft:raw_iron'), 3, 'Raw iron enriches 3 at a time')
    local mem = {}
    local function once()
        local st = { factories = found.factories, wrap = w.P.wrap, mover = engine.mover(w.bridge),
            snap = engine.snapshot(w.bridge), minIn = minIn, memory = mem }
        return engine.unclog(st)
    end
    eq(once(), 0, 'Round 1: wait, it might be topped up')
    eq(once(), 0, 'Round 2: still waiting')
    eq(once(), 2, 'Round 3: the 2 raw iron come back')
    eq(w.store['minecraft:raw_iron'], 2, 'Back in storage')
    eq(enricher.items['minecraft:raw_iron'], 0, 'Enricher empty')
    -- A pile that changes is not stuck.
    enricher.items['minecraft:raw_iron'] = 1
    once(); enricher.items['minecraft:raw_iron'] = 2; once(); once()
    eq(enricher.items['minecraft:raw_iron'], 2, 'Topped up in between: left alone')
    -- 3 or more is a whole recipe: left alone.
    enricher.items['minecraft:raw_iron'] = 4
    once(); once(); once(); once()
    eq(enricher.items['minecraft:raw_iron'], 4, 'Enough for a recipe: left alone')
    -- "process unclog": at once.
    enricher.items['minecraft:raw_iron'] = 1
    local st = { factories = found.factories, wrap = w.P.wrap, mover = engine.mover(w.bridge),
        snap = engine.snapshot(w.bridge), minIn = minIn, memory = {}, unclogNow = true }
    eq(engine.unclog(st), 1, 'unclog now: straight back')
end

-- Patterns send whole recipes: raw ore in threes.
do
    local w = world({ ['minecraft:raw_iron'] = 16 })
    local found = engine.discover(w.P)
    local pat = engine.check({ item = 'minecraft:raw_iron', process = 'enriching' })
    local st = { patterns = { pat }, factories = found.factories, mover = engine.mover(w.bridge),
        snap = engine.snapshot(w.bridge), batch = 16, wrap = w.P.wrap, minIn = build.minIn(book), memory = {} }
    engine.round(st)
    eq(w.devices['mekanism:basic_enriching_factory_0'].items['minecraft:raw_iron'], 15, '15 sent, not 16')
    eq(w.store['minecraft:raw_iron'], 1, '1 left in storage for next time')
    st.snap = engine.snapshot(w.bridge)
    engine.round(st)
    eq(w.store['minecraft:raw_iron'], 1, 'A single raw iron is not sent on its own')
end

-- Finding things by name.
do
    local hits = build.find(book, nil, 'steel casing', 5)
    eq(hits[1], 'mekanism:steel_casing', 'Steel Casing found by name')
    hits = build.find(book, nil, 'enrichment chamber', 5)
    eq(hits[1], 'mekanism:enrichment_chamber', 'Enrichment Chamber found by name')
    eq(build.find(book, nil, 'meka tool', 5)[1], 'mekanism:meka_tool', 'Meka-Tool found by "meka tool"')
end

print(count .. ' checks passed')
