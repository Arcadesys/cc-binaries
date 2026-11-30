-- turtleos/strategies/crafter/essence.lua
-- Mystical Agriculture helper for a Crafting Turtle next to a big chest
-- full of essence. It never moves, it only turns, and needs no fuel.
--
--   chest : BESIDE the turtle (left by default). Essence collects here.
--   tube  : on the other side (right by default): a pipe, tube or
--           conveyor that takes items away into your storage system.
--
-- Every few seconds it:
--   1. sends Fertilized Essence from the chest into the tube.
--   2. makes Supremium when the chest has 256 Inferium Essence and an
--      Infusion Crystal: 256 inferium -> 64 prudentium -> 16 tertium
--      -> 4 imperium -> 1 supremium, then sends the supremium out.
--   3. crafts resource essence into its item (9 diamond essence -> 1
--      diamond) whenever there is enough, and sends the items out.
--
-- To pick one stack out of the chest, it moves that stack to the chest's
-- first slot (pushItems within the chest) and sucks it. So the chest
-- needs ONE empty slot.
--
-- Recipes: the RECIPES table below (from the Mystical Agriculture 1.21
-- recipe files) plus /essence_recipes.lua on the turtle, which survives
-- reinstalls. Each line is:
--   { essence, pattern, items made per craft, what it makes }
-- `essence` is the short name ("diamond" means
-- "mysticalagriculture:diamond_essence") or a full item id. The pattern
-- is the crafting grid, rows split by "|", "E" for essence, a space for
-- an empty cell. "What it makes" is only a label.
--
-- This file also runs on its own, without TurtleOS:
--   wget <raw URL of this file> essence
--   essence
-- Hold Ctrl+T to stop.

local USER_FILE = "/essence_recipes.lua"
local MA = "mysticalagriculture:"
local INFERIUM = MA .. "inferium_essence"
local FERTILIZED = MA .. "fertilized_essence"
local CRYSTALS = { MA .. "master_infusion_crystal", MA .. "infusion_crystal" }
local TIERS = { "inferium", "prudentium", "tertium", "imperium", "supremium" }
local SUPREMIUM = MA .. "supremium_essence"
local NEED = 256 -- inferium per supremium (4 * 4 * 4 * 4)
local CROSS = { 2, 5, 7, 10 } -- the four cells around the crystal
local CRYSTAL_SLOT, WORK_SLOT = 6, 16
local MAX_OUT = 6 * 64 -- room left for results with a full 3x3 grid
local SIDES = { "front", "right", "back", "left" }

