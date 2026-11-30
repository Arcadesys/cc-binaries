-- turtleos/strategies/crafter/essence.lua
-- Mystical Agriculture helper for a Crafting Turtle next to a big chest
-- full of essence. It never moves, it only turns, and needs no fuel.
--
--   chest : BESIDE the turtle (left by default). Essence collects here.
--   tube  : on the other side (right by default): a pipe, tube or
--           conveyor that takes items away into your storage system.
--   more  : any other chest beside, above or below the turtle is a source
--           of essence too (option "Take essence from"), except a side used
--           for output. Leftovers go back to the chest they came from.
--
-- Every few seconds it:
--   1. sends Fertilized Essence from the chest into the tube.
--   2. makes Supremium when the chest has 256 Inferium Essence and an
--      Infusion Crystal: 256 inferium -> 64 prudentium -> 16 tertium
--      -> 4 imperium -> 1 supremium, then sends the supremium out.
--   3. crafts resource essence into its item (9 diamond essence -> 1
--      diamond) whenever there is enough, and sends the items out.
--
--   buffer: a small EMPTY chest beside the turtle, connected to nothing.
--           The turtle finds it (the first empty chest beside, above or
--           below it) and saves the side in /.turtleos/essence_buffer.
--           A turtle can't pick one item out of a chest: suck() takes
--           whatever the chest offers, and big chests with stack upgrades
--           don't keep slot order. So the chest pushes the exact stack
--           into the buffer (pushItems), and the turtle sucks the buffer.
--           Items going back travel the same way. The buffer is always
--           left empty.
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
local STATE_DIR = "/.turtleos"
local FACING_FILE = STATE_DIR .. "/essence_facing"
local BUFFER_FILE = STATE_DIR .. "/essence_buffer"
local CHOICE_FILE = STATE_DIR .. "/essence_choices"

