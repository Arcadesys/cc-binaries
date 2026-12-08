-- PINE FACE: its own install. It boots straight into the game; with no modem (CraftOS-PC
-- has none here) the computer hosts a game against three bots, and the match starts.
local function install(T)
    -- PINE FACE is under MORE, so the main menu keeps two lines per choice.
    T.installRole("MORE", { { "MORE PROGRAMS", function(T) T.tap("PINE FACE") end } })
    T.reboot()
end

local function play(T)
    T.boot("PINE FACE")
    T.waitFor("P I N E   F A C E", { timeout = 20 })
    T.waitFor("you vs 3 bots", { timeout = 10 })
    T.shot("pine face lobby")
    T.enter()
    T.wait(3)
    T.alive("Pine Face")
    T.shot("pine face playing")
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { phases = { install, play } }
