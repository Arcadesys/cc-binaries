-- turtleos/strategies/crafter/compress.lua
-- A Crafting Turtle that compresses blocks: whenever it can gather 9 of an
-- input (4 for a 2x2 recipe), it fills the grid and crafts. It turns in
-- place to reach chests on its sides, but never moves and needs no fuel.
-- Made for Refined Storage, but any pipe or hopper works.
--
--   inputs : chests or Refined Storage Interfaces on any of its four
--            sides (front, left, right, back; each can be switched off),
--            and items an RS Exporter pushes straight into the turtle.
--            An Interface can also sit ON TOP, with the turtle right under
--            it. An Interface can't be sorted: set its filter to only the
--            inputs, and the turtle takes whatever it hands out first.
--   bridge : an Advanced Peripherals RS Bridge touching the turtle, plus
--            an EMPTY plain chest touching it (the buffer). The turtle
--            then asks the whole network for exact inputs, and sends
--            results and leftovers back in. Preferred when present.
--   output : a chest beside the turtle that an RS Importer drains
--            (Auto picks it when inputs come from the network; or set
--            "Output chest side"), or a chest BELOW the turtle (pull results out of it with an RS
--            Importer), or back into the Interface ("Results go to").
--            An Interface takes items into a free slot and sends them on
--            to the network, so leave one of its slots unconfigured.
--   spare  : optional chest ON TOP, empty and unconnected. Leftovers and
--            anything the turtle doesn't know go there.
--
-- Safety: the turtle only takes recipe inputs out of chests, and only
-- sends the results of its own crafts to the output. Anything else it
-- finds in its inventory goes to the spare chest (or, without one, back
-- into an input chest). It never drops items on the ground. When it
-- stops, or hits an error, it puts everything it holds back into a chest.
--
-- To take one kind of item out of a chest, the turtle moves that stack
-- into the chest's first slot and sucks it. So each input chest needs a
-- few empty slots: enough to move whatever is in slot 1 out of the way,
-- 64 at a time (a slot with a stack upgrade can hold hundreds).
--
-- Recipes: RECIPES below, plus any in /compress_recipes.lua on the
-- turtle (that file survives reinstalls and updates):
--
--   { name = "Cobblestone", input = "minecraft:cobblestone" }          -- 9 in a 3x3
--   { name = "Quartz block", input = "minecraft:quartz", size = 2 }    -- 4 in a 2x2
--
-- `output` is optional. Without it, the turtle learns what the craft made.
-- If one recipe's result is another recipe's input (1x compressed -> 2x),
-- the turtle keeps it and crafts on. "Compress up to" skips recipes with
-- a `tier` above it.
--
-- This file also runs on its own, without TurtleOS:
--   wget <raw URL of this file> compressor
--   compressor                 (every side)
--   compressor front left      (only those sides)
--   compressor 2x              (stop at 2x compressed; default 4x)
-- Hold Ctrl+T to stop.

local OUTPUT, SPARE = "bottom", "top"
local USER_FILE = "/compress_recipes.lua"
local FACING_FILE = "/.compress_facing"
local OUTPUT_FILE = "/.compress_output" -- where results went last time
local SETUP_FILE = "/.compress_setup" -- sides picked with "compressor setup"
local ALL_SIDES = { "top", "front", "right", "back", "left", "bottom" }
local SIDES = { "front", "right", "back", "left" } -- right turns from home

-- =====================================================================
-- RECIPES
-- Cobblestone and cobbled deepslate: All The Compressed (in ATM10). If
-- a craft fails, the turtle logs "didn't craft" and skips that recipe.
-- Refined Obsidian: ids and shapes from Mekanism 1.21's recipe files
-- (recipe/storage_blocks/refined_obsidian.json and
-- recipe/processing/refined_obsidian/ingot/from_nuggets.json).
-- =====================================================================
local ATC = "allthecompressed:"
local RECIPES = {
    -- All The Compressed (ids from its 1.21.1 recipe files,
    -- recipe/compress/cobblestone_1x.json and so on). Each tier is 9 of
    -- the tier below. `tier` is the level it makes: "Compress up to"
    -- skips any tier above the one picked.
    { name = "Cobblestone", input = "minecraft:cobblestone", output = ATC .. "cobblestone_1x", tier = 1 },
    { name = "Cobblestone 2x", input = ATC .. "cobblestone_1x", output = ATC .. "cobblestone_2x", tier = 2 },
    { name = "Cobblestone 3x", input = ATC .. "cobblestone_2x", output = ATC .. "cobblestone_3x", tier = 3 },
    { name = "Cobblestone 4x", input = ATC .. "cobblestone_3x", output = ATC .. "cobblestone_4x", tier = 4 },
    { name = "Cobbled deepslate", input = "minecraft:cobbled_deepslate", output = ATC .. "cobbled_deepslate_1x", tier = 1 },
    { name = "Cobbled deepslate 2x", input = ATC .. "cobbled_deepslate_1x", output = ATC .. "cobbled_deepslate_2x", tier = 2 },
    { name = "Cobbled deepslate 3x", input = ATC .. "cobbled_deepslate_2x", output = ATC .. "cobbled_deepslate_3x", tier = 3 },
    { name = "Cobbled deepslate 4x", input = ATC .. "cobbled_deepslate_3x", output = ATC .. "cobbled_deepslate_4x", tier = 4 },
    { name = "Refined obsidian nuggets", input = "mekanism:nugget_refined_obsidian",
      output = "mekanism:ingot_refined_obsidian" },
    { name = "Refined obsidian ingots", input = "mekanism:ingot_refined_obsidian",
      output = "mekanism:block_refined_obsidian", option = "obsidianBlocks" },
    -- More tiers (up to 9x in All The Compressed) can go in
    -- /compress_recipes.lua, for example:
    -- { name = "Cobblestone 5x", input = "allthecompressed:cobblestone_4x",
    --   output = "allthecompressed:cobblestone_5x", tier = 5 },
}

