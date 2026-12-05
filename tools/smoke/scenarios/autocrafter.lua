-- AUTOCRAFTER: the one-file Autocrafter installs, starts on boot, asks what it
-- makes (MY OWN here), says which
-- chest is missing, stops on Ctrl+T, its commands answer, and the menu
-- turns a recipe off. CraftOS-PC has no
-- turtles or chests, so the turtle API is a stand-in.
local function install(T)
    T.installRole("AUTOCRAFTER")
    T.reboot()
end

local function setUp(T)
    T.boot("AUTOCRAFTER")
    -- First start asks what it makes: COMPRESSOR, ESSENCE, ... MY OWN.
    T.waitFor("WHAT DOES THIS TURTLE MAKE?", { timeout = 20 })
    T.waitFor("COMPRESSOR", { timeout = 5 })
    T.shot("autocrafter configurations")
    T.type("5")
    T.waitFor("No chest next to the turtle", { timeout = 20 })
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
    T.waitFor("1 patterns", { timeout = 10 })
    T.waitFor("Cobblestone 1x-2x", { timeout = 5 })
    T.shot("autocrafter list")
    T.waitExit()
    T.noErrors()
end

-- The menu: see the recipe, turn it off, and leave.
local function menu(T)
    T.start("/turtleos/strategies/crafter/autocraft.lua menu")
    T.waitFor("AUTOCRAFTER MENU", { timeout = 10 })
    T.waitFor("RECIPES: 1 ON, 0 OFF", { timeout = 5 })
    T.shot("autocrafter menu")
    T.waitFor("FOCUS: EVERYTHING", { timeout = 5 })
    T.type("3")
    T.waitFor("TAP TO TURN ON/OFF", { timeout = 5 })
    T.waitFor("ON   Cobblestone 1x-2x", { timeout = 5 })
    T.type("1")
    T.waitFor("OFF  Cobblestone 1x-2x", { timeout = 5 })
    T.shot("autocrafter recipe off")
    T.type("q")
    T.waitFor("RECIPES: 0 ON, 1 OFF", { timeout = 5 })
    T.waitFor("FOCUS: NOTHING", { timeout = 5 })
    T.type("2")
    T.waitFor("FOCUS: WHAT SHOULD IT MAKE?", { timeout = 5 })
    T.waitFor("ALL THE COMPRESSED", { timeout = 5 })
    T.shot("autocrafter focus")
    T.type("q")
    T.waitFor("AUTOCRAFTER MENU", { timeout = 5 })
    T.type("7")
    T.waitExit()
    T.noErrors()
end

return { setup = function(T) T.turtle() end, phases = { install, setUp, commands, menu } }
