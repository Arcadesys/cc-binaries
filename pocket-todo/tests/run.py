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
    res = g.__run_tests(b"/src/pocket-todo/tests/test_todo.lua")
    tag = "%dx%d%s" % (size[0], size[1], "" if color else "-grey")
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
