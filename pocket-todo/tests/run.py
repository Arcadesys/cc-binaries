#!/usr/bin/env python3
"""Pocket To-Do checks on a 26 x 20 pocket screen, with pictures.

  python3 pocket-todo/tests/run.py [OUT_DIR]

Uses factory-manager/tests/ccsim.py (needs lupa and the CC:Tweaked ROM, see
the top of that file). With OUT_DIR (and pillow) it saves the screens as PNGs.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "factory-manager", "tests"))
import ccsim  # noqa: E402

out = sys.argv[1] if len(sys.argv) > 1 else None
failed = 0
for size, color in (((26, 20), True), ((26, 20), False), ((51, 19), True)):
    lua, disk = ccsim.new_computer(size=size, color=color)
    g = lua.globals()
    # CC has bit32 (its Lua is 5.2-based); cc.audio.dfpwm needs it, lupa's 5.4 has none.
    lua.execute(b"""bit32 = {
        band = function(a, b, ...) local r = a & b; for _, c in ipairs({...}) do r = r & c end; return r & 0xFFFFFFFF end,
        bor = function(a, b, ...) local r = a | b; for _, c in ipairs({...}) do r = r | c end; return r & 0xFFFFFFFF end,
        bxor = function(a, b) return (a ~ b) & 0xFFFFFFFF end,
        lshift = function(a, n) return (a << n) & 0xFFFFFFFF end,
        rshift = function(a, n) return (a & 0xFFFFFFFF) >> n end,
        arshift = function(a, n) a = a & 0xFFFFFFFF; if a >= 0x80000000 then a = a - 0x100000000 end; return (a >> n) | (a < 0 and ~(0xFFFFFFFF >> n) or 0) end,
        btest = function(a, b) return (a & b) ~= 0 end,
    }""")
    tag = "%dx%d%s" % (size[0], size[1], "" if color else "-grey")
    suites = [b"test_todo.lua", b"test_listen.lua"]
    if size == (26, 20):
        suites.append(b"test_pocket_install.lua")  # the installer on a pocket-sized screen
    for suite in suites:
        res = g.__run_tests(b"/src/pocket-todo/tests/" + suite)
        for i in range(1, len(res) + 1):
            r = res[i]
            ok = r[b"ok"]
            failed += 0 if ok else 1
            print(("ok   " if ok else "FAIL ") + tag + " " + r[b"name"].decode() + ("" if ok else "\n     " + r[b"err"].decode()))
    if out and g.__shots:
        import shots  # noqa: E402
        os.makedirs(out, exist_ok=True)
        s = g.__shots
        for i in range(1, len(s) + 1):
            shot = s[i]
            shots.render(shot, os.path.join(out, "%s-%s.png" % (tag, shot[b"name"].decode())), 6)
print("ALL PASSED" if failed == 0 else "%d FAILED" % failed)
sys.exit(1 if failed else 0)