-- =====================================================================
-- RECIPES. Generated from the Mystical Agriculture 1.21 recipe files.
-- Crops your pack turns off simply won't craft: the turtle logs
-- "didn't craft" once and skips that essence until it restarts.
-- To stop one, put "--" in front of its line.
-- =====================================================================
local RECIPES = {
    { "aluminum", "EEE|E E|EEE", 8, "c:ingots/aluminum" },
    { "amethyst", "EEE|E E|EEE", 20, "minecraft:amethyst_shard" },
    { "amethyst_bronze", "EEE|E E|EEE", 4, "tconstruct:amethyst_bronze_ingot" },
    { "apatite", "EEE|E E|EEE", 16, "c:gems/apatite" },
    { "aquamarine", "EEE|E E|EEE", 16, "astralsorcery:aquamarine" },
    { "armadillo", "EEE|E E|EEE", 4, "minecraft:armadillo_scute" },
    { "basalz", "EEE|E E|EEE", 6, "thermal:basalz_rod" },
    { "blaze", "EEE|E E|EEE", 6, "minecraft:blaze_rod" },
    { "blazing_crystal", "EEE|E E|EEE", 3, "powah:crystal_blazing" },
    { "blitz", "EEE|E E|EEE", 6, "thermal:blitz_rod" },
    { "blizz", "EEE|E E|EEE", 6, "thermal:blizz_rod" },
    { "brass", "EEE|E E|EEE", 4, "c:ingots/brass" },
    { "breeze", "EEE|E E|EEE", 4, "minecraft:breeze_rod" },
    { "bronze", "EEE|E E|EEE", 4, "c:ingots/bronze" },
    { "certus_quartz", "EEE|E E|EEE", 6, "ae2:certus_quartz_crystal" },
    { "chicken", "E  | E |  E", 8, "minecraft:feather" },
    { "coal", "EEE|E E|EEE", 12, "minecraft:coal" },
    { "cobalt", "EEE|E E|EEE", 3, "tconstruct:cobalt_ingot" },
    { "compressed_iron", "EEE|E E|EEE", 6, "pneumaticcraft:ingot_iron_compressed" },
    { "conductive_alloy", "EEE|E E|EEE", 5, "enderio:conductive_alloy_ingot" },
    { "constantan", "EEE|E E|EEE", 4, "c:ingots/constantan" },
    { "copper", "EEE|E E|EEE", 6, "minecraft:copper_ingot" },
    { "copper_alloy", "EEE|E E|EEE", 6, "enderio:copper_alloy_ingot" },
    { "cow", "E  | E |  E", 6, "minecraft:leather" },
    { "creeper", "EEE|   |   ", 6, "minecraft:gunpowder" },
    { "cyanite", "EEE|E E|EEE", 3, "bigreactors:cyanite_ingot" },
    { "dark_steel", "EEE|E E|EEE", 4, "enderio:dark_steel_ingot" },
    { "deepslate", "EEE|E E|EEE", 24, "minecraft:cobbled_deepslate" },
    { "diamond", "EEE|EEE|EEE", 1, "minecraft:diamond" },
    { "dirt", "EEE|E E|EEE", 24, "minecraft:dirt" },
    { "draconium", "EEE|E E|EEE", 1, "draconicevolution:draconium_ingot" },
    { "electrum", "EEE|E E|EEE", 4, "c:ingots/electrum" },
    { "elementium", "EEE|E E|EEE", 4, "botania:elementium_ingot" },
    { "emerald", "EEE|EEE|EEE", 1, "minecraft:emerald" },
    { "end", "EEE|E E|EEE", 24, "minecraft:end_stone" },
    { "end_steel", "EEE|E E|EEE", 2, "enderio:end_steel_ingot" },
    { "enderium", "EEE|E E|EEE", 2, "c:ingots/enderium" },
    { "enderman", "EEE|E E|EEE", 4, "minecraft:ender_pearl" },
    { "energetic_alloy", "EEE|E E|EEE", 3, "enderio:energetic_alloy_ingot" },
    { "energized_steel", "EEE|E E|EEE", 3, "powah:steel_energized" },
    { "experience", "EEE|E E|EEE", 8, "mysticalagriculture:experience_droplet" },
    { "fiery_ingot", "EEE|E E|EEE", 2, "twilightforest:fiery_ingot" },
    { "fluix", "EEE|E E|EEE", 6, "ae2:fluix_crystal" },
    { "fluorite", "EEE|E E|EEE", 8, "mekanism:fluorite_gem" },
    { "flux_infused_gem", "EEE|E E|EEE", 1, "redstone_arsenal:flux_gem" },
    { "flux_infused_ingot", "EEE|E E|EEE", 3, "redstone_arsenal:flux_ingot" },
    { "ghast", "EEE|E E|EEE", 2, "minecraft:ghast_tear" },
    { "glowstone", "EEE|E E|EEE", 12, "minecraft:glowstone_dust" },
    { "gold", "EEE|E E|EEE", 4, "minecraft:gold_ingot" },
    { "grains_of_infinity", "EEE|   |   ", 8, "enderio:grains_of_infinity" },
    { "graphite", "EEE|E E|EEE", 5, "c:ingots/graphite" },
    { "hepatizon", "EEE|E E|EEE", 2, "tconstruct:hepatizon_ingot" },
    { "honey", "EEE|   |   ", 6, "minecraft:honeycomb" },
    { "hop_graphite", "EEE|E E|EEE", 3, "immersiveengineering:ingot_hop_graphite" },
    { "ice", "EEE|E E|EEE", 24, "minecraft:ice" },
    { "invar", "EEE|E E|EEE", 4, "c:ingots/invar" },
    { "iridium", "EEE|E E|EEE", 2, "c:ingots/iridium" },
    { "iron", "EEE|E E|EEE", 6, "minecraft:iron_ingot" },
    { "ironwood", "EEE|E E|EEE", 4, "twilightforest:ironwood_ingot" },
    { "knightmetal", "EEE|E E|EEE", 3, "twilightforest:knightmetal_ingot" },
    { "lapis_lazuli", "EEE|E E|EEE", 12, "minecraft:lapis_lazuli" },
    { "lead", "EEE|E E|EEE", 4, "c:ingots/lead" },
    { "limestone", "EEE|E E|EEE", 16, "create:limestone" },
    { "lumium", "EEE|E E|EEE", 4, "c:ingots/lumium" },
    { "manasteel", "EEE|E E|EEE", 5, "botania:manasteel_ingot" },
    { "manyullyn", "EEE|E E|EEE", 2, "tconstruct:manyullyn_ingot" },
    { "menril", " E | E | E ", 8, "integrateddynamics:menril_berries" },
    { "nether", "EEE|E E|EEE", 24, "minecraft:netherrack" },
    { "nether_quartz", "EEE|E E|EEE", 12, "minecraft:quartz" },
    { "netherite", "EEE|E E|EEE", 1, "minecraft:netherite_ingot" },
    { "nickel", "EEE|E E|EEE", 4, "c:ingots/nickel" },
    { "niotic_crystal", "EEE|EEE|EEE", 1, "powah:crystal_niotic" },
    { "obsidian", "EEE|E E|EEE", 8, "minecraft:obsidian" },
    { "osmium", "EEE|E E|EEE", 4, "mekanism:ingot_osmium" },
    { "peridot", "EEE|E E|EEE", 6, "c:gems/peridot" },
    { "phantom", "EEE|E E|EEE", 4, "minecraft:phantom_membrane" },
    { "pig", "EEE|   |   ", 6, "minecraft:porkchop" },
    { "pig_iron", "EEE|E E|EEE", 4, "tconstruct:pig_iron_ingot" },
    { "platinum", "EEE|E E|EEE", 2, "c:ingots/platinum" },
    { "prismarine", "EEE|   |   ", 8, "minecraft:prismarine_shard" },
    { "pulsating_alloy", "EEE|E E|EEE", 3, "enderio:pulsating_alloy_ingot" },
    { "quartz_enriched_iron", "EEE|E E|EEE", 8, "refinedstorage:quartz_enriched_iron" },
    { "queens_slime", "EEE|E E|EEE", 2, "tconstruct:queens_slime_ingot" },
    { "rabbit", "  E| E |E  ", 8, "minecraft:rabbit_hide" },
    { "redstone", "EEE|E E|EEE", 12, "minecraft:redstone" },
    { "redstone_alloy", "EEE|E E|EEE", 5, "enderio:redstone_alloy_ingot" },
    { "refined_glowstone", "EEE|E E|EEE", 3, "mekanism:ingot_refined_glowstone" },
    { "refined_obsidian", "EEE|E E|EEE", 2, "mekanism:ingot_refined_obsidian" },
    { "rock_crystal", "EEE|E E|EEE", 1, "astralsorcery:rock_crystal" },
    { "rose_gold", "EEE|E E|EEE", 3, "tconstruct:rose_gold_ingot" },
    { "rubber", "EEE|   |   ", 8, "c:rubbers" },
    { "ruby", "EEE|E E|EEE", 6, "c:gems/ruby" },
    { "saltpeter", "EEE|   |   ", 8, "c:dusts/saltpeter" },
    { "sapphire", "EEE|E E|EEE", 6, "c:gems/sapphire" },
    { "sculk", "   |EEE|   ", 16, "minecraft:sculk" },
    { "sheep", "EEE|E E|EEE", 6, "minecraft:white_wool" },
    { "signalum", "EEE|E E|EEE", 4, "c:ingots/signalum" },
    { "silicon", "EEE|   |   ", 8, "c:silicon" },
    { "silver", "EEE|E E|EEE", 4, "c:ingots/silver" },
    { "skeleton", "EEE|E E|EEE", 12, "minecraft:bone" },
    { "sky_stone", "EEE|E E|EEE", 16, "ae2:sky_stone_block" },
    { "slime", "EEE|   |   ", 8, "minecraft:slime_ball" },
    { "slimesteel", "EEE|E E|EEE", 4, "tconstruct:slimesteel_ingot" },
    { "soularium", "EEE|E E|EEE", 4, "enderio:soularium_ingot" },
    { "soulium", "EEE|E E|EEE", 4, "mysticalagriculture:soulium_dust" },
    { "spider", "EEE|   |   ", 8, "minecraft:string" },
    { "spirited_crystal", "EEE|EEE|EEE", 1, "powah:crystal_spirited" },
    { "squid", "EEE|   |   ", 6, "minecraft:ink_sac" },
    { "starmetal", "EEE|E E|EEE", 4, "astralsorcery:starmetal_ingot" },
    { "steel", "EEE|E E|EEE", 3, "c:ingots/steel" },
    { "steeleaf", "EEE|E E|EEE", 4, "twilightforest:steeleaf_ingot" },
    { "stone", "EEE|E E|EEE", 24, "minecraft:cobblestone" },
    { "sulfur", "EEE|   |   ", 8, "c:dusts/sulfur" },
    { "terrasteel", "EEE|E E|EEE", 2, "botania:terrasteel_ingot" },
    { "tin", "EEE|E E|EEE", 4, "c:ingots/tin" },
    { "turtle", "EEE|E E|EEE", 4, "minecraft:turtle_scute" },
    { "uraninite", "EEE|E E|EEE", 2, "powah:uraninite" },
    { "uranium", "EEE|E E|EEE", 2, "c:ingots/uranium" },
    { "vibrant_alloy", "EEE|E E|EEE", 2, "enderio:vibrant_alloy_ingot" },
    { "yellorium", "EEE|E E|EEE", 4, "bigreactors:yellorium_ingot" },
    { "zinc", "EEE|E E|EEE", 4, "c:ingots/zinc" },
    { "zombie", "EEE|   |   ", 12, "minecraft:rotten_flesh" },
    -- Essences that make more than one thing. Remove the "--" in front
    -- of a line to turn it on (one line per essence).
    --    { "certus_quartz", "EEE|   |   ", 3, "ae2:certus_quartz_dust" },
    --    { "chicken", "EEE|   |   ", 6, "minecraft:chicken" },
    --    { "chicken", "E E| E |   ", 8, "minecraft:egg" },
    --    { "cow", "EEE|   |   ", 6, "minecraft:beef" },
    --    { "dye", "   |EE |  E", 6, "minecraft:black_dye" },
    --    { "dye", "   | E |E E", 6, "minecraft:blue_dye" },
    --    { "dye", "  E| E |  E", 6, "minecraft:brown_dye" },
    --    { "dye", "E E| E |   ", 6, "minecraft:cyan_dye" },
    --    { "dye", "  E| E |E  ", 6, "minecraft:gray_dye" },
    --    { "dye", "  E|EE |   ", 6, "minecraft:green_dye" },
    --    { "dye", "EE |   |  E", 6, "minecraft:light_blue_dye" },
    --    { "dye", " E | E |  E", 6, "minecraft:light_gray_dye" },
    --    { "dye", "  E|  E|E  ", 6, "minecraft:lime_dye" },
    --    { "dye", " E |  E|E  ", 6, "minecraft:magenta_dye" },
    --    { "dye", "  E|   |EE ", 6, "minecraft:orange_dye" },
    --    { "dye", "E  |   |E E", 6, "minecraft:pink_dye" },
    --    { "dye", "   |  E|E E", 6, "minecraft:purple_dye" },
    --    { "dye", "  E| E | E ", 6, "minecraft:red_dye" },
    --    { "dye", "EEE|   |   ", 6, "minecraft:white_dye" },
    --    { "dye", "  E|E  | E ", 6, "minecraft:yellow_dye" },
    --    { "end", " E |E E| E ", 8, "minecraft:purpur_block" },
    --    { "fish", "E  | E |  E", 6, "minecraft:cod" },
    --    { "fish", "EEE|E E|EEE", 6, "minecraft:pufferfish" },
    --    { "fish", "   |EEE|   ", 6, "minecraft:salmon" },
    --    { "fish", "E E| E |   ", 6, "minecraft:tropical_fish" },
    --    { "fluix", "EEE|   |   ", 3, "ae2:fluix_dust" },
    --    { "ice", "EEE|EEE|EEE", 20, "minecraft:packed_ice" },
    --    { "ice", " E |E E| E ", 12, "minecraft:snow_block" },
    --    { "menril", "   |EEE|   ", 16, "integrateddynamics:menril_log" },
    --    { "mystical_flower", "   |EE |  E", 6, "botania:black_mystical_flower" },
    --    { "mystical_flower", "   | E |E E", 6, "botania:blue_mystical_flower" },
    --    { "mystical_flower", "  E| E |  E", 6, "botania:brown_mystical_flower" },
    --    { "mystical_flower", "E E| E |   ", 6, "botania:cyan_mystical_flower" },
    --    { "mystical_flower", "  E| E |E  ", 6, "botania:gray_mystical_flower" },
    --    { "mystical_flower", "  E|EE |   ", 6, "botania:green_mystical_flower" },
    --    { "mystical_flower", "EE |   |  E", 6, "botania:light_blue_mystical_flower" },
    --    { "mystical_flower", " E | E |  E", 6, "botania:light_gray_mystical_flower" },
    --    { "mystical_flower", "  E|  E|E  ", 6, "botania:lime_mystical_flower" },
    --    { "mystical_flower", " E |  E|E  ", 6, "botania:magenta_mystical_flower" },
    --    { "mystical_flower", "  E|   |EE ", 6, "botania:orange_mystical_flower" },
    --    { "mystical_flower", "E  | E |  E", 6, "botania:pink_mystical_flower" },
    --    { "mystical_flower", "  E|  E| E ", 6, "botania:purple_mystical_flower" },
    --    { "mystical_flower", "  E| E | E ", 6, "botania:red_mystical_flower" },
    --    { "mystical_flower", "EEE|   |   ", 6, "botania:white_mystical_flower" },
    --    { "mystical_flower", "  E|E  | E ", 6, "botania:yellow_mystical_flower" },
    --    { "nature", "E  | E |  E", 8, "minecraft:apple" },
    --    { "nature", "  E| E |  E", 12, "minecraft:bamboo" },
    --    { "nature", "E  | E | E ", 8, "minecraft:beetroot" },
    --    { "nature", "EEE| E |EEE", 16, "minecraft:cactus" },
    --    { "nature", "  E|EE |   ", 8, "minecraft:carrot" },
    --    { "nature", "E  |E  |  E", 8, "minecraft:cocoa_beans" },
    --    { "nature", "EEE|EEE| E ", 8, "minecraft:lily_pad" },
    --    { "nature", "EEE|EEE|EEE", 16, "minecraft:melon" },
    --    { "nature", "   |EEE|   ", 8, "minecraft:potato" },
    --    { "nature", "EEE|E E|EEE", 16, "minecraft:pumpkin" },
    --    { "nature", " E |EEE|E E", 16, "minecraft:sugar_cane" },
    --    { "nature", " E | E | E ", 12, "minecraft:vine" },
    --    { "nature", "EE |  E|   ", 8, "minecraft:wheat" },
    --    { "nether", " E |E E| E ", 8, "minecraft:nether_bricks" },
    --    { "prismarine", "E  | E |  E", 8, "minecraft:prismarine_crystals" },
    --    { "rabbit", "EEE|   |   ", 6, "minecraft:rabbit" },
    --    { "rabbit", " E |E E|   ", 3, "minecraft:rabbit_foot" },
    --    { "saltpeter", "   |EEE|   ", 8, "c:dusts/niter" },
    --    { "sculk", "EEE|E E|EEE", 3, "minecraft:sculk_catalyst" },
    --    { "sculk", "EEE| E |EEE", 2, "minecraft:sculk_sensor" },
    --    { "sculk", "E E|EEE|E E", 2, "minecraft:sculk_shrieker" },
    --    { "sculk", " E | E | E ", 12, "minecraft:sculk_vein" },
    --    { "sheep", "EEE|   |   ", 6, "minecraft:mutton" },
    --    { "skeleton", "EEE|   |   ", 8, "minecraft:arrow" },
    --    { "spider", "EEE|E E|EEE", 4, "minecraft:spider_eye" },
    --    { "squid", " E | E | E ", 4, "minecraft:glow_ink_sac" },
    --    { "wood", " E | E |  E", 16, "minecraft:acacia_log" },
    --    { "wood", "   |  E|EE ", 16, "minecraft:birch_log" },
    --    { "wood", "  E| E |E  ", 16, "minecraft:cherry_log" },
    --    { "wood", "  E|  E|  E", 16, "minecraft:dark_oak_log" },
    --    { "wood", "E  | E | E ", 16, "minecraft:jungle_log" },
    --    { "wood", "E  |EE |   ", 16, "minecraft:mangrove_log" },
    --    { "wood", "EEE|   |   ", 16, "minecraft:oak_log" },
    --    { "wood", " EE|E  |   ", 16, "minecraft:spruce_log" },
}

