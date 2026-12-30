#!/usr/bin/env python3
"""Build turtleos/autocraft_presets.json, the Autocrafter's ready-made pattern sets.

  python3 cc-turtleos/tools/autocraft_presets.py

Reads the recipe tables in cc-turtleos/tools/recipe_tables.lua:
  ATC_BLOCKS            (All The Compressed blocks)
  RECIPES and DEFAULTS  (Mystical Agriculture essence into items)
Run it again after changing a table.
"""
import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
TABLES = os.path.join(HERE, "recipe_tables.lua")
OUT = os.path.join(ROOT, "turtleos", "autocraft_presets.json")
MA = "mysticalagriculture:"


def label(word):
    w = word.replace("_", " ")
    return w[:1].upper() + w[1:]


def block(src, name):
    start = src.index("local %s = {" % name)
    end = src.index("\n}", start)
    return src[start:end]


# Essences the Autocrafter never turns into their plain item. Austen
# (2026-12-03): dirt essence goes into clay and sand, never into dirt.
SKIP = {"dirt"}


def essence_sets():
    src = open(TABLES).read()
    defaults = dict(re.findall(r'\["([a-z_]+)"\] = "([^"]+)"', block(src, "DEFAULTS")))
    rows = re.findall(r'\{ "([a-z_]+)", "([^"]+)", (\d+), "([^"]+)" \}', block(src, "RECIPES"))
    by_essence = {}
    for e, _, _, _ in rows:
        by_essence[e] = by_essence.get(e, 0) + 1
    # Recipes that mix two essences (the RECIPES table only has one-essence ones).
    # From the Mystical Agriculture 1.21 recipe/essence files. First, so
    # they get their essence before the one-essence recipes do.
    out = [
        {"name": "Clay ball", "pattern": "EF |FE ", "key": {"E": MA + "water_essence", "F": MA + "dirt_essence"},
         "for": "clay"},  # 24 clay balls
        {"name": "Sand", "pattern": "EF |FE ", "key": {"E": MA + "fire_essence", "F": MA + "dirt_essence"},
         "for": "sand"},  # 16 sand
    ]
    seen = {p["name"] for p in out}
    for e, pattern, _, makes in rows:
        if e in SKIP:
            continue
        word = re.split(r"[:/]", makes)[-1]
        name = label(word)
        if name in seen:
            name = "%s (%s)" % (name, label(e))
        seen.add(name)
        p = {"name": name, "pattern": pattern, "key": {"E": MA + e + "_essence"}, "for": e}
        if by_essence[e] > 1 and defaults.get(e) != makes:
            p["extra"] = True
        out.append(p)
    return out


def compress_set():
    src = open(TABLES).read()
    out = []
    for b, first, makes in re.findall(r'\{ "([a-z0-9_]+)", "([^"]+)"(, makes = true)? \}', block(src, "ATC_BLOCKS")):
        p = {"name": label(b), "compress": first, "into": "allthecompressed:" + b, "tiers": 4, "for": b}
        if makes:
            p["base"] = True  # 9 of the item make the plain block first
        out.append(p)
    out.append({"name": "Refined obsidian", "pattern": "NNN|NNN|NNN", "key": {"N": "mekanism:nugget_refined_obsidian"},
                "for": "refined_obsidian"})
    return out


def tiers_set():
    names = ["inferium", "prudentium", "tertium", "imperium", "supremium"]
    return [{"name": label(names[i + 1]), "pattern": " E |EXE| E ",
             "key": {"E": MA + names[i] + "_essence", "X": "#mysticalagriculture:infusion_crystals"}, "keep": "X"}
            for i in range(len(names) - 1)]


def storage_set():
    # Refined Storage 2 (ATM10) recipe: refinedstorage/recipe/64k_storage_part.json.
    # "stock": the turtle stops once the network has this many.
    rs = "refinedstorage:"
    return [{"name": "64k storage part", "pattern": "PEP|SRS|PSP",
             "key": {"P": rs + "advanced_processor", "E": rs + "quartz_enriched_iron",
                     "S": rs + "16k_storage_part", "R": "minecraft:redstone"},
             "makes": rs + "64k_storage_part", "stock": 7, "for": "64k"}]


