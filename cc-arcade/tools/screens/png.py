"""Turn screen dumps from tools/screens/shoot.lua into PNG pictures.

Usage: python3 tools/screens/png.py DIR   (writes DIR/name.png beside each DIR/name.json)

Each character cell is drawn 12 x 18 pixels, close to ComputerCraft's 6 x 9 font at 2x.
Teletext characters (128-159), which Pine3D uses for its 3D view, are drawn as their
2 x 3 blocks. Other text uses DejaVu Sans Mono Bold, so letters look a little different
from the in-game font.
"""
import json
import pathlib
import sys

from PIL import Image, ImageDraw, ImageFont

CW, CH = 12, 18
FONT_PATHS = [
    '/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf',
]


def font():
    for path in FONT_PATHS:
        if pathlib.Path(path).exists():
            return ImageFont.truetype(path, 15)
    return ImageFont.load_default()


def rgb(value):
    return ((value >> 16) & 255, (value >> 8) & 255, value & 255)


def render(dump, typeface):
    pal = {k: rgb(v) for k, v in dump['palette'].items()}
    img = Image.new('RGB', (dump['w'] * CW, dump['h'] * CH))
    draw = ImageDraw.Draw(img)
    for y, row in enumerate(dump['rows']):
        for x, code in enumerate(row['t']):
            fg, bg = pal[row['f'][x]], pal[row['b'][x]]
            x0, y0 = x * CW, y * CH
            draw.rectangle([x0, y0, x0 + CW - 1, y0 + CH - 1], fill=bg)
            if 128 <= code <= 159:
                bits = code - 128
                for k in range(6):
                    if bits & (1 << k):
                        sx, sy = k % 2, k // 2
                        draw.rectangle([x0 + sx * CW // 2, y0 + sy * CH // 3,
                                        x0 + (sx + 1) * CW // 2 - 1, y0 + (sy + 1) * CH // 3 - 1], fill=fg)
            elif code > 32:
                draw.text((x0 + CW // 2, y0 + CH // 2), chr(code), fill=fg, font=typeface, anchor='mm')
    return img


def main():
    folder = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else 'screens')
    typeface = font()
    for path in sorted(folder.glob('*.json')):
        img = render(json.loads(path.read_text()), typeface)
        img.save(path.with_suffix('.png'))
        print('wrote', path.with_suffix('.png'))


if __name__ == '__main__':
    main()
