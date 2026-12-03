-- Mekanism Processing checks, run with plain Lua from the mek-processor folder:
--   lua5.4 tests/run.lua
-- Uses a pretend RS Bridge and pretend machines, not Minecraft.
package.path = './?.lua;' .. package.path
local engine = require('engine')
local count = 0
local function check(v, msg) count = count + 1; assert(v, msg) end
local function eq(a, b, msg) check(a == b, (msg or '') .. ': expected ' .. tostring(b) .. ', got ' .. tostring(a)) end

-- Names and kinds.
eq(engine.squash('mekanism:elite_enriching_factory_3'), 'enrichingfactory', 'Tier and number dropped')
eq(engine.squash('enrichmentChamber_0'), 'enrichmentchamber', 'Camel case name')
eq(engine.kindOf('mekanism:enrichment_chamber_0', { 'inventory' }), 'enrichment', 'Generic peripheral name')
eq(engine.kindOf('enrichmentChamber_2', { 'enrichmentChamber' }), 'enrichment', 'Mekanism peripheral name')
eq(engine.kindOf('mekanism:ultimate_crushing_factory_1', {}), 'crusher', 'Factory counts as its machine')
eq(engine.kindOf('mekanism:metallurgic_infuser_0', {}), 'infuser', 'Infuser')
eq(engine.kindOf('minecraft:chest_0', { 'inventory' }), nil, 'A chest is not a machine')

