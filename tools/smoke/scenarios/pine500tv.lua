-- PINE 500 SCREEN: the spectator screen. CraftOS-PC has no modem here, so it shows that it
-- needs one, and keeps running until it gets one.
local function install(T)
    T.installRole("MORE", { { "MORE PROGRAMS", function(T) T.tap("PINE 500 SCREEN") end } })
    T.reboot()
end

local function play(T)
    T.boot("PINE 500 SCREEN")
    T.waitFor("SPECTATOR SCREEN", { timeout = 20 })
    T.wait(5)
    T.alive("Pine 500 spectator screen")
    T.shot("pine 500 spectator screen")
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { phases = { install, play } }
