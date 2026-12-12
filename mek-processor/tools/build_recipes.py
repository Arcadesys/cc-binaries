#!/usr/bin/env python3
"""Builds mek-processor/recipes.lua: the recipe book the BUILD planner works from.

It reads recipe, tag and name files that the mods generate, so nothing is typed by
hand:

  python3 mek-processor/tools/build_recipes.py MEKANISM NEOFORGE MCMETA_DATA MCMETA_ASSETS

  MEKANISM       a checkout of github.com/mekanism/Mekanism (branch 1.21.x)
  NEOFORGE       a checkout of github.com/neoforged/NeoForge (branch 1.21.1)
  MCMETA_DATA    github.com/misode/mcmeta, branch 1.21.1-data
  MCMETA_ASSETS  github.com/misode/mcmeta, branch 1.21.1-assets

Sparse checkouts are enough (see docs in mek-processor/README.md, "Recipe book").

Kept: every Mekanism and Mekanism Generators crafting recipe, every recipe of the
nine factories (enriching, crushing, combining, sawing, injecting, purifying,
infusing, compressing, smelting), and the vanilla crafting and smelting recipes
those need, followed down to raw materials.
"""
import json
import os
import sys
from pathlib import Path

MEK, NEO, MCD, MCA = (Path(p) for p in sys.argv[1:5])
OUT = Path(__file__).resolve().parent.parent / "recipes.lua"

GEN = MEK / "src/datagen/generated"
MODS = ["mekanism", "mekanismgenerators"]

MACHINES = {
    "mekanism:enriching": "enriching", "mekanism:crushing": "crushing",
    "mekanism:combining": "combining", "mekanism:sawing": "sawing",
    "mekanism:injecting": "injecting", "mekanism:purifying": "purifying",
    "mekanism:metallurgic_infusing": "infusing", "mekanism:compressing": "compressing",
    "minecraft:smelting": "smelting",
}
CRAFTING = {"minecraft:crafting_shaped", "minecraft:crafting_shapeless", "mekanism:mek_data"}
# A chemical used every tick: one operation of a basic factory takes 200 ticks.
TICKS = 200


def read(p):
    with open(p) as f:
        return json.load(f)


# ------------------------------------------------------------------ tags
tag_files = {}


def add_tag_dir(root, namespace):
    base = root / namespace / "tags" / "item"
    if not base.is_dir():
        return
    for p in base.rglob("*.json"):
        name = namespace + ":" + str(p.relative_to(base))[:-5]
        tag_files.setdefault(name, []).append(p)


for mod in MODS:
    add_tag_dir(GEN / mod / "data", "c")
    add_tag_dir(GEN / mod / "data", mod)
add_tag_dir(GEN / "mekanism" / "data", "minecraft")
add_tag_dir(NEO / "src/generated/resources/data", "c")
add_tag_dir(MCD / "data", "minecraft")

_tag_cache = {}


def tag_items(name, seen=None):
    if name in _tag_cache:
        return _tag_cache[name]
    seen = seen or set()
    if name in seen:
        return []
    seen.add(name)
    out = []
    for p in tag_files.get(name, []):
        for v in read(p).get("values", []):
            if isinstance(v, dict):
                v = v.get("id")
            if not isinstance(v, str):
                continue
            if v.startswith("#"):
                out += tag_items(v[1:], seen)
            elif ":" in v:
                out.append(v)
    uniq = list(dict.fromkeys(out))
    _tag_cache[name] = uniq
    return uniq


# ------------------------------------------------------------------ ingredients
used_tags = {}
alts = {}


def ing(x):
    """A recipe ingredient as one string: an item ID, or #tag (a list of choices
    becomes a made-up tag, #any:N)."""
    if isinstance(x, list):
        names = []
        for y in x:
            s = ing(y)
            if s is None:
                continue
            names += tag_items(s[1:]) if s.startswith("#") else [s]
        names = list(dict.fromkeys(names))
        if not names:
            return None
        if len(names) == 1:
            return names[0]
        key = tuple(names)
        if key not in alts:
            alts[key] = "any:%d" % (len(alts) + 1)
            used_tags[alts[key]] = names
        return "#" + alts[key]
    if not isinstance(x, dict):
        return None
    t = x.get("type")
    if t in ("neoforge:difference", "neoforge:intersection"):
        return ing(x.get("base") or (x.get("children") or [None])[0])
    if t == "neoforge:compound":
        return ing(x.get("children"))
    if "item" in x:
        return x["item"]
    if "tag" in x:
        items = tag_items(x["tag"])
        if not items:
            return None
        used_tags[x["tag"]] = items
        return "#" + x["tag"]
    return None