-- =====================================================================
-- RECIPES. Generated from the Mystical Agriculture 1.21 recipe files:
-- every crafting recipe made of one essence. Some essences make several
-- things (End essence makes End Stone or Purpur Blocks); DEFAULTS below
-- picks one, and "essence choose" on the turtle changes it.
-- Crops your pack turns off simply won't craft: the turtle logs
-- "didn't craft" once and skips that essence until it restarts.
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
    { "certus_quartz", "EEE|   |   ", 3, "ae2:certus_quartz_dust" },
    { "chicken", "EEE|   |   ", 6, "minecraft:chicken" },
    { "chicken", "E E| E |   ", 8, "minecraft:egg" },
    { "chicken", "E  | E |  E", 8, "minecraft:feather" },
    { "coal", "EEE|E E|EEE", 12, "minecraft:coal" },
    { "cobalt", "EEE|E E|EEE", 3, "tconstruct:cobalt_ingot" },
    { "compressed_iron", "EEE|E E|EEE", 6, "pneumaticcraft:ingot_iron_compressed" },
    { "conductive_alloy", "EEE|E E|EEE", 5, "enderio:conductive_alloy_ingot" },
    { "constantan", "EEE|E E|EEE", 4, "c:ingots/constantan" },
    { "copper", "EEE|E E|EEE", 6, "minecraft:copper_ingot" },
    { "copper_alloy", "EEE|E E|EEE", 6, "enderio:copper_alloy_ingot" },
    { "cow", "EEE|   |   ", 6, "minecraft:beef" },
    { "cow", "E  | E |  E", 6, "minecraft:leather" },
    { "creeper", "EEE|   |   ", 6, "minecraft:gunpowder" },
    { "cyanite", "EEE|E E|EEE", 3, "bigreactors:cyanite_ingot" },
    { "dark_steel", "EEE|E E|EEE", 4, "enderio:dark_steel_ingot" },
    { "deepslate", "EEE|E E|EEE", 24, "minecraft:cobbled_deepslate" },
    { "diamond", "EEE|EEE|EEE", 1, "minecraft:diamond" },
    { "dirt", "EEE|E E|EEE", 24, "minecraft:dirt" },
    { "draconium", "EEE|E E|EEE", 1, "draconicevolution:draconium_ingot" },
    { "dye", "   |EE |  E", 6, "minecraft:black_dye" },
    { "dye", "   | E |E E", 6, "minecraft:blue_dye" },
    { "dye", "  E| E |  E", 6, "minecraft:brown_dye" },
    { "dye", "E E| E |   ", 6, "minecraft:cyan_dye" },
    { "dye", "  E| E |E  ", 6, "minecraft:gray_dye" },
    { "dye", "  E|EE |   ", 6, "minecraft:green_dye" },
    { "dye", "EE |   |  E", 6, "minecraft:light_blue_dye" },
    { "dye", " E | E |  E", 6, "minecraft:light_gray_dye" },
    { "dye", "  E|  E|E  ", 6, "minecraft:lime_dye" },
    { "dye", " E |  E|E  ", 6, "minecraft:magenta_dye" },
    { "dye", "  E|   |EE ", 6, "minecraft:orange_dye" },
    { "dye", "E  |   |E E", 6, "minecraft:pink_dye" },
    { "dye", "   |  E|E E", 6, "minecraft:purple_dye" },
    { "dye", "  E| E | E ", 6, "minecraft:red_dye" },
    { "dye", "EEE|   |   ", 6, "minecraft:white_dye" },
    { "dye", "  E|E  | E ", 6, "minecraft:yellow_dye" },
    { "electrum", "EEE|E E|EEE", 4, "c:ingots/electrum" },
    { "elementium", "EEE|E E|EEE", 4, "botania:elementium_ingot" },
    { "emerald", "EEE|EEE|EEE", 1, "minecraft:emerald" },
    { "end", "EEE|E E|EEE", 24, "minecraft:end_stone" },
    { "end", " E |E E| E ", 8, "minecraft:purpur_block" },
    { "end_steel", "EEE|E E|EEE", 2, "enderio:end_steel_ingot" },
    { "enderium", "EEE|E E|EEE", 2, "c:ingots/enderium" },
    { "enderman", "EEE|E E|EEE", 4, "minecraft:ender_pearl" },
    { "energetic_alloy", "EEE|E E|EEE", 3, "enderio:energetic_alloy_ingot" },
    { "energized_steel", "EEE|E E|EEE", 3, "powah:steel_energized" },
    { "experience", "EEE|E E|EEE", 8, "mysticalagriculture:experience_droplet" },
    { "fiery_ingot", "EEE|E E|EEE", 2, "twilightforest:fiery_ingot" },
    { "fish", "E  | E |  E", 6, "minecraft:cod" },
    { "fish", "EEE|E E|EEE", 6, "minecraft:pufferfish" },
    { "fish", "   |EEE|   ", 6, "minecraft:salmon" },
    { "fish", "E E| E |   ", 6, "minecraft:tropical_fish" },
    { "fluix", "EEE|E E|EEE", 6, "ae2:fluix_crystal" },
    { "fluix", "EEE|   |   ", 3, "ae2:fluix_dust" },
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
    { "ice", "EEE|EEE|EEE", 20, "minecraft:packed_ice" },
    { "ice", " E |E E| E ", 12, "minecraft:snow_block" },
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
    { "menril", "   |EEE|   ", 16, "integrateddynamics:menril_log" },
    { "mystical_flower", "   |EE |  E", 6, "botania:black_mystical_flower" },
    { "mystical_flower", "   | E |E E", 6, "botania:blue_mystical_flower" },
    { "mystical_flower", "  E| E |  E", 6, "botania:brown_mystical_flower" },
    { "mystical_flower", "E E| E |   ", 6, "botania:cyan_mystical_flower" },
    { "mystical_flower", "  E| E |E  ", 6, "botania:gray_mystical_flower" },
    { "mystical_flower", "  E|EE |   ", 6, "botania:green_mystical_flower" },
    { "mystical_flower", "EE |   |  E", 6, "botania:light_blue_mystical_flower" },
    { "mystical_flower", " E | E |  E", 6, "botania:light_gray_mystical_flower" },
    { "mystical_flower", "  E|  E|E  ", 6, "botania:lime_mystical_flower" },
    { "mystical_flower", " E |  E|E  ", 6, "botania:magenta_mystical_flower" },
    { "mystical_flower", "  E|   |EE ", 6, "botania:orange_mystical_flower" },
    { "mystical_flower", "E  | E |  E", 6, "botania:pink_mystical_flower" },
    { "mystical_flower", "  E|  E| E ", 6, "botania:purple_mystical_flower" },
    { "mystical_flower", "  E| E | E ", 6, "botania:red_mystical_flower" },
    { "mystical_flower", "EEE|   |   ", 6, "botania:white_mystical_flower" },
    { "mystical_flower", "  E|E  | E ", 6, "botania:yellow_mystical_flower" },
    { "nature", "E  | E |  E", 8, "minecraft:apple" },
    { "nature", "  E| E |  E", 12, "minecraft:bamboo" },
    { "nature", "E  | E | E ", 8, "minecraft:beetroot" },
    { "nature", "EEE| E |EEE", 16, "minecraft:cactus" },
    { "nature", "  E|EE |   ", 8, "minecraft:carrot" },
    { "nature", "E  |E  |  E", 8, "minecraft:cocoa_beans" },
    { "nature", "EEE|EEE| E ", 8, "minecraft:lily_pad" },
    { "nature", "EEE|EEE|EEE", 16, "minecraft:melon" },
    { "nature", "   |EEE|   ", 8, "minecraft:potato" },
    { "nature", "EEE|E E|EEE", 16, "minecraft:pumpkin" },
    { "nature", " E |EEE|E E", 16, "minecraft:sugar_cane" },
    { "nature", " E | E | E ", 12, "minecraft:vine" },
    { "nature", "EE |  E|   ", 8, "minecraft:wheat" },
    { "nether", " E |E E| E ", 8, "minecraft:nether_bricks" },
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
    { "prismarine", "E  | E |  E", 8, "minecraft:prismarine_crystals" },
    { "prismarine", "EEE|   |   ", 8, "minecraft:prismarine_shard" },
    { "pulsating_alloy", "EEE|E E|EEE", 3, "enderio:pulsating_alloy_ingot" },
    { "quartz_enriched_iron", "EEE|E E|EEE", 8, "refinedstorage:quartz_enriched_iron" },
    { "queens_slime", "EEE|E E|EEE", 2, "tconstruct:queens_slime_ingot" },
    { "rabbit", "EEE|   |   ", 6, "minecraft:rabbit" },
    { "rabbit", " E |E E|   ", 3, "minecraft:rabbit_foot" },
    { "rabbit", "  E| E |E  ", 8, "minecraft:rabbit_hide" },
    { "redstone", "EEE|E E|EEE", 12, "minecraft:redstone" },
    { "redstone_alloy", "EEE|E E|EEE", 5, "enderio:redstone_alloy_ingot" },
    { "refined_glowstone", "EEE|E E|EEE", 3, "mekanism:ingot_refined_glowstone" },
    { "refined_obsidian", "EEE|E E|EEE", 2, "mekanism:ingot_refined_obsidian" },
    { "rock_crystal", "EEE|E E|EEE", 1, "astralsorcery:rock_crystal" },
    { "rose_gold", "EEE|E E|EEE", 3, "tconstruct:rose_gold_ingot" },
    { "rubber", "EEE|   |   ", 8, "c:rubbers" },
    { "ruby", "EEE|E E|EEE", 6, "c:gems/ruby" },
    { "saltpeter", "   |EEE|   ", 8, "c:dusts/niter" },
    { "saltpeter", "EEE|   |   ", 8, "c:dusts/saltpeter" },
    { "sapphire", "EEE|E E|EEE", 6, "c:gems/sapphire" },
    { "sculk", "   |EEE|   ", 16, "minecraft:sculk" },
    { "sculk", "EEE|E E|EEE", 3, "minecraft:sculk_catalyst" },
    { "sculk", "EEE| E |EEE", 2, "minecraft:sculk_sensor" },
    { "sculk", "E E|EEE|E E", 2, "minecraft:sculk_shrieker" },
    { "sculk", " E | E | E ", 12, "minecraft:sculk_vein" },
    { "sheep", "EEE|   |   ", 6, "minecraft:mutton" },
    { "sheep", "EEE|E E|EEE", 6, "minecraft:white_wool" },
    { "signalum", "EEE|E E|EEE", 4, "c:ingots/signalum" },
    { "silicon", "EEE|   |   ", 8, "c:silicon" },
    { "silver", "EEE|E E|EEE", 4, "c:ingots/silver" },
    { "skeleton", "EEE|   |   ", 8, "minecraft:arrow" },
    { "skeleton", "EEE|E E|EEE", 12, "minecraft:bone" },
    { "sky_stone", "EEE|E E|EEE", 16, "ae2:sky_stone_block" },
    { "slime", "EEE|   |   ", 8, "minecraft:slime_ball" },
    { "slimesteel", "EEE|E E|EEE", 4, "tconstruct:slimesteel_ingot" },
    { "soularium", "EEE|E E|EEE", 4, "enderio:soularium_ingot" },
    { "soulium", "EEE|E E|EEE", 4, "mysticalagriculture:soulium_dust" },
    { "spider", "EEE|E E|EEE", 4, "minecraft:spider_eye" },
    { "spider", "EEE|   |   ", 8, "minecraft:string" },
    { "spirited_crystal", "EEE|EEE|EEE", 1, "powah:crystal_spirited" },
    { "squid", " E | E | E ", 4, "minecraft:glow_ink_sac" },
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
    { "wood", " E | E |  E", 16, "minecraft:acacia_log" },
    { "wood", "   |  E|EE ", 16, "minecraft:birch_log" },
    { "wood", "  E| E |E  ", 16, "minecraft:cherry_log" },
    { "wood", "  E|  E|  E", 16, "minecraft:dark_oak_log" },
    { "wood", "E  | E | E ", 16, "minecraft:jungle_log" },
    { "wood", "E  |EE |   ", 16, "minecraft:mangrove_log" },
    { "wood", "EEE|   |   ", 16, "minecraft:oak_log" },
    { "wood", " EE|E  |   ", 16, "minecraft:spruce_log" },
    { "yellorium", "EEE|E E|EEE", 4, "bigreactors:yellorium_ingot" },
    { "zinc", "EEE|E E|EEE", 4, "c:ingots/zinc" },
    { "zombie", "EEE|   |   ", 12, "minecraft:rotten_flesh" },
}

