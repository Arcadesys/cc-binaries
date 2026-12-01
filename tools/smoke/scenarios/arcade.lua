-- ARCADE: install from the menu, reboot, then open every game from Pine Arcade's grid
-- (its attract mode, then the game itself) and leave it, by the X or by Ctrl+T.
local function install(T)
    T.installRole("ARCADE", { { "WHAT DOES THIS CABINET PLAY?", function() T.tap("EVERY GAME") end } })
    T.waitFor("TOUCH A GAME", { timeout = 60 })
    T.alive("Pine Arcade")
    T.reboot()
end

local function playEverything(T)
    T.boot("ARCADE")
    T.waitFor("TOUCH A GAME", { timeout = 60 })
    T.alive("Pine Arcade")
    T.shot("grid")
    T.moving(nil, 8)
    if T.sounds() ~= 0 then T.fail("the grid made a sound before anyone touched it") end
    local games = T.arcadeGames()
    if #games < 5 then T.fail("only " .. #games .. " games installed") end
    for n, g in ipairs(games) do
        T.log("game " .. n .. ": " .. g.title)
        T.arcadeGame(g.title, 1, n % 2 == 0)
        if n == 1 and T.sounds() == 0 then T.fail("Pine Arcade played no sound once touched") end
    end
    T.log(#games .. " games opened and closed")
    -- The menu itself stops on Ctrl+T without an error.
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { phases = { install, playEverything }, setup = function(T) T.speaker("speaker_0") end }
