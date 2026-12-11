-- REACTOR: Fission Reactor installs, starts on boot, says there is no reactor
-- (CraftOS-PC has no Mekanism), shows it on a monitor, Q closes it, and its
-- commands answer.
local function setup(T)
    T.monitor("monitor_0", 5, 3)
end

local function install(T)
    T.installRole("MORE", { { "MORE PROGRAMS", function(T) T.tap("FISSION REACTOR") end } })
    T.reboot()
end

local function screen(T)
    T.boot("FISSION REACTOR")
    T.waitFor("FISSION REACTOR", { timeout = 20 })
    T.waitFor("REACTOR NOT FOUND", { timeout = 10 })
    T.waitFor("REACTOR NOT FOUND", { timeout = 10, on = "monitor_0" })
    T.waitFor("START", { timeout = 5 })
    T.shot("reactor not found")
    -- START with no reactor does nothing harmful.
    T.type("r")
    T.alive("Fission Reactor")
    T.type("q")
    T.waitFor("Fission Reactor closed", { timeout = 10 })
    T.noErrors()
    T.reboot()
end

local function commands(T)
    T.start("/fission/reactor.lua limits")
    T.waitFor("maxTemp", { timeout = 10 })
    T.waitFor("1000 K", { timeout = 10 })
    T.waitExit()
    T.start("/fission/reactor.lua set maxTemp 5000")
    T.waitFor("past the safe ceiling", { timeout = 10 })
    T.waitFor("1150 K", { timeout = 10 })
    T.waitExit()
    T.start("/fission/reactor.lua status")
    T.waitFor("REACTOR NOT FOUND", { timeout = 10 })
    T.waitExit()
    T.noErrors()
end

return { setup = setup, phases = { install, screen, commands } }
