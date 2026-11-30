-- supremium.lua: turns 4 stacks (256) of Inferium Essence into 1 Supremium
-- Essence on a Crafting Turtle. Each tier is 4 essence around an Infusion
-- Crystal: 256 inferium -> 64 prudentium -> 16 tertium -> 4 imperium -> 1.
--
-- Setup:
--   * Inferium is piped straight into the turtle's inventory.
--   * One Infusion Crystal sits anywhere in the turtle's inventory
--     (a Master Infusion Crystal never wears out).
--   * A chest ON TOP of the turtle. Supremium goes there. The turtle also
--     parks things there while it works and takes them back later.
-- Hold Ctrl+T to stop.

local INFERIUM = "mysticalagriculture:inferium_essence"
local TIERS = { "inferium", "prudentium", "tertium", "imperium", "supremium" }
local NEED = 256
local CHECK_EVERY = 10 -- seconds between checks while waiting

local CRYSTAL_SLOT, WORK_SLOT = 6, 16
local CELLS = { 2, 5, 7, 10 } -- the four cells around the crystal
local IS_CELL = { [2] = true, [5] = true, [7] = true, [10] = true }

if type(turtle.craft) ~= "function" then error("This turtle has no crafting table", 0) end
local top = peripheral.wrap("top")
if not (top and top.list) then error("No chest on top of the turtle", 0) end

local function essence(tier) return "mysticalagriculture:" .. TIERS[tier] .. "_essence" end

local function isCrystal(name)
    return name ~= nil and name:find("infusion_crystal", 1, true) ~= nil
end

local function nameIn(slot)
    local d = turtle.getItemDetail(slot)
    return d and d.name
end

local function count(name)
    local n = 0
    for slot = 1, 16 do
        if slot ~= CRYSTAL_SLOT and nameIn(slot) == name then n = n + turtle.getItemCount(slot) end
    end
    return n
end

local function chestCount(name)
    local n = 0
    for _, item in pairs(top.list()) do
        if item.name == name then n = n + item.count end
    end
    return n
end

local function freeSlot()
    for slot = 16, 1, -1 do
        if slot ~= CRYSTAL_SLOT and turtle.getItemCount(slot) == 0 then return slot end
    end
end

local function park(slot)
    turtle.select(slot)
    while turtle.getItemCount(slot) > 0 and not turtle.dropUp() do
        print("Chest on top is full, waiting")
        sleep(CHECK_EVERY)
    end
end

-- Park everything except the crystal and items named `keep`.
local function parkAllBut(keep)
    for slot = 1, 16 do
        local name = nameIn(slot)
        if name and name ~= keep and not (slot == CRYSTAL_SLOT and isCrystal(name)) then park(slot) end
    end
end

-- Put a crystal in slot 6. Returns false if there isn't one.
local function placeCrystal()
    if isCrystal(nameIn(CRYSTAL_SLOT)) then return true end
    for slot = 1, 16 do
        if isCrystal(nameIn(slot)) then
            if turtle.getItemCount(CRYSTAL_SLOT) > 0 then
                turtle.select(CRYSTAL_SLOT)
                local spare = freeSlot()
                if not spare or not turtle.transferTo(spare) then park(CRYSTAL_SLOT) end
            end
            turtle.select(slot)
            turtle.transferTo(CRYSTAL_SLOT)
            return true
        end
    end
    return false
end

-- Take items from the chest on top until the turtle holds `amount` of
-- `name`. Other things that come out first are put back afterwards.
local function fetch(name, amount)
    while count(name) < amount and chestCount(name) > 0 do
        local slot = freeSlot()
        if not slot then break end
        turtle.select(slot)
        if not turtle.suckUp() then break end
    end
    parkAllBut(name)
    return count(name) >= amount
end

-- Exactly `per` of `name` in each of the four cells; any extra is parked.
local function arrange(name, per)
    for _, cell in ipairs(CELLS) do
        if turtle.getItemCount(cell) > 0 and nameIn(cell) ~= name then park(cell) end
        if turtle.getItemCount(cell) > per then
            turtle.select(cell)
            local spare = freeSlot()
            if spare then turtle.transferTo(spare, turtle.getItemCount(cell) - per) end
        end
    end
    for _, cell in ipairs(CELLS) do
        for slot = 1, 16 do
            local short = per - turtle.getItemCount(cell)
            if short <= 0 then break end
            local source = slot ~= cell and slot ~= CRYSTAL_SLOT and nameIn(slot) == name
                and not (IS_CELL[slot] and turtle.getItemCount(slot) <= per)
            if source then
                turtle.select(slot)
                local spare = IS_CELL[slot] and turtle.getItemCount(slot) - per or short
                turtle.transferTo(cell, math.min(short, spare))
            end
        end
    end
    for slot = 1, 16 do
        if not IS_CELL[slot] and slot ~= CRYSTAL_SLOT and turtle.getItemCount(slot) > 0 then park(slot) end
    end
    for _, cell in ipairs(CELLS) do
        if turtle.getItemCount(cell) ~= per then return false end
    end
    return true
end

-- Craft until the cells are empty. A turtle won't craft with anything
-- outside the grid, so each result (and any inferium the pipe slips in)
-- is parked on top, and the results are fetched back at the end.
local function craftTier(tier, per)
    local function cellsFull()
        for _, cell in ipairs(CELLS) do
            if turtle.getItemCount(cell) == 0 then return false end
        end
        return true
    end
    local function strays()
        local found = false
        for slot = 1, 16 do
            if not IS_CELL[slot] and slot ~= CRYSTAL_SLOT and turtle.getItemCount(slot) > 0 then
                park(slot)
                found = true
            end
        end
        return found
    end
    local fails = 0
    while cellsFull() do
        strays()
        turtle.select(WORK_SLOT)
        if turtle.craft() then
            fails = 0
        else
            -- The pipe may have slipped inferium in just before the craft.
            fails = fails + 1
            if not strays() or fails > 5 then
                if not isCrystal(nameIn(CRYSTAL_SLOT)) then
                    error("The Infusion Crystal wore out. Put a new one in the turtle.", 0)
                end
                error("Crafting failed. Check the recipe in JEI.", 0)
            end
        end
    end
    parkAllBut(nil)
    local made = essence(tier + 1)
    if not fetch(made, per) then error("Lost track of " .. made .. ". Check the chest on top.", 0) end
    print(("Made %d %s"):format(per, TIERS[tier + 1]))
end

local function makeOne()
    if not fetch(INFERIUM, NEED) then return false end
    if not arrange(INFERIUM, 64) then return false end
    local per = 64
    for tier = 1, 4 do
        craftTier(tier, per)
        if tier == 4 then break end
        per = math.floor(per / 4)
        if not arrange(essence(tier + 1), per) then error("Couldn't lay out " .. TIERS[tier + 1], 0) end
    end
    parkAllBut(nil) -- the supremium goes into the chest on top
    return true
end

print("Supremium maker. Ctrl+T to stop.")
local made = 0
while true do
    local have = count(INFERIUM) + chestCount(INFERIUM)
    local crystal = placeCrystal()
    if have >= NEED and crystal then
        if makeOne() then
            made = made + 1
            print("Supremium #" .. made .. " is in the chest on top")
        end
    else
        print(("Waiting: %d/%d inferium%s"):format(have, NEED, crystal and "" or ", no crystal"))
        sleep(CHECK_EVERY)
    end
end
