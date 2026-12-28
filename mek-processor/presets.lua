-- Ready-made patterns for Mekanism Processing (P, then 2 on the processing screen,
-- or "process load"). Each says what goes into which factory; the factories send
-- what comes out back into storage themselves.
return {
    { name = "Raw ores", process = "enriching", tag = "c:raw_materials",
      about = "Every raw ore, into the Enriching Factory" },
    { name = "Dust to ingots", process = "smelting", tag = "c:dusts",
      about = "Every smeltable dust (never redstone)" },
    { name = "Iron for alloy", process = "infusing", item = "minecraft:iron_ingot", keep = 256,
      about = "Infused alloy, part 1: keeps 256 iron" },
    { name = "Redstone for alloy", process = "infusing", item = "minecraft:redstone", keep = 256,
      about = "Infused alloy, part 2: keeps 256 redstone" },
    { name = "Cobblestone", process = "crushing", item = "minecraft:cobblestone", keep = 1024,
      about = "Crushed into gravel, keeps 1,024" },
    { name = "Gravel", process = "crushing", item = "minecraft:gravel", keep = 1024,
      about = "Crushed into sand, keeps 1,024" },
    { name = "Logs", process = "sawing", tag = "minecraft:logs", keep = 64,
      about = "Sawn into planks, keeps 64 of each" },
}
