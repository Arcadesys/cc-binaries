-- turtleos/strategies/crafter/autocraft.lua
-- A Crafting Turtle that watches a chest and crafts from it whenever it
-- holds enough for a recipe. It never moves.
--
--   input chest  : in FRONT of the turtle. Feed it with a pipe, a
--                  transporter or a storage exporter.
--   buffer chest : ON TOP of the turtle. Leave it empty and unconnected.
--                  The turtle can't pull one chosen item out of a chest,
--                  so it moves each item into this chest first, then
--                  sucks it into the right crafting slot.
--   output chest : BELOW the turtle. Results go here.
--
-- Recipes: the ones in RECIPES below, plus any in /recipes.lua on the
-- turtle (that file survives reinstalls). A recipe is written the way a
-- crafting table recipe looks in JEI:
--
--   {
--       name = "Obsidian (MA)",
--       pattern = { "EEE", "E E", "EEE" },   -- up to 3 rows of 3; space = empty
--       key = { E = "mysticalagriculture:obsidian_essence" },
--   }
--
-- A key can be an item name, a tag ("#c:ingots/iron"), or a list of either.
-- `keep = "X"` marks letters whose item is a tool that survives the craft,
-- like an Infusion Crystal. The turtle puts just one in its cell, crafts
-- as many times as the other cells allow, then returns the tool to the
-- input chest instead of the output.
-- Only crafting-grid (shaped) recipes work. A turtle can't use machines
-- or altars, such as the Mystical Agriculture Infusion Altar.

local INPUT, BUFFER, OUTPUT = "front", "top", "bottom"
local USER_FILE = "/recipes.lua"

local RECIPES = {}

-- Essence tier-ups: 4 essence around an Infusion Crystal (or Master
-- Infusion Crystal) makes 1 of the next tier. The crystal stays.
local TIERS = { "inferium", "prudentium", "tertium", "imperium", "supremium" }
for i = 1, #TIERS - 1 do
    local from, to = TIERS[i], TIERS[i + 1]
    RECIPES[#RECIPES + 1] = {
        name = to:sub(1, 1):upper() .. to:sub(2) .. " (MA)",
        pattern = { " E ", "EXE", " E " },
        key = {
            E = "mysticalagriculture:" .. from .. "_essence",
            X = "#mysticalagriculture:infusion_crystals",
        },
        keep = "X",
    }
end

-- 8 Obsidian Essence in a ring makes 8 Obsidian.
RECIPES[#RECIPES + 1] = {
    name = "Obsidian (MA)",
    pattern = { "EEE", "E E", "EEE" },
    key = { E = "mysticalagriculture:obsidian_essence" },
}

local ALL = "Every recipe"