def induction_set(kind, goal):
    # kind "cell" or "provider". Mekanism 1.21.1 recipes (energy_tablet,
    # steel_casing, energy_cube/*, induction/*), which All the Mods 10 leaves as
    # they are. The two sets share their first recipes, word for word.
    # "goal": have this many in storage. "part": made only as the goals need it.
    mek = "mekanism:"
    osmium = [mek + "ingot_osmium", "alltheores:osmium_ingot", "#c:ingots/osmium"]
    steel = [mek + "ingot_steel", "alltheores:steel_ingot", "#c:ingots/steel"]
    lithium = [mek + "dust_lithium", "#c:dusts/lithium"]
    tablet = mek + "energy_tablet"

    def part(name, pattern, key, makes):
        return {"name": name, "pattern": pattern, "key": key, "makes": mek + makes, "part": True}

    out = [
        part("Energy tablet", "RIR|AIA|RIR", {"R": "minecraft:redstone", "I": "minecraft:gold_ingot",
                                              "A": mek + "alloy_infused"}, "energy_tablet"),
        part("Steel casing", "SGS|GOG|SGS", {"S": steel, "G": ["minecraft:glass", "#c:glass_blocks/cheap"],
                                             "O": osmium}, "steel_casing"),
    ]
    tiers = [("basic", "minecraft:redstone", "minecraft:iron_ingot"), ("advanced", mek + "alloy_infused", osmium),
             ("elite", mek + "alloy_reinforced", "minecraft:gold_ingot"),
             ("ultimate", mek + "alloy_atomic", "minecraft:diamond")]
    cube, last = mek + "steel_casing", lithium
    for t, alloy, metal in tiers:
        out.append(part(label(t) + " energy cube", "AEA|IPI|AEA",
                        {"A": alloy, "E": tablet, "I": metal, "P": cube}, t + "_energy_cube"))
        cube = mek + t + "_energy_cube"
        # A provider is a cell with that tier's control circuits for the tablets.
        # The circuits come from storage (the PROCESSING computer infuses them).
        e = tablet if kind == "cell" else mek + t + "_control_circuit"
        out.append(part(label(t) + " induction " + kind, "LEL|ECE|LEL" if t == "basic" else "EPE|PCP|EPE",
                        {"L" if t == "basic" else "P": last, "E": e, "C": cube}, t + "_induction_" + kind))
        last = mek + t + "_induction_" + kind
    del out[-1]["part"]
    out[-1]["goal"] = goal
    return out


def main():
    sets = {
        "tiers": {"about": "Essence tier-ups: Inferium up to Supremium. Keep an Infusion Crystal in the input chest.",
                  "patterns": tiers_set()},
        "obsidian": {"about": "8 Obsidian Essence in a ring makes Obsidian.",
                     "patterns": [{"name": "Obsidian", "pattern": "EEE|E E|EEE",
                                   "key": {"E": MA + "obsidian_essence"}}]},
        "essence": {"about": "Mystical Agriculture essence into items. Name essences to load only those: load essence coal iron",
                    "patterns": essence_sets()},
        "compress": {"about": "All The Compressed blocks, 1x to 4x. Name blocks to load only those: load compress cobblestone dirt",
                     "patterns": compress_set()},
        "storage": {"about": "Refined Storage parts, made only until there are enough in the network: load storage",
                    "patterns": storage_set()},
        "induction": {"about": "One Mekanism Ultimate Induction Cell and every part of it, then it stops: focus induction",
                      "patterns": induction_set("cell", 1)},
        # Two: what one Gravitational Modulating Unit (creative flight) takes in ATM10.
        "provider": {"about": "Mekanism Ultimate Induction Providers and every part of them. 2 (one creative flight unit), or say how many: focus provider 4",
                     "patterns": induction_set("provider", 2)},
    }
    lines = ["{"]
    keys = list(sets)
    for i, k in enumerate(keys):
        s = sets[k]
        lines.append('  "%s": {' % k)
        lines.append('    "about": %s,' % json.dumps(s["about"]))
        lines.append('    "patterns": [')
        ps = s["patterns"]
        for j, p in enumerate(ps):
            lines.append("      " + json.dumps(p, separators=(",", ":")) + ("," if j < len(ps) - 1 else ""))
        lines.append("    ]")
        lines.append("  }" + ("," if i < len(keys) - 1 else ""))
    lines.append("}")
    with open(OUT, "w") as f:
        f.write("\n".join(lines) + "\n")
    print("wrote %s: %s" % (OUT, ", ".join("%s %d" % (k, len(sets[k]["patterns"])) for k in keys)))


if __name__ == "__main__":
    main()