-- What an essence makes when it can make more than one thing and you
-- haven't chosen yet ("off" = leave it in the chest). Change it on the
-- turtle with: essence choose
local DEFAULTS = {
    ["certus_quartz"] = "ae2:certus_quartz_crystal",
    ["chicken"] = "minecraft:feather",
    ["cow"] = "minecraft:leather",
    ["dye"] = "off",
    ["end"] = "minecraft:end_stone",
    ["fish"] = "off",
    ["fluix"] = "ae2:fluix_crystal",
    ["ice"] = "minecraft:ice",
    ["menril"] = "integrateddynamics:menril_berries",
    ["mystical_flower"] = "off",
    ["nature"] = "off",
    ["nether"] = "minecraft:netherrack",
    ["prismarine"] = "minecraft:prismarine_shard",
    ["rabbit"] = "minecraft:rabbit_hide",
    ["saltpeter"] = "c:dusts/saltpeter",
    ["sculk"] = "minecraft:sculk",
    ["sheep"] = "minecraft:white_wool",
    ["skeleton"] = "minecraft:bone",
    ["spider"] = "minecraft:string",
    ["squid"] = "minecraft:ink_sac",
    ["wood"] = "off",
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

-- What it makes: "minecraft:purpur_block" -> "Purpur block",
-- "c:dusts/saltpeter" -> "Saltpeter".
local function makesLabel(makes)
    if type(makes) ~= "string" then return "?" end
    local short = makes:match("([^:/]+)$") or makes
    short = short:gsub("_", " ")
    return short:sub(1, 1):upper() .. short:sub(2)
end

-- Saved choices: essence id -> what it makes, or "off".
local function loadChoices()
    if not fs.exists(CHOICE_FILE) then return {} end
    local f = fs.open(CHOICE_FILE, "r")
    local text = f.readAll()
    f.close()
    local t = textutils.unserialize(text or "")
    return type(t) == "table" and t or {}
end

local function saveChoices(t)
    if not fs.exists(STATE_DIR) then fs.makeDir(STATE_DIR) end
    local f = fs.open(CHOICE_FILE, "w")
    f.write(textutils.serialize(t))
    f.close()
end

-- Every recipe, grouped by essence: { id, name, options = { rec, ... },
-- default = makes or "off" }, in RECIPES order. A line in
-- /essence_recipes.lua adds an option and becomes that essence's default.
local function loadGroups()
    local groups, byId, problems = {}, {}, {}
    local function add(r, fromUser)
        local rec, problem = parse(r)
        if not rec then problems[#problems + 1] = problem return end
        local g = byId[rec.id]
        if not g then
            g = { id = rec.id, name = rec.name, options = {} }
            groups[#groups + 1] = g
            byId[rec.id] = g
        end
        local replaced = false
        for i, o in ipairs(g.options) do
            if o.makes == rec.makes then g.options[i] = rec replaced = true end
        end
        if not replaced then g.options[#g.options + 1] = rec end
        if fromUser then g.default = rec.makes end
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
                for _, r in ipairs(user) do add(r, true) end
            end
        end
    end
    for _, g in ipairs(groups) do
        if not g.default then
            local short = g.id:match("^mysticalagriculture:(.+)_essence$")
            g.default = (short and DEFAULTS[short]) or g.options[1].makes
        end
    end
    return groups, problems
end

-- The recipe each essence uses now: the saved choice, else the default.
-- Returns the list of recipes to craft (one per essence, "off" left out).
local function loadRecipes()
    local groups, problems = loadGroups()
    local choices = loadChoices()
    local list = {}
    for _, g in ipairs(groups) do
        local want = choices[g.id] or g.default
        local pick
        for _, o in ipairs(g.options) do
            if o.makes == want then pick = o end
        end
        if want ~= "off" then
            if not pick then pick = g.options[1] end
            list[#list + 1] = pick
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
    local home = sideIndex(opts.chest)
    local tubeDir = sideIndex(opts.tube)
    if home == tubeDir then error("The chest and the tube can't be on the same side", 0) end

    -- Which way the turtle faces, counted in right turns from how it was
    -- placed. Saved before every turn, so a reboot can't lose track.
    local facing
    local function saveFacing()
        if not fs.exists(STATE_DIR) then fs.makeDir(STATE_DIR) end
        local f = fs.open(FACING_FILE, "w")
        f.write(tostring(facing))
        f.close()
    end
    local function face(dir)
        while facing ~= dir do
            if (dir - facing) % 4 == 3 then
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
    local function relative(dir) return SIDES[(dir - facing) % 4 + 1] end

    local function isInventory(p) return p ~= nil and p.list ~= nil and p.size ~= nil end

    -- First run with no saved facing: if there's a chest on the side the
    -- options name, the turtle is still as placed. If not (an older version
    -- left it facing its chest), the main chest is the side holding the
    -- most Mystical Agriculture items.
    if fs.exists(FACING_FILE) then
        local f = fs.open(FACING_FILE, "r")
        facing = tonumber(f.readAll()) or 0
        f.close()
        facing = facing % 4
    elseif isInventory(peripheral.wrap(SIDES[home + 1])) then
        facing = 0
        saveFacing()
    else
        local best, bestScore = nil, -1
        for i, side in ipairs(SIDES) do
            local p = peripheral.wrap(side)
            if isInventory(p) then
                local score = 0
                for _, item in pairs(p.list()) do
                    if item.name:find(MA, 1, true) == 1 then score = score + item.count end
                end
                if score > bestScore then best, bestScore = i - 1, score end
            end
        end
        if best == nil then error("No chest beside the turtle", 0) end
        facing = (home - best) % 4
        saveFacing()
    end

    -- Places around the turtle: { dir = 0..3 } beside it (counted from how
    -- it was placed), or { v = "top" / "bottom" }.
    local function placeOf(side)
        if side == "top" or side == "bottom" then return { v = side, label = side } end
        return { dir = sideIndex(side), label = side }
    end
    local function nameOf(p) return p.v or relative(p.dir) end
    local function wrapAt(p)
        local w = peripheral.wrap(nameOf(p))
        if isInventory(w) then return w end
    end
    local function same(a, b) return a.v == b.v and a.dir == b.dir end

    local MAIN, TUBE = placeOf(opts.chest), placeOf(opts.tube)
    local function isOutput(p)
        for _, out in ipairs({ opts.supremiumTo, opts.craftedTo }) do
            if (out == "up" and p.v == "top") or (out == "down" and p.v == "bottom") then return true end
        end
        return false
    end

    -- The buffer chest: the side the options name, or else the side saved
    -- in /.turtleos/essence_buffer, or else the first EMPTY chest found
    -- beside the turtle (then above, then below). The find is saved.
    local function findBuffer()
        if opts.buffer and opts.buffer ~= "find it" then return placeOf(opts.buffer) end
        local function usable(p) return not same(p, MAIN) and not same(p, TUBE) and not isOutput(p) end
        if fs.exists(BUFFER_FILE) then
            local f = fs.open(BUFFER_FILE, "r")
            local side = f.readAll()
            f.close()
            if sideIndex(side) or side == "top" or side == "bottom" then
                local p = placeOf(side)
                if usable(p) and wrapAt(p) then return p end
            end
        end
        local candidates = {}
        for dir = 0, 3 do candidates[#candidates + 1] = { dir = dir, label = SIDES[dir + 1] } end
        candidates[#candidates + 1] = { v = "top", label = "top" }
        candidates[#candidates + 1] = { v = "bottom", label = "bottom" }
        for _, p in ipairs(candidates) do
            local w = usable(p) and wrapAt(p)
            if w and next(w.list()) == nil then
                if not fs.exists(STATE_DIR) then fs.makeDir(STATE_DIR) end
                local f = fs.open(BUFFER_FILE, "w")
                f.write(p.label)
                f.close()
                io.log("Buffer chest: " .. p.label)
                return p
            end
        end
        error("Put an EMPTY chest beside the turtle, connected to nothing (the buffer)", 0)
    end
    local BUFFER = findBuffer()
    if same(BUFFER, MAIN) or same(BUFFER, TUBE) then
        error("The buffer chest needs a side of its own", 0)
    end
    if isOutput(BUFFER) then error("The buffer chest can't also be an output", 0) end

    -- The turtle's own drop and suck toward a place (turning for sides).
    local function dropTo(p)
        if p.v == "top" then return turtle.dropUp() elseif p.v == "bottom" then return turtle.dropDown() end
        face(p.dir)
        return turtle.drop()
    end
    local function suckFrom(p, n)
        if p.v == "top" then return turtle.suckUp(n) elseif p.v == "bottom" then return turtle.suckDown(n) end
        face(p.dir)
        return turtle.suck(n)
    end
    local function rest() face(home) end

    -- The buffer: a small EMPTY chest connected to nothing. A turtle can't
    -- pick one item out of a chest (suck takes whatever the chest offers,
    -- and big chests with stack upgrades don't keep slot order), so the
    -- chest pushes the exact stack into the buffer and the turtle sucks
    -- the buffer, which holds nothing else.
    local buffer
    local function needBuffer()
        buffer = wrapAt(BUFFER)
        if not buffer then
            error("Put an EMPTY chest on the turtle's " .. BUFFER.label .. " (the buffer)", 0)
        end
        return buffer
    end

    -- Push everything in the buffer to `to` (then the main chest).
    -- Returns true when the buffer is empty.
    local function emptyBuffer(to)
        needBuffer()
        for _, target in ipairs({ to or MAIN, MAIN }) do
            if wrapAt(target) then
                local name = nameOf(target)
                for slot in pairs(buffer.list()) do buffer.pushItems(name, slot) end
            end
        end
        return next(buffer.list()) == nil
    end

    -- A source is a chest the turtle takes essence from: the main chest,
    -- plus every other chest beside, above or below it, unless the option
    -- says main only. Never the tube, the buffer, or an output side.
    local sources = { MAIN }
    local function findSources()
        needBuffer()
        if not wrapAt(MAIN) then error("No chest on the turtle's " .. opts.chest, 0) end
        sources = { MAIN }
        if opts.extra == "main chest only" then return end
        for dir = 0, 3 do
            local p = { dir = dir, label = SIDES[dir + 1] }
            if not same(p, MAIN) and not same(p, TUBE) and not same(p, BUFFER) and wrapAt(p) then
                sources[#sources + 1] = p
            end
        end
        for _, v in ipairs({ { "top", "up" }, { "bottom", "down" } }) do
            local p = { v = v[1], label = v[1] }
            local used = opts.supremiumTo == v[2] or opts.craftedTo == v[2]
            if not used and not same(p, BUFFER) and wrapAt(p) then sources[#sources + 1] = p end
        end
    end

    -- Item totals over every source.
    local function chestTotals()
        local t = {}
        for _, s in ipairs(sources) do
            local p = wrapAt(s)
            if p then
                for _, item in pairs(p.list()) do t[item.name] = (t[item.name] or 0) + item.count end
            end
        end
        return t
    end

    -- Where each turtle slot's items came from, so they go back there.
    local origin = {}

    -- Put `slot` back into the chest it came from (or the main chest), by
    -- way of the buffer. If the chests are full, the items come back into
    -- the turtle and it waits: nothing is ever left in the buffer.
    local function stash(slot)
        while turtle.getItemCount(slot) > 0 do
            needBuffer()
            if next(buffer.list()) == nil or emptyBuffer(MAIN) then
                turtle.select(slot)
                dropTo(BUFFER)
                if not emptyBuffer(origin[slot] or MAIN) then
                    turtle.select(slot)
                    for _ = 1, 16 do
                        if next(buffer.list()) == nil or not suckFrom(BUFFER) then break end
                    end
                end
                rest()
            end
            if turtle.getItemCount(slot) == 0 then break end
            if io.stopping() then return false end
            io.wait(10, "Chest is full")
        end
        origin[slot] = nil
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
            for _, slot in ipairs(slots) do
                origin[slot] = MAIN
                stash(slot)
            end
            return
        end
        local drop, detect, label = turtle.drop, turtle.detect, "the tube side"
        if where == "up" then drop, detect, label = turtle.dropUp, turtle.detectUp, "top"
        elseif where == "down" then drop, detect, label = turtle.dropDown, turtle.detectDown, "bottom"
        else face(TUBE.dir) end
        if not detect() then
            rest()
            error("Nothing on " .. label .. " to take items. Check the sides in the options.", 0)
        end
        for _, slot in ipairs(slots) do
            turtle.select(slot)
            while turtle.getItemCount(slot) > 0 and nameIn(slot) == wanted[slot] and not drop() do
                if io.stopping() then break end
                io.wait(10, "Output is full")
            end
            if turtle.getItemCount(slot) == 0 then origin[slot] = nil end
        end
        rest()
    end

    -- Slots holding exactly `name`, for sendOut.
    local function slotsOf(name)
        local t = {}
        for slot = 1, 16 do
            if nameIn(slot) == name then t[slot] = name end
        end
        return t
    end

    -- On an error or a stop: put everything back, Infusion Crystals first,
    -- so nothing is left behind or sent anywhere else.
    local function returnAll()
        for pass = 1, 2 do
            for slot = 1, 16 do
                if turtle.getItemCount(slot) > 0 and (pass == 1) == isProtected(nameIn(slot)) then
                    stash(slot)
                end
            end
        end
        rest()
    end

    -- Take up to `amount` of `name` into turtle `slot`, from any source:
    -- the chest pushes that exact stack into the buffer, the turtle sucks it.
    local function pull(name, amount, slot)
        needBuffer()
        if next(buffer.list()) ~= nil and not emptyBuffer(MAIN) then
            error("The buffer chest isn't empty and the main chest is full", 0)
        end
        local got = 0
        for _, s in ipairs(sources) do
            local chest = wrapAt(s)
            if chest then
                for i, item in pairs(chest.list()) do
                    local want = math.min(amount - got, turtle.getItemSpace(slot))
                    if want <= 0 then break end
                    if item.name == name then
                        local moved = chest.pushItems(nameOf(BUFFER), i, want)
                        if moved and moved > 0 then
                            turtle.select(slot)
                            local before = {}
                            for k = 1, 16 do before[k] = { nameIn(k), turtle.getItemCount(k) } end
                            suckFrom(BUFFER, moved)
                            -- Anything that came in but isn't `name` goes straight back.
                            local wrong = false
                            for k = 1, 16 do
                                local n = nameIn(k)
                                if n and n ~= name and (before[k][1] ~= n or turtle.getItemCount(k) > before[k][2]) then
                                    wrong = true
                                    origin[k] = s
                                    stash(k)
                                end
                            end
                            if wrong then error("The buffer chest had something else in it. Empty it.", 0) end
                            for k = 1, 16 do
                                if turtle.getItemCount(k) > before[k][2] then origin[k] = s end
                            end
                            got = got + turtle.getItemCount(slot) - before[slot][2]
                            emptyBuffer(s) -- anything that didn't fit goes back
                        end
                    end
                end
            end
            if got >= amount then break end
        end
        rest()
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
        findSources()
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
        "2. Big essence chest on the turtle's LEFT.",
        "3. A tube or pipe into your storage on the turtle's RIGHT.",
        "4. An EMPTY chest beside it, connected to nothing (the buffer). It finds it.",
        "5. Put an Infusion Crystal (a Master one never wears out) in the chest.",
        "6. Change the sides below if yours are different.",
        "Other chests beside, above or below it are used too, except the tube side and output sides.",
        "To pick what an essence makes (End: Purpur or End Stone), run this file with 'choose'.",
        "To add recipes, run 'edit /essence_recipes.lua'. See the README.",
    },
    options = {
        { key = "chest", label = "Chest is on the", type = "choice", default = "left", choices = { "left", "right", "front", "back" } },
        { key = "tube", label = "Tube is on the", type = "choice", default = "right", choices = { "right", "left", "front", "back" } },
        { key = "supremiumTo", label = "Supremium goes to", type = "choice", default = "tube", choices = { "tube", "chest", "up", "down" } },
        { key = "craftedTo", label = "Crafted items go to", type = "choice", default = "tube", choices = { "tube", "chest", "up", "down" } },
        { key = "buffer", label = "Empty buffer chest is", type = "choice", default = "find it", choices = { "find it", "back", "front", "left", "right", "top", "bottom" } },
        { key = "extra", label = "Take essence from", type = "choice", default = "every chest", choices = { "every chest", "main chest only" } },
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

-- "essence choose": pick what each essence makes, on a plain big-text
-- screen. Type a number and press Enter. N = next page. Q = back.
local function chooseMenu()
    local color = function(c) if term.isColor and term.isColor() then term.setTextColor(c) end end
    local w, h = term.getSize()
    local per = math.max(1, h - 3)
    local function fit(t) return #t > w and t:sub(1, w) or t end

    -- Show `items` (strings) in pages; returns the chosen index or nil.
    local function pick(title, items, current)
        local pages = math.max(1, math.ceil(#items / per))
        local page = current and math.ceil(current / per) or 1
        while true do
            if term.setBackgroundColor then term.setBackgroundColor(colors.black) end
            term.clear()
            term.setCursorPos(1, 1)
            color(colors.yellow)
            print(fit(pages > 1 and ("%s  %d/%d"):format(title, page, pages) or title))
            for i = 1, per do
                local idx = (page - 1) * per + i
                if not items[idx] then break end
                color(idx == current and colors.lime or colors.white)
                print(fit(("%d %s"):format(i, items[idx])))
            end
            color(colors.yellow)
            write(pages > 1 and "Number. N next. Q back: " or "Number. Q back: ")
            color(colors.white)
            local answer = (read() or ""):lower():gsub("%s", "")
            if answer == "q" or answer == "" then return nil end
            if answer == "n" then
                page = page % pages + 1
            else
                local n = tonumber(answer)
                local idx = n and (page - 1) * per + n
                if n and n >= 1 and n <= per and items[idx] then return idx end
            end
        end
    end

    local groups = loadGroups()
    local multi = {}
    for _, g in ipairs(groups) do
        if #g.options > 1 then multi[#multi + 1] = g end
    end
    table.sort(multi, function(a, b) return a.name < b.name end)
    local choices = loadChoices()
    local function current(g) return choices[g.id] or g.default end
    local function show(g)
        local c = current(g)
        return c == "off" and "OFF" or makesLabel(c)
    end

    local last
    while true do
        local items = {}
        for i, g in ipairs(multi) do items[i] = g.name .. ": " .. show(g) end
        local gi = pick("PICK AN ESSENCE", items, last)
        if not gi then break end
        last = gi
        local g = multi[gi]
        local opts, now = { "Off: leave it in the chest" }, 1
        for i, o in ipairs(g.options) do
            opts[i + 1] = ("%s (%d)"):format(makesLabel(o.makes), o.count)
            if o.makes == current(g) then now = i + 1 end
        end
        local oi = pick(g.name:upper() .. " MAKES", opts, now)
        if oi then
            choices[g.id] = oi == 1 and "off" or g.options[oi - 1].makes
            saveChoices(choices)
        end
    end
    term.clear()
    term.setCursorPos(1, 1)
    color(colors.lime)
    print("Saved. Restart the crafter to use it.")
    color(colors.white)
end

if MODULE == "choose" then
    chooseMenu()
    return
end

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
say("To pick recipes: essence choose")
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
