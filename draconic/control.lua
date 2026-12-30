-- Draconic reactor logic: reading it, judging each gauge, working out how far to open
-- the two flux gates, and deciding when to shut it down. No screen code here, so tests
-- can run it in plain Lua.
--
-- What the mod gives a computer (Draconic Evolution 3.1.4, Minecraft 1.21.1, its source):
--   A Reactor Stabilizer or Energy Injector with a modem is a "draconic_reactor":
--     getReactorInfo()  temperature, fieldStrength/max, energySaturation/max,
--                       fuelConversion/max, generationRate, fieldDrainRate, status
--     chargeReactor(), activateReactor(), stopReactor(): these say true even when the
--     reactor refuses, so the status has to be read again afterwards.
--   A Flux Gate is a "flow_gate": setOverrideEnabled(true), setFlowOverride(OP per tick).
--
-- What can go wrong, from the same source: if the shield (containment field) reaches 0
-- while the core is above 2,000 C it explodes, and nothing can stop it. The shield keeps
-- draining DURING a shutdown, so the shield gate must never be closed on a hot core.
local M = {}

M.DEFAULTS = {
    goalTemp = 5000,    -- C, the heat it steers for; more heat = more power
    maxTemp = 8000,     -- C; above this the shield drains faster and faster
    minShield = 0.30,   -- shut down below this
    maxUsed = 0.85,     -- fuel turned to chaos; past about 0.92 the core heats up by itself
    minBackup = 0,      -- OP that must stay in storage, on top of what a shutdown costs
}
M.LOW = { goalTemp = 2500, maxTemp = 4000, minShield = 0.20, maxUsed = 0.10, minBackup = 0 }
M.HIGH = { goalTemp = 7500, maxTemp = 8500, minShield = 0.45, maxUsed = 0.90, minBackup = 1e18 }
M.SHIELD_GOAL = 0.50    -- where the shield is held
M.TEMP_STEP = 250
local MIN_CORE = 0.05   -- core energy (saturation); below this the heat runs away
local MIN_FUEL = 144    -- one ingot of awakened draconium, the least it will charge with
local DRAIN = 10.923556 -- from the mod: shield drain = output / this

local function clamp(n, a, b) return math.max(a, math.min(b, n)) end
local function num(v) return type(v) == 'number' and v == v and v > -math.huge and v < math.huge end

-- Limits from a saved config, clamped so a typo can't make the reactor less safe.
function M.limits(cfg)
    local out = {}
    for k, v in pairs(M.DEFAULTS) do
        local n = tonumber(type(cfg) == 'table' and cfg[k]) or v
        if not num(n) then n = v end
        out[k] = clamp(n, M.LOW[k], M.HIGH[k])
    end
    out.goalTemp = math.max(M.LOW.goalTemp, math.min(out.goalTemp, out.maxTemp - 500))
    return out
end

---------------------------------------------------------------- finding things

-- Every type a peripheral has, as one lower-case string.
local function types(per, name)
    local t = { per.getType(name) }
    for i = 1, #t do t[i] = tostring(t[i]):lower() end
    return ' ' .. table.concat(t, ' ') .. ' '
end

