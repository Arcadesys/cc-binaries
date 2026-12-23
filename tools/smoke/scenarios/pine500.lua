-- PINE 500: its own install, the driving game. With no modem (CraftOS-PC has none here)
-- the computer races three bots. Starts a race on EASY, where the car works its own gas.
local function install(T)
    T.installRole("MORE", { { "MORE PROGRAMS", function(T) T.tap("PINE 500") end } })
    T.reboot()
end

local function play(T)
    T.boot("PINE 500")
    T.waitFor("PINE SPEEDWAY", { timeout = 20 })
    T.waitFor("you vs 3 bots", { timeout = 10 })
    T.waitFor("EASY", { timeout = 5 })
    T.shot("pine 500 lobby")
    T.enter()
    -- It starts on EASY: the car drives off by itself.
    T.waitFor("GAS ON", { timeout = 10 })
    T.wait(8)
    T.moving(nil, 5)
    T.alive("Pine 500")
    T.shot("pine 500 racing")
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { phases = { install, play } }
