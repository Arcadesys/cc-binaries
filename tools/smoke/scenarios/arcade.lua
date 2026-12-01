-- ARCADE: install from the menu, reboot, then open and leave every game in Pine Arcade.
local function install(T)
    T.installRole("ARCADE", { { "WHAT DOES THIS CABINET PLAY?", function() T.tap("EVERY GAME") end } })
    T.waitFor("PLAY", { timeout = 60 })
    T.alive("Pine Arcade")
    T.reboot()
end

local function playEverything(T)
    T.boot("ARCADE")
    T.waitFor("PLAY", { timeout = 60 })
    T.alive("Pine Arcade")
    T.shot("menu")
    T.moving()
    if T.sounds() == 0 then T.fail("the menu played no sound on the speaker") end
    local seen, n = {}, 0
    for _ = 1, 30 do
        if T.find("CHOOSE WHAT STARTS AT BOOT") then break end
        local x, y = T.find("PLAY ")
        if not x then T.shot("no-play"); T.fail("no PLAY button on the menu") end
        local title = T.lines()[y]:sub(x + 5):match("^(.-)%s%s") or T.lines()[y]:sub(x + 5):match("^(.-)%s*$")
        if seen[title] then T.fail("went round the menu without reaching STARTUP") end
        seen[title] = true
        n = n + 1
        T.log("game " .. n .. ": " .. title)
        T.tap("PLAY " .. title:sub(1, 6))
        T.wait(4)
        T.alive(title)
        T.notBlank()
        T.shot(title)
        -- Leave by the X, or by Ctrl+T on every other game.
        if n % 2 == 1 then T.tapX() else T.ctrlT() end
        T.waitFor("PLAY", { timeout = 20 })
        T.alive("Pine Arcade after " .. title)
        T.key("right")
        T.wait(0.8)
    end
    if n < 5 then T.fail("only " .. n .. " games on the menu") end
    T.log(n .. " games opened and closed")
    -- The menu itself stops on Ctrl+T without an error.
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { phases = { install, playEverything }, setup = function(T) T.speaker("speaker_0") end }
