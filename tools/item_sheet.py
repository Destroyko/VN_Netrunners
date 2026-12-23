"""Лист предметов инвентаря: крупно и в настоящем размере ячейки (docs/art/items.md).

    python tools/item_sheet.py                      -> tools/out/items/sheet.png
    python tools/item_sheet.py --clay               -> форма без шейдера, sheet_clay.png
Ячейка — как в игре: сторона 44 и доля значка из src/ui/inventory/item_cell.gd, цвета темы `dialogue`.
"""

import argparse
import glob
import json
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OUT = os.path.join(ROOT, "tools", "out", "items")
SIDE, SHARE = 44, 0.88
SCALES = ((1.0, "720p"), (1.5, "1080p"), (2.0, "1440p"), (3.0, "4K"))
COLORS = json.load(open(os.path.join(ROOT, "data", "themes", "dialogue", "theme.json"), encoding="utf-8"))["colors"]
PAD = 24


def font(size):
    return ImageFont.truetype("arial.ttf", size)


def cell(img, scale, share):
    side = round(SIDE * scale)
    c = Image.new("RGBA", (side, side), COLORS["panel_raised"])
    ImageDraw.Draw(c).rectangle((0, 0, side - 1, side - 1), outline=COLORS["border"])
    g = round(side * share)
    c.alpha_composite(img.resize((g, g), Image.LANCZOS), ((side - g) // 2, (side - g) // 2))
    return c


def sheet(names, share):
    imgs = {n: Image.open(os.path.join(OUT, "item_%s.png" % n)).convert("RGBA") for n in names}
    big = 400
    rows = [(s, t, round(SIDE * s)) for s, t in SCALES]
    w = PAD + (big + PAD) * len(names)
    h = PAD * 2 + big + sum(r[2] + 34 for r in rows)
    out = Image.new("RGBA", (w, h), COLORS["background"])
    d = ImageDraw.Draw(out)
    y = PAD
    for i, n in enumerate(names):
        x = PAD + i * (big + PAD)
        d.rectangle((x, y, x + big, y + big), fill=COLORS["panel_raised"], outline=COLORS["border"])
        out.alpha_composite(imgs[n].resize((big - 20, big - 20), Image.LANCZOS), (x + 10, y + 10))
    y += big + PAD
    for s, title, side in rows:
        d.text((PAD, y), "Ячейка в игре, экран %s" % title, font=font(14), fill="#C7CBD2")
        y += 22
        for i, n in enumerate(names):
            out.alpha_composite(cell(imgs[n], s, share), (PAD + i * (side + 8), y))
        y += side + 12
    return out


def clay():
    files = sorted(glob.glob(os.path.join(OUT, "*_clay?.png")))
    a = Image.open(files[0]).width
    out = Image.new("RGBA", (a * 3, a * (len(files) // 3)), "#3A3D44")
    for i, f in enumerate(files):
        out.alpha_composite(Image.open(f).convert("RGBA"), (i % 3 * a, i // 3 * a))
    return out


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--items", nargs="*", default=["book", "usb", "coffee"])
    p.add_argument("--share", type=float, default=SHARE, help="доля ячейки под картинку")
    p.add_argument("--name", default="sheet")
    p.add_argument("--clay", action="store_true")
    a = p.parse_args()
    path = os.path.join(OUT, ("sheet_clay" if a.clay else a.name) + ".png")
    (clay() if a.clay else sheet(a.items, a.share)).convert("RGB").save(path)
    print(path)