-- { reactor = name, gates = { names }, storage = { name =, kind = } }
function M.find(per)
    local out = { gates = {} }
    for _, name in ipairs(per.getNames()) do
        local t = types(per, name)
        if t:find(' draconic_reactor ', 1, true) then
            out.reactor = out.reactor or name
        elseif t:find(' flow_gate ', 1, true) or t:find(' flux_gate ', 1, true) then
            out.gates[#out.gates + 1] = name
        elseif t:find(' draconic_rf_storage ', 1, true) then
            if not out.storage or out.storage.kind ~= 'pylon' then out.storage = { name = name, kind = 'pylon' } end
        elseif t:find('inductionport', 1, true) or t:find('induction_port', 1, true) then
            out.storage = out.storage or { name = name, kind = 'induction' }
        end
    end
    table.sort(out.gates)
    return out
end

-- Which gate does what. Saved as cfg.gateIn / cfg.gateOut (lists of names).
-- Returns ins, outs, why (nil when all is well: both lists set and all on the network).
function M.gates(cfg, found)
    local here = {}
    for _, n in ipairs(found.gates) do here[n] = true end
    if type(cfg.gateIn) ~= 'table' or type(cfg.gateOut) ~= 'table' or #cfg.gateIn == 0 or #cfg.gateOut == 0 then
        return {}, {}, #found.gates < 2 and 'NEEDS 2 FLUX GATES' or 'GATES NOT SET'
    end
    local ins, outs, why = {}, {}, nil
    for _, n in ipairs(cfg.gateIn) do if here[n] then ins[#ins + 1] = n else why = 'SHIELD GATE LOST' end end
    for _, n in ipairs(cfg.gateOut) do if here[n] then outs[#outs + 1] = n else why = why or 'POWER GATE LOST' end end
    return ins, outs, why
end

---------------------------------------------------------------- reading

-- Turns getReactorInfo()'s table into ours, or { ok = false, why = }.
function M.parse(info, detail)
    if type(info) ~= 'table' then
        return { ok = false, why = detail and "CAN'T READ THE REACTOR" or 'REACTOR NOT COMPLETE', detail = detail }
    end
    local r = { ok = true, status = tostring(info.status):lower(), temp = info.temperature,
        field = info.fieldStrength, maxField = info.maxFieldStrength,
        sat = info.energySaturation, maxSat = info.maxEnergySaturation,
        used = info.fuelConversion, fuel = info.maxFuelConversion,
        gen = info.generationRate, drain = info.fieldDrainRate }
    for _, k in ipairs({ 'temp', 'field', 'maxField', 'sat', 'maxSat', 'used', 'fuel', 'gen', 'drain' }) do
        if not num(r[k]) then return { ok = false, why = "CAN'T READ THE REACTOR", detail = 'No number for ' .. k } end
    end
    r.shield = r.maxField > 0 and r.field / r.maxField or 0
    r.core = r.maxSat > 0 and r.sat / r.maxSat or 0
    r.conv = r.fuel > 0 and r.used / r.fuel or 0
    r.hot = r.status == 'running' or r.status == 'stopping'
    return r
end

---------------------------------------------------------------- the mod's own math

local function level(conv) return conv * 1.3 - 0.3 end -- the mod's "conversion level", -0.3 to 1

-- How full the core must stay for the heat to settle at temp (0 to 1).
function M.coreFor(temp, conv)
    local t = math.min(temp / 10000 * 50, 99)
    local L = level(conv)
    local want = t ^ 4 / (100 - t) * (1 - L) - L * 1000 - 444.7
    if want <= 0 then return 1 end
    local a, b = 0, 99
    for _ = 1, 40 do
        local m = (a + b) / 2
        if m ^ 3 / (100 - m) < want then a = m else b = m end
    end
    return 1 - a / 99
end

-- The core's size comes from its fuel (until a charge starts, the reactor reports 0 or
-- the size it had with the old fuel).
local function maxSatOf(r) return r.fuel * 96.45061728395062 * 1000 end

-- OP/t the shield gate needs once it runs at the heat goal (mult: the server's
-- reactorOutputMultiplier, learned while it runs).
function M.shieldNeed(r, lim, mult)
    local core = math.min(0.5, M.coreFor(lim.goalTemp, r.conv)) -- it starts half full
    local base = maxSatOf(r) / 1000 * 15 * (mult or 1)
    return base / DRAIN * math.max(0.01, 1 - core) / (1 - M.SHIELD_GOAL)
end

-- OP to charge it from cold: half the shield, half the core, and the heat to 2,000 C.
function M.chargeCost(r)
    local sat = maxSatOf(r)
    return math.max(0, sat / 20 - r.field) + math.max(0, sat / 2 - r.sat)
        + math.max(0, 2000 - r.temp) * (1000 + (r.fuel - r.used) * 10)
end

-- OP the shield eats from pressing stop until the core is under 2,000 C.
function M.stopCost(r, mult, temp, core)
    mult = mult or 1
    temp = temp or r.temp
    core = core or r.core
    local L = math.min(level(r.conv), 0.95)
    local base = maxSatOf(r) / 1000 * 15 * mult / DRAIN
    local filling = (1 - core) / (0.015 * mult * (1 + 2 * L)) -- until the core is full again
    local cooling = 0.01 * math.max(0, temp - 2000) / (1 - L)  -- then it cools slowly
    return base * (filling + cooling) / (1 - M.SHIELD_GOAL)
end

-- The server's output multiplier, worked out from a running reactor (or nil).
function M.multiplier(r)
    if r.status ~= 'running' or r.core > 0.95 or r.maxSat <= 0 or r.gen <= 0 then return end
    local plain = (1 - r.core) * r.maxSat * 0.015 * (1 + 2 * level(r.conv))
    if plain < 100 then return end
    return clamp(r.gen / plain, 0.05, 1000)
end

-- How much backup power must be in storage while it runs.
function M.reserve(r, lim, mult)
    local cost = M.stopCost(r, mult, math.max(r.temp, lim.goalTemp), math.min(r.hot and r.core or 0.5, M.coreFor(lim.goalTemp, r.conv)))
    return cost * 1.5 + lim.minBackup
end

---------------------------------------------------------------- the gates

-- How far to open the shield gate and the power gate, OP per tick.
function M.flows(r, lim, mem)
    if not r.ok then
        -- Blind: hold the shield up with more than it last needed, take nothing out.
        return (mem.flowIn or 0) * (mem.blind and 1 or 1.5), 0
    end
    if r.status == 'warming_up' then return M.shieldNeed(r, lim, mem.mult) * 2, 0 end
    if not r.hot then return 0, 0 end
    -- Shield: only (1 - shield) of what goes in sticks, so replace the drain and close
    -- a twentieth of the gap each tick; never less than what holds the goal.
    local goal = M.SHIELD_GOAL
    local keep = r.drain / (1 - goal) * 1.05
    local fix = (r.drain + 0.05 * (goal - r.shield) * r.maxField) / math.max(0.05, 1 - r.shield)
    local flowIn = math.max(keep, fix)
    if r.status == 'stopping' then return flowIn, 0 end
    -- Power: hold the core at the level that settles at the heat goal. Being fuller than
    -- that is always cooler, so it climbs to the goal and doesn't shoot past it.
    local core = M.coreFor(lim.goalTemp, r.conv)
    if r.temp > lim.goalTemp then core = core + (r.temp - lim.goalTemp) / 1000 end
    core = clamp(core, 0.10, 0.98)
    local flowOut = r.gen + 0.01 * (r.sat - core * r.maxSat)
    return flowIn, math.max(0, flowOut)
end

---------------------------------------------------------------- how fast power arrives

-- While it charges, measures what the power line really delivers (OP/t, best full second).
-- ticks = a clock in game ticks. Keeps its notes in mem.
function M.measure(mem, r, ticks)
    if not r.ok or r.status ~= 'warming_up' then mem.meter = nil; return end
    if r.temp >= 2000 then mem.meter = nil; return end
    local have = r.field + r.sat + r.temp * (1000 + (r.fuel - r.used) * 10)
    local m = mem.meter
    if not m then mem.meter = { t = ticks, have = have, began = ticks }; mem.supply = nil; return end
    if ticks - m.t >= 20 then
        local rate = (have - m.have) / (ticks - m.t)
        mem.supply = math.max(mem.supply or 0, rate)
        mem.now = rate
        m.t, m.have = ticks, have
    end
end

---------------------------------------------------------------- judging

function M.short(n)
    local a = math.abs(n)
    for _, u in ipairs({ { 1e15, 'Q' }, { 1e12, 'T' }, { 1e9, 'B' }, { 1e6, 'M' }, { 1e3, 'k' } }) do
        if a >= u[1] then
            local v = n / u[1]
            return ((math.abs(v) >= 100 and '%.0f' or math.abs(v) >= 10 and '%.1f' or '%.2f') .. ' %s'):format(v, u[2])
        end
    end
    return ('%.0f'):format(n)
end

local function pct(f) return math.floor(f * 100 + 0.5) .. ' %' end

-- One row per gauge: { key, label, text, frac, limit, state, why }. state is OK, WATCH,
-- STOP, or for gauges that don't matter right now, a blank.
-- backup = { stored =, max = } or nil; gateWhy from M.gates.
function M.judge(r, lim, mult, backup, gateWhy)
    local rows = {}
    local function add(row) rows[#rows + 1] = row end
    local run = r.status == 'running'
    local function grade(stop, watch) return stop and 'STOP' or watch and 'WATCH' or 'OK' end
    add({ key = 'temp', label = 'TEMPERATURE', text = ('%d C'):format(math.floor(r.temp + 0.5)), frac = r.temp / 10000,
        limit = lim.maxTemp / 10000, state = grade(r.temp >= lim.maxTemp, r.temp >= lim.maxTemp - 300), why = 'TOO HOT' })
    add({ key = 'shield', label = 'SHIELD', text = pct(r.shield), frac = r.shield, limit = lim.minShield,
        state = r.hot and grade(r.shield < lim.minShield, r.shield < lim.minShield + 0.08) or '', why = 'SHIELD LOW' })
    add({ key = 'core', label = 'CORE ENERGY', text = pct(r.core), frac = r.core, limit = MIN_CORE,
        state = run and grade(r.core < MIN_CORE, r.core < MIN_CORE + 0.03) or '', why = 'CORE ENERGY LOW' })
    add({ key = 'fuel', label = 'FUEL USED', text = r.fuel > 0 and pct(r.conv) or 'EMPTY', frac = r.conv, limit = lim.maxUsed,
        state = r.fuel <= 0 and 'EMPTY' or grade(r.conv >= lim.maxUsed, r.conv >= lim.maxUsed - 0.05), why = 'FUEL USED UP' })
    if backup then
        local need = r.fuel > 0 and M.reserve(r, lim, mult) or 0
        add({ key = 'backup', label = 'BACKUP', text = M.short(backup.stored), frac = backup.stored / math.max(1, backup.max),
            limit = math.min(1, need / math.max(1, backup.max)),
            state = grade(backup.stored < need, backup.stored < need * 1.5), why = 'BACKUP POWER LOW' })
    else
        add({ key = 'backup', label = 'BACKUP', text = 'NOT SEEN', frac = 0, state = '' })
    end
    if gateWhy == 'SHIELD GATE LOST' or gateWhy == 'POWER GATE LOST' then
        add({ key = 'gates', label = 'FLUX GATES', text = 'LOST', frac = 0, state = 'STOP', why = gateWhy })
    end
    local stops, watch = {}, {}
    for _, row in ipairs(rows) do
        if row.state == 'STOP' then stops[#stops + 1] = row.why end
        if row.state == 'WATCH' then watch[#watch + 1] = row.label end
    end
    return rows, stops, watch
end

---------------------------------------------------------------- deciding

-- Why it can't be charged and started right now (or nil).
function M.cantStart(r, lim, mult, backup, gateWhy)
    if gateWhy then return gateWhy == 'GATES NOT SET' and 'Press G and pick the shield gate first' or 'Can\'t start: ' .. gateWhy end
    if r.fuel < MIN_FUEL then return 'Put in awakened draconium first (1 to 8 blocks)' end
    if r.conv >= lim.maxUsed - 0.02 then return 'Fuel is used up. Swap it for new fuel' end
    if backup then
        local need = M.reserve(r, lim, mult) + (r.status == 'warming_up' and 0 or M.chargeCost(r))
        if backup.stored < need then
            return 'Storage has ' .. M.short(backup.stored) .. ' OP. Starting needs ' .. M.short(need)
        end
    end
end

-- One round. mem keeps the latch: after any stop it stays off until START is pressed.
-- want = 'start' | 'stop' | nil. Returns action ('stop' | 'charge' | 'activate' | nil)
-- and a message for the screen (or nil).
function M.decide(mem, r, lim, want, backup, gateWhy)
    if not r.ok then
        mem.go = nil
        if mem.wasHot and not mem.latch then mem.latch = r.why end
        return mem.seen and 'stop' or nil
    end
    mem.seen = true
    mem.wasHot = r.hot
    local _, stops = M.judge(r, lim, mem.mult, backup, gateWhy)
    local s = r.status
    if s == 'beyond_hope' then mem.go = nil; mem.latch = 'MELTDOWN'; return end
    if want == 'stop' then
        mem.latch, mem.go = 'STOPPED BY HAND', nil
        return (s == 'running' or s == 'warming_up') and 'stop' or nil,
            'Stopping. The shield stays on until it is cool.'
    end
    if s == 'running' then
        mem.go = nil
        if #stops > 0 then
            mem.latch = stops[1]
            return 'stop', 'SAFETY STOP: ' .. table.concat(stops, ', ')
        end
        if mem.latch then return 'stop', 'It was started somewhere else. Press START here.' end
        if want == 'start' then return nil, 'It is already running.' end
        return
    end
    if s == 'stopping' then
        if want == 'start' then return nil, 'Still shutting down. Wait until it says COOLING.' end
        return
    end
    if want == 'start' then
        if s == 'invalid' then return nil, 'Can\'t start: it needs 4 stabilizers around the core' end
        local no = M.cantStart(r, lim, mem.mult, backup, gateWhy)
        if no then return nil, no end
        mem.latch, mem.go = nil, true
        if s ~= 'warming_up' then return 'charge', 'Charging. It starts by itself when ready.' end
    end
    if s == 'warming_up' and mem.go and r.temp >= 2000 then
        local no = M.cantStart(r, lim, mem.mult, backup, gateWhy)
        if no then mem.go = nil; return nil, no end
        local need = M.shieldNeed(r, lim, mem.mult) * 1.25
        if not mem.supply then
            mem.go = nil
            return nil, 'Power line not tested. Press STOP, let it go cold, START.'
        end
        if mem.supply < need then
            mem.go = nil
            return nil, 'Power line gives ' .. M.short(mem.supply) .. ', needs ' .. M.short(need) .. '. Press - or add power'
        end
        return 'activate', 'Running.'
    end
end

-- A new heat goal for the + and - buttons; the second value says why not.
function M.newGoal(r, lim, mem, dir)
    local goal = clamp(lim.goalTemp + dir * M.TEMP_STEP, M.LOW.goalTemp, math.min(M.HIGH.goalTemp, lim.maxTemp - 500))
    if goal == lim.goalTemp then return goal, dir > 0 and 'That is as hot as it may run.' or 'That is as low as it goes.' end
    if dir > 0 and r.ok and r.hot and mem.supply then
        local try = {}
        for k, v in pairs(lim) do try[k] = v end
        try.goalTemp = goal
        local need = M.shieldNeed(r, try, mem.mult) * 1.25
        if mem.supply < need then
            return lim.goalTemp, 'No: the shield would need ' .. M.short(need) .. ', your line gives ' .. M.short(mem.supply)
        end
    end
    return goal
end

-- The big banner: { words, second line, kind = 'RUN' | 'OFF' | 'STOP' | 'WATCH' }.
function M.banner(mem, r, lim, backup, gateWhy)
    if not r.ok then return { r.why, r.why == 'REACTOR NOT FOUND' and 'Put a modem on a stabilizer' or 'Check the modem and the stabilizers', kind = 'STOP' } end
    local _, _, watch = M.judge(r, lim, mem.mult, backup, gateWhy)
    local s = r.status
    if s == 'beyond_hope' then return { 'MELTDOWN: GET AWAY NOW', 'Nothing can stop it. Run far, 400 blocks', kind = 'STOP' } end
    local stopped = mem.latch and mem.latch ~= 'STOPPED BY HAND' and mem.latch
    if s == 'running' then
        if gateWhy then return { 'RUNNING, NOT STEERED', gateWhy .. ': it can only stop it', kind = 'WATCH' } end
        if #watch > 0 then return { 'RUNNING: WATCH ' .. watch[1], 'Stops by itself at the limit', kind = 'WATCH' } end
        return { 'RUNNING', ('Steering for %d C'):format(lim.goalTemp), kind = 'RUN' }
    end
    if s == 'stopping' then
        return { stopped and 'STOPPING: ' .. stopped or 'SHUTTING DOWN', 'Shield power must stay on until 2000 C', kind = stopped and 'STOP' or 'WATCH' }
    end
    if s == 'warming_up' then
        if r.temp >= 2000 then return { 'CHARGED', mem.go and 'Starting' or 'Press START to run it', kind = 'WATCH' } end
        local cost = M.chargeCost(r)
        local all = M.chargeCost({ field = 0, sat = 0, temp = 20, fuel = r.fuel, used = r.used, maxSat = r.maxSat })
        local m = mem.meter
        if m and m.t - m.began >= 100 and (mem.now or 0) < 1 then
            return { 'NO POWER ARRIVING', 'Check the line, or G: gates swapped?', kind = 'STOP' }
        end
        return { ('CHARGING %d %%'):format(math.floor(clamp(1 - cost / all, 0, 1) * 100)), M.short(cost) .. ' OP to go', kind = 'WATCH' }
    end
    if s == 'invalid' then return { 'REACTOR NOT COMPLETE', 'It needs 4 stabilizers around the core', kind = 'STOP' } end
    if stopped then return { 'STOPPED: ' .. stopped, 'Fix that, then press START', kind = 'STOP' } end
    if gateWhy then return { gateWhy, gateWhy == 'GATES NOT SET' and 'Press G to set them' or 'Put a modem on each flux gate', kind = 'WATCH' } end
    if s == 'cooling' then return { 'COOLING', 'Safe. START works again now', kind = 'OFF' } end
    return { 'OFF', 'Press START to charge and run it', kind = 'OFF' }
end

return M
