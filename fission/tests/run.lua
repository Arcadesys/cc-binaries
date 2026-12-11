-- Fission Reactor safety checks, run with plain Lua from the fission folder:
--   lua5.4 tests/run.lua
-- Uses a pretend reactor, not Minecraft.
package.path = './?.lua;./tests/?.lua;' .. package.path
local safety = require('safety')
local fake = require('fake')
local count = 0
local function check(v, msg) count = count + 1; assert(v, msg) end
local function eq(a, b, msg) check(a == b, (msg or '') .. ': expected ' .. tostring(b) .. ', got ' .. tostring(a)) end

local lim = safety.limits({})
-- Limits: a config can only make it safer.
eq(lim.maxTemp, 1000, 'Default top temperature')
eq(safety.limits({ maxTemp = 5000 }).maxTemp, 1150, 'Too-high temperature limit clamped under the damage line')
eq(safety.limits({ maxTemp = 800 }).maxTemp, 800, 'A lower limit is kept')
eq(safety.limits({ minCoolant = 0 }).minCoolant, 0.10, 'Coolant limit never below 10 %')
eq(safety.limits({ maxWaste = 1 }).maxWaste, 0.90, 'Waste limit never above 90 %')
eq(safety.limits({ maxDamage = 50 }).maxDamage, 5, 'Damage limit never above 5 %')
eq(safety.limits({ maxTemp = 'hot' }).maxTemp, 1000, 'Nonsense falls back to the default')

-- One round with a pretend reactor: read, decide, act (what reactor.lua does).
local function round(p, mem, want)
    local r = safety.read(p)
    local action, msg = safety.decide(mem, r, lim, want)
    if action and p then pcall(p[action]) end
    return action, msg, r
end

-- Finding it.
do
    local p = fake()
    local per = { getNames = function() return { 'monitor_0', 'fissionReactorLogicAdapter_0' } end,
        getType = function(n) return n == 'monitor_0' and 'monitor' or 'fissionReactorLogicAdapter' end,
        wrap = function(n) return n == 'monitor_0' and {} or p end }
    local name, got = safety.find(per)
    eq(name, 'fissionReactorLogicAdapter_0', 'Logic Adapter found by type')
    check(got == p, 'Wrapped')
    local per2 = { getNames = function() return { 'thing_0' } end, getType = function() return 'thing' end,
        wrap = function() return p end }
    eq(safety.find(per2), 'thing_0', 'Anything with scram and getDamagePercent counts')
    eq(safety.find({ getNames = function() return {} end }), nil, 'Nothing there')
end

-- Running fine: nothing happens.
do
    local p, s = fake({ active = true, temp = 600 })
    local mem = {}
    local action, _, r = round(p, mem)
    eq(action, nil, 'Healthy reactor left alone')
    check(s.active, 'Still running')
    eq(safety.banner(mem, r, lim).kind, 'RUN', 'Banner says RUNNING')
end

-- Each danger stops it, and it stays off.
for _, case in ipairs({
    { 'temp', 1000, 'TOO HOT' }, { 'damage', 1, 'DAMAGED' }, { 'coolant', 0.2, 'COOLANT LOW' },
    { 'heated', 0.85, 'HOT COOLANT FULL' }, { 'waste', 0.8, 'WASTE FULL' }, { 'locked', true, 'LOCKED BY MEKANISM' },
}) do
    local opts = { active = true, temp = 600 }
    opts[case[1]] = case[2]
    local p, s = fake(opts)
    local mem = {}
    local action, msg, r = round(p, mem)
    eq(action, 'scram', case[1] .. ' stops it')
    check(not s.active, case[1] .. ': reactor off')
    eq(mem.latch, case[3], case[1] .. ' reason kept')
    check(msg:find(case[3], 1, true), case[1] .. ' message names it: ' .. msg)
    local b = safety.banner(mem, safety.read(p), lim)
    eq(b.kind, 'STOP', case[1] .. ' banner')
    check(b[1]:find(case[3], 1, true), case[1] .. ' banner names it')
end

-- After a safety stop: started from Mekanism's own screen -> stopped again.
do
    local p, s = fake({ active = true, temp = 1100 })
    local mem = {}
    round(p, mem)
    s.temp = 500 -- cooled down
    eq(safety.banner(mem, safety.read(p), lim)[2], 'Safe again: press START', 'Says it is safe to restart')
    s.active = true -- someone pressed Activate in the reactor GUI
    local action, msg = round(p, mem)
    eq(action, 'scram', 'Latched: started elsewhere gets stopped')
    check(msg:find('somewhere else', 1, true), 'Says why')
    -- START here works now it is cool.
    action = round(p, mem, 'start')
    eq(action, 'activate', 'START once safe')
    check(s.active, 'Running again')
    eq(mem.latch, nil, 'Latch cleared')