-- Built-in recipes, then the turtle's own /recipes.lua. A user recipe with
-- the same name replaces the built-in one. Returns the list and any error
-- from reading the file.
local function loadRecipes()
    local list, byName = {}, {}
    local function add(r)
        if type(r) ~= "table" or type(r.name) ~= "string" then return end
        if byName[r.name] then
            list[byName[r.name]] = r
        else
            list[#list + 1] = r
            byName[r.name] = #list
        end
    end
    for _, r in ipairs(RECIPES) do add(r) end
    local err
    if fs.exists(USER_FILE) then
        local fn, loadErr = loadfile(USER_FILE, "t", {})
        if not fn then
            err = loadErr
        else
            local ok, user = pcall(fn)
            if not ok then
                err = user
            elseif type(user) == "table" then
                for _, r in ipairs(user) do add(r) end
            end
        end
    end
    return list, err
end

-- The nine grid cells of a recipe as { slot = turtle slot, key = letter }.
-- Turtle slots 1-3, 5-7 and 9-11 are the crafting grid.
local function cells(recipe)
    local out = {}
    for row = 1, 3 do
        local line = recipe.pattern[row] or ""
        for col = 1, 3 do
            local ch = line:sub(col, col)
            if ch ~= "" and ch ~= " " then
                out[#out + 1] = { slot = (row - 1) * 4 + col, key = ch }
            end
        end
    end
    return out
end

local function check(recipe)
    if type(recipe.pattern) ~= "table" or #recipe.pattern == 0 or #recipe.pattern > 3 then
        return "needs a pattern of 1 to 3 rows"
    end
    if type(recipe.key) ~= "table" then return "needs a key" end
    for _, c in ipairs(cells(recipe)) do
        if recipe.key[c.key] == nil then return "has no key for '" .. c.key .. "'" end
    end
    if #cells(recipe) == 0 then return "has an empty pattern" end
end

-- Does the item in the input chest's `slot` (named `name`) fit `spec`?
local function matches(spec, name, chest, slot, tagCache)
    if type(spec) == "table" then
        for _, s in ipairs(spec) do
            if matches(s, name, chest, slot, tagCache) then return true end
        end
        return false
    end
    if spec:sub(1, 1) ~= "#" then return spec == name end
    if tagCache[slot] == nil then
        local d = chest.getItemDetail(slot)
        tagCache[slot] = d and d.tags or {}
    end
    return tagCache[slot][spec:sub(2)] == true
end

local function slotsFor(spec, items, chest, tagCache)
    local out, total = {}, 0
    for slot, item in pairs(items) do
        if matches(spec, item.name, chest, slot, tagCache) then
            out[#out + 1] = slot
            total = total + item.count
        end
    end
    table.sort(out)
    return out, total
end

local function kept(recipe, letter)
    return type(recipe.keep) == "string" and recipe.keep:find(letter, 1, true) ~= nil
end

-- How many times the chest's contents could make the recipe right now.
local function possible(recipe, items, chest, tagCache)
    local uses = {}
    for _, c in ipairs(cells(recipe)) do uses[c.key] = (uses[c.key] or 0) + 1 end
    local n = math.huge
    for letter, count in pairs(uses) do
        local _, total = slotsFor(recipe.key[letter], items, chest, tagCache)
        if kept(recipe, letter) then
            if total < count then return 0 end
        else
            n = math.min(n, math.floor(total / count))
        end
    end
    return n
end

-- Does the item in turtle `slot` fit `spec`?
local function turtleMatches(spec, slot)
    local d = turtle.getItemDetail(slot, true)
    if not d then return false end
    local fake = { getItemDetail = function() return d end }
    return matches(spec, d.name, fake, slot, {})
end

local function dropAll(drop)
    local ok = true
    for slot = 1, 16 do
        if turtle.getItemCount(slot) > 0 then
            turtle.select(slot)
            if not drop() then ok = false end
        end
    end
    turtle.select(1)
    return ok
end

local function inventoryEmpty()
    for slot = 1, 16 do
        if turtle.getItemCount(slot) > 0 then return false end
    end
    return true
end

-- Empty the buffer chest and the turtle back into the input chest.
local function tidy(ctx)
    turtle.select(1)
    while turtle.suckUp() do
        if not turtle.drop() then break end
    end
    if not dropAll(turtle.drop) then
        ctx.log("Input chest is full; holding items")
    end
end

local GRID = { [1] = true, [2] = true, [3] = true, [5] = true, [6] = true,
               [7] = true, [9] = true, [10] = true, [11] = true }

-- Fill the grid with `n` of each ingredient. Returns the number of crafts
-- every cell has items for, or nil and a reason.
local function fillGrid(recipe, n, chest)
    local tagCache = {}
    local filled = n
    for _, c in ipairs(cells(recipe)) do
        local spec = recipe.key[c.key]
        local tool = kept(recipe, c.key)
        local need = tool and 1 or n
        local items = chest.list()
        for _, slot in ipairs((slotsFor(spec, items, chest, tagCache))) do
            if need <= 0 then break end
            local moved = chest.pushItems(BUFFER, slot, need)
            if moved and moved > 0 then
                turtle.select(c.slot)
                turtle.suckUp(moved)
                need = need - moved
            end
        end
        local have = turtle.getItemCount(c.slot)
        if have == 0 then
            return nil, "couldn't move " .. (type(spec) == "table" and spec[1] or spec)
        end
        if not tool then filled = math.min(filled, have) end
    end
    turtle.select(1)
    -- Anything outside the grid came from a buffer chest that wasn't empty.
    for slot = 1, 16 do
        if not GRID[slot] and turtle.getItemCount(slot) > 0 then
            return nil, "the chest on top must stay empty"
        end
    end
    return filled
end

local recipes, fileError = loadRecipes()
local choices = { ALL }
for _, r in ipairs(recipes) do choices[#choices + 1] = r.name end

return {
    title = "Autocrafter",
    summary = "Crafts from a chest when it can",
    description = "Needs a Crafting Turtle (a turtle with a crafting table). Watches a chest in front of it, and whenever the chest holds enough for a recipe, crafts it and drops the result into a chest below. Comes with Mystical Agriculture essence tier-ups (Inferium to Supremium, using an Infusion Crystal) and obsidian. Add your own recipes in /recipes.lua. Grid recipes only: no machines or Infusion Altar.",
    setup = {
        "1. Make a Crafting Turtle: craft a turtle with a crafting table. It needs no fuel and never moves.",
        "2. Put the INPUT chest in FRONT of the turtle. Pipe or export ingredients into it.",
        "3. Put an EMPTY chest ON TOP of the turtle. Connect nothing to it. The turtle passes each item through it.",
        "4. Put the OUTPUT chest BELOW the turtle. Pipe results out of it.",
        "5. Pick a recipe, or 'Every recipe' to make whatever the input chest has enough for.",
        "To add recipes, run 'edit /recipes.lua'. Copy the shape from JEI. See the README for the format.",
    },
    options = {
        { key = "recipe", label = "Recipe", type = "choice", default = choices[2] or ALL, choices = choices },
        { key = "batch", label = "Crafts at a time", type = "number", default = 8, min = 1, max = 64, step = 1 },
        { key = "wait", label = "Seconds between checks", type = "number", default = 10, min = 1, max = 300, step = 1 },
    },
    repeats = true,
    run = function(opts, ctx)
        if type(turtle.craft) ~= "function" then
            error("No crafting table. Craft this turtle with a crafting table first.", 0)
        end
        local chest = peripheral.wrap(INPUT)
        if not (chest and chest.list and chest.pushItems) then
            error("No chest in front of the turtle", 0)
        end
        local buffer = peripheral.wrap(BUFFER)
        if not (buffer and buffer.list) then
            error("No empty chest on top of the turtle", 0)
        end
        if not peripheral.wrap(OUTPUT) then
            error("No output chest below the turtle", 0)
        end
        if fileError then ctx.log("recipes.lua: " .. tostring(fileError)) end

        local active = {}
        for _, r in ipairs(recipes) do
            if opts.recipe == ALL or r.name == opts.recipe then
                local problem = check(r)
                if problem then
                    ctx.log(r.name .. " " .. problem)
                else
                    active[#active + 1] = r
                end
            end
        end
        if #active == 0 then error("No usable recipe. Check /recipes.lua", 0) end

        -- One try at a recipe. Returns true if it crafted.
        local function try(recipe)
            local n = math.min(opts.batch, possible(recipe, chest.list(), chest, {}))
            if n <= 0 then return false end
            ctx.status("Crafting " .. recipe.name)
            local crafted = false
            local got, why = fillGrid(recipe, n, chest)
            if not got then
                ctx.log(recipe.name .. ": " .. why)
            elseif turtle.craft(got) then
                crafted = true
                -- Tools that survive the craft go back for next time.
                for _, c in ipairs(cells(recipe)) do
                    if kept(recipe, c.key) and turtleMatches(recipe.key[c.key], c.slot) then
                        turtle.select(c.slot)
                        turtle.drop()
                    end
                end
                turtle.select(1)
                ctx.count("Crafts", got)
                local made = 0
                for slot = 1, 16 do made = made + turtle.getItemCount(slot) end
                while not dropAll(turtle.dropDown) and not ctx.stopping() do
                    ctx.wait(opts.wait, "Output chest full")
                end
                ctx.count("Items out", made)
            else
                ctx.log(recipe.name .. " didn't craft. Check its shape in JEI.")
                recipe.broken = true
            end
            if not inventoryEmpty() then tidy(ctx) end
            return crafted
        end

        tidy(ctx)
        while not ctx.stopping() do
            local crafted, working = false, 0
            for _, recipe in ipairs(active) do
                if not recipe.broken and not ctx.stopping() then
                    working = working + 1
                    if try(recipe) then crafted = true end
                end
            end
            if working == 0 and not ctx.stopping() then
                error("No recipe crafted. Check the shapes in JEI and /recipes.lua", 0)
            end
            if not crafted then ctx.wait(opts.wait, "Waiting for items") end
        end
        tidy(ctx)
        return "Stopped"
    end,
}