local function label(id)
    local short = id:match("^mysticalagriculture:(.+)_essence$") or id:match(":(.+)$") or id
    short = short:gsub("_", " ")
    return short:sub(1, 1):upper() .. short:sub(2)
end

-- Turn one table entry into { id, name, slots, count } or nil, problem.
local function parse(r)
    if type(r) ~= "table" then return nil, "is not a table" end
    local essence = r.essence or r[1]
    local pattern = r.pattern or r[2]
    local count = tonumber(r.count or r[3]) or 16
    local makes = r.makes or r[4]
    if type(essence) ~= "string" or essence == "" then return nil, "needs an essence" end
    local id = essence:find(":", 1, true) and essence or (MA .. essence .. "_essence")
    if type(pattern) ~= "string" then return nil, label(id) .. ": needs a pattern like \"EEE|EEE|EEE\"" end
    local slots, row = {}, 0
    for line in (pattern .. "|"):gmatch("([^|]*)|") do
        row = row + 1
        if row > 3 or #line > 3 then return nil, label(id) .. ": pattern is bigger than 3x3" end
        for col = 1, #line do
            local ch = line:sub(col, col)
            if ch ~= " " then slots[#slots + 1] = (row - 1) * 4 + col end
        end
    end
    if #slots == 0 then return nil, label(id) .. ": pattern is empty" end
    return { id = id, name = label(id), slots = slots, count = math.max(1, count), makes = makes }
end

local function loadRecipes()
    local list, byId, problems = {}, {}, {}
    local function add(r)
        local rec, problem = parse(r)
        if not rec then problems[#problems + 1] = problem return end
        if byId[rec.id] then list[byId[rec.id]] = rec else
            list[#list + 1] = rec
            byId[rec.id] = #list
        end
    end
    for _, r in ipairs(RECIPES) do add(r) end
    if fs.exists(USER_FILE) then
        local fn, err = loadfile(USER_FILE, "t", {})
        if not fn then
            problems[#problems + 1] = "essence_recipes.lua: " .. tostring(err)
        else
            local ok, user = pcall(fn)
            if not ok then
                problems[#problems + 1] = "essence_recipes.lua: " .. tostring(user)
            elseif type(user) == "table" then
                for _, r in ipairs(user) do add(r) end
            end
        end
    end
    return list, problems
end

local function sideIndex(side)
    for i, s in ipairs(SIDES) do if s == side then return i - 1 end end
end

local function nameIn(slot)
    local d = turtle.getItemDetail(slot)
    return d and d.name
end

-- Items that must only ever go back into the chest: every Infusion
-- Crystal (normal, Master, and any other tier with that name).
local function isProtected(name)
    return name ~= nil and name:find("infusion_crystal", 1, true) ~= nil
end

-- The working part. `io` has log(text), wait(seconds, label), stopping(),
-- status(text), count(name, n).
local function newWorker(opts, recipes, io)
    local turns = (sideIndex(opts.tube) - sideIndex(opts.chest)) % 4
    if turns == 0 then error("The chest and the tube can't be on the same side", 0) end
    local chest
    local facingChest = false

    local function turn(n)
        n = n % 4
        if n == 3 then turtle.turnLeft() return end
        for _ = 1, n do turtle.turnRight() end
    end

    -- Find the essence chest beside the turtle and face it: the inventory
    -- holding the most Mystical Agriculture items, then the biggest one.
    -- This also fixes things after a reboot while facing the tube.
    local function faceChest()
        if facingChest then return end
        local best, bestScore, bestSize
        for _, side in ipairs(SIDES) do
            local p = peripheral.wrap(side)
            if p and p.list and p.size then
                local score, size = 0, p.size()
                for _, item in pairs(p.list()) do
                    if item.name:find(MA, 1, true) == 1 then score = score + item.count end
                end
                if not best or score > bestScore or (score == bestScore and size > bestSize) then
                    best, bestScore, bestSize = side, score, size
                end
            end
        end
        if not best then error("No chest beside the turtle", 0) end
        turn(sideIndex(best))
        chest = peripheral.wrap("front")
        facingChest = true
    end

    local function faceTube()
        if not facingChest then faceChest() end
        turn(turns)
        facingChest = false
    end

    local function chestTotals()
        local t = {}
        for _, item in pairs(chest.list()) do t[item.name] = (t[item.name] or 0) + item.count end
        return t
    end

    -- Put `slot` back in the chest, waiting while the chest is full.
    local function stash(slot)
        faceChest()
        turtle.select(slot)
        while turtle.getItemCount(slot) > 0 and not turtle.drop() do
            if io.stopping() then return false end
            io.wait(10, "Chest is full")
        end
        return true
    end

    local function stashAll()
        for slot = 1, 16 do
            if turtle.getItemCount(slot) > 0 then stash(slot) end
        end
    end

    -- Send the slots listed in `wanted` (slot -> item name) to `where`.
    -- Only those exact slots move, only if they still hold that item, and
    -- never an Infusion Crystal. It won't drop into empty air either.
    local function sendOut(where, wanted)
        local slots = {}
        for slot = 1, 16 do
            local want = wanted[slot]
            if want and nameIn(slot) == want and not isProtected(want) then slots[#slots + 1] = slot end
        end
        if #slots == 0 then return end
        if where == "chest" then
            for _, slot in ipairs(slots) do stash(slot) end
            return
        end
        local drop, detect, label = turtle.drop, turtle.detect, "the tube side"
        if where == "up" then drop, detect, label = turtle.dropUp, turtle.detectUp, "top"
        elseif where == "down" then drop, detect, label = turtle.dropDown, turtle.detectDown, "bottom"
        else faceTube() end
        if not detect() then
            faceChest()
            error("Nothing on " .. label .. " to take items. Check the sides in the options.", 0)
        end
        for _, slot in ipairs(slots) do
            turtle.select(slot)
            while turtle.getItemCount(slot) > 0 and nameIn(slot) == wanted[slot] and not drop() do
                if io.stopping() then break end
                io.wait(10, "Output is full")
            end
        end
        faceChest()
    end

    -- Slots holding exactly `name`, for sendOut.
    local function slotsOf(name)
        local t = {}
        for slot = 1, 16 do
            if nameIn(slot) == name then t[slot] = name end
        end
        return t
    end

    -- On an error or a stop: put everything back in the chest, Infusion
    -- Crystals first, so nothing is left behind or sent anywhere else.
    local function returnAll()
        facingChest = false
        faceChest()
        for pass = 1, 2 do
            for slot = 1, 16 do
                if (pass == 1) == isProtected(nameIn(slot)) then
                    turtle.select(slot)
                    turtle.drop()
                end
            end
        end
    end

    -- Take up to `amount` of `name` from the chest into turtle `slot`.
    -- Moves the stack to the chest's first slot, because suck() always
    -- takes from the first slot that has something.
    local function pull(name, amount, slot)
        faceChest()
        local got = 0
        for _ = 1, 32 do
            local want = math.min(amount - got, turtle.getItemSpace(slot))
            if want <= 0 then break end
            local list, src = chest.list(), nil
            for s, item in pairs(list) do
                if item.name == name and (not src or s < src) then src = s end
            end
            if not src then break end
            if src ~= 1 then
                local first = list[1]
                if first and first.name ~= name then
                    local empty
                    for s = 2, chest.size() do
                        if not list[s] then empty = s break end
                    end
                    if not empty then error("The chest is full. Empty one slot.", 0) end
                    chest.pushItems("front", 1, nil, empty)
                end
                chest.pushItems("front", src, want, 1)
            end
            turtle.select(slot)
            local before = {}
            for s = 1, 16 do before[s] = { nameIn(s), turtle.getItemCount(s) } end
            turtle.suck(want)
            -- Anything that came in but isn't `name` goes straight back.
            local wrong = false
            for s = 1, 16 do
                local n = nameIn(s)
                if n and n ~= name and (before[s][1] ~= n or turtle.getItemCount(s) > before[s][2]) then
                    wrong = true
                    stash(s)
                end
            end
            if wrong then
                error("Couldn't sort the chest: it took out the wrong item. Is the chest beside the turtle?", 0)
            end
            local now = turtle.getItemCount(slot)
            if now <= before[slot][2] then break end
            got = got + (now - before[slot][2])
        end
        return got
    end

    local said = {}
    local function sayOnce(text)
        if not said[text] then said[text] = true io.log(text) end
    end

    -- 1. Fertilized essence goes straight into the tube.
    local function sendFertilized()
        local sent = 0
        for _ = 1, 64 do
            local left = chestTotals()[FERTILIZED] or 0
            if left == 0 then break end
            local batch = 0
            for slot = 1, 16 do
                if left - batch <= 0 then break end
                batch = batch + pull(FERTILIZED, math.min(64, left - batch), slot)
            end
            if batch == 0 then break end
            io.status("Sending Fertilized")
            sendOut("tube", slotsOf(FERTILIZED))
            stashAll()
            sent = sent + batch
            if io.stopping() then break end
        end
        if sent > 0 then io.count("Fertilized sent", sent) end
        return sent > 0
    end

    -- 2. One supremium from 256 inferium. Returns true when it made one.
    local function makeSupremium()
        local have = chestTotals()
        if (have[INFERIUM] or 0) < NEED then return false end
        local crystal
        for _, c in ipairs(CRYSTALS) do
            if (have[c] or 0) > 0 then crystal = c break end
        end
        if not crystal then
            sayOnce("Put an Infusion Crystal in the chest")
            return false
        end
        io.status("Making Supremium")
        stashAll()
        pull(crystal, 1, CRYSTAL_SLOT)
        for _, cell in ipairs(CROSS) do pull(INFERIUM, 64, cell) end
        for _, cell in ipairs(CROSS) do
            if turtle.getItemCount(cell) ~= 64 or turtle.getItemCount(CRYSTAL_SLOT) ~= 1 then
                stashAll()
                return false
            end
        end
        local per = 64
        for tier = 2, 5 do
            turtle.select(WORK_SLOT)
            if not turtle.craft(per) then
                local worn = not nameIn(CRYSTAL_SLOT)
                stashAll()
                if worn then sayOnce("The Infusion Crystal wore out") else
                    io.log("Supremium didn't craft. Check JEI.")
                end
                return false, not worn
            end
            if tier == 5 then break end
            per = math.floor(per / 4)
            -- Spread the new essence over the four cells.
            local made = MA .. TIERS[tier] .. "_essence"
            for _, cell in ipairs(CROSS) do
                for slot = 1, 16 do
                    local short = per - turtle.getItemCount(cell)
                    if short <= 0 then break end
                    local isCell = slot == 2 or slot == 5 or slot == 7 or slot == 10
                    if not isCell and nameIn(slot) == made then
                        turtle.select(slot)
                        turtle.transferTo(cell, short)
                    end
                end
            end
        end
        sendOut(opts.supremiumTo, slotsOf(SUPREMIUM))
        stashAll() -- the crystal goes back in the chest
        io.count("Supremium", 1)
        return true
    end

    -- 3. Essence into items.
    local broken = {}
    local function craftEssences()
        local did = false
        for _, r in ipairs(recipes) do
            if io.stopping() then break end
            if not broken[r.id] then
                for _ = 1, 16 do
                    local have = chestTotals()[r.id] or 0
                    local n = math.min(math.floor(have / #r.slots), 64, math.floor(MAX_OUT / r.count))
                    if n < 1 then break end
                    io.status("Crafting " .. r.name)
                    stashAll()
                    for _, slot in ipairs(r.slots) do pull(r.id, n, slot) end
                    for _, slot in ipairs(r.slots) do n = math.min(n, turtle.getItemCount(slot)) end
                    -- Craft only when the turtle holds nothing but this essence.
                    for slot = 1, 16 do
                        local name = nameIn(slot)
                        if name and name ~= r.id then n = 0 end
                    end
                    turtle.select(WORK_SLOT)
                    if n < 1 or not turtle.craft(n) then
                        stashAll()
                        if n >= 1 then
                            io.log(r.name .. " didn't craft")
                            broken[r.id] = true
                        end
                        break
                    end
                    -- What the craft made: every slot that now holds
                    -- something other than this essence.
                    local made = {}
                    for slot = 1, 16 do
                        local name = nameIn(slot)
                        if name and name ~= r.id then made[slot] = name end
                    end
                    sendOut(opts.craftedTo, made)
                    stashAll() -- leftover essence
                    io.count(r.name, n * r.count)
                    did = true
                end
            end
        end
        return did
    end

    local function cycle()
        faceChest()
        stashAll()
        local did = false
        if opts.fertilized then did = sendFertilized() or did end
        if opts.supremium then
            while not io.stopping() do
                local made, failed = makeSupremium()
                if not made then
                    if failed then opts.supremium = false end
                    break
                end
                did = true
            end
        end
        if opts.essence and not io.stopping() then did = craftEssences() or did end
        local have = chestTotals()[INFERIUM] or 0
        return did, have
    end

    return { cycle = cycle, returnAll = returnAll }
end

local MODULE = ...

local job = {
    title = "Essence crafter",
    summary = "MA: supremium, essence to items",
    description = "Needs a Crafting Turtle between a big chest of Mystical Agriculture essence and a tube into your storage. It sends Fertilized Essence into the tube, turns every 256 Inferium into 1 Supremium, and crafts resource essence into items (9 diamond essence into a diamond).",
    setup = {
        "1. Make a Crafting Turtle: craft a turtle with a crafting table. It needs no fuel and only turns.",
        "2. Big essence chest on the turtle's LEFT, with one empty slot.",
        "3. A tube or pipe into your storage on the turtle's RIGHT.",
        "4. Put an Infusion Crystal (a Master one never wears out) in the chest.",
        "5. Change the sides below if yours are different.",
        "To add recipes, run 'edit /essence_recipes.lua'. See the README.",
    },
    options = {
        { key = "chest", label = "Chest is on the", type = "choice", default = "left", choices = { "left", "right", "front", "back" } },
        { key = "tube", label = "Tube is on the", type = "choice", default = "right", choices = { "right", "left", "front", "back" } },
        { key = "supremiumTo", label = "Supremium goes to", type = "choice", default = "tube", choices = { "tube", "chest", "up", "down" } },
        { key = "craftedTo", label = "Crafted items go to", type = "choice", default = "tube", choices = { "tube", "chest", "up", "down" } },
        { key = "fertilized", label = "Send Fertilized", type = "bool", default = true },
        { key = "supremium", label = "Make Supremium", type = "bool", default = true },
        { key = "essence", label = "Craft essence", type = "bool", default = true },
        { key = "wait", label = "Seconds between checks", type = "number", default = 10, min = 1, max = 300, step = 1 },
    },
    repeats = true,
    run = function(opts, ctx)
        if type(turtle.craft) ~= "function" then
            error("No crafting table. Craft this turtle with a crafting table first.", 0)
        end
        local o = {}
        for k, v in pairs(opts) do o[k] = v end
        local recipes, problems = loadRecipes()
        for _, p in ipairs(problems) do ctx.log(p) end
        table.sort(recipes, function(a, b) return a.name < b.name end)
        local w = newWorker(o, recipes, {
            log = ctx.log, wait = ctx.wait, stopping = ctx.stopping,
            status = ctx.status, count = ctx.count,
        })
        while not ctx.stopping() do
            local ok, did, inferium = pcall(w.cycle)
            if not ok then
                pcall(w.returnAll)
                error(did, 0)
            end
            if not did and not ctx.stopping() then
                if o.supremium then
                    ctx.wait(o.wait, ("Inferium %d/%d"):format(math.min(inferium, NEED), NEED))
                else
                    ctx.wait(o.wait, "Waiting for essence")
                end
            end
        end
        w.returnAll()
        return "Stopped"
    end,
}

-- Loaded by TurtleOS (require passes the module name): be a job.
if type(MODULE) == "string" and MODULE:find("strategies", 1, true) then return job end

-- Run as a program until Ctrl+T. Big, plain lines for the small screen.
local function say(text, color)
    if term.isColor and term.isColor() then term.setTextColor(color or colors.white) end
    print(text)
    if term.isColor and term.isColor() then term.setTextColor(colors.white) end
end
local totals, lastWait = {}, nil
local opts = {}
for _, o in ipairs(job.options) do opts[o.key] = o.default end
say("ESSENCE CRAFTER", colors.yellow)
say("Hold Ctrl+T to stop")
job.run(opts, {
    status = function() end,
    log = function(text) say(text, colors.yellow) lastWait = nil end,
    count = function(name, n)
        totals[name] = (totals[name] or 0) + n
        say(("%s: %d"):format(name, totals[name]), colors.lime)
        lastWait = nil
    end,
    stopping = function() return false end,
    wait = function(seconds, text)
        if text ~= lastWait then say(text) lastWait = text end
        sleep(seconds)
    end,
})
