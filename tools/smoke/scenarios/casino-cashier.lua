-- CASINO cashier: iron in, credits out. Starts and draws its screen.
local casino = dofile("/smoke/casino.lua")

local function setup(T)
    casino.setup(T)
    T.monitor("monitor_0", 3, 2)
end

local function cashier(T)
    T.boot("CASINO")
    T.wait(5)
    T.alive("the cashier")
    T.shot("cashier")
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { setup = setup, phases = { function(T) casino.install(T, "CASHIER") end, cashier } }
