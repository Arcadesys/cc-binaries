-- Ready-made patterns for Mekanism Processing. Press P on the processing screen (or
-- run "process load") to add one. Each only says what goes IN; the machines send
-- what comes out back into storage themselves.
return {
    { name = "Raw ores to dust", machine = "enrichment", tag = "c:raw_materials",
      about = "Every raw ore the Enrichment Chamber knows" },
    { name = "Dust to ingots", machine = "smelter", tag = "c:dusts",
      about = "Smelts every dust that has a furnace recipe" },
    { name = "Infused alloy", machine = "infuser",
      ["in"] = { { name = "minecraft:iron_ingot", count = 1 }, { name = "minecraft:redstone", count = 1 } },
      out = "mekanism:alloy_infused", stock = 256, keep = 64,
      about = "Iron + redstone, until 256 alloys" },
    { name = "Cobblestone to gravel", machine = "crusher", ["in"] = { "minecraft:cobblestone" },
      out = "minecraft:gravel", stock = 1024, keep = 256,
      about = "Until 1,024 gravel, keeps 256 cobblestone" },
    { name = "Gravel to sand", machine = "crusher", ["in"] = { "minecraft:gravel" },
      out = "minecraft:sand", stock = 1024, keep = 256,
      about = "Until 1,024 sand, keeps 256 gravel" },
    { name = "Logs to planks", machine = "sawmill", tag = "minecraft:logs", keep = 64,
      about = "Saws logs into planks + sawdust, keeps 64 of each log" },
}
