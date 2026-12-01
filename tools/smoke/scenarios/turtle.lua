-- TURTLE: TurtleOS installs and its job menu comes up. CraftOS-PC has no turtles,
-- so the turtle API is a stand-in where every move works.
local function install(T)
    T.installRole("TURTLE")
    T.reboot()
end

local function menu(T)
    T.log("files: " .. table.concat(fs.list("/"), " ") .. " | turtleos: " .. table.concat(fs.isDir("/turtleos") and fs.list("/turtleos") or {}, " "))
    T.boot("TURTLE")
    T.wait(4)
    T.alive("TurtleOS")
    T.notBlank()
    T.shot("turtleos")
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { setup = function(T) T.turtle() end, phases = { install, menu } }
