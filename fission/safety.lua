-- Fission reactor safety logic: reading the reactor, judging each gauge, and deciding
-- when to shut it down (SCRAM). No screen code here, so tests can run it in plain Lua.
--
-- The reactor is Mekanism's own computer peripheral: a Fission Reactor Logic Adapter
-- or a Fission Reactor Port with a wired modem. Numbers it gives (Mekanism 10.7, 1.21.1):
--   getTemperature()  kelvin. Damage starts above 1,200 K; at 100 % damage it can melt down.
--   getDamagePercent() whole percent, 0 to 100.
--   get*FilledPercentage() 0 to 1.
--   scram() errors if already off; activate() errors if already on, or if Mekanism has
--   locked it (isForceDisabled) until it is cool and undamaged again.
local M = {}

-- Where it stops the reactor. Players can lower these (safer), never raise past CEILING.
M.DEFAULTS = {
    maxTemp = 1000,     -- kelvin; damage starts above 1,200 K
    maxDamage = 0,      -- percent; any damage at all stops it
    minCoolant = 0.25,  -- coolant tank at least a quarter full
    maxHeated = 0.80,   -- heated coolant (steam) tank at most 80 % full
    maxWaste = 0.80,    -- waste tank at most 80 % full
}
M.CEILING = { maxTemp = 1150, maxDamage = 5, minCoolant = 0.10, maxHeated = 0.90, maxWaste = 0.90 }
M.FLOOR = { maxTemp = 400, maxDamage = 0, minCoolant = 0.99, maxHeated = 0.05, maxWaste = 0.05 }
-- How close to a limit counts as WATCH (and blocks START).
local NEAR = { temp = 150, tank = 0.15 }

-- Limits from a saved config, clamped so a typo can't make the reactor less safe.
function M.limits(cfg)
    local out = {}
    for k, v in pairs(M.DEFAULTS) do
        local n = tonumber(type(cfg) == 'table' and cfg[k]) or v
        if k == 'minCoolant' then
            n = math.min(math.max(n, M.CEILING[k]), M.FLOOR[k])
        else
            n = math.max(math.min(n, M.CEILING[k]), M.FLOOR[k])
        end
        out[k] = n
    end
    out.maxBurn = tonumber(type(cfg) == 'table' and cfg.maxBurn) -- optional cap on the burn rate
    return out
end

---------------------------------------------------------------- finding it

local function lower(s) return tostring(s or ''):lower() end

-- The reactor on the network: a peripheral whose type says fission reactor, or any
-- peripheral with scram + getDamagePercent. Returns name, wrapped (or nil).
function M.find(per)
    local fallback
    for _, name in ipairs(per.getNames()) do
        local t = lower(per.getType(name))
        if t:find('fissionreactor', 1, true) or t:find('fission_reactor', 1, true) then
            return name, per.wrap(name)
        end
        if not fallback then
            local p = per.wrap(name)
            if type(p) == 'table' and p.scram and p.getDamagePercent then fallback = name end
        end
    end
    if fallback then return fallback, per.wrap(fallback) end
end

---------------------------------------------------------------- reading it

local function bad(n) return type(n) ~= 'number' or n ~= n end

