-- Draconic reactor checks, run with plain Lua from the draconic folder:
--   lua5.4 tests/run.lua
-- Uses a pretend reactor that runs the mod's own math (tests/fake.lua), not Minecraft.
package.path = './?.lua;./tests/?.lua;' .. package.path
local C = require('control')
local fake = require('fake')
local count = 0
local function check(v, msg) count = count + 1; assert(v, msg) end
local function eq(a, b, msg) check(a == b, (msg or '') .. ': expected ' .. tostring(b) .. ', got ' .. tostring(a)) end

-- Runs the reactor the way reactor.lua does: read, decide, act, set the gates, with a few
-- game ticks passing in between. each(s, r, mem) may return 'start' / 'stop'.
local function sim(o, cfg, maxTicks, each)
    local s = fake(o)
    local lim, mem, lat = C.limits(cfg), o.mem or {}, o.lat or 4
    local want, said = 'start', {}
    local nobackup = o.noBackup
    s.inGate.setOverrideEnabled(true); s.outGate.setOverrideEnabled(true)
    while s.ticks < maxTicks do
        local r = C.parse(s.reactor.getReactorInfo())
        mem.mult = r.ok and C.multiplier(r) or mem.mult
        C.measure(mem, r, s.ticks)
        want = each and each(s, r, mem) or want
        local action, msg = C.decide(mem, r, lim, want, not nobackup and { stored = s.storage, max = s.storageMax } or nil)
        want = nil
        if msg then said[#said + 1] = msg end
        for _ = 1, lat / 2 do s.tick() end
        if action then s.reactor[action .. 'Reactor']() end
        local flowIn, flowOut = C.flows(r, lim, mem)
        if r.ok then mem.flowIn = flowIn; mem.blind = nil elseif not mem.blind then mem.flowIn = flowIn; mem.blind = true end
        s.inGate.setFlowOverride(math.floor(flowIn)); s.outGate.setFlowOverride(math.floor(flowOut))
        for _ = 1, lat / 2 do s.tick() end
        if s.status == 'beyond_hope' or (s.ticks > 1000 and s.temp < 1900 and s.status ~= 'running' and s.status ~= 'warming_up') then break end
    end
    return s, mem, table.concat(said, ' | ')
end

-- Limits: a config can only make it safer than the ceiling.
eq(C.limits({}).maxTemp, 8000, 'Default top heat')
eq(C.limits({ maxTemp = 20000 }).maxTemp, 8500, 'Heat ceiling')
eq(C.limits({ minShield = 0 }).minShield, 0.20, 'Shield floor')
eq(C.limits({ maxUsed = 1 }).maxUsed, 0.90, 'Fuel ceiling')
eq(C.limits({ goalTemp = 9000 }).goalTemp, 7500, 'Heat goal ceiling')
eq(C.limits({ maxTemp = 5000, goalTemp = 7000 }).goalTemp, 4500, 'Goal stays under the limit')
eq(C.limits({ maxTemp = 'hot' }).maxTemp, 8000, 'Nonsense falls back')

-- Finding things by type; a second gate type and an induction port count too.
do
    local list = { flow_gate_1 = 'flow_gate', flow_gate_0 = 'flow_gate', draconic_reactor_0 = 'draconic_reactor',
        ['inductionPort_0'] = 'inductionPort', monitor_0 = 'monitor', fluid_gate_0 = 'fluid_gate' }
    local per = { getNames = function() local n = {} for k in pairs(list) do n[#n + 1] = k end return n end,
        getType = function(n) return list[n] end }
    local f = C.find(per)
    eq(f.reactor, 'draconic_reactor_0', 'Reactor'); eq(#f.gates, 2, 'Two gates'); eq(f.gates[1], 'flow_gate_0', 'Sorted')
    eq(f.storage.kind, 'induction', 'Induction port'); list.p = 'draconic_rf_storage'
    eq(C.find(per).storage.kind, 'pylon', 'An energy pylon comes first')
    local _, _, why = C.gates({}, f); eq(why, 'GATES NOT SET', 'Not set yet')
    _, _, why = C.gates({}, { gates = { 'a' } }); eq(why, 'NEEDS 2 FLUX GATES', 'One gate')
    local cfg = { gateIn = { 'flow_gate_0' }, gateOut = { 'flow_gate_1' } }
    local i, o, w = C.gates(cfg, f); eq(i[1], 'flow_gate_0', 'In'); eq(o[1], 'flow_gate_1', 'Out'); eq(w, nil, 'All well')
    _, _, w = C.gates(cfg, { gates = { 'flow_gate_1' } }); eq(w, 'SHIELD GATE LOST', 'Shield gate lost')
end

-- One ingot to eight blocks, fresh to used up (fuel burns 800 times faster here), three
-- heat goals, server multiplier 1 and 3, quick and laggy computer: never near trouble.
for _, fuel in ipairs({ 144, 10368 }) do
    for _, mult in ipairs({ 1, 3 }) do
        for _, goal in ipairs({ 2500, 5000, 7500 }) do
            for _, lat in ipairs({ 2, 8 }) do
                local name = ('%d fuel, x%d, goal %d, lag %d'):format(fuel, mult, goal, lat)
                local s, mem = sim({ left = fuel, mult = mult, lat = lat, fuelSpeed = fuel / 10368 * 800 }, { goalTemp = goal }, 40000)
                check(s.status == 'running' or s.status == 'cooling', name .. ': ' .. s.status)
                check(s.given > s.spent, name .. ': makes more than it uses')
                check(s.minField > 0.40, name .. ': shield never under 40 %, was ' .. s.minField)
                check(s.maxTemp < 7600, name .. ': hottest ' .. s.maxTemp)
                if s.status == 'cooling' then eq(mem.latch, 'FUEL USED UP', name .. ': stopped for fuel') end
            end
        end
    end
end

-- Half-used fuel at a low heat goal still charges quickly and runs.
do
    local s = sim({ left = 5184, used = 5184 }, { goalTemp = 2500 }, 3000)
    eq(s.status, 'running', 'Half-used fuel starts'); check(s.minField > 0.45, 'Shield ' .. s.minField)
end

-- Heat settles on the goal without shooting past it.
do
    local s = sim({}, { goalTemp = 5000 }, 5000)
    eq(s.status, 'running', 'Running'); check(math.abs(s.temp - 5000) < 30, 'Settled at ' .. s.temp)
    check(s.maxTemp < 5030, 'No overshoot: ' .. s.maxTemp)
end

-- STOP by hand from full heat: shield holds all the way down.
do
    local pressed
    local s, mem = sim({}, { goalTemp = 7500 }, 40000, function(s) if s.ticks > 6000 and not pressed then pressed = true; return 'stop' end end)
    eq(s.status, 'cooling', 'Cooled'); check(s.minField > 0.45, 'Shield on the way down: ' .. s.minField)
    eq(mem.latch, 'STOPPED BY HAND', 'Reason')
end

-- Shutdown cost: the estimate matches the pretend reactor (within a third), any goal.
for _, goal in ipairs({ 2500, 5000, 7500 }) do
    local pressed, before, guess
    local s = sim({}, { goalTemp = goal }, 60000, function(s, r, mem)
        if s.ticks > 8000 and not pressed then pressed = true; before = s.spent; guess = C.stopCost(r, mem.mult); return 'stop' end
    end)
    local real = s.spent - before
    check(guess > real * 0.75 and guess < real * 1.5, ('Stop cost at %d: guessed %.3g, was %.3g'):format(goal, guess, real))
end

-- Power is drained from storage by something else: it stops while there is still enough
-- to hold the shield until it is cool.
do
    local lowest
    local s, mem = sim({ storage = 2e10, sink = 1e12 }, { goalTemp = 5000 }, 60000, function(s)
        if s.ticks > 3000 and s.storage > 2.4e8 and not lowest then s.storage = s.storage - 2e7 end
        if s.status == 'stopping' then lowest = true end
    end)
    eq(mem.latch, 'BACKUP POWER LOW', 'Stops for low storage'); eq(s.status, 'cooling', 'And lives')
    check(s.storage > 0, 'Storage lasted'); check(s.minField > 0.4, 'Shield held: ' .. s.minField)
end

-- Power line gets weaker while running (to 85 % of what it uses): SHIELD LOW or held, no boom.
do
    local s, mem = sim({}, { goalTemp = 5000 }, 40000, function(s) if s.ticks > 5000 then s.line = 1.5e6 end end)
    check(s.status ~= 'beyond_hope', 'Weak line survived'); check(s.minField > 0.2, 'Shield ' .. s.minField .. ' ' .. tostring(mem.latch))
end

-- The one thing no computer can save: the power line cut dead while hot. It is stopped at
-- once, but the shield runs out anyway. The README says so; this keeps it honest.
do
    local s, mem = sim({}, { goalTemp = 5000 }, 40000, function(s) if s.ticks > 5000 then s.line = 0 end end)
    eq(mem.latch, 'SHIELD LOW', 'Tried'); eq(s.status, 'beyond_hope', 'Too late')
end

-- A power line too thin to hold the shield is caught while charging: it never starts.
do
    local s, mem, said = sim({ line = 1e6 }, { goalTemp = 5000 }, 3000)
    eq(s.status, 'warming_up', 'Held at charged'); check(said:find('Power line gives', 1, true), 'Says why: ' .. said)
    check(math.abs(mem.supply - 1e6) < 2e4, 'Measured the line: ' .. tostring(mem.supply))
end

-- Gates swapped: nothing arrives, and it says so. No danger, the core is cold.
do
    local s = fake({ line = 0 }); local mem, lim = {}, C.limits({})
    s.reactor.chargeReactor(); for _ = 1, 200 do s.tick(); C.measure(mem, C.parse(s.reactor.getReactorInfo()), s.ticks) end
    eq(C.banner(mem, C.parse(s.reactor.getReactorInfo()), lim)[1], 'NO POWER ARRIVING', 'Says no power arrives')
end

-- Reactor stops answering while hot (a stabilizer's modem comes off): the shield gate
-- opens wider and stays, so the shield holds; back again, it stops and stays off.
do
    local s, mem = sim({}, { goalTemp = 5000 }, 40000, function(s) s.complete = not (s.ticks > 4000 and s.ticks < 6000) end)
    eq(mem.latch, 'REACTOR NOT COMPLETE', 'Latched'); eq(s.status, 'cooling', 'Stopped'); check(s.minField > 0.45, 'Shield ' .. s.minField)
end

-- Computer gone: the gates keep their last setting. Stopped with the flow Q leaves behind
-- (reactor.lua: a quarter more than now), the shield lasts until it is cool.
do
    local s = sim({}, { goalTemp = 7500 }, 6000)
    eq(s.status, 'running', 'Hot'); s.reactor.stopReactor()
    s.inGate.setFlowOverride(math.floor(s.gateIn * 1.25)); s.outGate.setFlowOverride(0)
    while s.status == 'stopping' do s.tick() end
    eq(s.status, 'cooling', 'Unwatched stop ends cool'); check(s.minField > 0.45, 'Shield ' .. s.minField)
end

-- Every danger stops it, says so, and it stays off until START.
do
    local lim = C.limits({})
    local good = { temperature = 5000, fieldStrength = 50, maxFieldStrength = 100, energySaturation = 400, maxEnergySaturation = 1000,
        fuelConversion = 1000, maxFuelConversion = 10368, generationRate = 3, fieldDrainRate = 1, status = 'running' }
    for _, c in ipairs({ { 'temperature', 8000, 'TOO HOT' }, { 'fieldStrength', 29, 'SHIELD LOW' }, { 'energySaturation', 40, 'CORE ENERGY LOW' },
        { 'fuelConversion', 8900, 'FUEL USED UP' } }) do
        local info = {} for k, v in pairs(good) do info[k] = v end
        local mem = {}
        eq(C.decide(mem, C.parse(info), lim), nil, 'Healthy is left alone')
        info[c[1]] = c[2]
        eq(C.decide(mem, C.parse(info), lim), 'stop', c[3]); eq(mem.latch, c[3], 'Reason kept')
        info[c[1]] = good[c[1]]
        eq(C.decide(mem, C.parse(info), lim), 'stop', c[3] .. ': started elsewhere is stopped again')
        info.status = 'cooling'
        check(C.banner(mem, C.parse(info), lim)[1]:find(c[3], 1, true), 'Banner names it')
    end
    local mem = {}
    eq(C.decide(mem, C.parse(good), lim, nil, nil, 'SHIELD GATE LOST'), 'stop', 'Lost gate stops it')
    eq(C.decide({}, C.parse(good), lim, nil, nil, 'GATES NOT SET'), nil, 'Gates never set: only watches')
    local info = {} for k, v in pairs(good) do info[k] = v end
    info.status = 'beyond_hope'
    check(C.banner({}, C.parse(info), lim)[1]:find('GET AWAY', 1, true), 'Meltdown says run')
    info.temperature = 0 / 0; eq(C.parse(info).ok, false, 'Not a number is not OK')
    eq(C.decide({}, { ok = false, why = 'REACTOR NOT FOUND' }, lim), nil, 'Never seen yet: nothing')
end

-- START is refused without fuel, with used fuel, without gates, or with too little stored.
do
    local lim = C.limits({})
    local function try(o, backup, why)
        local s = fake(o); local mem = {}
        local a, msg = C.decide(mem, C.parse(s.reactor.getReactorInfo()), lim, 'start', backup, why)
        return a, msg or ''
    end
    eq(try({}), 'charge', 'Good to go')
    local a, msg = try({ left = 100 }); eq(a, nil, 'No fuel'); check(msg:find('awakened', 1, true), msg)
    a, msg = try({ left = 1000, used = 9000 }); eq(a, nil, 'Used fuel'); check(msg:find('used up', 1, true), msg)
    a, msg = try({}, nil, 'GATES NOT SET'); eq(a, nil, 'No gates'); check(msg:find('Press G', 1, true), msg)
    a, msg = try({}, { stored = 1e8, max = 1e13 }); eq(a, nil, 'Little storage'); check(msg:find('Storage has', 1, true), msg)
end

-- + power: refused when the measured power line couldn't hold the shield there.
do
    local s, mem = sim({}, { goalTemp = 5000 }, 4000)
    local r, lim = C.parse(s.reactor.getReactorInfo()), C.limits({ goalTemp = 5000 })
    eq(C.newGoal(r, lim, mem, 1), 5250, 'One step hotter')
    mem.supply = C.shieldNeed(r, lim, 1) * 1.25
    local goal, why = C.newGoal(r, lim, mem, 1); eq(goal, 5000, 'Refused'); check(why:find('your line gives', 1, true), why)
    eq(C.newGoal(r, lim, mem, -1), 4750, 'Cooler is always fine')
end

eq(C.short(1730000), '1.73 M', 'Short numbers'); eq(C.short(950), '950', 'Small numbers'); eq(C.short(2.1e9), '2.10 B', 'Billions')
io.write(('draconic ok (%d checks)\n'):format(count))