local TIERS = { "1x", "2x", "3x", "4x", "5x", "6x", "7x", "8x", "9x" }

-- Higher tiers first: a recipe whose input another recipe makes goes
-- before that recipe, so 1x blocks get pressed into 2x even while
-- plain cobblestone keeps coming in.
local function chainOrder(list)
    local maker = {}
    for _, r in ipairs(list) do
        if r.output then maker[r.output] = r end
    end
    local depth = {}
    local function depthOf(r, seen)
        if depth[r] then return depth[r] end
        seen = seen or {}
        if seen[r] then return 0 end
        seen[r] = true
        local m = maker[r.input]
        local d = m and (depthOf(m, seen) + 1) or 0
        depth[r] = d
        return d
    end
    local idx = {}
    for i, r in ipairs(list) do
        idx[r] = i
        depthOf(r)
    end
    table.sort(list, function(a, b)
        if depth[a] ~= depth[b] then return depth[a] > depth[b] end
        return idx[a] < idx[b]
    end)
    return list
end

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

-- A Refined Storage Interface: it lists and hands out only the items its
-- filter asks for, refilled from the network, and anything put into a
-- free slot of it goes into the network.
local function isInterface(side)
    local types = { peripheral.getType(side) }
    for _, t in ipairs(types) do
        if type(t) == "string" and t:find("interface", 1, true) and not t:find("disk", 1, true) then
            return true
        end
    end
    return false
end

-- An Advanced Peripherals RS Bridge: it sees the whole Refined Storage
-- network and moves exact items in and out of an inventory by name.
local function isBridge(side)
    for _, t in ipairs({ peripheral.getType(side) }) do
        if t == "rs_bridge" then return true end
    end
    return false
end

local function isChest(p)
    return p ~= nil and type(p.list) == "function" and type(p.pushItems) == "function"
end

-- What's on a side, in a few words.
local function describe(side)
    local t = peripheral.getType(side)
    if not t then return "nothing" end
    if isBridge(side) then return "RS Bridge" end
    if isInterface(side) then return "RS Interface" end
    if isChest(peripheral.wrap(side)) then return "chest" end
    return tostring(t)
end

local function cap(w) return w:sub(1, 1):upper() .. w:sub(2) end

