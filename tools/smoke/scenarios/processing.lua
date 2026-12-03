-- PROCESSING: Mekanism Processing installs, starts on boot, says there is no RS
-- Bridge (CraftOS-PC has no Refined Storage), adds a ready-made pattern with P,
-- turns it off and on with its number, shows it on a monitor, and its commands answer.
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
    T.type("p")
    T.waitFor("ADD A PATTERN", { timeout = 10 })
    T.shot("processing presets")
    T.type("4")
    T.waitFor("Cobblestone to gravel", { timeout = 10 })
    T.waitFor("Cobblestone to gravel", { timeout = 10, on = "monitor_0" })
    T.waitFor("WAITING", { timeout = 10 })
    T.type("1")
    T.waitGone("WAITING", { timeout = 10 })
    T.shot("processing pattern off")
    T.type("1")
    T.waitFor("WAITING", { timeout = 10 })
    T.alive("Mekanism Processing")
    T.type("q")
    T.waitFor("Mekanism Processing stopped", { timeout = 10 })
    T.noErrors()
    T.reboot()
end

-- Its commands, from the shell (no boot, so nothing else is running).
local function commands(T)
    T.start("/mek-processor/process.lua list")
    T.waitFor("1 patterns", { timeout = 10 })
    T.waitExit()
    T.start("/mek-processor/process.lua add")
    T.waitFor("Paste one pattern", { timeout = 10 })
    T.answer('{"machine":"enrichment","tag":"c:raw_materials"}')
    T.waitFor("Added 1 patterns", { timeout = 10 })
    T.waitExit()
    T.start("/mek-processor/process.lua machines")
    T.waitFor("RS Bridge: NOT FOUND", { timeout = 10 })
    T.waitExit()
    T.noErrors()
end

return { setup = setup, phases = { install, screen, commands } }