-- A pretend world: an RS Bridge (AP 0.8 style), machines that take what they have room for.
local function world(opts)
    opts = opts or {}
    local store = opts.store or {}
    local machines = {}
    local P = { devices = {} }
    local bridge = { log = {} }
    function bridge.getItems()
        local list = {}
        for name, n in pairs(store) do
            list[#list + 1] = { name = name, count = n, tags = (opts.tags or {})[name] }
        end
        return list
    end
    local function export(filter, target)
        local m = machines[target]
        if not m then return nil, 'TARGET_NOT_FOUND' end
        local have = store[filter.name] or 0
        local n = math.min(filter.count, have)
        if m.accepts and not m.accepts[filter.name] then n = 0 end
        local held = m.items[filter.name] or 0
        n = math.min(n, (m.room or 64) - held)
        if n <= 0 then return 0 end
        store[filter.name] = have - n
        m.items[filter.name] = held + n
        bridge.log[#bridge.log + 1] = target .. ' ' .. filter.name .. ' ' .. n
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
    P.devices.rsBridge_0 = { types = { 'rs_bridge' }, p = bridge }
    P.devices.monitor_0 = { types = { 'monitor' }, p = {} }
    for _, m in ipairs(opts.machines or {}) do
        machines[m.name] = { items = {}, accepts = m.accepts, room = m.room }
        P.devices[m.name] = { types = m.types or { 'inventory' }, p = {} }
    end
    function P.getNames() local l = {} for k in pairs(P.devices) do l[#l + 1] = k end return l end
    function P.getType(n) return table.unpack(P.devices[n].types) end
    function P.wrap(n) return P.devices[n] and P.devices[n].p end
    return { P = P, bridge = bridge, store = store, machines = machines }
end

local function go(w, patterns, batch)
    local found = engine.discover(w.P)
    local state = { patterns = patterns, machines = found.machines, P = w.P,
        mover = engine.mover(w.bridge), snap = engine.snapshot(w.bridge), batch = batch or 16 }
    return engine.round(state), found
end

-- Finds the bridge and machines, skips the monitor.
do
    local w = world({ machines = { { name = 'mekanism:crusher_0' }, { name = 'enrichmentChamber_0', types = { 'enrichmentChamber' } } } })
    local found = engine.discover(w.P)
    eq(found.bridge, 'rsBridge_0', 'Bridge found')
    eq(found.count, 2, 'Two machines found')
end

-- Two inputs go in their ratio; keep and stock are respected.
do
    local w = world({ store = { ['minecraft:iron_ingot'] = 100, ['minecraft:redstone'] = 100, ['mekanism:alloy_infused'] = 0 },
        machines = { { name = 'mekanism:metallurgic_infuser_0' } } })
    local pat = engine.check({ machine = 'infuser', ['in'] = { { name = 'minecraft:iron_ingot', count = 1 }, { name = 'minecraft:redstone', count = 1 } },
        out = 'mekanism:alloy_infused', stock = 10, keep = 64 })
    go(w, { pat })
    eq(pat.status, 'WORKING', 'Infuser fed')
    local m = w.machines['mekanism:metallurgic_infuser_0']
    eq(m.items['minecraft:iron_ingot'], 10, 'Only enough iron for the stock target')
    eq(m.items['minecraft:redstone'], 10, 'Redstone follows iron one for one')
    w.store['mekanism:alloy_infused'] = 10
    go(w, { pat })
    eq(pat.status, 'STOCKED', 'Stops at the stock target')
    w.store['mekanism:alloy_infused'] = 0
    w.store['minecraft:iron_ingot'] = 64
    go(w, { pat })
    eq(pat.status, 'NO INPUT', 'Keep leaves 64 iron alone')
end

-- A tag feeds what the machine has a recipe for, round robin over machines.
do
    local tags = { ['minecraft:raw_iron'] = { 'c:raw_materials' }, ['alltheores:raw_tin'] = { ['c:raw_materials'] = true } }
    local w = world({ store = { ['minecraft:raw_iron'] = 40, ['alltheores:raw_tin'] = 500 }, tags = tags,
        machines = { { name = 'mekanism:enrichment_chamber_0', accepts = { ['minecraft:raw_iron'] = true } },
                     { name = 'mekanism:enrichment_chamber_1', accepts = { ['minecraft:raw_iron'] = true } } } })
    local pat = engine.check({ machine = 'enrichment', tag = 'c:raw_materials' })
    eq(pat.name, 'c:raw_materials', 'Name from the tag')
    go(w, { pat })
    eq(pat.status, 'WORKING', 'Raw iron fed even though tin is first')
    eq(w.machines['mekanism:enrichment_chamber_0'].items['minecraft:raw_iron'], 16, 'First chamber gets a batch')
    eq(w.machines['mekanism:enrichment_chamber_1'].items['minecraft:raw_iron'], 16, 'Second chamber too')
    eq(w.store['alltheores:raw_tin'], 500, 'Tin the chamber refuses stays in storage')
end

-- Full machines, missing machines, patterns turned off.
do
    local w = world({ store = { ['minecraft:cobblestone'] = 999 }, machines = { { name = 'mekanism:crusher_0', room = 0 } } })
    local busy = engine.check({ machine = 'crusher', ['in'] = { 'minecraft:cobblestone' } })
    local none = engine.check({ machine = 'sawmill', ['in'] = { 'minecraft:oak_log' } })
    local off = engine.check({ machine = 'crusher', ['in'] = { 'minecraft:cobblestone' }, off = true })
    go(w, { busy, none, off })
    eq(busy.status, 'BUSY', 'Full crusher')
    eq(none.status, 'NO MACHINE', 'No sawmill')
    eq(off.status, 'OFF', 'Off')
end

-- Older or other Advanced Peripherals spelling: target first.
do
    local w = world({ targetFirst = true, store = { ['minecraft:gravel'] = 30 }, machines = { { name = 'mekanism:crusher_0' } } })
    local pat = engine.check({ machine = 'crusher', ['in'] = { 'minecraft:gravel' } })
    go(w, { pat })
    eq(w.machines['mekanism:crusher_0'].items['minecraft:gravel'], 16, 'Target-first exportItem works')
end

-- Other mods' machines by part of their name.
do
    local w = world({ store = { ['minecraft:sand'] = 30 }, machines = { { name = 'minecraft:furnace_0' } } })
    local pat = engine.check({ machine = 'furnace', ['in'] = { 'minecraft:sand' } })
    go(w, { pat })
    eq(pat.status, 'WORKING', 'A furnace by name')
end

-- Checking patterns.
check(not engine.check({ ['in'] = { 'x' } }), 'Needs a machine')
check(not engine.check({ machine = 'crusher' }), 'Needs inputs')
check(not engine.check({ machine = 'crusher', ['in'] = { 'x' }, stock = 5 }), 'Stock needs out')
for i, p in ipairs(require('presets')) do
    local c = {}
    for k, v in pairs(p) do c[k] = v end
    check(engine.check(c), 'Preset ' .. i .. ' is valid')
end

print(count .. ' checks passed')
