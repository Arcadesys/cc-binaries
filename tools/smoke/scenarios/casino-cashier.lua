-- CASINO cashier: iron in, credits out. It has its own storage and moves the iron
-- itself; the house bank only keeps the numbers. Starts and draws its screen.
local casino = dofile("/smoke/casino.lua")

local function setup(T)
    casino.setup(T)
    T.monitor("monitor_0", 3, 2)
    T.chest("minecraft:chest_0", { { name = "minecraft:iron_ingot", count = 64 } })
    T.chest("minecraft:chest_1")
    T.chest("minecraft:chest_2")
end

-- No storage questions: the cashier finds chest_0 (it holds the iron) as storage,
-- chest_1 as intake and chest_2 as payout by itself.
local answers = {}

local function cashier(T)
    T.boot("CASINO")
    T.wait(5)
    T.alive("the cashier")
    T.shot("cashier")
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { setup = setup, phases = { function(T) casino.install(T, "CASHIER", answers) end, cashier } }
