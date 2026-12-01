-- CASINO betting kiosk: the touch screen under the race wall comes up and takes a tap.
local casino = dofile("/smoke/casino.lua")

local function setup(T)
    casino.setup(T)
    T.monitor("monitor_0", 3, 2)
end

local function kiosk(T)
    T.boot("CASINO")
    T.wait(5)
    T.alive("the kiosk")
    T.notBlank("monitor_0")
    T.shot("kiosk")
    local w, h = 30, 10
    T.tapAt(5, 5, "monitor_0")
    T.wait(2)
    T.alive("the kiosk after a tap")
    T.shot("kiosk tapped")
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { setup = setup, phases = { function(T) casino.install(T, "BETTING KIOSK") end, kiosk } }
