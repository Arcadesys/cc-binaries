-- An ARCADE cabinet that plays one game (Pine Jack; Slots is Casino only): attract mode (a silent demo with TOUCH TO
-- PLAY) until a tap, the real game, then back to attract mode after the X.
local function install(T)
    T.installRole("ARCADE", { { "WHAT DOES THIS CABINET PLAY?", function() T.tap("PINE JACK") end } })
    T.reboot()
end

local function attract(T)
    T.boot("ARCADE")
    T.waitFor("TOUCH TO PLAY", { timeout = 30 })
    T.shot("attract")
    T.moving(nil, 8)
    T.alive("attract mode")
    local w, h = T.W, T.H
    T.tapAt(math.floor(w / 2), math.floor(h / 2))
    T.waitGone("TOUCH TO PLAY", { timeout = 10 })
    T.wait(3)
    T.alive("Pine Jack")
    T.shot("playing")
    T.tapX()
    T.waitFor("TOUCH TO PLAY", { timeout = 20 })
    T.alive("attract mode after the game")
    T.shot("back to attract")
end

return { phases = { install, attract } }
