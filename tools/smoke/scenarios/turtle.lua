-- TURTLE: TurtleOS installs and its job menu comes up. CraftOS-PC has no turtles,
-- so the turtle API is a stand-in where every move works.
local function install(T)
    T.installRole("TURTLE")
    T.reboot()
end

local function menu(T)
    T.boot("TURTLE")
    T.waitFor("Exit to shell", { timeout = 20 })
    T.alive("TurtleOS")
    T.shot("turtleos")
    -- Move down the job list; the menu must keep going.
    T.key("down"); T.key("down")
    T.wait(1)
    T.alive("the TurtleOS menu")
    T.shot("turtleos moved")
end

return { setup = function(T) T.turtle() end, phases = { install, menu } }
