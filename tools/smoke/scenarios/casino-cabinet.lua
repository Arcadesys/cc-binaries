-- CASINO game cabinet: Pine Arcade with credits. Opens a game and leaves it.
local casino = dofile("/smoke/casino.lua")

local function play(T)
    T.boot("CASINO")
    T.waitFor("PLAY", { timeout = 60 })
    T.alive("the casino menu")
    T.shot("menu")
    local x, y = T.find("PLAY ")
    local title = T.lines()[y]:sub(x + 5):match("^(.-)%s%s") or T.lines()[y]:sub(x + 5):match("^(.-)%s*$")
    T.tap("PLAY " .. title:sub(1, 6))
    T.wait(4)
    T.alive(title)
    T.shot(title)
    T.tapX()
    T.waitFor("PLAY", { timeout = 20 })
    T.alive("the casino menu after " .. title)
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { setup = casino.setup, phases = { function(T) casino.install(T, "GAME CABINET") end, play } }
