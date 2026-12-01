-- Shared by the casino-* scenarios: install one CASINO job from the menus, with a
-- wired modem on the back and the house bank as computer 5.
local M = {}

function M.install(T, job, extra)
    local answers = {
        { "CASINO: WHAT IS THIS COMPUTER?", function() T.tap(job) end },
        { "HOUSE BANK COMPUTER ID?", function() T.answer("5") end },
        { "ADMIN PIN?", function() T.enter() end },
        { "WHAT DOES THIS CABINET PLAY?", function() T.tap("EVERY GAME") end },
    }
    for _, a in ipairs(extra or {}) do answers[#answers + 1] = a end
    T.installRole("CASINO", answers)
    T.reboot()
end

function M.setup(T)
    T.attach("back", "modem")
    T.attach("top", "speaker")
end

return M
