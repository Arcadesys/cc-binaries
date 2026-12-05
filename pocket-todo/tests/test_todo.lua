-- Pocket To-Do on a 26 x 20 pocket screen. Run: python3 pocket-todo/tests/run.py [OUT_DIR]
local TODO = "/src/pocket-todo/todo.lua"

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
local function hasNot(word)
    return function()
        assert(not __screen.text():find(word, 1, true), word .. " still on screen:\n" .. __screen.text())
    end
end
-- A tap on the middle of a word.
local function tap(word)
    return function()
        for y = 1, 30 do
            local x = __screen.line(y):find(word, 1, true)
            if x then os.queueEvent("mouse_click", 1, x + math.floor(#word / 2), y); return end
        end
        error("no " .. word .. " to tap:\n" .. __screen.text())
    end
end
local function char(c) return { "char", c } end
local function seed()
    local f = fs.open("/.todo.json", "w")
    f.write(textutils.serializeJSON({ tasks = {
        { text = "Build a Mekanism Enrichment Chamber for ore doubling" },
        { text = "Find a Nether fortress" },
        { text = "Craft inferium seeds" },
        { text = "Set up the RS Bridge" },
        { text = "Make an elytra" },
        { text = "Tame a cat for the base" },
        { text = "Sort the storage chests" },
    }, done = { { text = "Make a pocket computer" } }, apps = {} }))
    f.close()
end
local function data()
    local f = fs.open("/.todo.json", "r"); local v = textutils.unserializeJSON(f.readAll()); f.close(); return v
end

return {
    { "empty: says nothing to do, A adds the first task, it shows as NEXT UP", function(T)
        _G.__answers = { "Mine 64 osmium ore" }
        T.ok(shell.run(TODO), "todo ran")
        T.eq(data().tasks[1].text, "Mine 64 osmium ore", "saved")
    end, script = {
        has("Nothing to do!"), has("A  ADD A TASK"), function() shot("1-empty") end,
        char("a"),
        has("DO IT NEXT"), function() shot("2-where") end,
        char("1"),
        has("NEXT UP"), has("Mine 64 osmium ore"), has("Added. It's next."), has("D DONE"),
        char("q"),
    } },
    { "home: the next task big, then the rest; D finishes it, L moves it to the end", function(T)
        seed()
        T.ok(shell.run(TODO), "todo ran")
        local d = data()
        T.eq(d.tasks[1].text, "Craft inferium seeds", "two down")
        T.eq(d.tasks[#d.tasks].text, "Find a Nether fortress", "later goes last")
        T.eq(d.done[1].text, "Build a Mekanism Enrichment Chamber for ore doubling", "finished first")
    end, script = {
        has("NEXT UP"), has("Enrichment"), has("THEN:"), has("2 Find a Nether fortress"), has("T TASKS"),
        function() shot("3-home") end,
        tap("D DONE"),
        has("Done: Build a Mekanism"), has("Find a Nether fortress"),
        function() shot("4-done-flash") end,
        tap("L LATER"),
        has("Moved to the end."),
        char("q"),
    } },
    { "tasks: pick one, move it to the top, delete one, see finished, redo it", function(T)
        seed()
        T.ok(shell.run(TODO), "todo ran")
        local d = data()
        T.eq(d.tasks[1].text, "Make a pocket computer", "redone goes on top")
        T.eq(d.tasks[2].text, "Craft inferium seeds", "moved to top before")
        T.eq(#d.tasks, 7, "one deleted, one back")
        T.eq(#d.done, 0, "redone leaves finished")
    end, script = {
        char("t"),
        has("TASKS: 7"), has(">1 Build"),
        { "key", keys.down }, { "key", keys.down },
        has(">3 Craft inferium"),
        function() shot("5-tasks") end,
        tap("T TOP"),
        has(">1 Craft inferium"),
        char("4"), has(">4 Set up the RS"),
        char("x"), has("DELETE?"), function() shot("6-delete") end, char("1"),
        has("TASKS: 6"), hasNot("Set up the RS"),
        char("f"), has("FINISHED: 1"), has("[x] Make a pocket"),
        function() shot("7-finished") end,
        char("r"), has("FINISHED: 0"),
        char("b"), has("TASKS: 7"),
        char("b"), has("NEXT UP"),
        char("q"),
    } },
    { "apps: lists GPS and the shell; a new app runs; shell quits", function(T)
        _G.__answers = { "Hello", "/src/pocket-todo/tests/hello.lua" }
        T.ok(shell.run(TODO), "todo ran")
        T.eq(data().apps[1].name, "Hello", "app saved")
        T.ok(_G.__hello, "app ran")
    end, script = {
        char("p"),
        has("APPS"), has("Where am I? (GPS)"), has("Shell (quit to-do)"),
        char("n"),
        has("2 Hello"), has("1 Pine Tube (sound)"),
        function() shot("8-apps") end,
        char("2"), char("o"),
        has("Any key: back"), { "key", keys.enter },
        has("APPS"),
        char("4"), char("o"),
        has("To-do closed"),
    } },
    { "commands: todo add, todo next, todo list", function(T)
        T.ok(shell.run(TODO, "add", "Get", "a", "jetpack"), "add")
        T.ok(shell.run(TODO, "next", "Eat"), "next")
        T.ok(shell.run(TODO, "list"), "list")
        T.ok(__screen.text():find("1 Eat\n2 Get a jetpack", 1, true), __screen.text())
    end },
}
