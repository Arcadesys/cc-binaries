# Pocket To-Do

A home screen for the pocket computer (26 x 20) that always shows the next task first. See the [main README](../README.md#pocket-to-do) for how to use it.

- `listen.lua`: Pine Tube, sound only (the `listen` command and the first app). Reads the sound part of `.tube` files and plain `.dfpwm` files in /pinetube/videos, or streams /audio from a live converter.
- `todo.lua`: the to-do program. Data in `/.todo.json`: `tasks`, `done` (the last 50) and `apps` (programs added with N).
- Tests: `python3 pocket-todo/tests/run.py [OUT_DIR]` runs the to-do list and Pine Tube sound on a 26 x 20 colour pocket, a 26 x 20 grey pocket and a 51 x 19 computer in the simulator (`factory-manager/tests/ccsim.py`), plus the root installer on a pocket (POCKET TO-DO first, no turtle jobs, boots into the list), and saves screens as PNGs in OUT_DIR.
- Smoke test in CraftOS-PC: `python3 tools/smoke/run.py pocket`.
