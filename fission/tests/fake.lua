-- A pretend Mekanism fission reactor peripheral, with the same errors Mekanism gives.
return function(o)
    o = o or {}
    local s = { active = o.active or false, temp = o.temp or 300, damage = o.damage or 0,
        coolant = o.coolant or 1, heated = o.heated or 0, waste = o.waste or 0, fuel = o.fuel or 0.8,
        burn = o.burn or 2, maxBurn = o.maxBurn or 40, locked = o.locked or false, formed = o.formed ~= false,
        calls = {} }
    local p = {}
    local function need() if not s.formed then error('Multiblock is not formed.', 0) end end
    local function getter(f) return function() need(); return f() end end
    p.isFormed = function() return s.formed end
    p.getStatus = getter(function() return s.active end)
    p.getTemperature = getter(function() return s.temp end)
    p.getDamagePercent = getter(function() return s.damage end)
    p.getCoolantFilledPercentage = getter(function() return s.coolant end)
    p.getHeatedCoolantFilledPercentage = getter(function() return s.heated end)
    p.getWasteFilledPercentage = getter(function() return s.waste end)
    p.getFuelFilledPercentage = getter(function() return s.fuel end)
    p.getBurnRate = getter(function() return s.burn end)
    p.getActualBurnRate = getter(function() return s.active and s.burn or 0 end)
    p.getMaxBurnRate = getter(function() return s.maxBurn end)
    p.isForceDisabled = getter(function() return s.locked end)
    p.getHeatingRate = getter(function() return s.active and 1000 or 0 end)
    p.scram = function()
        need(); s.calls[#s.calls + 1] = 'scram'
        if not s.active then error('Scram requires the reactor to be active.', 0) end
        s.active = false
    end
    p.activate = function()
        need(); s.calls[#s.calls + 1] = 'activate'
        if s.active then error('Reactor is already active.', 0) end
        if s.locked then error('Reactor must reach safe damage and temperature levels before it can be reactivated.', 0) end
        s.active = true
    end
    p.setBurnRate = function(rate)
        need()
        if rate < 0 or rate > s.maxBurn then error(('Burn Rate \'%.2f\' is out of range'):format(rate), 0) end
        s.burn = rate
    end
    return p, s
end
