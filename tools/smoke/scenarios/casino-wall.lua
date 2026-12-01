-- CASINO race wall: the big race screen on an 8 x 6 monitor keeps moving.
local casino = dofile("/smoke/casino.lua")

local function setup(T)
    casino.setup(T)
    T.monitor("monitor_0", 8, 6)
end

local function wall(T)
    T.boot("CASINO")
    T.wait(5)
    T.alive("the race wall")
    T.notBlank("monitor_0")
    T.moving("monitor_0", 8)
    T.shot("race wall")
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { setup = setup, phases = { function(T) casino.install(T, "RACE WALL") end, wall } }