def count_of(x):
    return int(x.get("count", 1)) if isinstance(x, dict) else 1


def result(d):
    r = d.get("result") or d.get("output") or d.get("main_output")
    if isinstance(r, str):
        return r, 1
    if isinstance(r, dict) and ("id" in r or "item" in r):
        return r.get("id") or r.get("item"), int(r.get("count", 1))
    return None, 0


# ------------------------------------------------------------------ recipes
def crafting(d):
    if d["type"] == "minecraft:crafting_shapeless":
        parts = d.get("ingredients", [])
        if not 0 < len(parts) <= 9:
            return None
        keys, key, pattern = {}, {}, ""
        for p in parts:
            s = ing(p)
            if s is None:
                return None
            if s not in keys:
                keys[s] = chr(ord("A") + len(keys))
                key[keys[s]] = s
            pattern += keys[s]
        rows = [pattern[i:i + 3] for i in range(0, len(pattern), 3)]
        return "|".join(rows), key
    pattern = d.get("pattern")
    if not pattern or len(pattern) > 3 or any(len(r) > 3 for r in pattern):
        return None
    key = {}
    for ch, v in d.get("key", {}).items():
        s = ing(v)
        if s is None:
            return None
        key[ch] = s
    return "|".join(pattern), key


def build(d, origin):
    t = d.get("type")
    out, n = result(d)
    if not out or n <= 0:
        return None
    r = {"o": out, "n": n}
    if t in CRAFTING:
        got = crafting(d)
        if not got:
            return None
        g, k = got
        need = {}
        for ch in g.replace("|", ""):
            if ch != " ":
                need[k[ch]] = need.get(k[ch], 0) + 1
        r.update(v="crafting", g=g, k=k, i=[[a, b] for a, b in need.items()])
        return r
    via = MACHINES.get(t)
    if not via:
        return None
    r["v"] = via
    if via == "smelting":
        s = ing(d.get("ingredient"))
        if s is None:
            return None
        r["i"] = [[s, 1]]
        return r
    main = d.get("item_input") or d.get("input") or d.get("main_input")
    s = ing(main)
    if s is None:
        return None
    r["i"] = [[s, count_of(main)]]
    if "extra_input" in d:
        e = ing(d["extra_input"])
        if e is None:
            return None
        r["i"].append([e, count_of(d["extra_input"])])
    chem = d.get("chemical_input")
    if chem:
        name = chem.get("tag") or chem.get("chemical")
        amt = int(chem.get("amount", 1))
        if d.get("per_tick_usage"):
            amt *= TICKS
        r["ch"], r["ca"] = name, amt
    return r


candidates = []
providers = {}


def recipe_files(root):
    for p in sorted(root.rglob("*.json")):
        yield p


for mod in MODS:
    root = GEN / mod / "data" / mod / "recipe"
    for p in recipe_files(root):
        rel = str(p.relative_to(root))
        if rel.startswith("compat/"):
            continue
        d = read(p)
        if d.get("type") == "mekanism:chemical_conversion":
            s = ing(d.get("input"))
            o = d.get("output", {})
            if s and o.get("id"):
                providers.setdefault(o["id"], []).append([s, int(o.get("amount", 1))])
            continue
        if d.get("type") == "minecraft:blasting":
            continue
        r = build(d, mod)
        if r:
            candidates.append(r)

# Vanilla crafting and smelting.
for p in recipe_files(MCD / "data/minecraft/recipe"):
    d = read(p)
    if d.get("type") not in ("minecraft:crafting_shaped", "minecraft:crafting_shapeless", "minecraft:smelting"):
        continue
    r = build(d, "minecraft")
    if r:
        candidates.append(r)

# Items never made from something else here: they are raw materials. Making them
# from blocks, ores or other goods would only empty storage of the wrong thing.
RAW = {
    "minecraft:redstone", "minecraft:coal", "minecraft:charcoal", "minecraft:diamond",
    "minecraft:emerald", "minecraft:lapis_lazuli", "minecraft:quartz", "minecraft:flint",
    "minecraft:gold_ingot", "minecraft:iron_ingot", "minecraft:copper_ingot",
    "minecraft:netherite_ingot", "minecraft:string", "minecraft:leather",
    "minecraft:slime_ball", "minecraft:glowstone_dust", "minecraft:bone_meal",
    "minecraft:sugar", "minecraft:paper", "minecraft:obsidian", "minecraft:wheat",
    "minecraft:dried_kelp", "minecraft:honeycomb", "minecraft:gunpowder", "minecraft:ender_pearl",
}

