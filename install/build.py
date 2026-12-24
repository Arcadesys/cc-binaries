#!/usr/bin/env python3
"""Build install/index.json: every role and the exact files each one installs.

  python3 install/build.py           write install/index.json
  python3 install/build.py --check   fail if index.json is out of date (CI runs this)

Inputs:
  install/roles/*.json        one file per role (Factory, Turtle, Arcade, Casino, ...)
  install/packages.json       folders of the repository and where they go on a computer
  cc-arcade/manifest.json     the arcade programs; each becomes the package arcade/<name>

A role with "arcade" programs also gets the arcade tools (house, config, attract) and
get.lua, unless it lists its own "tools".

Each file gets its size and Adler-32 checksum, so the installer can tell a stale
or cut-off download from GitHub and skip files that haven't changed. The version
is a hash of the whole index: any change to any installed file changes it.
"""
import fnmatch
import hashlib
import json
import os
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
OUT = os.path.join(HERE, "index.json")
VERSION = os.path.join(HERE, "version.txt")
ARCADE_DIR = "/arcade"


def read_json(path):
    with open(path) as f:
        return json.load(f)


def entry(src):
    path = os.path.join(REPO, src)
    if not os.path.isfile(path):
        sys.exit("Missing file: " + src)
    with open(path, "rb") as f:
        data = f.read()
    return {"src": src, "size": len(data), "sum": zlib.adler32(data) & 0xFFFFFFFF}


def matches(rel, pattern):
    """fnmatch, where "**/" also matches no folder at all (as in git): turtleos/**/*.lua
    includes turtleos/menu.lua as well as turtleos/lib/core.lua."""
    if fnmatch.fnmatch(rel, pattern):
        return True
    return "**/" in pattern and fnmatch.fnmatch(rel, pattern.replace("**/", ""))


def folder_files(spec):
    root = os.path.join(REPO, spec["from"])
    out = {}
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = sorted(d for d in dirnames if not d.startswith("."))
        for name in sorted(filenames):
            rel = os.path.relpath(os.path.join(dirpath, name), root).replace(os.sep, "/")
            if any(matches(rel, p) for p in spec["include"]):
                out["/" + "/".join(p for p in (spec["to"].strip("/"), rel) if p)] = spec["from"] + "/" + rel
    return out


def build():
    packages = {}
    for name, spec in read_json(os.path.join(HERE, "packages.json")).items():
        if name.startswith("_"):
            continue
        files = dict(spec.get("files", {}))
        if "folder" in spec:
            files.update(folder_files(spec["folder"]))
        packages[name] = files

    # Arcade programs, exactly as cc-arcade/get.lua installs them.
    manifest = read_json(os.path.join(REPO, "cc-arcade", "manifest.json"))
    catalog = {}
    for name, prog in manifest["programs"].items():
        files = {}
        for f in prog["files"]:
            files[ARCADE_DIR + "/" + f["path"]] = f.get("src") or ("cc-arcade/" + f["path"])
        packages["arcade/" + name] = files
        kind = ("tool" if name in manifest["tools"] else "kiosk" if name in manifest.get("kiosks", [])
                else "launcher" if name == manifest["launcher"] else "game")
        catalog[name] = {"title": prog["title"], "entry": prog["entry"], "description": prog["description"], "kind": kind}
        if "monitor" in prog:
            catalog[name]["monitor"] = prog["monitor"]
    # A renamed program's old name brings no files of its own. It only lets a cabinet that
    # was set to the old name keep starting that game after it updates.
    renamed = manifest.get("renamed", {})
    for old, new in renamed.items():
        packages["arcade/" + old] = {}
        catalog[old]["now"] = new
    packages["arcade/get"] = {ARCADE_DIR + "/get.lua": "cc-arcade/get.lua"}
    def expand(role):
        names = ["core"] + list(role.get("packages", []))
        if "arcade" in role:
            # "tools" picks which arcade tools come along (default: all of them). The
            # house tool carries the whole race engine, so free-play roles leave it out.
            tools = role.get("tools", manifest["tools"])
            for p in list(role["arcade"]) + list(tools):
                if p not in manifest["programs"]:
                    sys.exit("Unknown arcade program " + p)
            names += ["arcade/" + p for p in role["arcade"]] + ["arcade/" + t for t in tools] + ["arcade/get"]
            names += ["arcade/" + old for old, new in renamed.items() if new in role["arcade"]]
        for n in names:
            if n not in packages:
                sys.exit("Unknown package " + n)
        role["packages"] = list(dict.fromkeys(names))

    roles = {}
    for name in sorted(os.listdir(os.path.join(HERE, "roles"))):
        if not name.endswith(".json"):
            continue
        key = name[:-5]
        role = read_json(os.path.join(HERE, "roles", name))
        if "external" not in role:
            if "jobs" in role:
                for job in role["jobs"]:
                    expand(job)
            else:
                expand(role)
        roles[key] = role

    used = set()
    for role in roles.values():
        for holder in role.get("jobs", [role]):
            used.update(holder.get("packages", []))
    out_packages = {}
    for name in sorted(used):
        out_packages[name] = [dict(dest=dest, **entry(src)) for dest, src in sorted(packages[name].items())]

    index = {"roles": roles, "packages": out_packages, "arcade": catalog}
    body = json.dumps(index, sort_keys=True, separators=(",", ":"))
    index["version"] = hashlib.sha1(body.encode()).hexdigest()[:12]
    return json.dumps(index, sort_keys=True, indent=1) + "\n"


def main():
    text = build()
    if "--check" in sys.argv:
        old = open(OUT).read() if os.path.exists(OUT) else ""
        version = open(VERSION).read() if os.path.exists(VERSION) else ""
        if old != text or version != json.loads(text)["version"] + "\n":
            sys.exit("install/index.json is out of date. Run: python3 install/build.py")
        print("install/index.json is up to date")
        return
    with open(OUT, "w") as f:
        f.write(text)
    index = json.loads(text)
    with open(VERSION, "w") as f:
        f.write(index["version"] + "\n")
    print("version %s: %d roles, %d packages" % (index["version"], len(index["roles"]), len(index["packages"])))


if __name__ == "__main__":
    main()
