-- Shared by the casino-* scenarios: install one CASINO job from the menus, with a
-- wired modem on the back. No house bank runs, so nothing finds one (that's fine:
-- computers look the bank up by name when they need it).
local M = {}

function M.install(T, job, extra)
    local answers = {
        { "CASINO: WHAT IS THIS COMPUTER?", function() T.tap(job) end },
        { "ADMIN PIN?", function() T.enter() end },
        { "WHAT DOES THIS CABINET PLAY?", function() T.tap("EVERY GAME") end },
    }
    for _, a in ipairs(extra or {}) do answers[#answers + 1] = a end
    T.installRole("CASINO", answers)
    T.reboot()
end

function M.setup(T)
    T.attach("back", "modem")
    T.speaker("speaker_0")
end

return M
