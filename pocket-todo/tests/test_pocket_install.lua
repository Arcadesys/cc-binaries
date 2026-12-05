-- The root installer on a pocket computer (26 x 20, `pocket` API present):
-- MORE -> POCKET TO-DO installs from this checkout, fits the disk, boots into
-- the to-do list. Run: python3 pocket-todo/tests/run.py [OUT_DIR]
local ROOT = "/src/install.lua"

local function shot(name)
    _G.__shots = _G.__shots or {}
    local w, h = __screen.getSize()
    local cells = {}
    for y = 1, h do for x = 1, w do
        local c = __screen.cells[y * 1000 + x] or { " ", 1, 32768 }
        cells[#cells + 1] = { string.byte(c[1]), c[2], c[3] }
    end end
    _G.__shots[#_G.__shots + 1] = { name = name, w = w, h = h, cells = cells }
end
local function has(word)
    return function()
        assert(__screen.text():find(word, 1, true), "no " .. word .. " on screen:\n" .. __screen.text())
    end
end
local function tap(word)
    return function()
        for y = 1, 30 do
            local x = __screen.line(y):find(word, 1, true)
            if x then os.queueEvent("mouse_click", 1, x + 1, y); return end
        end
        error("no " .. word .. " to tap:\n" .. __screen.text())
    end
end
local function pocketOn() _G.pocket = { equipBack = function() return false end, unequipBack = function() return false end } end

return {
    { "pocket: MORE -> POCKET TO-DO installs, fits the disk, boots into the list", function(T)
        pocketOn()
        T.ok(shell.run(ROOT), "installer ran:\n" .. __screen.text())
        for _, p in ipairs({ "/pocket-todo/todo.lua", "/pocket-todo/listen.lua", "/startup.lua", "/cc/install.lua" }) do
            T.ok(fs.exists(p), p .. " installed")
        end
        T.eq(shell.aliases().todo, "/pocket-todo/todo.lua", "todo alias")
        T.eq(shell.aliases().listen, "/pocket-todo/listen.lua", "listen alias")
        local used = 1000000 - fs.getFreeSpace("/")
        T.ok(used < 200000, "uses " .. used .. " bytes")
        T.log("POCKET install uses " .. used .. " bytes")
        _G.pocket = nil
    end, script = {
        has("WHAT IS THIS COMPUTER FOR?"), has("1  POCKET TO-DO"), has("Tap, or type a number."),
        function()
            assert(not __screen.text():find("TURTLE", 1, true), "no turtle jobs on a pocket:\n" .. __screen.text())
            shot("12-install-menu")
        end,
        tap("POCKET TO-DO"),
        4,
        has("NEXT UP"), has("Nothing to do!"),
        { "char", "q" },
    } },
    { "computer: POCKET TO-DO stays under MORE", function(T)
        _G.pocket = nil
        T.ok(shell.run(ROOT), "installer ran")
    end, script = {
        has("8  MORE"),
        function() assert(not __screen.text():find("POCKET", 1, true), "not on a computer's main menu:\n" .. __screen.text()) end,
        { "char", "8" }, has("POCKET TO-DO"), { "char", "q" },
    } },
    { "pocket: `install pocket` by name, then a reboot starts the to-do list", function(T)
        pocketOn()
        T.ok(shell.run(ROOT, "pocket", "--no-run"), "installer ran:\n" .. __screen.text())
        T.ok(shell.run("/startup.lua"), "startup ran:\n" .. __screen.text())
        _G.pocket = nil
    end, script = {
        3, has("NEXT UP"), has("A  ADD A TASK"),
        { "char", "q" },
    } },
}
