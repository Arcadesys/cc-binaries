-- CASINO game cabinet: Pine Arcade with credits. Opens the first game and leaves it.
local casino = dofile("/smoke/casino.lua")

local function play(T)
    T.boot("CASINO")
    T.waitFor("TOUCH A GAME", { timeout = 60 })
    T.alive("the casino menu")
    T.shot("grid")
    local g = T.arcadeGames()[1]
    T.arcadeGame(g.title, 1)
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { setup = casino.setup, phases = { function(T) casino.install(T, "GAME CABINET") end, play } }
