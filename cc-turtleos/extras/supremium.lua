-- supremium.lua: turns 4 stacks (256) of Inferium Essence into 1 Supremium
-- Essence on a Crafting Turtle. Each tier is 4 essence around an Infusion
-- Crystal: 256 inferium -> 64 prudentium -> 16 tertium -> 4 imperium -> 1.
--
-- Setup:
--   FRONT  input chest: inferium essence, plus one Infusion Crystal
--          (a Master Infusion Crystal never wears out)
--   TOP    an EMPTY chest with nothing connected (items pass through it)
--   BOTTOM output chest: the Supremium Essence lands here
-- The turtle keeps the crystal in its own slot 6 between batches.
-- Hold Ctrl+T to stop.

local INPUT, BUFFER, OUTPUT = "front", "top", "bottom"
local INFERIUM = "mysticalagriculture:inferium_essence"
local NEED = 256
local CHECK_EVERY = 10 -- seconds between looks at the chest

local CRYSTAL_SLOT, WORK_SLOT = 6, 16
local CELLS = { 2, 5, 7, 10 } -- the four cells around the crystal

local input = peripheral.wrap(INPUT)
if type(turtle.craft) ~= "function" then error("This turtle has no crafting table", 0) end
if not (input and input.list) then error("No chest in front", 0) end
if not peripheral.wrap(BUFFER) then error("No empty chest on top", 0) end
if not peripheral.wrap(OUTPUT) then error("No output chest below", 0) end

local function isCrystal(name)
    return name ~= nil and name:find("infusion_crystal", 1, true) ~= nil
end

local function itemIn(slot)
    local d = turtle.getItemDetail(slot)
    return d and d.name, d and d.count or 0
end

-- Move `count` of an item from the input chest's `slot` into turtle `toSlot`,
-- through the empty chest on top.
local function pull(fromSlot, count, toSlot)
    local moved = input.pushItems(BUFFER, fromSlot, count)
    turtle.select(toSlot)
    if moved > 0 then turtle.suckUp(moved) end
    return moved
end

-- Put everything except the crystal back in the input chest.
local function tidy()
    while turtle.suckUp() do turtle.drop() end
    for slot = 1, 16 do
        if slot ~= CRYSTAL_SLOT and turtle.getItemCount(slot) > 0 then
            turtle.select(slot)
            turtle.drop()
        end
    end
    turtle.select(1)
end

-- Counts of inferium and crystals in the input chest.
local function stock()
    local inferium, crystalSlot = 0, nil
    for slot, item in pairs(input.list()) do
        if item.name == INFERIUM then inferium = inferium + item.count end
        if isCrystal(item.name) then crystalSlot = slot end
    end
    return inferium, crystalSlot
end

-- Craft until the four cells are empty. A turtle won't craft with items
-- outside the grid, so each result is parked in the top chest, then all
-- of it is taken back into WORK_SLOT at the end. (Some CC versions craft
-- only once per call when a crystal is in the grid, so keep calling.)
local function craftAll()
    turtle.select(WORK_SLOT)
    while turtle.getItemCount(CELLS[1]) > 0 do
        if not turtle.craft() then
            if not isCrystal(itemIn(CRYSTAL_SLOT)) then
                error("The Infusion Crystal wore out. Put a new one in the input chest.", 0)
            end
            error("Crafting failed. Check the recipe in JEI.", 0)
        end
        for slot = 1, 16 do
            if slot ~= CRYSTAL_SLOT and not (slot == 2 or slot == 5 or slot == 7 or slot == 10)
                and turtle.getItemCount(slot) > 0 then
                turtle.select(slot)
                turtle.dropUp()
            end
        end
        turtle.select(WORK_SLOT)
    end
    while turtle.suckUp() do end
    return itemIn(WORK_SLOT)
end

local function makeOne()
    -- Crystal into slot 6, unless the turtle already has it.
    if not isCrystal(itemIn(CRYSTAL_SLOT)) then
        local _, crystalSlot = stock()
        pull(crystalSlot, 1, CRYSTAL_SLOT)
        if not isCrystal(itemIn(CRYSTAL_SLOT)) then error("Couldn't move the crystal. Is the top chest empty?", 0) end
    end
    -- 64 inferium into each of the four cells.
    for _, cell in ipairs(CELLS) do
        while turtle.getItemCount(cell) < 64 do
            local got = false
            for slot, item in pairs(input.list()) do
                if item.name == INFERIUM then
                    pull(slot, 64 - turtle.getItemCount(cell), cell)
                    got = true
                    break
                end
            end
            if not got then tidy() return false end
        end
        if itemIn(cell) ~= INFERIUM then
            tidy()
            error("Something else came through the top chest. Empty it and restart.", 0)
        end
    end
    -- Climb the tiers: 64 crafts, then 16, then 4, then 1.
    local per = 16
    for tier = 1, 4 do
        local name, count = craftAll()
        print(("Tier %d: %d x %s"):format(tier, count, tostring(name)))
        if tier == 4 then break end
        turtle.select(WORK_SLOT)
        for _, cell in ipairs(CELLS) do turtle.transferTo(cell, per) end
        per = math.floor(per / 4)
    end
    turtle.select(WORK_SLOT)
    while not turtle.dropDown() do
        print("Output chest full, waiting")
        sleep(CHECK_EVERY)
    end
    return true
end

tidy()
print("Supremium maker. Ctrl+T to stop.")
local made = 0
while true do
    local inferium, crystalSlot = stock()
    local haveCrystal = crystalSlot or isCrystal(itemIn(CRYSTAL_SLOT))
    if inferium >= NEED and haveCrystal then
        if makeOne() then
            made = made + 1
            print("Made Supremium #" .. made)
        end
    else
        print(("Waiting: %d/%d inferium%s"):format(inferium, NEED, haveCrystal and "" or ", no crystal"))
        sleep(CHECK_EVERY)
    end
end
