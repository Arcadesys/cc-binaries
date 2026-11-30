-- turtleos/strategies/crafter/compress_recipes.lua
-- A Crafting Turtle that compresses blocks: whenever it holds 9 of an
-- input (4 for a 2x2 recipe), it fills the grid and crafts. It never moves.
-- Made for Refined Storage, but any pipe or hopper works.
--
--   input  : items arrive IN the turtle (an RS Exporter facing the
--            turtle), or in a chest in FRONT of it (the turtle takes
--            from it). Use either, or both.
--   output : a chest BELOW the turtle. Pull results out of it with an RS
--            Importer, or make it RS External Storage.
--   spare  : optional chest ON TOP, empty and unconnected. When the turtle
--            holds two kinds of input, it parks one there while it crafts
--            the other. Without it, the other kind goes out the bottom
--            and comes back later.
--
-- Recipes: RECIPES below, plus any in /compress_recipes.lua on the turtle (that
-- file survives reinstalls). A recipe names only its input, because the
-- crafting table decides what comes out:
--
--   { name = "Cobblestone", input = "minecraft:cobblestone" }          -- 9 in a 3x3
--   { name = "Quartz block", input = "minecraft:quartz", size = 2 }    -- 4 in a 2x2
--
-- Anything the turtle holds that isn't an input goes to the output chest,
-- so crafted blocks leave on their own. If a recipe's result is another
-- recipe's input (1x compressed -> 2x), the turtle keeps it and crafts on.
--
-- This file also runs on its own, without TurtleOS:
--   wget <raw URL of this file> compressor
--   compressor
-- Hold Ctrl+T to stop.

local OUTPUT, SPARE, FRONT = "bottom", "top", "front"
local USER_FILE = "/compress_recipes.lua"

-- =====================================================================
-- RECIPES. CHECK THESE IN JEI before relying on them.
-- Inputs are vanilla item ids. The turtle only crafts if JEI shows a
-- crafting-table recipe of 9 of that block in a 3x3. In ATM10 that comes
-- from the All The Compressed mod; if JEI shows none, the turtle logs
-- "didn't craft" and skips that recipe.
-- =====================================================================
local RECIPES = {
    { name = "Cobblestone", input = "minecraft:cobblestone" },
    { name = "Cobbled deepslate", input = "minecraft:cobbled_deepslate" },
    -- To compress again (9 compressed -> 1 double compressed), add the
    -- 1x block's id from JEI (press F3+H to see ids in tooltips) to
    -- /compress_recipes.lua. NOT VERIFIED, look it up first, for example:
    -- { name = "Cobble 2x", input = "allthecompressed:cobblestone_1x" },
}

local GRIDS = {
    [3] = { 1, 2, 3, 5, 6, 7, 9, 10, 11 },
    [2] = { 1, 2, 5, 6 },
}
local CRAFT_SLOT = 16 -- selected while crafting, outside the grid

local ALL = "Every recipe"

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

local function check(r)
    if type(r.input) ~= "string" or not r.input:find(":", 1, true) then
        return "needs an input like \"minecraft:cobblestone\""
    end
    if not GRIDS[r.size or 3] then return "size must be 3 or 2" end
end

local function nameIn(slot)
    local d = turtle.getItemDetail(slot)
    return d and d.name
end

