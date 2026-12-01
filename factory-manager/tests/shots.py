#!/usr/bin/env python3
"""Pictures of the monitor during the search test (tests/test_search.lua).

  python3 factory-manager/tests/shots.py OUT_DIR

Needs what ccsim.py needs, plus pillow. Teletext pixels (characters 128-159,
which Pine3D and the big fonts draw with) become 2x3 blocks; other text uses a
plain font, so letters look a little different from Minecraft's.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ccsim  # noqa: E402

PALETTE = {
    1: 0xF0F0F0, 2: 0xF2B233, 4: 0xE57FD8, 8: 0x99B2F2, 16: 0xDEDE6C, 32: 0x7FCC19,
    64: 0xF2B2CC, 128: 0x4C4C4C, 256: 0x999999, 512: 0x4C99B2, 1024: 0xB266E5,
    2048: 0x3366CC, 4096: 0x7F664C, 8192: 0x57A64E, 16384: 0xCC4C4C, 32768: 0x111111,
}


def rgb(c):
    v = PALETTE.get(int(c), 0x111111)
    return (v >> 16 & 255, v >> 8 & 255, v & 255)


def render(shot, path, scale):
    w, h, cells = shot[b"w"], shot[b"h"], shot[b"cells"]
    cw, ch = int(6 * scale), int(9 * scale)
    img = Image.new("RGB", (w * cw, h * ch))
    d = ImageDraw.Draw(img)
    try:
        font = ImageFont.truetype("DejaVuSansMono-Bold.ttf", int(ch * 0.8))
    except OSError:
        font = ImageFont.load_default()
    for i in range(1, w * h + 1):
        c, fg, bg = cells[i][1], cells[i][2], cells[i][3]
        x, y = (i - 1) % w * cw, (i - 1) // w * ch
        d.rectangle([x, y, x + cw - 1, y + ch - 1], fill=rgb(bg))
        if 128 <= c <= 159:
            bits, pw, ph = c - 128, cw // 2, ch // 3
            for k in range(5):
                if bits >> k & 1:
                    px, py = x + (k % 2) * pw, y + (k // 2) * ph
                    d.rectangle([px, py, px + pw - 1, py + ph - 1], fill=rgb(fg))
        elif c > 32:
            d.text((x + cw // 2, y + ch // 2), chr(c), fill=rgb(fg), font=font, anchor="mm")
    img.save(path)
    print(path)


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(out, exist_ok=True)
    lua, disk = ccsim.new_computer()
    g = lua.globals()
    # A second argument picks another suite: test_root_install.lua shows the installer.
    suite = sys.argv[2] if len(sys.argv) > 2 else "test_search.lua"
    prefix = "fm-" if suite == "test_search.lua" else "install-"
    res = g.__run_tests(("/src/factory-manager/tests/" + suite).encode())
    for i in range(1, len(res) + 1):
        if not res[i][b"ok"]:
            sys.exit(res[i][b"err"].decode())
    shots = g.__shots
    for i in range(1, len(shots) + 1):
        s = shots[i]
        # every monitor is the same physical size, so text size sets the cell size
        scale = 1968 / (s[b"w"] * 6)
        render(s, os.path.join(out, prefix + s[b"name"].decode() + ".png"), scale)
