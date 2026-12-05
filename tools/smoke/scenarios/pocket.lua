-- POCKET TO-DO: installs from MORE, starts on boot with nothing to do, adds a
-- task with A, marks it done with D, and the shell's todo command answers.
local function install(T)
    T.installRole("MORE", { { "MORE PROGRAMS", function(T) T.tap("POCKET TO-DO") end } })
    T.reboot()
end

local function screen(T)
    T.boot("POCKET TO-DO")
    T.waitFor("NEXT UP", { timeout = 20 })
    T.waitFor("Nothing to do!", { timeout = 10 })
    T.shot("pocket empty")
    T.type("a")
    T.waitFor("What do you need to do?", { timeout = 10 })
    T.answer("Mine osmium")
    T.waitFor("DO IT NEXT", { timeout = 10 })
    T.type("1")
    T.waitFor("Mine osmium", { timeout = 10 })
    T.waitFor("D DONE", { timeout = 10 })
    T.shot("pocket next up")
    T.type("d")
    T.waitFor("Done: Mine osmium", { timeout = 10 })
    T.waitFor("Nothing to do!", { timeout = 10 })
    T.type("t")
    T.waitFor("TASKS: 0", { timeout = 10 })
    T.type("b")
    T.waitFor("NEXT UP", { timeout = 10 })
    T.type("q")
    T.waitFor("To-do closed", { timeout = 10 })
    T.noErrors()
    T.reboot()
end

local function commands(T)
    T.start("/pocket-todo/todo.lua add Get a jetpack")
    T.waitFor("Added: Get a jetpack", { timeout = 10 })
    T.waitExit()
    T.start("/pocket-todo/todo.lua list")
    T.waitFor("1 Get a jetpack", { timeout = 10 })
    T.waitExit()
    T.noErrors()
end

return { phases = { install, screen, commands } }