# Kept: everything that makes a Mekanism item, then whatever makes the things
# those need, followed down.
by_out = {}
for r in candidates:
    by_out.setdefault(r["o"], []).append(r)


def expand(s):
    if s.startswith("#"):
        return used_tags.get(s[1:], [])
    return [s]


def needs(r):
    out = []
    for s, _ in r["i"]:
        out += expand(s)
    if "ch" in r:
        for s, _ in providers.get(r["ch"], []):
            out += expand(s)
    return out


recipes, wanted, todo = [], set(), []
for out, lst in by_out.items():
    if out.split(":")[0] in MODS:
        wanted.add(out)
        todo.append(out)
while todo:
    item = todo.pop()
    if item in RAW and not item.split(":")[0] in MODS:
        continue
    for r in by_out.get(item, []):
        recipes.append(r)
        for x in needs(r):
            if x not in wanted:
                wanted.add(x)
                todo.append(x)
recipes.sort(key=lambda r: (r["o"].split(":")[0] not in MODS, r["o"]))


def wanted_items():
    return wanted


# ------------------------------------------------------------------ names
names = {}
for mod in MODS:
    lang = read(GEN / mod / "assets" / mod / "lang" / "en_us.json")
    for k, v in lang.items():
        parts = k.split(".")
        if len(parts) == 3 and parts[0] in ("item", "block") and parts[1] == mod:
            names[mod + ":" + parts[2]] = v
mclang = read(MCA / "assets/minecraft/lang/en_us.json")
for k, v in mclang.items():
    parts = k.split(".")
    if len(parts) == 3 and parts[0] in ("item", "block") and parts[1] == "minecraft":
        names.setdefault("minecraft:" + parts[2], v)

# Only names of things in the book (outputs and inputs) are kept.
keep_names = set(r["o"] for r in recipes) | wanted_items()
names = {k: v for k, v in names.items() if k in keep_names}

# Tags: only those used, each item once; at most 24 choices.
tags = {t: lst[:24] for t, lst in used_tags.items()
        if any(("#" + t) == s for r in recipes for s, _ in r["i"])
        or any(("#" + t) == s for lst2 in providers.values() for s, _ in lst2)}

# Chemicals the recipes need, and the items that give them.
chems = {}
for r in recipes:
    if "ch" in r:
        chems[r["ch"]] = providers.get(r["ch"], [])
# Chemical tags name the chemical itself (mekanism:redstone -> mekanism:redstone).


# ------------------------------------------------------------------ write Lua
def q(s):
    return json.dumps(s)


lines = [
    "-- The recipe book for BUILD. Made by mek-processor/tools/build_recipes.py from",
    "-- Mekanism's, NeoForge's and Minecraft's own data (Minecraft 1.21.1). Don't edit by hand.",
    "-- o = makes, n = how many, v = which factory (or crafting), i = { {ingredient, count} },",
    "-- g/k = crafting grid and key, ch/ca = chemical and how much (from items in chem).",
    "return {",
    "recipes = {",
]
for r in recipes:
    parts = ["o=" + q(r["o"]), "n=%d" % r["n"], "v=" + q(r["v"])]
    parts.append("i={" + ",".join("{%s,%d}" % (q(a), b) for a, b in r["i"]) + "}")
    if "g" in r:
        parts.append("g=" + q(r["g"]))
        parts.append("k={" + ",".join("[%s]=%s" % (q(a), q(b)) for a, b in sorted(r["k"].items())) + "}")
    if "ch" in r:
        parts.append("ch=" + q(r["ch"]))
        parts.append("ca=%d" % r["ca"])
    lines.append("{" + ",".join(parts) + "},")
lines.append("},")
lines.append("tags = {")
for t in sorted(tags):
    lines.append("[%s]={%s}," % (q(t), ",".join(q(x) for x in tags[t])))
lines.append("},")
lines.append("chem = {")
for c in sorted(chems):
    lines.append("[%s]={%s}," % (q(c), ",".join("{%s,%d}" % (q(a), b) for a, b in chems[c])))
lines.append("},")
lines.append("names = {")
for k in sorted(names):
    lines.append("[%s]=%s," % (q(k), q(names[k])))
lines.append("},")
lines.append("}")
OUT.write_text("\n".join(lines) + "\n")
print("%d recipes, %d tags, %d chemicals, %d names -> %s (%d KB)" % (
    len(recipes), len(tags), len(chems), len(names), OUT, OUT.stat().st_size // 1024))
