-- Mekanism Processing checks, run with plain Lua from the mek-processor folder:
--   lua5.4 tests/run.lua
-- Uses a pretend RS Bridge and pretend factories, not Minecraft.
package.path = './?.lua;' .. package.path
local engine = require('engine')
local count = 0
local function check(v, msg) count = count + 1; assert(v, msg) end
local function eq(a, b, msg) check(a == b, (msg or '') .. ': expected ' .. tostring(b) .. ', got ' .. tostring(a)) end

-- Names and processes.
eq(engine.squash('mekanism:elite_enriching_factory_3'), 'enrichingfactory', 'Tier and number dropped')
eq(engine.processOf('mekanism:ultimate_crushing_factory_1', {}), 'crushing', 'Factory by name')
eq(engine.processOf('enrichingFactory_0', { 'enrichingFactory' }), 'enriching', 'Mekanism peripheral name')
eq(engine.processOf('mekanism:energized_smelter_0', {}), 'smelting', 'A single machine counts too')
eq(engine.processOf('mekanism:metallurgic_infuser_0', {}), 'infusing', 'Infuser')
eq(engine.processOf('minecraft:chest_0', { 'inventory' }), nil, 'A chest is not a factory')
eq(#engine.PROCESSES, 9, 'Nine factories, one key each')

-- A pretend world: an RS Bridge (AP 0.8 style), factories that take what they have room for.
local function world(opts)
    opts = opts or {}
    local store = opts.store or {}
    local machines = {}
    local devices = {}
    local bridge = {}
    function bridge.getItems()
        local list = {}
        for name, n in pairs(store) do
            list[#list + 1] = { name = name, count = n, tags = (opts.tags or {})[name],
                displayName = '[' .. engine.pretty(name) .. ']' }
        end
        return list
    end
    local function export(filter, target)
        local m = machines[target]
        if not m then return nil, 'TARGET_NOT_FOUND' end
        local n = math.min(filter.count, store[filter.name] or 0)
        if m.accepts and not m.accepts[filter.name] then n = 0 end
        local held = m.items[filter.name] or 0
        n = math.min(n, (m.room or 64) - held)
        if n <= 0 then return 0 end
        store[filter.name] = store[filter.name] - n
        m.items[filter.name] = held + n
        return n
    end
    if opts.targetFirst then
        bridge.exportItem = function(t, f)
            if type(t) ~= 'string' then error('bad argument #1 (string expected, got table)', 0) end
            return export(f, t)
        end
    else
        bridge.exportItem = function(f, t)
            if type(f) ~= 'table' then error('bad argument #1 (table expected, got string)', 0) end
            return export(f, t)
        end
    end
    devices.rsBridge_0 = { types = { 'rs_bridge' }, p = bridge }
    devices.monitor_0 = { types = { 'monitor' }, p = {} }
    devices['minecraft:chest_0'] = { types = { 'minecraft:chest', 'inventory' }, p = {} }
    for _, m in ipairs(opts.machines or {}) do
        machines[m.name] = { items = {}, accepts = m.accepts, room = m.room }
        devices[m.name] = { types = m.types or { 'inventory' }, p = {} }
    end
    local P = {}
    function P.getNames() local l = {} for k in pairs(devices) do l[#l + 1] = k end return l end
    function P.getType(n) return table.unpack(devices[n].types) end
    function P.wrap(n) return devices[n] and devices[n].p end
    return { P = P, bridge = bridge, store = store, machines = machines }
end

local function go(w, patterns, batch)
    local found = engine.discover(w.P)
    local state = { patterns = patterns, factories = found.factories,
        mover = engine.mover(w.bridge), snap = engine.snapshot(w.bridge), batch = batch or 16 }
    return engine.round(state), found, state.snap
end

-- Finds the bridge and the factories, skips the monitor and the chest.
do
    local w = world({ machines = { { name = 'mekanism:elite_crushing_factory_0' }, { name = 'enrichingFactory_0', types = { 'enrichingFactory' } } } })
    local found = engine.discover(w.P)
    eq(found.bridge, 'rsBridge_0', 'Bridge found')
    eq(found.count, 2, 'Two factories found')
    eq(found.factories.crushing[1], 'mekanism:elite_crushing_factory_0', 'Crushing factory filed under crushing')
end

-- An item and a process; keep is left in storage.
do
    local w = world({ store = { ['minecraft:iron_ingot'] = 300, ['minecraft:redstone'] = 100 },
        machines = { { name = 'mekanism:basic_infusing_factory_0' } } })
    local iron = engine.check({ item = 'minecraft:iron_ingot', process = 'infusing', keep = 256 })
    local red = engine.check({ item = 'minecraft:redstone', process = 'infusing' })
    eq(iron.name, 'Iron Ingot', 'Name from the item ID')
    go(w, { iron, red })
    local m = w.machines['mekanism:basic_infusing_factory_0']
    eq(iron.status, 'WORKING', 'Iron fed'); eq(m.items['minecraft:iron_ingot'], 16, 'One batch of iron')
    eq(m.items['minecraft:redstone'], 16, 'Redstone from its own pattern')
    w.store['minecraft:iron_ingot'] = 256
    go(w, { iron })
    eq(iron.status, 'NOTHING', 'Keep leaves 256 iron alone')
end

-- A tag feeds what the factory has a recipe for, round robin over factories.
do
    local tags = { ['minecraft:raw_iron'] = { 'c:raw_materials' }, ['alltheores:raw_tin'] = { ['c:raw_materials'] = true } }
    local w = world({ store = { ['minecraft:raw_iron'] = 40, ['alltheores:raw_tin'] = 500 }, tags = tags,
        machines = { { name = 'mekanism:enriching_factory_0', accepts = { ['minecraft:raw_iron'] = true } },
                     { name = 'mekanism:enriching_factory_1', accepts = { ['minecraft:raw_iron'] = true } } } })
    local pat = engine.check({ process = 'enriching', tag = 'c:raw_materials' })
    eq(pat.name, 'Raw Materials', 'Name from the tag')
    go(w, { pat })
    eq(pat.status, 'WORKING', 'Raw iron fed even though tin is the bigger pile')
    eq(w.machines['mekanism:enriching_factory_0'].items['minecraft:raw_iron'], 16, 'First factory gets a batch')
    eq(w.machines['mekanism:enriching_factory_1'].items['minecraft:raw_iron'], 16, 'Second factory too')
    eq(w.store['alltheores:raw_tin'], 500, 'Tin the factory refuses stays in storage')
end

-- Smelting never takes redstone dust (or other dusts no furnace smelts) out of
-- storage, even though the "Dusts" pattern's c:dusts tag matches them.
do
    local tags = { ['minecraft:redstone'] = { 'c:dusts', 'c:dusts/redstone' },
        ['mekanism:dust_iron'] = { 'c:dusts', 'c:dusts/iron' },
        ['mekanism:dust_lithium'] = { 'c:dusts', 'c:dusts/lithium' },
        ['minecraft:glowstone_dust'] = { 'c:dusts', 'c:dusts/glowstone' } }
    -- A smelter that takes anything you give it, like a furnace's top slot.
    local w = world({ store = { ['minecraft:redstone'] = 5000, ['mekanism:dust_lithium'] = 900,
        ['minecraft:glowstone_dust'] = 700, ['mekanism:dust_iron'] = 40 }, tags = tags,
        machines = { { name = 'mekanism:smelting_factory_0' } } })
    local dusts = engine.check({ process = 'smelting', tag = 'c:dusts' })
    local red = engine.check({ process = 'smelting', item = 'minecraft:redstone' })
    go(w, { dusts, red })
    eq(w.store['minecraft:redstone'], 5000, 'Redstone dust stays in storage')
    eq(w.store['mekanism:dust_lithium'], 900, 'Lithium dust stays in storage')
    eq(w.store['minecraft:glowstone_dust'], 700, 'Glowstone dust stays in storage')
    eq(w.machines['mekanism:smelting_factory_0'].items['minecraft:redstone'], nil, 'No redstone in the smelter')
    eq(w.store['mekanism:dust_iron'], 24, 'Iron dust is still smelted')
    eq(dusts.status, 'WORKING', 'Dusts pattern works')
    eq(red.status, 'NOTHING', 'A redstone smelting pattern does nothing')
end
check(engine.wontSmelt('minecraft:redstone'), 'Redstone won\'t smelt')
check(engine.wontSmelt('mekanism:dust_sulfur'), 'Sulfur dust won\'t smelt')
check(not engine.wontSmelt('mekanism:dust_osmium'), 'Osmium dust smelts')
check(not engine.wontSmelt('alltheores:tin_dust'), 'Tin dust smelts')
check(not engine.wontSmelt('minecraft:raw_iron'), 'Raw iron smelts')
check(not engine.wontSmelt('minecraft:beef'), 'Beef smelts')

-- The dust smelter: every smeltable dust becomes ingots, whatever its mod or pile.
do
    local tags, store = {}, {}
    -- Four big piles the smelter has no recipe for must not hold up the small ones.
    for i, n in ipairs({ 'ruby', 'sapphire', 'peridot', 'cinnabar' }) do
        store['alltheores:' .. n .. '_dust'] = 9000 + i
        tags['alltheores:' .. n .. '_dust'] = { 'c:dusts' }
    end
    store['mekanism:dust_iron'] = 800; tags['mekanism:dust_iron'] = { 'c:dusts', 'c:dusts/iron' }
    store['alltheores:tin_dust'] = 20; tags['alltheores:tin_dust'] = { 'c:dusts/tin' } -- only the narrow tag
    store['othermod:zinc_dust'] = 10 -- no tag at all
    store['minecraft:redstone'] = 5000; tags['minecraft:redstone'] = { 'c:dusts' }
    local takes = { ['mekanism:dust_iron'] = true, ['alltheores:tin_dust'] = true, ['othermod:zinc_dust'] = true, ['minecraft:redstone'] = true }
    local w = world({ store = store, tags = tags, machines = { { name = 'mekanism:smelting_factory_0', accepts = takes, room = 100000 } } })
    local pat = engine.check({ process = 'smelting', tag = 'c:dusts' })
    check(pat.dusts, 'A saved c:dusts smelting pattern is the dust smelter')
    for _ = 1, 12 do go(w, { pat }) end
    eq(store['alltheores:tin_dust'], 0, 'All the tin dust smelted')
    eq(store['othermod:zinc_dust'], 0, 'All the zinc dust smelted')
    check(store['mekanism:dust_iron'] < 800, 'Iron dust smelted too')
    eq(store['minecraft:redstone'], 5000, 'Redstone never')

    -- What another pattern keeps, and what a BUILD order uses, stays in storage.
    store['mekanism:dust_iron'], store['alltheores:tin_dust'] = 100, 100
    local other = engine.check({ item = 'mekanism:dust_iron', process = 'infusing', keep = 90 })
    local build = require('build')
    local hold = build.holds({ { item = 'mekanism:ingot_bronze', plan = { steps = { { item = 'mekanism:dust_bronze',
        inputs = { { items = { { 'alltheores:tin_dust', 1 } } } } } } } } })
    for _ = 1, 12 do
        local found = engine.discover(w.P)
        engine.round({ patterns = { pat, other }, factories = found.factories, hold = hold,
            mover = engine.mover(w.bridge), snap = engine.snapshot(w.bridge), batch = 16 })
    end
    eq(store['mekanism:dust_iron'], 90, 'Leaves the 90 another pattern keeps')
    eq(store['alltheores:tin_dust'], 100, 'Leaves dust a BUILD order is using')
    eq(build.holds({}), nil, 'No orders, nothing held')
    eq(build.holds({ { item = 'x', done = true } }), nil, 'Finished orders hold nothing')
    eq(build.holds({ { item = 'x' } }), true, 'Waits for the first plan')
end

-- The last of a pile, in the smelter with none left in storage, is not pulled back out.
do
    local store = { ['mekanism:dust_iron'] = 10 }
    local slots, took = {}, 0
    local bridge = { getItems = function()
        local l = {}
        for n, c in pairs(store) do if c > 0 then l[#l + 1] = { name = n, count = c, tags = { 'c:dusts' } } end end
        return l
    end, exportItem = function(f) local n = math.min(f.count, store[f.name] or 0)
        store[f.name] = store[f.name] - n; slots[1] = { name = f.name, count = n }; return n
    end, importItem = function(f) took = took + f.count; return f.count end }
    local pat = engine.check({ process = 'smelting', tag = 'c:dusts' })
    for _ = 1, 3 do
        engine.round({ patterns = { pat }, factories = { smelting = { 's' } }, mover = engine.mover(bridge),
            snap = engine.snapshot(bridge), wrap = function() return { list = function() return slots end } end })
    end
    eq(slots[1].count, 10, 'The last iron dust went in')
    eq(took, 0, 'and stays in until it is smelted')
end
eq(engine.guessResult('mekanism:dust_lithium', 'smelting'), nil, 'No ingot guessed for lithium dust')

-- Full factories, a missing factory, patterns turned off.
do
    local w = world({ store = { ['minecraft:cobblestone'] = 999 }, machines = { { name = 'mekanism:crushing_factory_0', room = 0 } } })
    local busy = engine.check({ process = 'crushing', item = 'minecraft:cobblestone' })
    local none = engine.check({ process = 'sawing', item = 'minecraft:oak_log' })
    local off = engine.check({ process = 'crushing', item = 'minecraft:cobblestone', off = true })
    go(w, { busy, none, off })
    eq(busy.status, 'FULL', 'Full factory')
    eq(none.status, 'NO FACTORY', 'No sawing factory')
    eq(off.status, 'OFF', 'Off')
end

-- Older or other Advanced Peripherals spelling: target first.
do
    local w = world({ targetFirst = true, store = { ['minecraft:gravel'] = 30 }, machines = { { name = 'mekanism:crushing_factory_0' } } })
    local pat = engine.check({ process = 'crushing', item = 'minecraft:gravel' })
    go(w, { pat })
    eq(w.machines['mekanism:crushing_factory_0'].items['minecraft:gravel'], 16, 'Target-first exportItem works')
end

-- Searching storage for the menu: by ID or display name, biggest pile first.
do
    local w = world({ store = { ['minecraft:raw_iron'] = 40, ['minecraft:iron_ingot'] = 900, ['minecraft:dirt'] = 5 } })
    local snap = engine.snapshot(w.bridge)
    local found = engine.search(snap, 'IRON', 9)
    eq(#found, 2, 'Two iron things'); eq(found[1], 'minecraft:iron_ingot', 'Most first')
    eq(snap.labels['minecraft:raw_iron'], 'Raw Iron', 'Display name without brackets')
    eq(#engine.search(snap, 'zzz', 9), 0, 'Nothing matches')
end

-- The Crafter: grid patterns, filling by slot, pulsing, sending back what it can't craft.
eq(engine.grid('EF |FE ')[5], 'E', 'Slot 5 is the middle'); eq(engine.grid('EF |FE ')[3], nil, 'Spaces are empty slots')
check(not engine.grid('AAAA'), 'Rows are 3 at most')
do
    local store = { ['minecraft:iron_ingot'] = 100, ['minecraft:dirt'] = 50, ['mysticalagriculture:water_essence'] = 10,
        ['mysticalagriculture:dirt_essence'] = 10, ['minecraft:cobblestone'] = 5 }
    local slots = {}
    local crafter = { list = function() local l = {} for k, v in pairs(slots) do l[k] = { name = v.name, count = v.count } end return l end }
    local bridge = {
        getItems = function() local l = {} for n, c in pairs(store) do l[#l + 1] = { name = n, count = c } end return l end,
        exportItem = function(f, t)
            assert(t == 'back', 'Into the Crafter')
            local s = slots[f.toSlot]
            if s and s.name ~= f.name then return 0 end
            local n = math.min(f.count, store[f.name] or 0, 64 - (s and s.count or 0))
            store[f.name] = store[f.name] - n
            slots[f.toSlot] = { name = f.name, count = (s and s.count or 0) + n }
            return n
        end,
        importItem = function(f, t)
            local n = 0
            for k, v in pairs(slots) do
                if v.name == f.name then n = n + v.count; slots[k] = nil end
            end
            store[f.name] = (store[f.name] or 0) + n
            return n
        end,
    }
    -- Recipes the pretend Crafter knows: 9 iron, and the clay ball's essences.
    local function recipe()
        local key = {}
        for k = 1, 9 do key[k] = slots[k] and slots[k].name or '-' end
        key = table.concat(key, ',')
        local iron = 'minecraft:iron_ingot'
        local w, d = 'mysticalagriculture:water_essence', 'mysticalagriculture:dirt_essence'
        return key == table.concat({ iron, iron, iron, iron, iron, iron, iron, iron, iron }, ',')
            or key == table.concat({ w, d, '-', d, w, '-', '-', '-', '-' }, ',')
    end
    local pulses = 0
    local function pulse(name, n)
        if name ~= 'back' then return false end
        for _ = 1, n do
            pulses = pulses + 1
            if recipe() then
                for k, v in pairs(slots) do v.count = v.count - 1; if v.count == 0 then slots[k] = nil end end
            end
        end
        return true
    end
    local mover = engine.mover(bridge)
    local function round(pats, crafters)
        local state = { patterns = pats, factories = {}, crafters = crafters or { 'back' }, mover = mover,
            snap = engine.snapshot(bridge), batch = 4, pulse = pulse, wrap = function() return crafter end }
        engine.round(state)
    end
    local block = engine.check({ process = 'crafting', item = 'minecraft:iron_ingot', shape = '3x3', keep = 10 })
    eq(block.name, 'Iron Ingot', 'Named after the item')
    round({ block })
    eq(block.status, 'WORKING', 'Crafted iron blocks'); eq(block.moved, 4, 'One batch of 4 crafts')
    eq(store['minecraft:iron_ingot'], 64, '36 iron used'); eq(next(slots), nil, 'Grid empty after crafting')
    -- Autocrafter format, with spaces: clay ball.
    local clay = engine.check({ name = 'Clay ball', process = 'crafting', pattern = 'EF |FE ',
        key = { E = 'mysticalagriculture:water_essence', F = 'mysticalagriculture:dirt_essence' } })
    round({ clay })
    eq(clay.status, 'WORKING', 'Clay ball crafted'); eq(store['mysticalagriculture:water_essence'], 2, 'Two water essence each, four times')
    -- Something the Crafter can't craft goes back into storage.
    local junk = engine.check({ process = 'crafting', item = 'minecraft:dirt', shape = '1' })
    round({ junk })
    eq(junk.status, 'CANT', 'No recipe'); eq(store['minecraft:dirt'], 50, 'Dirt back in storage'); eq(next(slots), nil, 'Grid cleared')
    -- Leftovers of another recipe are sent back first.
    slots[1] = { name = 'minecraft:cobblestone', count = 3 }; store['minecraft:cobblestone'] = 2
    round({ block })
    eq(block.status, 'CLEARED', 'Other items cleared'); eq(store['minecraft:cobblestone'], 5, 'Cobblestone back in storage')
    -- No Crafter, no redstone.
    round({ block }, {})
    eq(block.status, 'NO CRAFTER', 'No Crafter on the network')
    round({ block }, { 'minecraft:crafter_0' })
    eq(block.status, 'NO REDSTONE', 'Crafter out of redstone reach')
    -- A recipe that keeps a tool in the grid is refused.
    check(not engine.check({ process = 'crafting', pattern = ' E |EXE| E ', key = { E = 'a', X = 'b' }, keep = 'X' }), 'Keep-in-grid recipes refused')
end

-- Finding the Crafter and a Redstone Relay.
do
    local devices = { back = { 'minecraft:crafter', 'inventory' }, redstone_relay_0 = { 'redstone_relay' },
        ['mekanism:crushing_factory_0'] = { 'inventory' } }
    local P = { getNames = function() local l = {} for k in pairs(devices) do l[#l + 1] = k end return l end,
        getType = function(n) return table.unpack(devices[n]) end, wrap = function() return {} end }
    local found = engine.discover(P)
    eq(found.crafters[1], 'back', 'Crafter beside the computer'); eq(found.relays[1], 'redstone_relay_0', 'Relay found')
    eq(found.count, 1, 'The Crafter is not a factory')
end

-- The pulser: the computer's own side, or every Redstone Relay.
do
    local log = {}
    local rs = { setOutput = function(side, on) log[#log + 1] = side .. tostring(on) end }
    local relay = { setOutput = function(side, on) if side == 'top' then log[#log + 1] = 'relay' .. tostring(on) end end }
    local pulse = engine.pulser({ redstone = rs, relays = { 'r' }, wrap = function() return relay end, sleep = function() end })
    check(pulse('back', 2), 'Pulses beside the computer'); eq(table.concat(log, ' '), 'backtrue backfalse backtrue backfalse', 'Two pulses')
    log = {}
    check(pulse('minecraft:crafter_0', 1), 'Pulses through the relay'); eq(table.concat(log, ' '), 'relaytrue relayfalse', 'Relay pulse')
    local none = engine.pulser({ redstone = rs, relays = {}, wrap = function() end, sleep = function() end })
    check(not none('minecraft:crafter_0', 1), 'No way to pulse')
end

-- Checking patterns, and patterns saved by the first version.
check(not engine.check({ item = 'x' }), 'Needs a process')
check(not engine.check({ process = 'crushing' }), 'Needs an item or tag')
check(not engine.check({ process = 'melting', item = 'x' }), 'Only the nine processes')
local old = engine.check({ name = 'Infused alloy', machine = 'infuser', ['in'] = { { name = 'minecraft:iron_ingot', count = 1 }, { name = 'minecraft:redstone', count = 1 } } })
eq(old.process, 'infusing', 'Old machine word'); eq(old.item, 'minecraft:iron_ingot', 'Old first input')
local oldTag = engine.check({ machine = 'enrichment', tag = 'c:raw_materials' })
eq(oldTag.process, 'enriching', 'Old tag pattern')
for i, p in ipairs(require('presets')) do
    local c = {}
    for k, v in pairs(p) do c[k] = v end
    check(engine.check(c), 'Preset ' .. i .. ' is valid')
end

-- Furnaces on the network: found, fed in the top slot, fuelled, emptied, and
-- given back what they won't smelt. Maximums stop at enough of the result.
do
    local store = { ['minecraft:raw_iron'] = 100, ['minecraft:coal'] = 40, ['minecraft:beef'] = 10 }
    local furnaces = {}
    local function furnace(kind, smelts)
        local f = { slots = {}, smelts = smelts }
        function f.list() local l = {} for k, v in pairs(f.slots) do l[k] = { name = v.name, count = v.count } end return l end
        -- One "tick": smelt up to 8 of slot 1 if it knows the item and has fuel.
        function f.tick()
            local i, fuel = f.slots[1], f.slots[2]
            if not (i and fuel and f.smelts[i.name]) then return end
            local n = math.min(8, i.count)
            i.count = i.count - n; if i.count == 0 then f.slots[1] = nil end
            fuel.count = fuel.count - 1; if fuel.count == 0 then f.slots[2] = nil end
            local o = f.slots[3] or { name = f.smelts[i.name], count = 0 }
            o.count = o.count + n; f.slots[3] = o
        end
        furnaces[kind] = f
        return f
    end
    furnace('minecraft:furnace_0', { ['minecraft:raw_iron'] = 'minecraft:iron_ingot', ['minecraft:beef'] = 'minecraft:cooked_beef' })
    furnace('minecraft:smoker_0', { ['minecraft:beef'] = 'minecraft:cooked_beef' })
    local bridge = {}
    function bridge.getItems()
        local l = {}
        for name, n in pairs(store) do l[#l + 1] = { name = name, count = n } end
        return l
    end
    function bridge.exportItem(f, target)
        local fur = furnaces[target]
        if not fur then return 0 end
        local slot = f.toSlot
        assert(slot == 1 or slot == 2, 'Furnaces are fed by slot')
        local cur = fur.slots[slot]
        if cur and cur.name ~= f.name then return 0 end
        local n = math.min(f.count, store[f.name] or 0, 64 - (cur and cur.count or 0))
        if n <= 0 then return 0 end
        store[f.name] = store[f.name] - n
        fur.slots[slot] = { name = f.name, count = (cur and cur.count or 0) + n }
        return n
    end
    function bridge.importItem(f, source)
        local fur = furnaces[source]
        local cur = fur and fur.slots[f.fromSlot]
        if not cur or cur.name ~= f.name then return 0 end
        local n = math.min(f.count, cur.count)
        cur.count = cur.count - n; if cur.count == 0 then fur.slots[f.fromSlot] = nil end
        store[f.name] = (store[f.name] or 0) + n
        return n
    end
    local devices = { rsBridge_0 = { 'rs_bridge' }, ['minecraft:furnace_0'] = { 'minecraft:furnace', 'inventory' },
        ['minecraft:smoker_0'] = { 'minecraft:smoker', 'inventory' } }
    local P = {}
    function P.getNames() local l = {} for k in pairs(devices) do l[#l + 1] = k end return l end
    function P.getType(n) return table.unpack(devices[n]) end
    function P.wrap(n) return n == 'rsBridge_0' and bridge or furnaces[n] end
    local found = engine.discover(P)
    eq(#found.factories.smelting, 2, 'Both furnaces smelt')
    eq(found.furnaces['minecraft:smoker_0'], 'smoker', 'Smoker found')
    local iron = engine.check({ item = 'minecraft:raw_iron', process = 'smelting', max = 40 })
    eq(iron.makes, 'minecraft:iron_ingot', 'Raw iron makes iron ingots')
    local memory = { refuse = {}, seen = {} }
    local mover = engine.mover(bridge)
    local function round()
        local state = { patterns = { iron }, factories = found.factories, furnaces = found.furnaces,
            mover = mover, snap = engine.snapshot(bridge), batch = 16, wrap = P.wrap, memory = memory }
        engine.round(state)
        for _, f in pairs(furnaces) do f.tick() end
        return state
    end
    round()
    eq(iron.status, 'WORKING', 'Smelting in furnaces')
    eq(furnaces['minecraft:furnace_0'].slots[2].name, 'minecraft:coal', 'Furnace fuelled from storage')
    -- The Smoker won't smelt raw iron: after a few rounds it is sent back, and not offered again.
    for _ = 1, 8 do round() end
    check(store['minecraft:iron_ingot'] and store['minecraft:iron_ingot'] >= 40, 'Ingots came back into storage')
    eq(iron.status, 'AT MAX', 'Stops at the maximum')
    check(engine.refuses({ memory = memory }, 'minecraft:smoker_0', 'minecraft:raw_iron'), 'Smoker refuses raw iron')
    eq(furnaces['minecraft:smoker_0'].slots[1], nil, 'Raw iron taken back out of the smoker')
    -- Redstone left in a furnace goes straight back into storage.
    furnaces['minecraft:furnace_0'].slots[1] = { name = 'minecraft:redstone', count = 3 }
    local red = store['minecraft:redstone'] or 0
    round()
    eq(furnaces['minecraft:furnace_0'].slots[1], nil, 'Redstone taken out of the furnace at once')
    eq(store['minecraft:redstone'], red + 3, 'Redstone back in storage')
    local left = store['minecraft:raw_iron']
    round()
    eq(store['minecraft:raw_iron'], left, 'Nothing more smelted at the maximum')
    -- A maximum with no known result never runs away.
    local beef = engine.check({ item = 'minecraft:beef', process = 'smelting', max = 5 })
    eq(beef.makes, nil, 'Beef result unknown')
    local st = { patterns = { beef }, factories = found.factories, furnaces = found.furnaces,
        mover = mover, snap = engine.snapshot(bridge), batch = 16, wrap = P.wrap, memory = { refuse = {}, seen = {} } }
    engine.round(st)
    eq(beef.status, 'AT MAX', 'Unknown result + maximum = wait')
end
-- A Smelting Factory's results come back into storage (no auto-eject needed), and
-- leftover redstone goes back too. Its input and its energy tablet stay.
do
    local store = { ['mekanism:dust_iron'] = 50 }
    local slots = { [1] = { name = 'mekanism:dust_iron', count = 10 }, [2] = { name = 'minecraft:iron_ingot', count = 20 },
        [3] = { name = 'minecraft:redstone', count = 5 }, [4] = { name = 'mekanism:energy_tablet', count = 1 } }
    local smelter = { list = function() return slots end }
    local bridge = {}
    function bridge.getItems()
        local l = {}
        for n, c in pairs(store) do l[#l + 1] = { name = n, count = c, tags = { 'c:dusts' } } end
        return l
    end
    function bridge.exportItem(f, t) return 0 end
    function bridge.importItem(f, source)
        local cur = source == 'mekanism:smelting_factory_0' and slots[f.fromSlot]
        if not cur or cur.name ~= f.name then return 0 end
        local n = math.min(f.count, cur.count)
        cur.count = cur.count - n; if cur.count == 0 then slots[f.fromSlot] = nil end
        store[f.name] = (store[f.name] or 0) + n
        return n
    end
    local dusts = engine.check({ process = 'smelting', tag = 'c:dusts' })
    local state = { patterns = { dusts }, factories = { smelting = { 'mekanism:smelting_factory_0' } },
        mover = engine.mover(bridge), snap = engine.snapshot(bridge), batch = 16,
        wrap = function(n) return n == 'mekanism:smelting_factory_0' and smelter or nil end }
    eq((engine.collect(state)), 25, 'Ingots and redstone came back')
    eq(store['minecraft:iron_ingot'], 20, 'Iron ingots back in storage')
    eq(store['minecraft:redstone'], 5, 'Old redstone back in storage')
    eq(slots[1].count, 10, 'Iron dust still smelting')
    eq(slots[4].name, 'mekanism:energy_tablet', 'Energy tablet left alone')
    eq(state.snap.counts['minecraft:iron_ingot'], 20, 'Storage count updated')
    -- A machine that doesn't show its slots is skipped.
    state.wrap = function() return {} end
    eq((engine.collect(state)), 0, 'No list, nothing taken')
end
-- Every factory is emptied, even when the modem can't show its slots: Mekanism's
-- own getOutput(process) says what is in each output slot.
do
    local store = { ['minecraft:cobblestone'] = 500 }
    local outs = { [0] = { name = 'minecraft:gravel', count = 12 }, [1] = { name = 'minecraft:air', count = 0 },
        [2] = { name = 'minecraft:gravel', count = 4 } }
    local crusher = { getOutput = function(p)
        if type(p) ~= 'number' then error('Expected a number', 0) end
        if p > 2 then error('Process out of range', 0) end
        return outs[p]
    end }
    local smelter = { getOutput = function() return { name = 'minecraft:iron_ingot', count = 7 } end }
    local held = { ['mekanism:crushing_factory_0'] = { ['minecraft:gravel'] = 16 },
        ['mekanism:energized_smelter_0'] = { ['minecraft:iron_ingot'] = 7 } }
    local bridge = { getItems = function()
        local l = {}
        for n, c in pairs(store) do l[#l + 1] = { name = n, count = c } end
        return l
    end }
    function bridge.importItem(f, source)
        local h = held[source]
        local n = math.min(f.count, h and h[f.name] or 0)
        if n <= 0 then return 0 end
        h[f.name] = h[f.name] - n
        store[f.name] = (store[f.name] or 0) + n
        return n
    end
    local cobble = engine.check({ process = 'crushing', item = 'minecraft:cobblestone' })
    local state = { patterns = { cobble },
        factories = { crushing = { 'mekanism:crushing_factory_0' }, smelting = { 'mekanism:energized_smelter_0' } },
        mover = engine.mover(bridge), snap = engine.snapshot(bridge), batch = 16,
        wrap = function(n) return n == 'mekanism:crushing_factory_0' and crusher or smelter end }
    local back, report = engine.collect(state)
    eq(back, 23, 'Gravel and ingots came back')
    eq(store['minecraft:gravel'], 16, 'Gravel from every process slot')
    eq(store['minecraft:iron_ingot'], 7, 'Energized Smelter output too')
    eq(#report, 2, 'A line per factory')
    check(report[1].mekanism, 'Read through Mekanism')
end
eq(engine.guessResult('mekanism:dust_osmium', 'smelting'), 'mekanism:ingot_osmium', 'Osmium dust -> ingot')
eq(engine.guessResult('minecraft:raw_gold', 'enriching'), 'mekanism:dust_gold', 'Raw gold -> gold dust')
eq(engine.guessResult('minecraft:iron_ingot', 'smelting'), nil, 'Ingots are not smelted')

print(count .. ' checks passed')
