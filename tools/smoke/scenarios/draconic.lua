-- DRACONIC: Draconic Reactor installs, starts on boot, says there is no reactor
-- (CraftOS-PC has no Draconic Evolution), shows it on a monitor, Q closes it, and its
-- commands answer.
local function setup(T)
    T.monitor("monitor_0", 5, 3)
end

local function install(T)
    T.installRole("MORE", { { "MORE PROGRAMS", function(T) T.tap("DRACONIC REACTOR") end } })
    T.reboot()
end

local function screen(T)
    T.boot("DRACONIC REACTOR")
    T.waitFor("REACTOR NOT FOUND", { timeout = 20 })
    T.waitFor("REACTOR NOT FOUND", { timeout = 10, on = "monitor_0" })
    T.waitFor("START", { timeout = 5 })
    T.shot("reactor not found")
    -- START and G with nothing there do nothing harmful.
    T.type("r")
    T.type("g")
    T.waitFor("modem on each flux gate", { timeout = 5 })
    T.alive("Draconic Reactor")
    T.type("q")
    T.waitFor("Draconic Reactor closed", { timeout = 10 })
    T.noErrors()
    T.reboot()
end

local function commands(T)
    T.start("/draconic/reactor.lua limits")
    T.waitFor("maxTemp", { timeout = 10 })
    T.waitFor("8000 C", { timeout = 10 })
    T.waitExit()
    T.start("/draconic/reactor.lua set maxTemp 20000")
    T.waitFor("past what is safe", { timeout = 10 })
    T.waitFor("8500 C", { timeout = 10 })
    T.waitExit()
    T.start("/draconic/reactor.lua gates")
    T.waitFor("No flux gates found", { timeout = 10 })
    T.waitExit()
    T.start("/draconic/reactor.lua status")
    T.waitFor("REACTOR NOT FOUND", { timeout = 10 })
    T.waitExit()
    T.noErrors()
end

return { setup = setup, phases = { install, screen, commands } }
