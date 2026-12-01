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
--   bridge : an Advanced Peripherals RS Bridge touching the turtle
--            (below is best), on the network. Nothing else needed. The
--            turtle asks the whole network for exact inputs, and sends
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
local BRIDGE_DIR_FILE = "/.compress_bridge_dir" -- way from a side bridge to the turtle
local ALL_SIDES = { "top", "front", "right", "back", "left", "bottom" }
local SIDES = { "front", "right", "back", "left" } -- right turns from home

-- =====================================================================
-- RECIPES
-- All The Compressed: every block it compresses, from its own 1.21.1
-- recipe files (data/allthecompressed/recipe/compress/*.json, mod
-- 4.4.0). Each is 9 in a 3x3. Tier 1 is 9 of the plain block, and each
-- tier after is 9 of the tier below, up to 9x. Blocks from mods that
-- aren't installed simply never show up. If a craft fails, the turtle
-- logs "didn't craft" and skips that recipe.
-- Refined Obsidian: ids and shapes from Mekanism 1.21's recipe files
-- (recipe/storage_blocks/refined_obsidian.json and
-- recipe/processing/refined_obsidian/ingot/from_nuggets.json).
-- =====================================================================
local ATC = "allthecompressed:"
-- { block, what tier 1 is made of }. `makes`: All The Compressed also
-- makes the plain block itself, from 9 of that item.
local ATC_BLOCKS = {
    { "acacia_log", "minecraft:acacia_log" },
    { "acacia_planks", "minecraft:acacia_planks" },
    { "allthemodium_block", "allthemodium:allthemodium_block" },
    { "aluminum_block", "alltheores:aluminum_block" },
    { "amethyst_block", "minecraft:amethyst_block" },
    { "ancient_log_0", "allthemodium:ancient_log_0" },
    { "ancient_rock", "aoa3:ancient_rock" },
    { "ancient_stone", "allthemodium:ancient_stone" },
    { "andesite", "minecraft:andesite" },
    { "antimatter_block", "mekanism:pellet_antimatter", makes = true },
    { "atm_star_block", "allthetweaks:atm_star_block" },
    { "baobab_log", "aoa3:baobab_log" },
    { "baobab_planks", "aoa3:baobab_planks" },
    { "basalt", "minecraft:basalt" },
    { "birch_log", "minecraft:birch_log" },
    { "birch_planks", "minecraft:birch_planks" },
    { "black_concrete", "minecraft:black_concrete" },
    { "blackstone", "minecraft:blackstone" },
    { "blaze_rod_block", "minecraft:blaze_rod", makes = true },
    { "blazing_crystal_block", "powah:blazing_crystal_block" },
    { "blue_concrete", "minecraft:blue_concrete" },
    { "blue_ice", "minecraft:blue_ice" },
    { "bone_block", "minecraft:bone_block" },
    { "brass_block", "alltheores:brass_block" },
    { "bricks", "minecraft:bricks" },
    { "bronze_block", "alltheores:bronze_block" },
    { "brown_concrete", "minecraft:brown_concrete" },
    { "calcite", "minecraft:calcite" },
    { "certus_quartz_block", "ae2:quartz_block" },
    { "charged_redstone_block", "appflux:charged_redstone_block" },
    { "cherry_log", "minecraft:cherry_log" },
    { "cherry_planks", "minecraft:cherry_planks" },
    { "cinnabar_block", "alltheores:cinnabar_block" },
    { "clay", "minecraft:clay" },
    { "coal_block", "minecraft:coal_block" },
    { "cobbled_deepslate", "minecraft:cobbled_deepslate" },
    { "cobblestone", "minecraft:cobblestone" },
    { "compressed_iron_block", "pneumaticcraft:compressed_iron_block" },
    { "conductive_alloy_block", "enderio:conductive_alloy_block" },
    { "constantan_block", "alltheores:constantan_block" },
    { "copper_alloy_block", "enderio:copper_alloy_block" },
    { "copper_block", "minecraft:copper_block" },
    { "crushed_blackstone", "exdeorum:crushed_blackstone" },
    { "crushed_deepslate", "exdeorum:crushed_deepslate" },
    { "crushed_end_stone", "exdeorum:crushed_end_stone" },
    { "crushed_netherrack", "exdeorum:crushed_netherrack" },
    { "cyan_concrete", "minecraft:cyan_concrete" },
    { "dark_oak_log", "minecraft:dark_oak_log" },
    { "dark_oak_planks", "minecraft:dark_oak_planks" },
    { "dark_steel_block", "enderio:dark_steel_block" },
    { "darkstone", "forbidden_arcanus:darkstone" },
    { "deepslate", "minecraft:deepslate" },
    { "diamond_block", "minecraft:diamond_block" },
    { "diorite", "minecraft:diorite" },
    { "dirt", "minecraft:dirt" },
    { "dried_kelp_block", "minecraft:dried_kelp_block" },
    { "dripstone_block", "minecraft:dripstone_block" },
    { "dust", "exdeorum:dust" },
    { "electrum_block", "alltheores:electrum_block" },
    { "emberstone_block", "aoa3:emberstone_block" },
    { "emerald_block", "minecraft:emerald_block" },
    { "end_steel_block", "enderio:end_steel_block" },
    { "end_stone", "minecraft:end_stone" },
    { "ender_pearl_block", "allthetweaks:ender_pearl_block" },
    { "enderium_block", "alltheores:enderium_block" },
    { "energetic_alloy_block", "enderio:energetic_alloy_block" },
    { "energized_steel_block", "powah:energized_steel_block" },
    { "entro_block", "extendedae:entro_block" },
    { "flint_block", "minecraft:flint", makes = true },
    { "fluix_block", "ae2:fluix_block" },
    { "fluorite_block", "alltheores:fluorite_block" },
    { "glass", "minecraft:glass" },
    { "glowstone", "minecraft:glowstone" },
    { "gold_block", "minecraft:gold_block" },
    { "granite", "minecraft:granite" },
    { "grass_block", "minecraft:grass_block" },
    { "gravel", "minecraft:gravel" },
    { "gray_concrete", "minecraft:gray_concrete" },
    { "green_concrete", "minecraft:green_concrete" },
    { "greg_star_block", "allthetweaks:greg_star_block" },
    { "hay_block", "minecraft:hay_block" },
    { "honey_block", "minecraft:honey_block" },
    { "honeycomb_block", "minecraft:honeycomb_block" },
    { "invar_block", "alltheores:invar_block" },
    { "iridium_block", "alltheores:iridium_block" },
    { "iron_block", "minecraft:iron_block" },
    { "jade_block", "aoa3:jade_block" },
    { "jungle_log", "minecraft:jungle_log" },
    { "jungle_planks", "minecraft:jungle_planks" },
    { "kivi", "xycraft_world:kivi" },
    { "lapis_block", "minecraft:lapis_block" },
    { "lead_block", "alltheores:lead_block" },
    { "light_blue_concrete", "minecraft:light_blue_concrete" },
    { "light_gray_concrete", "minecraft:light_gray_concrete" },
    { "lime_concrete", "minecraft:lime_concrete" },
    { "limonite_block", "aoa3:limonite_block" },
    { "lumium_block", "alltheores:lumium_block" },
    { "magenta_concrete", "minecraft:magenta_concrete" },
    { "magma_block", "minecraft:magma_block" },
    { "mangrove_log", "minecraft:mangrove_log" },
    { "mangrove_planks", "minecraft:mangrove_planks" },
    { "melon", "minecraft:melon" },
    { "moss_block", "minecraft:moss_block" },
    { "mud", "minecraft:mud" },
    { "mycelium", "minecraft:mycelium" },
    { "nether_star_block", "allthetweaks:nether_star_block" },
    { "nether_wart_block", "minecraft:nether_wart_block" },
    { "netherite_block", "minecraft:netherite_block" },
    { "netherrack", "minecraft:netherrack" },
    { "nickel_block", "alltheores:nickel_block" },
    { "niotic_crystal_block", "powah:niotic_crystal_block" },
    { "nitro_crystal_block", "powah:nitro_crystal_block" },
    { "oak_log", "minecraft:oak_log" },
    { "oak_planks", "minecraft:oak_planks" },
    { "obsidian", "minecraft:obsidian" },
    { "orange_concrete", "minecraft:orange_concrete" },
    { "osmium_block", "alltheores:osmium_block" },
    { "packed_mud", "minecraft:packed_mud" },
    { "peridot_block", "alltheores:peridot_block" },
    { "piglich_heart_block", "allthemodium:piglich_heart_block" },
    { "pink_concrete", "minecraft:pink_concrete" },
    { "platinum_block", "alltheores:platinum_block" },
    { "podzol", "minecraft:podzol" },
    { "precasian_cobblestone", "aoa3:precasian_cobblestone" },
    { "precasian_soil", "aoa3:precasian_soil" },
    { "precasian_stone", "aoa3:precasian_stone" },
    { "pulsating_alloy_block", "enderio:pulsating_alloy_block" },
    { "pumpkin", "minecraft:pumpkin" },
    { "purple_concrete", "minecraft:purple_concrete" },
    { "quartz_block", "minecraft:quartz_block" },
    { "raw_allthemodium_block", "allthemodium:raw_allthemodium_block" },
    { "raw_aluminum_block", "alltheores:raw_aluminum_block" },
    { "raw_copper_block", "minecraft:raw_copper_block" },
    { "raw_emberstone_block", "aoa3:raw_emberstone_block" },
    { "raw_gold_block", "minecraft:raw_gold_block" },
    { "raw_iridium_block", "alltheores:raw_iridium_block" },
    { "raw_iron_block", "minecraft:raw_iron_block" },
    { "raw_lead_block", "alltheores:raw_lead_block" },
    { "raw_limonite_block", "aoa3:raw_limonite_block" },
    { "raw_nickel_block", "alltheores:raw_nickel_block" },
    { "raw_osmium_block", "alltheores:raw_osmium_block" },
    { "raw_platinum_block", "alltheores:raw_platinum_block" },
    { "raw_silver_block", "alltheores:raw_silver_block" },
    { "raw_tin_block", "alltheores:raw_tin_block" },
    { "raw_unobtainium_block", "allthemodium:raw_unobtainium_block" },
    { "raw_uranium_block", "alltheores:raw_uranium_block" },
    { "raw_vibranium_block", "allthemodium:raw_vibranium_block" },
    { "raw_zinc_block", "alltheores:raw_zinc_block" },
    { "red_concrete", "minecraft:red_concrete" },
    { "red_sand", "minecraft:red_sand" },
    { "redstone_alloy_block", "enderio:redstone_alloy_block" },
    { "redstone_block", "minecraft:redstone_block" },
    { "ruby_block", "alltheores:ruby_block" },
    { "salt_block", "alltheores:salt_block" },
    { "sand", "minecraft:sand" },
    { "sapphire_block", "alltheores:sapphire_block" },
    { "signalum_block", "alltheores:signalum_block" },
    { "silicon_block", "extendedae:silicon_block" },
    { "silver_block", "alltheores:silver_block" },
    { "skeletal_ingot_block", "aoa3:skeletal_ingot_block" },
    { "sky_bronze_block", "megacells:sky_bronze_block" },
    { "sky_osmium_block", "megacells:sky_osmium_block" },
    { "sky_steel_block", "megacells:sky_steel_block" },
    { "sky_stone_block", "ae2:sky_stone_block" },
    { "smooth_stone", "minecraft:smooth_stone" },
    { "snow", "minecraft:snow_block" },
    { "soul_sand", "minecraft:soul_sand" },
    { "soul_soil", "minecraft:soul_soil" },
    { "soularium_block", "enderio:soularium_block" },
    { "spirited_crystal_block", "powah:spirited_crystal_block" },
    { "sponge", "minecraft:sponge" },
    { "spruce_log", "minecraft:spruce_log" },
    { "spruce_planks", "minecraft:spruce_planks" },
    { "steel_block", "alltheores:steel_block" },
    { "stone", "minecraft:stone" },
    { "stranglewood_log", "aoa3:stranglewood_log" },
    { "stranglewood_planks", "aoa3:stranglewood_planks" },
    { "sulfur_block", "alltheores:sulfur_block" },
    { "terracotta", "minecraft:terracotta" },
    { "tin_block", "alltheores:tin_block" },
    { "tuff", "minecraft:tuff" },
    { "unobtainium_allthemodium_alloy_block", "allthemodium:unobtainium_allthemodium_alloy_block" },
    { "unobtainium_block", "allthemodium:unobtainium_block" },
    { "unobtainium_vibranium_alloy_block", "allthemodium:unobtainium_vibranium_alloy_block" },
    { "uraninite_block", "powah:uraninite_block" },
    { "uranium_block", "alltheores:uranium_block" },
    { "vibranium_allthemodium_alloy_block", "allthemodium:vibranium_allthemodium_alloy_block" },
    { "vibranium_block", "allthemodium:vibranium_block" },
    { "vibrant_alloy_block", "enderio:vibrant_alloy_block" },
    { "warped_wart_block", "minecraft:warped_wart_block" },
    { "wax_block", "productivebees:wax_block" },
    { "white_concrete", "minecraft:white_concrete" },
    { "xychorium_storage_blue", "xycraft_world:xychorium_storage_blue" },
    { "xychorium_storage_dark", "xycraft_world:xychorium_storage_dark" },
    { "xychorium_storage_green", "xycraft_world:xychorium_storage_green" },
    { "xychorium_storage_light", "xycraft_world:xychorium_storage_light" },
    { "xychorium_storage_red", "xycraft_world:xychorium_storage_red" },
    { "yellow_concrete", "minecraft:yellow_concrete" },
    { "zinc_block", "alltheores:zinc_block" },
}

local ATC_TOP = 9

local function pretty(id)
    local w = id:gsub("_", " ")
    return w:sub(1, 1):upper() .. w:sub(2)
end

local RECIPES = {}
for _, b in ipairs(ATC_BLOCKS) do
    local base, group = ATC .. b[1], pretty(b[1])
    local first = b[2]
    if b.makes then
        RECIPES[#RECIPES + 1] = { name = group, group = group, input = b[2], output = base, tier = 0, uncraft = true }
        first = base
    end
    for n = 1, ATC_TOP do
        RECIPES[#RECIPES + 1] = {
            name = (n == 1 and not b.makes) and group or (group .. " " .. n .. "x"),
            group = group,
            input = n == 1 and first or (base .. "_" .. (n - 1) .. "x"),
            output = base .. "_" .. n .. "x",
            tier = n,
            uncraft = true, -- All The Compressed: 1 block -> 9 of the tier below
        }
    end
end
RECIPES[#RECIPES + 1] = { name = "Refined obsidian nuggets", group = "Refined obsidian", input = "mekanism:nugget_refined_obsidian",
    output = "mekanism:ingot_refined_obsidian" }
RECIPES[#RECIPES + 1] = { name = "Refined obsidian ingots", group = "Refined obsidian", input = "mekanism:ingot_refined_obsidian",
    output = "mekanism:block_refined_obsidian", option = "obsidianBlocks" }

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
local function newCompressor(active, sides, io, resultsTo, outputSide, setup, keep)
    local inputs, results = {}, {}
    for _, r in ipairs(active) do
        inputs[r.input] = true
        if r.output then results[r.output] = true end
    end

    -- "Keep singles": the first input of each chain (plain cobblestone,
    -- darkstone, flint...) keeps `keep` in the network. Only what's above
    -- that gets compressed. When it drops below, a compressed block is
    -- uncrafted to refill it (All The Compressed has a 1 -> 9 recipe for
    -- every block). chains[base] = { 1x, 2x, ... } from the built-in data.
    keep = math.max(0, math.floor(tonumber(keep) or 0))
    local made, nextOf = {}, {}
    for _, r in ipairs(RECIPES) do
        if r.output then made[r.output] = true end
        if r.uncraft then nextOf[r.input] = r.output end
    end
    for _, r in ipairs(active) do
        if r.output then made[r.output] = true end
    end
    local chains, chainItem = {}, {}
    if keep > 0 then
        for _, r in ipairs(active) do
            if not made[r.input] and not chains[r.input] then
                local chain, x = {}, nextOf[r.input]
                while x and #chain < 12 do
                    chain[#chain + 1] = x
                    chainItem[x] = true
                    x = nextOf[x]
                end
                chains[r.input] = chain
                chainItem[r.input] = true
            end
        end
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
            if s == "bridge" then
                -- handled below with the bridge
            elseif s ~= SPARE and not turnsFor[s] then
                error("Setup: input can't be " .. s .. ".\nUse top, front, right, back or left.\nRun: compressor setup", 0)
            end
            if s == setup.output and s ~= "bridge" then
                error("Setup: " .. s .. " can't be input AND results.\nRun: compressor setup", 0)
            end
            if s == "bridge" then
                -- nothing to check here
            elseif not isChest(peripheral.wrap(s)) then
                error("NO INPUT " .. placeWord(s):upper() .. ".\nSetup says input is " .. s .. ",\nbut nothing is there.\nPut a chest or RS Interface " .. placeWord(s) .. ",\nor run: compressor setup", 0)
            end
            if s == "bridge" then
                -- inputs come from the bridge
            elseif isInterface(s) then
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
        if o == "bridge" then
            setupOut = { kind = "bridge" }
        elseif o ~= SPARE and o ~= OUTPUT and not turnsFor[o] then
            error("Setup: results can't go " .. o .. ".\nRun: compressor setup", 0)
        elseif not isChest(peripheral.wrap(o)) then
            error("NO RESULTS CHEST " .. placeWord(o):upper() .. ".\nPut a chest " .. placeWord(o) .. "\n(with an RS Importer on it),\nor run: compressor setup", 0)
        end
        if setupOut then
            -- the bridge
        elseif isInterface(o) then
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

    -- An RS Bridge right above or below the turtle, cabled to the
    -- network: it moves exact items between the network and the turtle
    -- itself (a turtle is an inventory to it). No chest needed. The
    -- bridge reads a side name as ITS OWN side, so only "up" and "down"
    -- (the same from both blocks) can point back at the turtle.
    local bridge, bridgeDir, bridgeSide, buffer
    local wantBridge = not setup
    if setup then
        for _, s in ipairs(setup.inputs) do
            if s == "bridge" then wantBridge = true end
        end
        if setup.output == "bridge" then wantBridge = true end
    end
    if wantBridge then
        for _, s in ipairs({ OUTPUT, SPARE, "front", "right", "back", "left" }) do
            if isBridge(s) then
                bridge, bridgeSide = peripheral.wrap(s), s
                if s == OUTPUT or s == SPARE then
                    bridgeDir = s == OUTPUT and "up" or "down"
                else
                    -- Beside the turtle: the way from the bridge to the
                    -- turtle is a compass direction the turtle can't
                    -- see. It's found by test the first time items move,
                    -- and saved.
                    local h = fs.open(BRIDGE_DIR_FILE, "r")
                    local saved = h and (h.readAll() or ""):match("%a+")
                    if h then h.close() end
                    if saved == "north" or saved == "south" or saved == "east" or saved == "west" then
                        bridgeDir = saved
                    end
                end
                break
            end
        end
        if bridge and bridge.isConnected and not bridge.isConnected() then
            io.log("RS Bridge isn't on a network.")
            io.log("Connect it with cable.")
            bridge = nil
        end
        if setup and not bridge then
            error("NO RS BRIDGE.\nSetup says to use one.\nPut it next to the turtle,\nor run: compressor setup", 0)
        end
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

    -- Calls to the bridge. A bridge beside the turtle is reached by its
    -- side name, which only means that block while facing home.
    local function bcall(method, ...)
        if bridgeSide ~= OUTPUT and bridgeSide ~= SPARE then home() end
        return pcall(bridge[method], ...)
    end

    -- Advanced Peripherals changed exportItem/importItem between
    -- versions (checked in its source):
    --   0.8 (ATM10): exportItem("@up", {name=, count=, toSlot=})
    --       target first, "@" + direction, slots count from 1;
    --       a miss returns nil, "INVENTORY_NOT_FOUND".
    --   0.7: exportItem({name=, count=, toSlot=}, "up")
    --       filter first, plain direction, slots count from 0.
    -- Try 0.8 first. If the bridge says "bad argument", use 0.7.
    -- Remember which one worked.
    local apiNew = nil
    local shown = {}
    local function showError(method, dir, item, why)
        local key = method .. dir .. item.name .. tostring(why)
        if shown[key] then return end
        shown[key] = true
        io.log("RS Bridge error")
        io.log(" call: " .. method)
        io.log(" way: " .. dir)
        io.log(" item: " .. item.name)
        io.log(" count: " .. tostring(item.count))
        if item.slot then io.log(" slot: " .. item.slot) end
        io.log(" says: " .. tostring(why))
    end
    -- Move items between the network and turtle slot item.slot (or
    -- anywhere if nil). Returns ok, moved, why. ok is false only when
    -- the bridge threw an error (shown on screen).
    local function bmove(method, dir, item)
        local slotKey = method == "exportItem" and "toSlot" or "fromSlot"
        local function try(new)
            local f = { name = item.name, count = item.count }
            if item.slot then f[slotKey] = new and item.slot or item.slot - 1 end
            if new then return bcall(method, "@" .. dir, f) end
            return bcall(method, f, dir)
        end
        local ok, moved, why
        if apiNew == nil then
            ok, moved, why = try(true)
            if not ok and tostring(moved):find("bad argument", 1, true) then
                ok, moved, why = try(false)
                if ok then apiNew = false end
            elseif ok then
                apiNew = true
            end
        else
            ok, moved, why = try(apiNew)
        end
        if not ok then
            showError(method, dir, item, moved)
            return false, 0, moved
        end
        return true, tonumber(moved) or 0, why
    end

    -- Find which way (north, south, east, west) leads from a bridge
    -- beside the turtle to the turtle: send 1 `name` each way and see
    -- where it lands. If it lands in some other inventory there, take it
    -- straight back. Saves the answer.
    local function findDir(name)
        local slot = freeSlot()
        if not slot then return nil end
        for _, d in ipairs({ "north", "east", "south", "west" }) do
            local before = turtleCount(name)
            local _, moved = bmove("exportItem", d, { name = name, count = 1, slot = slot })
            if moved > 0 then
                if turtleCount(name) > before then
                    local h = fs.open(BRIDGE_DIR_FILE, "w")
                    if h then h.write(d) h.close() end
                    io.log("RS Bridge reaches the turtle (" .. d .. ").")
                    return d
                end
                bmove("importItem", d, { name = name, count = moved })
            end
        end
        return nil
    end

    -- Send a known item straight from a turtle slot into the network.
    local bridgeBroken = false
    local function toNetwork(slot)
        local name, n = nameIn(slot), turtle.getItemCount(slot)
        if not (bridge and name and bridgeDir) or bridgeBroken then return false end
        local ok = bmove("importItem", bridgeDir, { name = name, count = n, slot = slot })
        if not ok then return false end
        return turtle.getItemCount(slot) == 0
    end

    -- Ask the network for `name` until the turtle holds `want`. Each
    -- batch goes into one empty slot, so nothing lands on top of other
    -- items.
    local function fromNetwork(name, want)
        if not bridgeDir then
            bridgeDir = findDir(name)
            if not bridgeDir then
                warnOnce("RS Bridge can't reach the turtle.")
                warnOnce("Put it right below the turtle.")
                bridgeBroken = true
                return
            end
        end
        for _ = 1, 16 do
            if bridgeBroken or turtleCount(name) >= want then return end
            local slot = freeSlot()
            if not slot then return end
            local before = turtleCount(name)
            local item = { name = name, count = math.min(64, want - turtleCount(name)), slot = slot }
            local ok, moved, why = bmove("exportItem", bridgeDir, item)
            if not ok then
                bridgeBroken = true
                return
            end
            if moved <= 0 then
                -- Nothing came. "INVENTORY_NOT_FOUND" means the bridge
                -- can't see the turtle that way: say so and stop asking.
                if why == "INVENTORY_NOT_FOUND" then
                    showError("exportItem", bridgeDir, item, why)
                    bridgeBroken = true
                end
                return
            end
            if turtleCount(name) <= before then
                -- It went somewhere else (the bridge was moved?): take it
                -- back and find the way again next time.
                bmove("importItem", bridgeDir, { name = name, count = moved })
                if fs.exists(BRIDGE_DIR_FILE) then fs.delete(BRIDGE_DIR_FILE) end
                bridgeDir = nil
                return
            end
            local got = nameIn(slot)
            if got and got ~= name then
                -- Not what was asked for: send it straight back.
                warnOnce("RS Bridge sent " .. got .. " instead of " .. name .. ".")
                if not toNetwork(slot) then bridgeBroken = true end
                return
            end
        end
    end

    -- Somewhere to keep a known input, or an item the turtle doesn't
    -- know: the spare chest, else an input chest. Never the ground.
    -- Only a known input may go back into storage (an Interface, or the
    -- chest below). Returns false if there's nowhere.
    local function stash(slot)
        local n = nameIn(slot) or ""
        if bridge and not bridgeBroken and (inputs[n] or chainItem[n]) and toNetwork(slot) then return true end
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
            if name and (inputs[name] or chainItem[name]) then t[name] = (t[name] or 0) + turtle.getItemCount(slot) end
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
            -- One call for the whole network: asking item by item would
            -- take a tick each, and there are hundreds of inputs.
            local ok, items = bcall("getItems")
            if ok and type(items) == "table" then
                for _, item in pairs(items) do
                    if type(item) == "table" and (inputs[item.name] or chainItem[item.name]) and tonumber(item.count) then
                        t[item.name] = (t[item.name] or 0) + tonumber(item.count)
                    end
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
        if bridge and not bridgeBroken and bridgeDir then return end -- the bridge picks exact items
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

    -- The reserve only works with an RS Bridge: only then does the turtle
    -- see how much the network holds.
    local function reserving()
        return keep > 0 and bridge and not bridgeBroken and bridgeDir
    end

    -- Empty the turtle: inputs and chain items back to the network,
    -- results out, anything else to a chest.
    local function emptyTurtle()
        for slot = 1, 16 do
            local n = nameIn(slot)
            if n then putAway(slot, n) end
        end
        for slot = 1, 16 do
            if turtle.getItemCount(slot) > 0 then return false end
        end
        return true
    end

    -- Uncraft up to `count` of `name` (1 block -> 9 of the tier below).
    -- Returns how many it uncrafted.
    local noUncraft = {}
    local function uncraft(name, count)
        if noUncraft[name] or not emptyTurtle() then return 0 end
        fromNetwork(name, math.min(64, count))
        for slot = 2, 16 do
            if nameIn(slot) == name then
                turtle.select(slot)
                turtle.transferTo(1)
            end
        end
        local k = nameIn(1) == name and turtle.getItemCount(1) or 0
        if k == 0 then return 0 end
        turtle.select(CRAFT_SLOT)
        local ok = turtle.craft(k)
        turtle.select(1)
        if not ok then
            io.log("Couldn't uncraft " .. name .. ".")
            noUncraft[name] = true
            return 0
        end
        return k
    end

    -- Refill the singles of one chain to `keep`, from the lowest tier the
    -- network has. Uncrafts only what's needed, so fewer than 9 of each
    -- tier are left over and nothing gets pressed straight back.
    local function refill(base, chain, have)
        local short = keep - (have[base] or 0)
        if short <= 0 then return false end
        local need, needs, top = short, {}, nil
        for i, x in ipairs(chain) do
            need = math.ceil(need / 9)
            needs[i] = need
            if (have[x] or 0) > 0 then
                top = i
                break
            end
        end
        if not top then return false end
        io.log("Refilling " .. pretty(base:match(":(.+)$") or base) .. " to " .. keep .. ".")
        local avail = have[chain[top]]
        for i = top, 1, -1 do
            local k = uncraft(chain[i], math.min(needs[i], avail))
            if k == 0 then break end
            avail = k * 9
        end
        emptyTurtle()
        return true
    end

    -- One pass. Returns the recipe and the number of crafts, or nil.
    local function step()
        home()
        sortInventory()
        gatherInterfaces()
        local have = totals()
        if reserving() then
            local did = false
            for base, chain in pairs(chains) do
                if refill(base, chain, have) then did = true end
            end
            if did then have = totals() end
        end
        for _, r in ipairs(active) do
            local cells = GRIDS[r.size or 3]
            local avail = have[r.input] or 0
            if chains[r.input] and reserving() then avail = avail - keep end
            if not broken[r.name] and avail >= #cells then
                local want = math.min(#cells * 64, avail - avail % #cells)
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

    -- A bridge beside the turtle with no saved way: find it now, with
    -- any input the network has, so a bridge that can't reach is known
    -- before anything else waits on it.
    if bridge and not bridgeDir then
        local ok, items = bcall("getItems")
        local name
        if ok and type(items) == "table" then
            for _, item in pairs(items) do
                if type(item) == "table" and inputs[item.name] and (tonumber(item.count) or 0) > 0 then
                    name = item.name
                    break
                end
            end
        end
        if name then
            bridgeDir = findDir(name)
            if not bridgeDir then
                io.log("RS Bridge can't reach the turtle.")
                io.log("Put it right below the turtle.")
                bridgeBroken = true
            end
        end
    end

    return {
        step = step,
        workable = workable,
        putBack = putBack,
        chests = chests,
        interfaces = interfaces,
        output = out,
        bridge = bridge ~= nil,
        interfaceAbove = interfaces[#interfaces] == SPARE,
        hasSpare = hasSpare,
        hasBridge = bridge ~= nil,
        keeping = (keep > 0 and bridge and not bridgeBroken) and keep or nil,
    }
end

local recipes, fileError = loadRecipes()
-- One choice per block (all its tiers), not one per tier.
local choices, seenChoice = { ALL }, {}
for _, r in ipairs(recipes) do
    local c = r.group or r.name
    if not seenChoice[c] then
        seenChoice[c] = true
        choices[#choices + 1] = c
    end
end

-- Blocks picked with "compressor choose": words like "cobble darkstone".
-- A recipe counts if a word is part of its block's name or input id.
local BLOCKS_FILE = "/.compress_blocks"
local function loadBlocks()
    if not fs.exists(BLOCKS_FILE) then return nil end
    local h = fs.open(BLOCKS_FILE, "r")
    if not h then return nil end
    local words = {}
    for w in (h.readAll() or ""):lower():gmatch("[%w_:]+") do words[#words + 1] = w end
    h.close()
    if #words == 0 or words[1] == "all" then return nil end
    return words
end
local function picked(r, words)
    if not words then return true end
    local hay = ((r.group or r.name) .. " " .. r.input):lower():gsub(" ", "_")
    for _, w in ipairs(words) do
        if hay:find(w, 1, true) then return true end
    end
    return false
end

local job = {
    title = "Compressor",
    summary = "Compresses All The Compressed blocks",
    description = "Needs a Crafting Turtle. Compresses every All The Compressed block (cobblestone, darkstone and 197 more), 1x up to 9x, and Refined Obsidian nuggets. Easiest with an RS Bridge right below the turtle; chests and RS Interfaces work too. It only moves items it knows.",
    setup = {
        "1. Make a Crafting Turtle: craft a turtle with a crafting table. It needs no fuel. It turns but never moves.",
        "2. Inputs: chests or RS Interfaces on any side (front, left, right, back), or an Interface on top. Leave a few empty slots in each chest. Set the Interface filter to only the inputs, and leave it one free slot.",
        "3. Results go to a chest BELOW (with an RS Importer), or back into the Interface: see 'Results go to'.",
        "EASIEST: an RS Bridge touching the turtle (below is best), cabled to the network. Nothing else needed.",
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
        { key = "keep", label = "Keep singles in storage", type = "number", default = 64, min = 0, max = 4096, step = 64 },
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

        local blocks = loadBlocks()
        if blocks then ctx.log("Only: " .. table.concat(blocks, ", ")) end
        local active = {}
        for _, r in ipairs(recipes) do
            local chosen = (opts.recipe == ALL and picked(r, blocks)) or r.name == opts.recipe or r.group == opts.recipe
            local allowed = not r.option or opts[r.option] or r.name == opts.recipe
            local maxTier = 4
            for i, t in ipairs(TIERS) do
                if t == opts.upTo then maxTier = i end
            end
            if r.tier and tonumber(r.tier) and tonumber(r.tier) > maxTier and r.name ~= opts.recipe and r.group ~= opts.recipe then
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
        }, resultsTo, opts.outputSide, setup, opts.keep or 64)
        ctx.log("Results go to " .. c.output.where)
        if setup then ctx.log("Using your saved setup.") end
        if c.keeping then ctx.log("Keeps " .. c.keeping .. " singles in storage.") end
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
    -- Best: an RS Bridge touching the turtle. It needs nothing else.
    local bridgeAt
    for _, s in ipairs({ "bottom", "top", "front", "right", "back", "left" }) do
        if not bridgeAt and isBridge(s) then bridgeAt = s end
    end
    if bridgeAt then
        print("RS BRIDGE " .. (({ bottom = "BELOW", top = "ON TOP" })[bridgeAt] or ("ON THE " .. bridgeAt:upper())) .. ".")
        print("Best setup. Use it for")
        print("input AND results? (y/n)")
        write("> ")
        if ((read() or ""):lower():sub(1, 1)) ~= "n" then
            saveSetup({ "bridge" }, "bridge")
            if fs.exists(OUTPUT_FILE) then fs.delete(OUTPUT_FILE) end
            if fs.exists(BRIDGE_DIR_FILE) then fs.delete(BRIDGE_DIR_FILE) end
            print("")
            print("SAVED: RS Bridge.")
            print("Now run: compressor")
            return
        end
    else
        print("EASIEST: an RS Bridge")
        print("touching the turtle,")
        print("cabled to the network.")
        print("Or answer below.")
        print("")
    end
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

-- "compressor choose": which blocks to compress. Words, not exact names:
-- "cobble" matches cobblestone and cobbled deepslate.
local function runChoose()
    print("COMPRESS WHICH BLOCKS?")
    print("Type words, like:")
    print("  cobble darkstone")
    print("Or type: all")
    local now = loadBlocks()
    print("Now: " .. (now and table.concat(now, " ") or "all"))
    write("> ")
    local text = (read() or ""):lower()
    local words = {}
    for w in text:gmatch("[%w_:]+") do words[#words + 1] = w end
    if #words == 0 or words[1] == "all" then
        if fs.exists(BLOCKS_FILE) then fs.delete(BLOCKS_FILE) end
        print("SAVED: all blocks.")
        return
    end
    local groups, seen = {}, {}
    for _, r in ipairs(recipes) do
        local g = r.group or r.name
        if not seen[g] and picked(r, words) then
            seen[g] = true
            groups[#groups + 1] = g
        end
    end
    if #groups == 0 then
        print("No block matches that.")
        print("Nothing saved.")
        return
    end
    local h = fs.open(BLOCKS_FILE, "w")
    if h then h.write(table.concat(words, " ")) h.close() end
    print("SAVED. " .. #groups .. " blocks:")
    for i = 1, math.min(#groups, 8) do print("  " .. groups[i]) end
    if #groups > 8 then print("  and " .. (#groups - 8) .. " more") end
end

if args[1] == "choose" then
    runChoose()
    return
elseif args[1] == "setup" then
    runSetup()
    return
elseif args[1] == "auto" then
    if fs.exists(SETUP_FILE) then fs.delete(SETUP_FILE) end
    if fs.exists(OUTPUT_FILE) then fs.delete(OUTPUT_FILE) end
    print("Setup cleared. The turtle will guess again.")
    return
end

local opts = { recipe = ALL, wait = 5, obsidianBlocks = false, resultsTo = "Auto", upTo = "4x", keep = 64 }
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
        elseif a:match("^keep=%d+$") then
            opts.keep = tonumber(a:sub(6))
        elseif a:match("^[1-9]x$") then
            opts.upTo = a
        elseif a == "front" or a == "left" or a == "right" or a == "back" then
            opts[a] = true
        else
            error("Usage: compressor [front] [left] [right] [back] [blocks] [1x..9x] [keep=64] [bridge|interface|below|beside] [out=left|right|front|back|below]", 0)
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
