-- THEATER: Pine Tube installs, finds the converter (run.py's stand-in answers
-- /health), and the theater asks what to watch. Playing needs the real converter.
local function setup(T)
    T.monitor("monitor_0", 4, 3)
    T.attach("top", "speaker")
end

local function install(T)
    T.installRole("THEATER", { { "CONVERTER ADDRESS?", function()
        T.answer(T.base)
        if T.waitFor({ "Found it.", "Couldn't reach" }) ~= "Found it." then
            T.fail("the installer could not reach the converter stand-in")
        end
    end } })
    T.reboot()
end

local function theater(T)
    T.boot("THEATER")
    T.waitFor("What should we watch?", { timeout = 20 })
    T.alive("Pine Tube")
    T.notBlank("monitor_0")
    T.shot("theater")
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { setup = setup, phases = { install, theater } }
