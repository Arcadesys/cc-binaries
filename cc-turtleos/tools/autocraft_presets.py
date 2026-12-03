#!/usr/bin/env python3
"""Build turtleos/autocraft_presets.json, the Autocrafter's ready-made pattern sets.

  python3 cc-turtleos/tools/autocraft_presets.py

Reads the recipe tables already in the repository:
  compress.lua  ATC_BLOCKS  (All The Compressed blocks)
  essence.lua   RECIPES and DEFAULTS  (Mystical Agriculture essence into items)
Run it again after changing either table.
"""
import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
CRAFTER = os.path.join(ROOT, "turtleos", "strategies", "crafter")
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
    src = open(os.path.join(CRAFTER, "essence.lua")).read()
    defaults = dict(re.findall(r'\["([a-z_]+)"\] = "([^"]+)"', block(src, "DEFAULTS")))
    rows = re.findall(r'\{ "([a-z_]+)", "([^"]+)", (\d+), "([^"]+)" \}', block(src, "RECIPES"))
    by_essence = {}
    for e, _, _, _ in rows:
        by_essence[e] = by_essence.get(e, 0) + 1
    # Recipes that mix two essences (essence.lua only knows one-essence ones).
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
    src = open(os.path.join(CRAFTER, "compress.lua")).read()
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