-- The compressing part, shared by the job's loop. `io` has:
--   log(text), wait(seconds, label), stopping()
local function newCompressor(active, io)
    local inputs = {}
    for _, r in ipairs(active) do inputs[r.input] = true end

    local spare = peripheral.wrap(SPARE)
    local hasSpare = spare ~= nil and spare.list ~= nil
    local front = peripheral.wrap(FRONT)
    local hasFront = front ~= nil and front.list ~= nil
    local warnedNoSpare = false

    -- Move the selected slot out with `drop`, waiting while it's full.
    local function out(slot, drop, label)
        turtle.select(slot)
        while turtle.getItemCount(slot) > 0 and not drop() do
            if io.stopping() then return false end
            io.wait(10, label)
        end
        return true
    end

    local function toOutput(slot)
        return out(slot, turtle.dropDown, "Output chest full")
    end

    -- Put an input aside while another one is crafted.
    local function park(slot)
        turtle.select(slot)
        if hasSpare and turtle.dropUp() and turtle.getItemCount(slot) == 0 then return true end
        if not hasSpare and not warnedNoSpare then
            io.log("No chest on top: extra inputs go out the bottom")
            warnedNoSpare = true
        end
        return toOutput(slot)
    end

    local function freeSlot()
        for slot = 16, 1, -1 do
            if turtle.getItemCount(slot) == 0 then return slot end
        end
    end

    -- Take items from the front chest and back from the spare chest.
    local function gather()
        if hasSpare then
            while next(spare.list()) ~= nil do
                local slot = freeSlot()
                if not slot then break end
                turtle.select(slot)
                if not turtle.suckUp() then break end
            end
        end
        if hasFront then
            while next(front.list()) ~= nil do
                local slot = freeSlot()
                if not slot then break end
                turtle.select(slot)
                if not turtle.suck() then break end
            end
        end
    end

    -- Send everything that isn't an input to the output chest.
    local function sendOthers()
        local sent = 0
        for slot = 1, 16 do
            local name = nameIn(slot)
            if name and not inputs[name] then
                sent = sent + turtle.getItemCount(slot)
                if not toOutput(slot) then return sent end
            end
        end
        return sent
    end

    local function totals()
        local t = {}
        for slot = 1, 16 do
            local name = nameIn(slot)
            if name then t[name] = (t[name] or 0) + turtle.getItemCount(slot) end
        end
        return t
    end

    -- Everything that isn't in one of `cells` with `name`, park it.
    local function clearOutside(name, cells)
        local isCell = {}
        for _, c in ipairs(cells) do isCell[c] = true end
        local found = false
        for slot = 1, 16 do
            local n = nameIn(slot)
            if n and not (isCell[slot] and n == name) then
                found = true
                turtle.select(slot)
                park(slot)
            end
        end
        return found
    end

    -- Spread `name` evenly over `cells`. Returns crafts possible.
    local function arrange(name, cells)
        local isCell = {}
        for _, c in ipairs(cells) do isCell[c] = true end
        -- Other things out of the way first.
        for slot = 1, 16 do
            local n = nameIn(slot)
            if n and n ~= name then
                turtle.select(slot)
                park(slot)
            end
        end
        -- Pull loose input into the cells.
        for slot = 1, 16 do
            if not isCell[slot] and turtle.getItemCount(slot) > 0 then
                turtle.select(slot)
                for _, c in ipairs(cells) do
                    if turtle.getItemCount(slot) == 0 then break end
                    if turtle.getItemSpace(c) > 0 then turtle.transferTo(c) end
                end
            end
        end
        -- Even them out: biggest cell gives to smallest.
        for _ = 1, 64 do
            local hi, lo = cells[1], cells[1]
            for _, c in ipairs(cells) do
                if turtle.getItemCount(c) > turtle.getItemCount(hi) then hi = c end
                if turtle.getItemCount(c) < turtle.getItemCount(lo) then lo = c end
            end
            local gap = turtle.getItemCount(hi) - turtle.getItemCount(lo)
            if gap <= 1 then break end
            turtle.select(hi)
            turtle.transferTo(lo, math.floor(gap / 2))
        end
        -- More than the grid holds: the rest waits outside.
        clearOutside(name, cells)
        local n = 64
        for _, c in ipairs(cells) do n = math.min(n, turtle.getItemCount(c)) end
        return n
    end

    local broken = {}

    -- One pass. Returns the recipe and the number of crafts, or nil.
    local function step()
        gather()
        sendOthers()
        local have = totals()
        for _, r in ipairs(active) do
            local cells = GRIDS[r.size or 3]
            if not broken[r.name] and (have[r.input] or 0) >= #cells then
                local n = arrange(r.input, cells)
                if n > 0 then
                    local ok = false
                    -- An exporter can slip items in just before the craft;
                    -- park them and try again.
                    for _ = 1, 4 do
                        turtle.select(CRAFT_SLOT)
                        if turtle.craft(n) then
                            ok = true
                            break
                        end
                        if not clearOutside(r.input, cells) then break end
                    end
                    turtle.select(1)
                    if ok then
                        sendOthers()
                        return r, n
                    end
                    io.log(r.name .. " didn't craft. Check JEI.")
                    broken[r.name] = true
                end
            end
        end
        turtle.select(1)
        return nil
    end

    local function workable()
        for _, r in ipairs(active) do
            if not broken[r.name] then return true end
        end
        return false
    end

    return { step = step, workable = workable, hasFront = hasFront }