-- Sides saved by "compressor setup": { inputs = { "top" }, output = "left" }.
local function loadSetup()
    if not fs.exists(SETUP_FILE) then return nil end
    local h = fs.open(SETUP_FILE, "r")
    if not h then return nil end
    local text = h.readAll() or ""
    h.close()
    local inputs, output = {}, text:match("output=(%a+)")
    for w in (text:match("input=([%a ]+)") or ""):gmatch("%a+") do inputs[#inputs + 1] = w end
    if #inputs == 0 or not output then return nil end
    return { inputs = inputs, output = output }
end

local function saveSetup(inputs, output)
    local h = fs.open(SETUP_FILE, "w")
    if h then
        h.write("input=" .. table.concat(inputs, " ") .. "\noutput=" .. output .. "\n")
        h.close()
    end
end

-- The compressing part. `sides` is the list of input sides to use.
-- `io` has log(text), wait(seconds, label), stopping().
local function newCompressor(active, sides, io, resultsTo, outputSide, setup)
    local inputs, results = {}, {}
    for _, r in ipairs(active) do
        inputs[r.input] = true
        if r.output then results[r.output] = true end
    end

    -- Facing, counted in right turns from where the job started. Saved
    -- before each turn so a reboot can turn back.
    local facing = 0
    local function saveFacing()
        local h = fs.open(FACING_FILE, "w")
        if h then h.write(tostring(facing)) h.close() end
    end
    local function face(want)
        while facing ~= want do
            local diff = (want - facing) % 4
            if diff == 3 then
                facing = (facing + 3) % 4
                saveFacing()
                turtle.turnLeft()
            else
                facing = (facing + 1) % 4
                saveFacing()
                turtle.turnRight()
            end
        end
    end
    local function home() face(0) end
    if fs.exists(FACING_FILE) then
        local h = fs.open(FACING_FILE, "r")
        facing = (tonumber(h and h.readAll() or "") or 0) % 4
        if h then h.close() end
        home()
    end

    local turnsFor = {}
    for i, s in ipairs(SIDES) do turnsFor[s] = i - 1 end

    -- Input chests and RS Interfaces, found once while facing home.
    local chests, interfaces = {}, {}
    for _, s in ipairs(sides) do
        if isChest(peripheral.wrap(s)) then
            if isInterface(s) then
                interfaces[#interfaces + 1] = s
            else
                chests[#chests + 1] = s
            end
        end
    end
    local hasBelow = isChest(peripheral.wrap(OUTPUT))
    local spare = peripheral.wrap(SPARE)
    local hasSpare = isChest(spare)
    -- An Interface on top (the turtle right under it) is an input, not a
    -- spare chest.
    if hasSpare and isInterface(SPARE) then
        hasSpare = false
        interfaces[#interfaces + 1] = SPARE
    end
    -- Where inputs can come from: the input chests, then the spare chest
    -- (inputs parked there earlier).
    local sources = {}
    for _, s in ipairs(chests) do sources[#sources + 1] = s end
    if hasSpare then sources[#sources + 1] = SPARE end

    local function placeWord(side)
        if side == SPARE then return "on top" end
        if side == OUTPUT then return "below" end
        return ({ front = "in front", back = "behind", left = "on the left", right = "on the right" })[side] or side
    end

    -- Sides saved with "compressor setup": no guessing.
    local setupOut
    if setup then
        chests, interfaces, sources = {}, {}, {}
        hasBelow = false
        for _, s in ipairs(setup.inputs) do
            if s ~= SPARE and not turnsFor[s] then
                error("Setup: input can't be " .. s .. ".\nUse top, front, right, back or left.\nRun: compressor setup", 0)
            end
            if s == setup.output then
                error("Setup: " .. s .. " can't be input AND results.\nRun: compressor setup", 0)
            end
            if not isChest(peripheral.wrap(s)) then
                error("NO INPUT " .. placeWord(s):upper() .. ".\nSetup says input is " .. s .. ",\nbut nothing is there.\nPut a chest or RS Interface " .. placeWord(s) .. ",\nor run: compressor setup", 0)
            end
            if isInterface(s) then
                interfaces[#interfaces + 1] = s
            elseif s ~= SPARE then
                chests[#chests + 1] = s
            end
        end
        -- A plain chest on top that isn't the output is the spare chest.
        hasSpare = isChest(spare) and not isInterface(SPARE) and setup.output ~= SPARE
        for _, s in ipairs(chests) do sources[#sources + 1] = s end
        if hasSpare then sources[#sources + 1] = SPARE end
        local o = setup.output
        if o ~= SPARE and o ~= OUTPUT and not turnsFor[o] then
            error("Setup: results can't go " .. o .. ".\nRun: compressor setup", 0)
        end
        if not isChest(peripheral.wrap(o)) then
            error("NO RESULTS CHEST " .. placeWord(o):upper() .. ".\nPut a chest " .. placeWord(o) .. "\n(with an RS Importer on it),\nor run: compressor setup", 0)
        end
        if isInterface(o) then
            setupOut = { kind = "interface", side = o }
        elseif o == OUTPUT then
            hasBelow = true
            setupOut = { kind = "below" }
        else
            setupOut = { kind = "side", side = o }
        end
    end

    -- "Output chest side": a chest the user named as the output, such as
    -- one an RS Importer drains. It is never an input or the buffer.
    local fixedOut = outputSide and outputSide ~= "Auto" and outputSide:lower() or nil
    if fixedOut == "below" then fixedOut = OUTPUT end
    if fixedOut then
        if fixedOut ~= OUTPUT and not turnsFor[fixedOut] then
            error("'Output chest side' must be Below, Front, Right, Back or Left.", 0)
        end
        local c = peripheral.wrap(fixedOut)
        if not isChest(c) or isInterface(fixedOut) then
            error("'Output chest side' is " .. outputSide .. ", but there's no chest there.", 0)
        end
    end

    -- An RS Bridge touching the turtle lets it ask the network for exact
    -- items. They pass through a buffer: an EMPTY plain chest below,
    -- above or beside the turtle. The buffer is never an input or output.
    local bridge, buffer
    for _, s in ipairs({ OUTPUT, SPARE, "front", "right", "back", "left" }) do
        if not setup and isBridge(s) then
            bridge = peripheral.wrap(s)
            break
        end
    end
    if bridge then
        for _, s in ipairs({ OUTPUT, SPARE, "front", "right", "back", "left" }) do
            local c = peripheral.wrap(s)
            if s ~= fixedOut and isChest(c) and not isInterface(s) and next(c.list()) == nil then
                buffer = s
                break
            end
        end
        if not buffer then
            io.log("RS Bridge found, but it needs an EMPTY chest beside, above or below the turtle to pass items through.")
            bridge = nil
        elseif bridge.isConnected and not bridge.isConnected() then
            io.log("RS Bridge isn't connected to a network. Connect it with cable.")
            bridge = nil
        end
    end
    if bridge then
        local function drop(list)
            for i = #list, 1, -1 do
                if list[i] == buffer then table.remove(list, i) end
            end
        end
        drop(chests)
        drop(sources)
        if buffer == SPARE then hasSpare = false end
        if buffer == OUTPUT then hasBelow = false end
    end

    -- Where results go. "Auto" picks, in order: the side saved last time
    -- (if it still has an inventory); when inputs come from the network
    -- (an Interface or RS Bridge), a plain chest beside the turtle, which
    -- is then the chest an RS Importer drains; an RS Bridge; an RS
    -- Interface; a chest below; a plain chest beside. A chest beside that
    -- takes results is no longer an input.
    local function nameOf(side)
        if side == SPARE then return isInterface(SPARE) and "the Interface above" or "the chest on top" end
        if side == OUTPUT then return "the chest below" end
        return "the chest " .. ({ front = "in front", back = "behind", left = "on the left", right = "on the right" })[side]
    end
    local out
    local function besideChest()
        for _, side in ipairs(SIDES) do
            if side ~= buffer and isChest(peripheral.wrap(side)) and not isInterface(side) then return side end
        end
    end
    if setupOut then
        out = setupOut
    elseif fixedOut and (resultsTo == "Auto" or resultsTo == "Chest beside" or resultsTo == "Chest below") then
        out = fixedOut == OUTPUT and { kind = "below" } or { kind = "side", side = fixedOut }
    elseif resultsTo == "RS Bridge" then
        if not bridge then
            error("'Results go to' is RS Bridge, but there's no working RS Bridge touching the turtle.", 0)
        end
        out = { kind = "bridge" }
    elseif resultsTo == "Interface" then
        if #interfaces == 0 then
            error("'Results go to' is Interface, but there's no RS Interface beside or above the turtle.", 0)
        end
        out = { kind = "interface" }
    elseif resultsTo == "Chest below" then
        if not hasBelow then
            error("'Results go to' is Chest below, but there's nothing below the turtle. Set it to Auto.", 0)
        end
        out = { kind = "below" }
    elseif resultsTo == "Chest beside" then
        local side = besideChest()
        if not side then error("'Results go to' is Chest beside, but there's no chest beside the turtle.", 0) end
        out = { kind = "side", side = side }
    else
        if fs.exists(OUTPUT_FILE) then
            local h = fs.open(OUTPUT_FILE, "r")
            local saved = h and h.readAll() or ""
            if h then h.close() end
            -- Choices saved before Importer chests were picked up start
            -- without "v2:"; pick again.
            saved = saved:match("^v2:(.*)$") or ""
            if saved == "bridge" and bridge then
                out = { kind = "bridge" }
            elseif saved == "interface" and #interfaces > 0 then
                out = { kind = "interface" }
            elseif saved == "below" and hasBelow then
                out = { kind = "below" }
            else
                local side = saved:match("^side:(%a+)$")
                if side and turnsFor[side] and side ~= buffer and isChest(peripheral.wrap(side)) and not isInterface(side) then
                    out = { kind = "side", side = side }
                end
            end
        end
        if not out and (bridge or #interfaces > 0) then
            local side = besideChest()
            if side then out = { kind = "side", side = side } end
        end
        if not out then
            if bridge then
                out = { kind = "bridge" }
            elseif #interfaces > 0 then
                out = { kind = "interface" }
            elseif hasBelow then
                out = { kind = "below" }
            else
                local side = besideChest()
                if side then out = { kind = "side", side = side } end
            end
        end
        if not out then
            error("NOWHERE FOR RESULTS.\nPut a chest beside the turtle\n(with an RS Importer on it),\nor run: compressor setup", 0)
        end
        -- Only one chest beside, and nothing else to take from: it could
        -- be the input or the output. Ask instead of guessing.
        if out.kind == "side" and #interfaces == 0 and not bridge then
            local other = false
            for _, s in ipairs(chests) do
                if s ~= out.side then other = true end
            end
            if not other then
                error("ONLY ONE CHEST: " .. placeWord(out.side) .. ".\nNo RS Interface found.\nIs that chest input or results?\nRun: compressor setup", 0)
            end
        end
    end
    if out.kind == "side" then
        out.where = nameOf(out.side)
        for i = #chests, 1, -1 do
            if chests[i] == out.side then table.remove(chests, i) end
        end
        for i = #sources, 1, -1 do
            if sources[i] == out.side then table.remove(sources, i) end
        end
    elseif out.kind == "bridge" then
        out.where = "the network, through the RS Bridge"
    elseif out.kind == "interface" then
        local s = out.side or interfaces[1]
        out.where = s == SPARE and "the Interface above"
            or "the Interface " .. placeWord(s)
    else
        out.where = "the chest below"
    end
    if not setup then
        local h = fs.open(OUTPUT_FILE, "w")
        if h then
            h.write("v2:" .. (out.kind == "side" and ("side:" .. out.side) or out.kind))
            h.close()
        end
    end

    local warned = {}
    local function warnOnce(text)
        if not warned[text] then
            warned[text] = true
            io.log(text)
        end
    end

    local function freeSlot()
        for slot = 16, 1, -1 do
            if turtle.getItemCount(slot) == 0 then return slot end
        end
    end

    -- Put the selected slot into the chest in front (facing `side`).
    local function dropInto(side, slot)
        turtle.select(slot)
        if side == SPARE then
            turtle.dropUp()
        elseif side == OUTPUT then
            turtle.dropDown()
        else
            face(turnsFor[side])
            turtle.drop()
        end
        return turtle.getItemCount(slot) == 0
    end

    local function turtleCount(name)
        local n = 0
        for slot = 1, 16 do
            if nameIn(slot) == name then n = n + turtle.getItemCount(slot) end
        end
        return n
    end

    -- The buffer chest: drop into it and suck from it.
    local function bufDrop(slot)
        turtle.select(slot)
        if buffer == SPARE then
            turtle.dropUp()
        elseif buffer == OUTPUT then
            turtle.dropDown()
        else
            face(turnsFor[buffer])
            turtle.drop()
        end
    end
    local function bufSuck(slot)
        turtle.select(slot)
        local ok
        if buffer == SPARE then
            ok = turtle.suckUp()
        elseif buffer == OUTPUT then
            ok = turtle.suckDown()
        else
            face(turnsFor[buffer])
            ok = turtle.suck()
        end
        home()
        return ok
    end
    local function bufferEmpty()
        home()
        local c = peripheral.wrap(buffer)
        return not c or next(c.list()) == nil
    end

    -- Send a known item into the network through the buffer. If the
    -- network won't take all of it, the rest comes back to the turtle.
    local function toNetwork(slot)
        local name, n = nameIn(slot), turtle.getItemCount(slot)
        if not (bridge and name) then return false end
        bufDrop(slot)
        home()
        local dropped = n - turtle.getItemCount(slot)
        if dropped > 0 then bridge.importItem({ name = name, count = dropped }, buffer) end
        -- Anything still in the buffer comes back.
        for _ = 1, 4 do
            if bufferEmpty() then break end
            local free = turtle.getItemCount(slot) == 0 and slot or freeSlot()
            if not free or not bufSuck(free) then break end
        end
        return turtle.getItemCount(slot) == 0
    end

    -- Ask the network for `name` until the turtle holds `want`.
    local bridgeBroken = false
    local function fromNetwork(name, want)
        for _ = 1, 16 do
            if bridgeBroken or turtleCount(name) >= want then return end
            local slot = freeSlot()
            if not slot or not bufferEmpty() then return end
            local before = turtleCount(name)
            local moved = bridge.exportItem({ name = name, count = math.min(64, want - turtleCount(name)) }, buffer) or 0
            if moved <= 0 then return end
            while not bufferEmpty() do
                local free = freeSlot()
                if not free or not bufSuck(free) then break end
                local got = nameIn(free)
                if got and got ~= name then
                    -- Something else got into the buffer: put it back, stop.
                    bufDrop(free)
                    home()
                    warnOnce("Something else is in the buffer chest. Keep it empty and connect nothing to it.")
                    bridgeBroken = true
                    return
                end
            end
            if turtleCount(name) <= before then
                -- The items left the buffer before the turtle got them:
                -- something drains it, most likely an RS Importer. Then
                -- it's an output chest, not a buffer.
                bridgeBroken = true
                io.log("Something empties the chest the RS Bridge uses (an RS Importer?). Using it for results instead. For the bridge, add another EMPTY chest that nothing drains.")
                if out.kind == "bridge" and buffer ~= SPARE then
                    out.kind = buffer == OUTPUT and "below" or "side"
                    out.side = buffer ~= OUTPUT and buffer or nil
                    out.where = nameOf(buffer)
                    if buffer == OUTPUT then hasBelow = true end
                end
                return
            end
        end
    end

    -- Somewhere to keep a known input, or an item the turtle doesn't
    -- know: the spare chest, else an input chest. Never the ground.
    -- Only a known input may go back into storage (an Interface, or the
    -- chest below). Returns false if there's nowhere.
    local function stash(slot)
        if bridge and not bridgeBroken and inputs[nameIn(slot) or ""] and toNetwork(slot) then return true end
        turtle.select(slot)
        if hasSpare and turtle.dropUp() and turtle.getItemCount(slot) == 0 then return true end
        for _, side in ipairs(chests) do
            if dropInto(side, slot) then return true end
        end
        if inputs[nameIn(slot) or ""] then
            -- An input that came in from storage: send it back there.
            for _, side in ipairs(interfaces) do
                if dropInto(side, slot) then return true end
            end
            if hasBelow then
                turtle.select(slot)
                if turtle.dropDown() and turtle.getItemCount(slot) == 0 then return true end
            end
        end
        return false
    end

    -- One try at sending a result where results go.
    local function sendResult(slot)
        if out.kind == "bridge" then
            return not bridgeBroken and toNetwork(slot)
        elseif out.kind == "interface" then
            for _, side in ipairs(out.side and { out.side } or interfaces) do
                if dropInto(side, slot) then return true end
            end
            return false
        elseif out.kind == "side" then
            return dropInto(out.side, slot)
        end
        turtle.select(slot)
        turtle.dropDown()
        return turtle.getItemCount(slot) == 0
    end

    -- Send a result out, waiting while the output is full.
    local function toOutput(slot)
        while turtle.getItemCount(slot) > 0 do
            if sendResult(slot) then return true end
            if io.stopping() then return false end
            io.wait(10, out.kind == "interface" and "Interface full: leave it a free slot" or "Output chest full")
        end
        return true
    end

    -- Results go out; unknown items go to a chest; inputs stay.
    local function sortInventory()
        for slot = 1, 16 do
            local name = nameIn(slot)
            if name and not inputs[name] then
                if results[name] then
                    toOutput(slot)
                elseif not stash(slot) then
                    warnOnce("No room for " .. name .. ". Empty the chest on top.")
                end
            end
        end
    end

    -- Totals of every input across the turtle and the input chests.
    -- Reads chests facing home, so the side names are right.
    local function totals()
        home()
        local t = {}
        for slot = 1, 16 do
            local name = nameIn(slot)
            if name and inputs[name] then t[name] = (t[name] or 0) + turtle.getItemCount(slot) end
        end
        for _, side in ipairs(sources) do
            local c = peripheral.wrap(side)
            if c then
                for _, item in pairs(c.list()) do
                    if inputs[item.name] then t[item.name] = (t[item.name] or 0) + item.count end
                end
            end
        end
        if bridge and not bridgeBroken then
            for name in pairs(inputs) do
                local item = bridge.getItem({ name = name })
                if type(item) == "table" and tonumber(item.count) then
                    t[name] = (t[name] or 0) + tonumber(item.count)
                end
            end
        end
        return t
    end

    -- Take `name` from the chest on `side` until the turtle holds
    -- `want`. Only ever sucks a slot after checking it holds `name`.
    local function fetchFrom(side, name, want)
        local at, suck, putBackOne = "front", turtle.suck, turtle.drop
        if side == SPARE then
            at, suck, putBackOne = SPARE, turtle.suckUp, turtle.dropUp
        else
            face(turnsFor[side])
        end
        local c = peripheral.wrap(at)
        if not isChest(c) then return end
        for _ = 1, 32 do
            if turtleCount(name) >= want then return end
            local slot = freeSlot()
            if not slot then return end
            local items = c.list()
            local from
            for k, item in pairs(items) do
                if item.name == name and (not from or k < from) then from = k end
            end
            if not from then return end
            if from ~= 1 then
                -- Clear the first slot completely. Chests with stack
                -- upgrades hold hundreds in one slot but move only a stack
                -- (64) at a time, so keep going until it's empty.
                for _ = 1, 64 do
                    local first = items[1]
                    if not first or first.name == name then break end
                    local empty
                    for k = 2, c.size() do
                        if not items[k] then empty = k break end
                    end
                    if not empty then
                        warnOnce("The " .. side .. " chest is full. Empty a few slots.")
                        return
                    end
                    if (c.pushItems(at, 1, nil, empty) or 0) == 0 then break end
                    items = c.list()
                end
                if items[1] and items[1].name ~= name then
                    warnOnce("Couldn't clear the first slot of the " .. side .. " chest. Empty a few slots.")
                    return
                end
                if not items[1] then
                    from = nil
                    for k, item in pairs(items) do
                        if item.name == name and (not from or k < from) then from = k end
                    end
                    if not from then return end
                    if (c.pushItems(at, from, nil, 1) or 0) == 0 then
                        warnOnce("Couldn't sort the " .. side .. " chest")
                        return
                    end
                end
            end
            local first = c.list()[1]
            if not first or first.name ~= name then return end
            turtle.select(slot)
            suck(math.min(64, want - turtleCount(name)))
            local got = nameIn(slot)
            if got and got ~= name then
                -- Something else slipped into slot 1: put it straight back.
                putBackOne()
                return
            end
            if not got then return end
        end
    end

    -- Take what an RS Interface hands out. Its slots hold only what its
    -- filter asks for, and suck() always takes the first filled slot, so
    -- the turtle can't pick: it takes the first item if it's a recipe
    -- input, and stops at anything else. Holds at most 9 stacks.
    local function gatherInterfaces()
        if bridge and not bridgeBroken then return end -- the bridge picks exact items
        for _, side in ipairs(interfaces) do
            for _ = 1, 16 do
                local held = 0
                for slot = 1, 16 do held = held + turtle.getItemCount(slot) end
                local slot = freeSlot()
                if held >= 9 * 64 or not slot then break end
                local at, suck, drop = SPARE, turtle.suckUp, turtle.dropUp
                if side ~= SPARE then
                    face(turnsFor[side])
                    at, suck, drop = "front", turtle.suck, turtle.drop
                end
                local c = peripheral.wrap(at)
                if not isChest(c) then break end
                local items, first = c.list(), nil
                for k in pairs(items) do
                    if not first or k < first then first = k end
                end
                if not first then break end
                local name = items[first].name
                if not inputs[name] then
                    if not results[name] then
                        warnOnce("The Interface " .. (side == SPARE and "above" or "on the " .. side) .. " hands out " .. name
                            .. ". Set its filter to only the inputs.")
                    end
                    break
                end
                turtle.select(slot)
                suck()
                local got = nameIn(slot)
                if not got then break end
                if not inputs[got] then
                    -- Not what it listed: put it straight back.
                    drop()
                    break
                end
            end
        end
        home()
    end

    -- Clear a slot before crafting: a result goes out, anything else
    -- into a chest. Stops the job rather than drop anything.
    local function putAway(slot, name)
        if results[name] and not inputs[name] then
            toOutput(slot)
        elseif not stash(slot) then
            error("No room to put " .. name .. " away. Empty the chest on top.", 0)
        end
    end

    -- Everything that isn't `name` in one of `cells`, out of the way.
    local function clearOutside(name, cells)
        local isCell = {}
        for _, c in ipairs(cells) do isCell[c] = true end
        local found = false
        for slot = 1, 16 do
            local n = nameIn(slot)
            if n and not (isCell[slot] and n == name) then
                found = true
                putAway(slot, n)
            end
        end
        return found
    end

    -- Spread `name` evenly over `cells`. Returns crafts possible.
    local function arrange(name, cells)
        local isCell = {}
        for _, c in ipairs(cells) do isCell[c] = true end
        for slot = 1, 16 do
            local n = nameIn(slot)
            if n and n ~= name then putAway(slot, n) end
        end
        for slot = 1, 16 do
            if not isCell[slot] and turtle.getItemCount(slot) > 0 then
                turtle.select(slot)
                for _, c in ipairs(cells) do
                    if turtle.getItemCount(slot) == 0 then break end
                    if turtle.getItemSpace(c) > 0 then turtle.transferTo(c) end
                end
            end
        end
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
        clearOutside(name, cells)
        local n = 64
        for _, c in ipairs(cells) do n = math.min(n, turtle.getItemCount(c)) end
        return n
    end

    local broken = {}

    -- One pass. Returns the recipe and the number of crafts, or nil.
    local function step()
        home()
        sortInventory()
        gatherInterfaces()
        local have = totals()
        for _, r in ipairs(active) do
            local cells = GRIDS[r.size or 3]
            if not broken[r.name] and (have[r.input] or 0) >= #cells then
                local want = #cells * 64
                if bridge and not bridgeBroken then fromNetwork(r.input, want) end
                for _, side in ipairs(sources) do
                    if turtleCount(r.input) >= want then break end
                    fetchFrom(side, r.input, want)
                end
                home()
                local n = turtleCount(r.input) >= #cells and arrange(r.input, cells) or 0
                if n > 0 then
                    local ok, clean, before = false, false, {}
                    for _ = 1, 8 do
                        for slot = 1, 16 do before[slot] = nameIn(slot) end
                        turtle.select(CRAFT_SLOT)
                        if turtle.craft(n) then
                            ok = true
                            break
                        end
                        -- An exporter can slip items in just before the
                        -- craft; put them away and try again. A craft
                        -- that fails with nothing in the way is a recipe
                        -- the pack doesn't have.
                        if not clearOutside(r.input, cells) then
                            clean = true
                            break
                        end
                    end
                    turtle.select(1)
                    if ok then
                        -- Learn what the craft made: anything new.
                        for slot = 1, 16 do
                            local name = nameIn(slot)
                            if name and name ~= r.input and name ~= before[slot] then
                                results[name] = true
                            end
                        end
                        sortInventory()
                        return r, n
                    end
                    if clean then
                        io.log(r.name .. " didn't craft. Check JEI.")
                        broken[r.name] = true
                    end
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

    -- Put everything back: results to the output, the rest into a chest.
    -- Returns a list of what it couldn't place.
    local function putBack()
        local stuck = {}
        for slot = 1, 16 do
            local name = nameIn(slot)
            if name then
                turtle.select(slot)
                local done = false
                if results[name] and not inputs[name] then
                    done = sendResult(slot)
                    -- Output full: keep it in a chest rather than the turtle.
                    if not done then done = stash(slot) end
                else
                    done = stash(slot)
                end
                if not done then stuck[#stuck + 1] = name end
            end
        end
        home()
        turtle.select(1)
        if fs.exists(FACING_FILE) then fs.delete(FACING_FILE) end
        return stuck
    end

    return {
        step = step,
        workable = workable,
        putBack = putBack,
        chests = chests,
        interfaces = interfaces,
        output = out,
        bridge = bridge ~= nil,
        buffer = buffer,
        interfaceAbove = interfaces[#interfaces] == SPARE,
        hasSpare = hasSpare,
        hasBridge = bridge ~= nil,
    }
end

local recipes, fileError = loadRecipes()
local choices = { ALL }
for _, r in ipairs(recipes) do choices[#choices + 1] = r.name end

local job = {
    title = "Compressor",
    summary = "Compresses cobble up to 4x",
    description = "Needs a Crafting Turtle. Gathers cobblestone (and other inputs) from chests and Refined Storage Interfaces on its sides, or from the whole network through an RS Bridge, crafts every 9 into the compressed block, up to 4x, and sends results to the network or a chest. Comes with cobblestone, cobbled deepslate and Mekanism Refined Obsidian; add more in /compress_recipes.lua. It only moves items it knows.",
    setup = {
        "1. Make a Crafting Turtle: craft a turtle with a crafting table. It needs no fuel. It turns but never moves.",
        "2. Inputs: chests or RS Interfaces on any side (front, left, right, back), or an Interface on top. Leave a few empty slots in each chest. Set the Interface filter to only the inputs, and leave it one free slot.",
        "3. Results go to a chest BELOW (with an RS Importer), or back into the Interface: see 'Results go to'.",
        "Best: an RS Bridge touching the turtle and an EMPTY chest beside it. Then it searches the whole network.",
        "With an RS Importer: put it on a chest beside the turtle, not on the turtle. Results go in that chest. 'Output chest side' picks it.",
        "4. Put an EMPTY chest ON TOP, connected to nothing. Leftovers and unknown items go there.",
        "5. In JEI, check that 9 cobblestone in a crafting table makes a compressed block.",
        "To add recipes, run 'edit /compress_recipes.lua'. See the README for the format.",
    },
    options = {
        { key = "recipe", label = "Recipe", type = "choice", default = ALL, choices = choices },
        { key = "front", label = "Use chest in front", type = "bool", default = true },
        { key = "left", label = "Use chest on left", type = "bool", default = true },
        { key = "right", label = "Use chest on right", type = "bool", default = true },
        { key = "back", label = "Use chest behind", type = "bool", default = true },
        { key = "resultsTo", label = "Results go to", type = "choice", default = "Auto", choices = { "Auto", "RS Bridge", "Interface", "Chest below", "Chest beside" } },
        { key = "outputSide", label = "Output chest side", type = "choice", default = "Auto", choices = { "Auto", "Below", "Front", "Right", "Back", "Left" } },
        { key = "upTo", label = "Compress up to", type = "choice", default = "4x", choices = TIERS },
        { key = "obsidianBlocks", label = "Refined obsidian blocks", type = "bool", default = false },
        { key = "wait", label = "Seconds between checks", type = "number", default = 5, min = 1, max = 300, step = 1 },
    },
    repeats = true,
    run = function(opts, ctx)
        if type(turtle.craft) ~= "function" then
            error("No crafting table. Craft this turtle with a crafting table first.", 0)
        end
        local resultsTo = opts.resultsTo or "Auto"
        if fileError then ctx.log("compress_recipes.lua: " .. tostring(fileError)) end

        local active = {}
        for _, r in ipairs(recipes) do
            local chosen = opts.recipe == ALL or r.name == opts.recipe
            local allowed = not r.option or opts[r.option] or r.name == opts.recipe
            local maxTier = 4
            for i, t in ipairs(TIERS) do
                if t == opts.upTo then maxTier = i end
            end
            if r.tier and tonumber(r.tier) and tonumber(r.tier) > maxTier and r.name ~= opts.recipe then
                allowed = false
            end
            if chosen and allowed then
                local problem = check(r)
                if problem then
                    ctx.log(r.name .. " " .. problem)
                else
                    active[#active + 1] = r
                end
            end
        end
        if #active == 0 then error("No usable recipe. Check /compress_recipes.lua", 0) end
        chainOrder(active)

        local sides = {}
        for _, s in ipairs(SIDES) do
            if opts[s] ~= false then sides[#sides + 1] = s end
        end

        local setup = loadSetup()
        local c = newCompressor(active, sides, {
            log = ctx.log,
            wait = ctx.wait,
            stopping = ctx.stopping,
        }, resultsTo, opts.outputSide, setup)
        ctx.log("Results go to " .. c.output.where)
        if setup then ctx.log("Using your saved setup.") end
        -- What the turtle sees, one side per line.
        for _, s in ipairs(ALL_SIDES) do ctx.log(cap(s) .. ": " .. describe(s)) end
        if #c.chests == 0 and #c.interfaces == 0 and not c.hasBridge then
            ctx.log("NO INPUT FOUND.")
            ctx.log("Put an RS Interface on top,")
            ctx.log("or run: compressor setup")
        end

        local ok, err = pcall(function()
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
        end)
        -- Stopped or failed: nothing stays in the turtle if it can help it.
        local stuck = c.putBack()
        if #stuck > 0 then ctx.log("Still in the turtle: " .. table.concat(stuck, ", ")) end
        if not ok then error(err, 0) end
        return "Stopped"
    end,
}

-- Loaded by TurtleOS (require passes the module name): be a job.
local MODULE = ...
if type(MODULE) == "string" and MODULE:find("strategies", 1, true) then return job end

-- Run as a program: `compressor` uses every side, `compressor front left`
-- only those. Hold Ctrl+T to stop; the turtle puts its items back first.
local args = { ... }

-- "compressor setup": say which side is input and which is results.
-- Saved in /.compress_setup and used from then on (TurtleOS too).
-- "compressor auto" forgets it and goes back to guessing.
local function runSetup()
    -- Turn back to where the job started, so the side names are right.
    if fs.exists(FACING_FILE) then
        local h = fs.open(FACING_FILE, "r")
        local f = (tonumber(h and h.readAll() or "") or 0) % 4
        if h then h.close() end
        for _ = 1, f do turtle.turnLeft() end
        fs.delete(FACING_FILE)
    end
    local function ok(side, forInput)
        if forInput and side == "bottom" then return false, "Bottom can't be an input." end
        local known = false
        for _, s in ipairs(ALL_SIDES) do
            if s == side then known = true end
        end
        if not known then return false, "Not a side: " .. side end
        if not isChest(peripheral.wrap(side)) then
            return false, cap(side) .. " has " .. describe(side) .. "."
        end
        return true
    end
    print("COMPRESSOR SETUP")
    print("")
    print("I see:")
    for _, s in ipairs(ALL_SIDES) do print("  " .. cap(s) .. ": " .. describe(s)) end
    print("")
    local inputs
    while not inputs do
        print("INPUT side?")
        print("Example: top")
        write("> ")
        local list, bad = {}, nil
        for w in (read() or ""):lower():gmatch("%a+") do
            local good, why = ok(w, true)
            if good then list[#list + 1] = w else bad = why end
        end
        if bad then print(bad) print("Try again.")
        elseif #list == 0 then print("Type a side, like: top")
        else inputs = list end
    end
    local output
    while not output do
        print("RESULTS side?")
        print("(the chest with the Importer)")
        write("> ")
        local w = ((read() or ""):lower():match("%a+")) or ""
        local good, why = ok(w, false)
        for _, s in ipairs(inputs) do
            if s == w then good, why = false, "That's the input side." end
        end
        if good then output = w else print(why or "Type a side, like: left") print("Try again.") end
    end
    saveSetup(inputs, output)
    if fs.exists(OUTPUT_FILE) then fs.delete(OUTPUT_FILE) end
    print("")
    print("SAVED.")
    print("Input: " .. table.concat(inputs, ", "))
    print("Results: " .. output)
    print("Now run: compressor")
end

if args[1] == "setup" then
    runSetup()
    return
elseif args[1] == "auto" then
    if fs.exists(SETUP_FILE) then fs.delete(SETUP_FILE) end
    if fs.exists(OUTPUT_FILE) then fs.delete(OUTPUT_FILE) end
    print("Setup cleared. The turtle will guess again.")
    return
end

local opts = { recipe = ALL, wait = 5, obsidianBlocks = false, resultsTo = "Auto", upTo = "4x" }
if #args > 0 then
    for _, s in ipairs(SIDES) do opts[s] = false end
    for _, a in ipairs(args) do
        if a == "blocks" then
            opts.obsidianBlocks = true
        elseif a == "interface" then
            opts.resultsTo = "Interface"
        elseif a == "bridge" then
            opts.resultsTo = "RS Bridge"
        elseif a == "below" then
            opts.resultsTo = "Chest below"
        elseif a == "beside" then
            opts.resultsTo = "Chest beside"
        elseif a:match("^out=") then
            local side = a:sub(5)
            opts.outputSide = side:sub(1, 1):upper() .. side:sub(2):lower()
        elseif a:match("^[1-9]x$") then
            opts.upTo = a
        elseif a == "front" or a == "left" or a == "right" or a == "back" then
            opts[a] = true
        else
            error("Usage: compressor [front] [left] [right] [back] [blocks] [1x..4x] [bridge|interface|below|beside] [out=left|right|front|back|below]", 0)
        end
    end
    if not (opts.front or opts.left or opts.right or opts.back) then
        for _, s in ipairs(SIDES) do opts[s] = true end
    end
end

local totals, lastWait, stopping = {}, nil, false
print("Compressor. Hold Ctrl+T to stop.")
local ctx = {
    status = function() end,
    log = function(text) print(text) end,
    count = function(name, n)
        totals[name] = (totals[name] or 0) + n
        print(("%s: %d made"):format(name, totals[name]))
        lastWait = nil
    end,
    stopping = function() return stopping end,
    wait = function(seconds, label)
        if label ~= lastWait then print(label) lastWait = label end
        -- Ctrl+T while waiting stops cleanly: the turtle puts items back.
        local timer = os.startTimer(seconds)
        while true do
            local ev = { os.pullEventRaw() }
            if ev[1] == "terminate" then
                stopping = true
                return
            end
            if ev[1] == "timer" and ev[2] == timer then return end
        end
    end,
}
print(job.run(opts, ctx))
