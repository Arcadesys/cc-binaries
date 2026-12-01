-- DISCO: 3D wallpapers on every colour monitor; a tap moves a monitor to its next scene.
local function setup(T)
    T.monitor("monitor_0", 4, 3)
    T.monitor("monitor_1", 2, 2)
end

local function install(T)
    T.installRole("DISCO")
    T.reboot()
end

local function dance(T)
    T.boot("DISCO")
    T.wait(3)
    for _, m in ipairs({ "monitor_0", "monitor_1" }) do
        T.notBlank(m)
        T.moving(m, 6)
    end
    T.shot("dancing")
    T.tapAt(5, 5, "monitor_0")
    T.wait(3)
    T.alive("the wallpapers")
    T.shot("after a tap")
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { setup = setup, phases = { install, dance } }
