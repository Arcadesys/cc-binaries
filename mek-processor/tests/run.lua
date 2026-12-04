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

print(count .. ' checks passed')
