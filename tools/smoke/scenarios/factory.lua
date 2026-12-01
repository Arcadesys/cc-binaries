-- FACTORY: the factory dashboard and storage genie start, and draw, with no RS Bridge.
local function setup(T)
    T.monitor("monitor_0", 3, 2)
end

local function install(T)
    T.installRole("FACTORY")
    T.reboot()
end

local function dashboard(T)
    T.boot("FACTORY")
    T.wait(5)
    T.alive("the factory dashboard")
    T.notBlank()
    T.shot("dashboard")
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { setup = setup, phases = { install, dashboard } }
