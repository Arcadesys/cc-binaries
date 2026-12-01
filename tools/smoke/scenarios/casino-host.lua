-- CASINO house bank: set up with three chests on the wired network, then it runs.
local casino = dofile("/smoke/casino.lua")

local function setup(T)
    casino.setup(T)
    T.chest("minecraft:chest_0", { { name = "minecraft:iron_ingot", count = 64 } })
    T.chest("minecraft:chest_1")
    T.chest("minecraft:chest_2")
end

local answers = {
    { "Bank inventory peripheral", function(T) T.answer("minecraft:chest_0") end },
    { "Cashier intake inventory", function(T) T.answer("minecraft:chest_1") end },
    { "Cashier output inventory", function(T) T.answer("minecraft:chest_2") end },
    { "station computer IDs", function(T) T.answer("1") end },
    { "display computer IDs", function(T) T.answer("2") end },
    { "cashier computer IDs", function(T) T.answer("3") end },
}

local function host(T)
    T.boot("CASINO")
    T.wait(5)
    T.alive("the house bank")
    T.notBlank()
    T.shot("house bank")
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { setup = setup, phases = { function(T) casino.install(T, "HOUSE BANK", answers) end, host } }