-- Every reading in one go. runAll(list of functions) may run them side by side
-- (parallel.waitForAll), so a whole read takes one game tick.
-- Returns { ok = true, ... } or { ok = false, why = 'REACTOR NOT FOUND' / 'NOT FORMED' / ... }.
function M.read(p, runAll)
    if not p then return { ok = false, why = 'REACTOR NOT FOUND' } end
    if p.isFormed then
        local okF, formed = pcall(p.isFormed)
        if okF and formed == false then return { ok = false, why = 'REACTOR NOT FORMED' } end
    end
    local r = { ok = true }
    local fails = {}
    local wanted = {
        { 'active', 'getStatus' }, { 'temp', 'getTemperature' }, { 'damage', 'getDamagePercent' },
        { 'coolant', 'getCoolantFilledPercentage' }, { 'heated', 'getHeatedCoolantFilledPercentage' },
        { 'waste', 'getWasteFilledPercentage' }, { 'fuel', 'getFuelFilledPercentage' },
        { 'burn', 'getBurnRate' }, { 'actualBurn', 'getActualBurnRate' }, { 'maxBurn', 'getMaxBurnRate' },
        { 'locked', 'isForceDisabled' }, { 'heating', 'getHeatingRate' },
    }
    local jobs = {}
    for _, w in ipairs(wanted) do
        jobs[#jobs + 1] = function()
            local f = p[w[2]]
            if not f then return end
            local ok, v = pcall(f)
            if ok then r[w[1]] = v else fails[#fails + 1] = tostring(v) end
        end
    end
    if runAll then runAll(table.unpack(jobs)) else for _, j in ipairs(jobs) do j() end end
    -- The safety numbers must all be there; anything else is optional.
    for _, k in ipairs({ 'temp', 'damage', 'coolant', 'heated', 'waste' }) do
        if bad(r[k]) then
            local why = fails[1] or ''
            if why:lower():find('formed', 1, true) then return { ok = false, why = 'REACTOR NOT FORMED' } end
            return { ok = false, why = 'CAN\'T READ THE REACTOR', detail = why }
        end
    end
    if type(r.active) ~= 'boolean' then return { ok = false, why = 'CAN\'T READ THE REACTOR', detail = fails[1] } end
    return r
end

---------------------------------------------------------------- judging it

local function pct(f) return math.floor(f * 100 + 0.5) .. ' %' end

-- One row per gauge: { key, label, text, frac (0..1 for the bar), limit (0..1 mark),
-- state = 'OK' | 'WATCH' | 'STOP' | 'LOW', why = words used when it stops the reactor }.
function M.judge(r, lim)
    local rows = {}
    local function add(row) rows[#rows + 1] = row; return row end
    -- Temperature: the bar runs to the 1,200 K damage line.
    local t = r.temp
    local tState = (t >= lim.maxTemp and 'STOP') or (t >= lim.maxTemp - NEAR.temp and 'WATCH') or 'OK'
    add({ key = 'temp', label = 'TEMPERATURE', text = math.floor(t + 0.5) .. ' K', frac = t / 1200,
        limit = lim.maxTemp / 1200, state = tState, why = 'TOO HOT' })
    local d = r.damage
    add({ key = 'damage', label = 'DAMAGE', text = math.floor(d + 0.5) .. ' %', frac = d / 100,
        limit = lim.maxDamage / 100, state = d > lim.maxDamage and 'STOP' or 'OK', why = 'DAMAGED' })
    local c = r.coolant
    add({ key = 'coolant', label = 'COOLANT', text = pct(c), frac = c, limit = lim.minCoolant,
        state = (c < lim.minCoolant and 'STOP') or (c < lim.minCoolant + NEAR.tank and 'WATCH') or 'OK',
        why = 'COOLANT LOW' })
    local h = r.heated
    add({ key = 'heated', label = 'HOT COOLANT', text = pct(h), frac = h, limit = lim.maxHeated,
        state = (h >= lim.maxHeated and 'STOP') or (h >= lim.maxHeated - NEAR.tank and 'WATCH') or 'OK',
        why = 'HOT COOLANT FULL' })
    local w = r.waste
    add({ key = 'waste', label = 'WASTE', text = pct(w), frac = w, limit = lim.maxWaste,
        state = (w >= lim.maxWaste and 'STOP') or (w >= lim.maxWaste - NEAR.tank and 'WATCH') or 'OK',
        why = 'WASTE FULL' })
    if not bad(r.fuel) then
        add({ key = 'fuel', label = 'FUEL', text = pct(r.fuel), frac = r.fuel,
            state = r.fuel < 0.05 and 'LOW' or 'OK' })
    end
    if r.locked then
        add({ key = 'locked', label = 'MEKANISM', text = 'LOCKED', frac = 0, state = 'STOP', why = 'LOCKED BY MEKANISM' })
    end
    local stops, watch = {}, {}
    for _, row in ipairs(rows) do
        if row.state == 'STOP' then stops[#stops + 1] = row.why end
        if row.state == 'WATCH' then watch[#watch + 1] = row.label end
    end
    return rows, stops, watch
end

---------------------------------------------------------------- deciding

-- One round. mem keeps the latch between rounds: once the reactor is stopped for
-- safety (or by hand) it stays off until someone presses START and every gauge is OK.
-- want = 'start' | 'stop' | nil (a button pressed this round).
-- Returns action ('scram' | 'activate' | nil) and a message for the screen (or nil).
function M.decide(mem, r, lim, want)
    if not r.ok then
        -- Can't see it: try to stop it anyway and keep it off. (Not found before it was
        -- ever seen is just the computer booting first, so that doesn't latch.)
        if not mem.latch and (mem.seen or r.why ~= 'REACTOR NOT FOUND') then mem.latch = r.why end
        return 'scram', nil
    end
    mem.seen = true
    local _, stops, watch = M.judge(r, lim)
    if want == 'stop' then
        mem.latch = 'STOPPED BY HAND'
        return r.active and 'scram' or nil, 'Stopped. Press START to run it again.'
    end
    if #stops > 0 then
        if r.active then
            mem.latch = stops[1]
            return 'scram', 'SAFETY STOP: ' .. table.concat(stops, ', ')
        end
        if want == 'start' then return nil, 'Can\'t start: ' .. table.concat(stops, ', ') end
        return nil, nil
    end
    if want == 'start' then
        if #watch > 0 then
            return nil, 'Can\'t start yet: ' .. table.concat(watch, ', ') .. ' too close to its limit'
        end
        mem.latch = nil
        if r.active then return nil, 'Running.' end
        return 'activate', 'Started.'
    end
    if mem.latch and r.active then
        return 'scram', 'It was started somewhere else. Press START here to run it.'
    end
    return nil, nil
end

-- What the big banner says: { words, kind = 'RUN' | 'OFF' | 'STOP' | 'WATCH' }.
function M.banner(mem, r, lim)
    if not r.ok then return { r.why, 'Check the modem and the reactor', kind = 'STOP' } end
    local _, stops, watch = M.judge(r, lim)
    if mem.latch and mem.latch ~= 'STOPPED BY HAND' then
        local again = #stops > 0 and 'Stays off until this is fixed' or 'Safe again: press START'
        return { 'STOPPED: ' .. mem.latch, again, kind = 'STOP' }
    end
    if r.active then
        if #watch > 0 then return { 'RUNNING: WATCH ' .. watch[1], 'Stops by itself at the limit', kind = 'WATCH' } end
        return { 'RUNNING', 'Watching it 4 times a second', kind = 'RUN' }
    end
    if #stops > 0 then return { 'OFF: ' .. stops[1], 'Can\'t start until this is fixed', kind = 'STOP' } end
    return { 'OFF', 'Press START to run it', kind = 'OFF' }
end

-- A burn rate the reactor will take: 0 .. its max (and the player's cap), 2 decimals.
function M.burnTarget(r, lim, rate)
    local top = tonumber(r.maxBurn) or 0
    if lim.maxBurn then top = math.min(top, lim.maxBurn) end
    rate = math.max(0, math.min(rate, top))
    return math.floor(rate * 100 + 0.5) / 100
end

-- Burn rate step for the + and - buttons: 1 mB/t, or 0.1 on small reactors.
function M.burnStep(r)
    return (tonumber(r.maxBurn) or 0) <= 10 and 0.1 or 1
end

return M
