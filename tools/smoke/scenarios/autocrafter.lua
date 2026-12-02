-- AUTOCRAFTER: the one-file Autocrafter installs, starts on boot, says which
-- chest is missing, stops on Ctrl+T, and its commands answer. CraftOS-PC has no
-- turtles or chests, so the turtle API is a stand-in.
local function install(T)
    T.installRole("AUTOCRAFTER")
    T.reboot()
end

local function setUp(T)
    T.boot("AUTOCRAFTER")
    T.waitFor("No INPUT chest", { timeout = 20 })
    T.alive("the Autocrafter")
    T.shot("autocrafter set up")
    T.ctrlT()
    T.wait(1)
    T.noErrors()
    T.reboot()
end

-- Its commands, from the shell (no boot, so nothing else is running).
local function commands(T)
    T.start("/turtleos/strategies/crafter/autocraft.lua load compress cobblestone 2x")
    T.waitFor("Added 1 patterns", { timeout = 10 })
    T.waitExit()
    T.start("/turtleos/strategies/crafter/autocraft.lua list")
    T.waitFor("6 patterns", { timeout = 10 })
    T.waitFor("Cobblestone 1x-2x", { timeout = 5 })
    T.shot("autocrafter list")
    T.waitExit()
    T.noErrors()
end

return { setup = function(T) T.turtle() end, phases = { install, setUp, commands } }