end

local MODULE = ...
local recipes, fileError = loadRecipes()
local choices = { ALL }
for _, r in ipairs(recipes) do choices[#choices + 1] = r.name end

local job = {
    title = "Compressor",
    summary = "Crafts 9 blocks into 1 compressed",
    description = "Needs a Crafting Turtle. Whenever it holds 9 of an input, it crafts them in a 3x3 into the compressed block and drops it in a chest below. Built for Refined Storage: an Exporter feeds the turtle, an Importer takes the results. Comes with cobblestone and cobbled deepslate; add more in /compress_recipes.lua.",
    setup = {
        "1. Make a Crafting Turtle: craft a turtle with a crafting table. It needs no fuel and never moves.",
        "2. Feed it: point an RS Exporter at the turtle, set to cobblestone. Or put a chest in FRONT and export into that.",
        "3. Put a chest BELOW the turtle. Put an RS Importer on it to bring the compressed blocks back.",
        "4. Optional: an EMPTY chest ON TOP, connected to nothing. It parks one input while the other is crafted.",
        "5. In JEI, check that 9 cobblestone in a crafting table makes a compressed block.",
        "To add recipes, run 'edit /compress_recipes.lua'. See the README for the format.",
    },
    options = {
        { key = "recipe", label = "Recipe", type = "choice", default = ALL, choices = choices },
        { key = "wait", label = "Seconds between checks", type = "number", default = 5, min = 1, max = 300, step = 1 },
    },
    repeats = true,
    run = function(opts, ctx)
        if type(turtle.craft) ~= "function" then
            error("No crafting table. Craft this turtle with a crafting table first.", 0)
        end
        local below = peripheral.wrap(OUTPUT)
        if not (below and below.list) then
            error("No chest below the turtle", 0)
        end
        if fileError then ctx.log("compress_recipes.lua: " .. tostring(fileError)) end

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
        if #active == 0 then error("No usable recipe. Check /compress_recipes.lua", 0) end

        local c = newCompressor(active, {
            log = ctx.log,
            wait = ctx.wait,
            stopping = ctx.stopping,
        })
        ctx.status("Waiting for items")
        while not ctx.stopping() do
            local r, n = c.step()
            if r then
                ctx.status("Compressed " .. r.name)
                ctx.count(r.name, n)
            else
                if not c.workable() then
                    error("No recipe crafted. Check the recipes in JEI and /compress_recipes.lua", 0)
                end
                ctx.wait(opts.wait, "Waiting for 9 of an input")
            end
        end
        return "Stopped"
    end,
}

-- Loaded by TurtleOS (require passes the module name): be a job.
if type(MODULE) == "string" and MODULE:find("strategies", 1, true) then return job end

-- Run as a program: compress with every recipe until Ctrl+T.
local totals, lastWait = {}, nil
print("Compressor. Hold Ctrl+T to stop.")
job.run({ recipe = ALL, wait = 5 }, {
    status = function() end,
    log = function(text) print(text) end,
    count = function(name, n)
        totals[name] = (totals[name] or 0) + n
        print(("%s: %d made"):format(name, totals[name]))
        lastWait = nil
    end,
    stopping = function() return false end,
    wait = function(seconds, label)
        if label ~= lastWait then print(label) lastWait = label end
        sleep(seconds)
    end,
})
