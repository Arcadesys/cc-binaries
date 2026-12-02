-- CASINO house bank: data only. Setup asks for no chests and no computer IDs.
local casino = dofile("/smoke/casino.lua")

local function setup(T)
    casino.setup(T)
end

local function host(T)
    T.boot("CASINO")
    T.wait(5)
    T.alive("the house bank")
    T.notBlank()
    T.waitFor("HOUSE BANK", { timeout = 10 })
    T.shot("house bank")
    T.ctrlT()
    T.wait(2)
    T.noErrors()
end

return { setup = setup, phases = { function(T) casino.install(T, "HOUSE BANK") end, host } }
