-- PROCESSING: Mekanism Processing installs, starts on boot, says there is no RS
-- Bridge (CraftOS-PC has no Refined Storage), adds a ready-made pattern with P,
-- turns it off and on with its number, shows it on a monitor, deletes it with D,
-- and its commands answer.
local function setup(T)
    T.monitor("monitor_0", 3, 2)
end

local function install(T)
    -- PROCESSING is under MORE, so the main menu keeps two lines per choice.
    T.installRole("MORE", { { "MORE PROGRAMS", function(T) T.tap("PROCESSING") end } })
    T.reboot()
end

local function screen(T)
    T.boot("PROCESSING")
    T.waitFor("MEKANISM PROCESSING", { timeout = 20 })
    T.waitFor("NO RS BRIDGE FOUND", { timeout = 10 })
    T.waitFor("No patterns yet", { timeout = 5 })
    T.shot("processing empty")
    -- Picking from storage needs the bridge: it says so.
    T.type("p")
    T.waitFor("ADD A PATTERN", { timeout = 10 })
    T.type("1")
    T.waitFor("NO RS BRIDGE: can't see storage", { timeout = 10 })
    T.type("x")
    -- A ready-made pattern.
    T.type("p")
    T.waitFor("ADD A PATTERN", { timeout = 10 })
    T.type("2")
    T.waitFor("READY-MADE PATTERNS", { timeout = 10 })
    T.shot("processing ready-made")
    T.type("5")
    T.waitFor("ADDED: Cobblestone", { timeout = 10 })
    T.type("x")
    T.waitFor("1 Cobblestone", { timeout = 10 })
    T.waitFor("Cobblestone", { timeout = 10, on = "monitor_0" })
    -- Off and on again.
    T.waitFor("WAITING", { timeout = 10 })
    T.type("1")
    T.waitGone("WAITING", { timeout = 10 })
    T.shot("processing pattern off")
    T.type("1")
    T.waitFor("WAITING", { timeout = 10 })
    T.alive("Mekanism Processing")
    -- S: the dust smelter, on and then off.
    T.type("s")
    T.waitFor("SMELT EVERY DUST INTO INGOTS?", { timeout = 10 })
    T.type("1")
    T.waitFor("DUST SMELTER ON", { timeout = 10 })
    T.type("x")
    T.waitFor("2 Dust to ingots", { timeout = 10 })
    T.type("d")
    T.waitFor("DELETE WHICH ONE?", { timeout = 10 })
    T.type("2")
    T.waitFor("DELETED: Dust to ingots", { timeout = 10 })
    T.type("x")
    -- Delete it.
    T.type("d")
    T.waitFor("DELETE WHICH ONE?", { timeout = 10 })
    T.type("1")
    T.waitFor("DELETED: Cobblestone", { timeout = 10 })
    T.type("x")
    T.waitFor("No patterns yet", { timeout = 10 })
    T.type("q")
    T.waitFor("Mekanism Processing stopped", { timeout = 10 })
    T.noErrors()
    T.reboot()
end

-- Its commands, from the shell (no boot, so nothing else is running).
local function commands(T)
    -- One add with a list: a Mekanism pattern and a Crafter pattern in the turtle
    -- Autocrafter's format. (A second add would match the first one's words
    -- still on screen and type before the program reads.)
    T.start("/mek-processor/process.lua add")
    T.waitFor("Paste one pattern", { timeout = 10 })
    T.answer('[{"item":"minecraft:raw_iron","process":"enriching","keep":64},{"name":"Clay ball","process":"crafting","pattern":"EF |FE ","key":{"E":"mysticalagriculture:water_essence","F":"mysticalagriculture:dirt_essence"}}]')
    T.waitFor("Added 2 patterns", { timeout = 10 })
    T.waitExit()
    T.start("/mek-processor/process.lua list")
    T.waitFor("1 Raw Iron  ENRICH  keep 64", { timeout = 10 })
    T.waitFor("2 Clay ball  CRAFT", { timeout = 10 })
    T.waitExit()
    T.start("/mek-processor/process.lua factories")
    T.waitFor("RS Bridge: NOT FOUND", { timeout = 10 })
    T.waitFor("CRAFTER: none", { timeout = 10 })
    T.waitExit()
    T.noErrors()
end

return { setup = setup, phases = { install, screen, commands } }
