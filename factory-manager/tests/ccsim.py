#!/usr/bin/env python3
"""A small headless CC:Tweaked computer for testing Factory Manager.

Runs Lua with lupa (pip install lupa) against CC:Tweaked's own ROM APIs
(colors, keys, textutils, window, cc.require), with a simulated disk, screen,
event queue, http and peripherals. No Minecraft or CraftOS-PC needed.

  python3 factory-manager/tests/ccsim.py            run every check
  CCT_ROM=/path/to/rom python3 ...                   use another ROM copy

The ROM comes from the CC:Tweaked repository:
  git clone --depth 1 --filter=blob:none --sparse https://github.com/cc-tweaked/CC-Tweaked /tmp/cct
  git -C /tmp/cct sparse-checkout set projects/core/src/main/resources/data/computercraft/lua
"""
import os
import shutil
import sys
import tempfile

import lupa.lua54 as lupa

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
ROM = os.environ.get("CCT_ROM", "/tmp/cct/projects/core/src/main/resources/data/computercraft/lua/rom")
CAPACITY = int(os.environ.get("CCSIM_CAPACITY", 1000000))  # CC:Tweaked's default computer disk size


class Disk:
    """The computer's drive: a temp folder, plus a read-only /rom and /src."""

    def __init__(self, capacity=CAPACITY):
        self.root = tempfile.mkdtemp(prefix="ccsim-")
        self.capacity = capacity
        self.mounts = {"rom": ROM, "src": REPO}

    def real(self, path):
        if isinstance(path, bytes):
            path = path.decode("latin-1")
        parts = [p for p in path.replace("\\", "/").split("/") if p not in ("", ".")]
        out = []
        for p in parts:
            if p == "..":
                if out:
                    out.pop()
            else:
                out.append(p)
        if out and out[0] in self.mounts:
            return os.path.join(self.mounts[out[0]], *out[1:]), True
        return os.path.join(self.root, *out), False

    # CC:Tweaked (WritableFileMount) charges every file and folder at least 500 bytes.
    MINIMUM = 500

    def used(self):
        n = 0
        for d, _, files in os.walk(self.root):
            if d != self.root:
                n += self.MINIMUM
            for f in files:
                n += max(self.MINIMUM, os.path.getsize(os.path.join(d, f)))
        return n

    def wipe(self):
        shutil.rmtree(self.root)
        os.makedirs(self.root)

    # ---- the fs API as plain functions
    def exists(self, p):
        return os.path.exists(self.real(p)[0])

    def isDir(self, p):
        return os.path.isdir(self.real(p)[0])

    def isReadOnly(self, p):
        return self.real(p)[1]

    def list(self, p):
        return [n.encode("latin-1") for n in sorted(os.listdir(self.real(p)[0]))]

    def makeDir(self, p):
        r, new = self.real(p)[0], 0
        d = r
        while not os.path.exists(d):
            new, d = new + 1, os.path.dirname(d)
        if new and self.used() + new * self.MINIMUM > self.capacity:
            raise RuntimeError("Out of space")
        os.makedirs(r, exist_ok=True)

    def delete(self, p):
        r, ro = self.real(p)
        if ro:
            raise RuntimeError("Access denied")
        if os.path.isdir(r):
            shutil.rmtree(r)
        elif os.path.exists(r):
            os.remove(r)

    def move(self, a, b):
        shutil.move(self.real(a)[0], self.real(b)[0])

    def copy(self, a, b):
        ra, rb = self.real(a)[0], self.real(b)[0]
        (shutil.copytree if os.path.isdir(ra) else shutil.copy)(ra, rb)

    def getSize(self, p):
        r = self.real(p)[0]
        return 0 if os.path.isdir(r) else os.path.getsize(r)

    def getFreeSpace(self, p):
        return max(0, self.capacity - self.used())

    def read(self, p):
        r = self.real(p)[0]
        if not os.path.isfile(r):
            return None
        with open(r, "rb") as f:
            return f.read()

    def write(self, p, data, append):
        r, ro = self.real(p)
        if ro:
            return False
        if isinstance(data, str):
            data = data.encode("latin-1")
        was = os.path.getsize(r) if os.path.isfile(r) else None
        now = len(data) + (was or 0 if append else 0)
        old = 0 if was is None else max(self.MINIMUM, was)
        if self.used() - old + max(self.MINIMUM, now) > self.capacity:
            raise RuntimeError("Out of space")
        os.makedirs(os.path.dirname(r), exist_ok=True)
        with open(r, "ab" if append else "wb") as f:
            f.write(data)
        return True


def new_computer(disk=None, http_files=None, color=True, size=(51, 19)):
    """Returns (lua runtime, disk). http_files maps URL prefix -> local folder."""
    disk = disk or Disk()
    # The installer's default download URL is served from this checkout.
    http_files = http_files or {"https://raw.githubusercontent.com/Arcadesys/cc-binaries/" + b: REPO for b in ("release", "main")}
    lua = lupa.LuaRuntime(unpack_returned_tuples=True, encoding=None)
    g = lua.globals()
    g.__disk = disk
    g.__http_files = lua.table_from(http_files or {})
    g.__W, g.__H, g.__COLOR = size[0], size[1], color

    def http_read(url):
        url = url.decode() if isinstance(url, bytes) else url
        url = url.split("?", 1)[0]
        for prefix, folder in (http_files or {}).items():
            if url.startswith(prefix):
                p = os.path.join(folder, url[len(prefix):].lstrip("/"))
                if os.path.isfile(p):
                    with open(p, "rb") as f:
                        return f.read()
        return None

    g.__http_read = http_read
    with open(os.path.join(HERE, "ccsim_boot.lua"), "rb") as f:
        lua.execute(f.read())
    return lua, disk


def run_suite(path):
    """Run a test file: it returns { {name, fn(T)}, ... }."""
    lua, disk = new_computer()
    # CCSIM_ONLY=words runs only the cases whose name has those words.
    if os.environ.get("CCSIM_ONLY"):
        lua.globals().__ONLY = os.environ["CCSIM_ONLY"].encode()
    results = lua.globals().__run_tests(path.encode())
    failed = 0
    for i in range(1, len(results) + 1):
        r = results[i]
        name = r[b"name"].decode()
        if r[b"ok"]:
            print("ok   " + name)
        else:
            failed += 1
            print("FAIL " + name + "\n     " + r[b"err"].decode())
    shutil.rmtree(disk.root, ignore_errors=True)
    return failed


if __name__ == "__main__":
    if not os.path.isdir(ROM):
        sys.exit("CC:Tweaked ROM not found at " + ROM + " (see the top of this file)")
    failed = 0
    for name in ("test_fm.lua", "test_install.lua", "test_search.lua", "test_root_install.lua"):
        print("== " + name)
        failed += run_suite("/src/factory-manager/tests/" + name)
    print("ALL PASSED" if failed == 0 else "%d FAILED" % failed)
    sys.exit(1 if failed else 0)
