-- A pretend draconic reactor that runs the mod's own math, copied from
-- TileReactorCore.updateOnlineState / injectEnergy (Draconic Evolution 3.1.4, 1.21.1).
-- s.tick(delivered) moves it one game tick. s.line = OP/t the power line can deliver.
return function(o)
    o = o or {}
    local s = { status = o.status or 'cold', temp = o.temp or 20, field = 0, maxField = 0, sat = 0, maxSat = 0,
        left = o.left or 10368, used = o.used or 0, gen = 0, drain = 0, init = false, line = o.line or 1e12,
        mult = o.mult or 1, storage = o.storage or 1e13, storageMax = 1e13, complete = o.complete ~= false,
        gateIn = 0, gateOut = 0, sink = o.sink or 1e15, minField = 1, maxTemp = 0, ticks = 0, given = 0, spent = 0 }
    local function trunc(n) return n >= 0 and math.floor(n) or math.ceil(n) end
    local function online()
        local core = s.sat / s.maxSat
        local neg = (1 - core) * 99
        local t50 = math.min(s.temp / 10000 * 50, 99)
        local L = s.used / (s.used + s.left) * 1.3 - 0.3
        local rise = (neg ^ 3 / (100 - neg) + 444.7 - t50 ^ 4 / (100 - t50) * (1 - L) + L * 1000) / 10000
        if s.status == 'stopping' and L < 1 then
            if s.temp <= 2001 then s.status = 'cooling'; s.init = false; return end
            if s.sat >= s.maxSat * 0.99 and s.left > 0 then s.temp = s.temp - (1 - L) else s.temp = s.temp + rise * 10 end
        else s.temp = s.temp + rise * 10 end
        local base = trunc(s.maxSat / 1000 * s.mult * 15)
        s.gen = (1 - core) * trunc(base * (1 + L * 2))
        s.sat = s.sat + trunc(s.gen)
        local T = s.temp
        local f = T > 8000 and 1 + (T - 8000) ^ 2 * 0.0000025 or T > 2000 and 1 or T > 1000 and (T - 1000) / 1000 or 0
        s.drain = trunc(math.min(f * math.max(0.01, 1 - core) * (base / 10.923556), 2147483647))
        s.field = s.field - math.min(s.drain, s.field)
        local use = f * (1 - core) * 0.005 * (o.fuelSpeed or 1)
        if s.left > 0 then s.used = s.used + use; s.left = s.left - use end
        if s.field <= 0 and T > 2000 then s.status = 'beyond_hope' end
    end
    local function offline()
        if s.temp > 20 then s.temp = s.temp - 0.5 end
        s.field = math.max(0, s.field - s.maxField * 0.00025)
    end
    local function inject(e)
        if s.status == 'warming_up' then
            if not s.init then return 0 end
            local got = 0
            if s.field < s.maxField / 2 then
                got = math.min(e, trunc(s.maxField / 2) - trunc(s.field) + 1)
                s.field = math.min(s.field + got, s.maxField / 2)
            elseif s.sat < s.maxSat / 2 then
                got = math.min(e, s.maxSat / 2 - s.sat); s.sat = s.sat + got
            elseif s.temp < 2000 then
                got = e; s.temp = math.min(2500, s.temp + e / (1000 + s.left * 10))
            end
            return got
        elseif s.status == 'running' or s.status == 'stopping' then
            local tf = s.temp > 15000 and 1 - math.min(1, (s.temp - 15000) / 10000) or 1
            s.field = math.min(s.maxField, s.field + math.min(e * (1 - s.field / s.maxField), s.maxField - s.field) * tf)
            return e
        end
        return 0
    end
    function s.tick()
        s.ticks = s.ticks + 1
        if s.status == 'cold' or s.status == 'invalid' then offline()
        elseif s.status == 'warming_up' then
            if not s.init then
                local fuel = s.left + s.used
                s.maxField = fuel * 96.45061728395062 * 100
                s.maxSat = math.floor(fuel * 96.45061728395062 * 1000)
                s.sat, s.field, s.init = math.min(s.sat, s.maxSat), math.min(s.field, s.maxField), true
            end
        elseif s.status == 'running' then online()
        elseif s.status == 'stopping' then online(); if s.temp <= 2000 then s.status = 'cooling' end
        elseif s.status == 'cooling' then offline(); if s.temp <= 100 then s.status = 'cold' end end
        if s.status == 'running' then
            local out = math.min(s.sat, s.gateOut, s.sink)
            s.sat = s.sat - out; s.storage = math.min(s.storageMax, s.storage + out); s.given = s.given + out
        end
        local got = inject(math.min(s.gateIn, s.line, s.storage))
        s.storage = s.storage - got; s.spent = s.spent + got
        if s.status == 'running' or s.status == 'stopping' then
            s.minField = math.min(s.minField, s.field / s.maxField); s.maxTemp = math.max(s.maxTemp, s.temp)
        end
    end
    local function round(n, by) return math.floor(n * by + 0.5) / by end
    s.reactor = {
        getReactorInfo = function()
            if not s.complete then return nil end
            return { temperature = round(s.temp, 100), fieldStrength = round(s.field, 100), maxFieldStrength = round(s.maxField, 100),
                energySaturation = math.floor(s.sat), maxEnergySaturation = s.maxSat, fuelConversion = round(s.used, 1000),
                maxFuelConversion = s.used + s.left, generationRate = trunc(s.gen), fieldDrainRate = s.drain,
                fuelConversionRate = 0, status = s.status, failSafe = false }
        end,
        chargeReactor = function()
            if (s.status == 'cold' or s.status == 'cooling') and s.left + s.used >= 144 then s.status = 'warming_up' end
            return true
        end,
        activateReactor = function()
            if s.temp >= 2000 and (s.status == 'stopping' or s.status == 'warming_up' and s.sat >= math.floor(s.maxSat / 2) and s.field >= s.maxField / 2) then
                s.status = 'running'
            end
            return true
        end,
        stopReactor = function() if s.status == 'running' or s.status == 'warming_up' then s.status = 'stopping' end return true end,
    }
    local function gate(key)
        local on, flow = false, 0
        local function set() s[key] = on and flow or 0 end
        return { setOverrideEnabled = function(v) on = v; set() end, getOverrideEnabled = function() return on end,
            setFlowOverride = function(n)
                assert(n == math.floor(n) and n >= 0, 'flow must be a whole number, not ' .. tostring(n)); flow = n; set()
            end, getFlow = function() return s[key] end }
    end
    s.inGate, s.outGate = gate('gateIn'), gate('gateOut')
    s.pylon = { getEnergyStored = function() return math.floor(s.storage) end, getMaxEnergyStored = function() return s.storageMax end }
    return s
end