end

-- START refused while still dangerous or close to a limit.
do
    local p, s = fake({ temp = 1050 })
    local mem = { latch = 'TOO HOT' }
    local action, msg = round(p, mem, 'start')
    eq(action, nil, 'No start while too hot')
    check(msg:find('TOO HOT', 1, true), 'Names the reason')
    s.temp = 900 -- inside 150 K of the 1,000 K limit
    action, msg = round(p, mem, 'start')
    eq(action, nil, 'No start while close to the limit')
    check(msg:find('TEMPERATURE', 1, true), 'Names the gauge: ' .. msg)
    check(not s.active, 'Still off')
    s.temp = 700
    action = round(p, mem, 'start')
    eq(action, 'activate', 'Starts when clear')
end

-- STOP by hand stays off, without an alarm reason.
do
    local p, s = fake({ active = true })
    local mem = {}
    local action = round(p, mem, 'stop')
    eq(action, 'scram', 'STOP button')
    check(not s.active, 'Off')
    eq(safety.banner(mem, safety.read(p), lim).kind, 'OFF', 'Banner says OFF, not an alarm')
    s.active = true
    eq(round(p, mem), 'scram', 'Kept off until START')
end

-- Can't read it: try to stop it, keep it off.
do
    local p, s = fake({ active = true, formed = false })
    local mem = {}
    local _, _, r = round(p, mem)
    eq(r.why, 'REACTOR NOT FORMED', 'Not formed')
    eq(mem.latch, 'REACTOR NOT FORMED', 'Latched')
    s.formed = true
    eq(round(p, mem), 'scram', 'Re-formed while active: stopped until START')
    local mem2 = {}
    local action, _, r2 = round(nil, mem2)
    eq(r2.why, 'REACTOR NOT FOUND', 'No reactor')
    eq(action, 'scram', 'Tries to stop')
    eq(mem2.latch, nil, 'Not found at boot (never seen yet) does not latch')
    local running = fake({ active = true })
    eq(round(running, mem2), nil, 'Reactor showing up later while running is just watched')
    eq(round(nil, mem2), 'scram', 'Then lost')
    eq(mem2.latch, 'REACTOR NOT FOUND', 'Lost after being seen latches')
    eq(round(running, mem2), 'scram', 'Back again while running: stopped until START')
    -- A read that errors part-way (a broken method): stop it.
    local q, t = fake({ active = true })
    q.getWasteFilledPercentage = function() error('boom', 0) end
    local a3, _, r3 = round(q, {})
    eq(r3.why, "CAN'T READ THE REACTOR", 'Broken reading')
    eq(a3, 'scram', 'Broken reading stops it')
    check(not t.active, 'Off after a broken reading')
    -- Not a number (an empty tank with no size) counts as broken.
    local z = fake({ active = true, coolant = 0 / 0 })
    eq(safety.read(z).ok, false, 'NaN coolant is not OK')
end

-- Gauges near the limit say WATCH, and the banner too.
do
    local p = fake({ active = true, waste = 0.7 })
    local mem = {}
    local action, _, r = round(p, mem)
    eq(action, nil, 'WATCH does not stop it')
    local b = safety.banner(mem, r, lim)
    eq(b.kind, 'WATCH', 'Banner WATCH')
    check(b[1]:find('WASTE', 1, true), 'Names the gauge')
    local rows = safety.judge(r, lim)
    local states = {}
    for _, row in ipairs(rows) do states[row.key] = row.state end
    eq(states.waste, 'WATCH', 'Waste row WATCH')
    eq(states.temp, 'OK', 'Temperature row OK')
    eq(states.fuel, 'OK', 'Fuel row OK')
    local low = fake({ fuel = 0.01 })
    for _, row in ipairs(safety.judge(safety.read(low), lim)) do if row.key == 'fuel' then eq(row.state, 'LOW', 'Low fuel says LOW') end end
end

-- Burn rate stays inside the reactor's range and the player's cap.
do
    local r = { maxBurn = 40 }
    eq(safety.burnTarget(r, lim, 50), 40, 'Capped at the reactor max')
    eq(safety.burnTarget(r, lim, -1), 0, 'Never below 0')
    eq(safety.burnTarget(r, safety.limits({ maxBurn = 10 }), 20), 10, 'Player cap')
    eq(safety.burnStep({ maxBurn = 4 }), 0.1, 'Small reactor: 0.1 steps')
    eq(safety.burnStep({ maxBurn = 40 }), 1, 'Big reactor: 1 steps')
end

io.write(('fission ok (%d checks)\n'):format(count))
