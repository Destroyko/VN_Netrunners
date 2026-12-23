"""Рисует атлас рекламы и вывесок для моделей города. Все названия выдуманы (docs/world/names.md, «Запас»).

Запуск:  python tools/city/ads_sheet.py [файл.png]
Раскладка атласа — в ads_layout.py: по ней же build_models.py ставит развёртку. Издалека надпись не читается,
поэтому каждую картинку держат цвет и крупный знак.
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from ads_layout import ROWS, SIZE

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/_source/blockout/city_ads.png"
SS = 2
BRANDS = [
    ("Spoonrunner", "bowl", "#E87B2E", "#FFF1DC"), ("Steam Owl", "owl", "#2F6F73", "#F0DC9F"),
    ("Skylark", "bird", "#3A72C4", "#FFFFFF"), ("Vitalyne", "pill", "#A9D4CE", "#8C2468"),
    ("Northpaw", "paw", "#D8453C", "#FFF1E6"), ("Solvane", "sun", "#F0C330", "#7A3412"),
    ("Pixel Moth", "moth", "#4A2F8A", "#F59AC0"), ("Ostra", "car", "#16263F", "#6FE0EC"),
]
LOGOS = [("MERIDIANE", "#CFE6FF"), ("HALCYRA", "#6FE0EC"), ("GILDSTONE", "#FFD27A"), ("ORVANE", "#FF6A55"),
         ("TESSIUM", "#9CF0B4"), ("HALVORSEN", "#FFFFFF"), ("CASTELLANE", "#D9B3FF"), ("SENTRA", "#FFB066")]
BLADES = [("HOTEL", "#FF5548"), ("DINER", "#FFC24A"), ("COFFEE", "#7FE6D8"), ("CINEMA", "#FF6FB0"),
          ("MARKET", "#8CE06A"), ("PHARMA", "#6FD0FF"), ("BOOKS", "#FFE0A0"), ("BAR", "#C08CFF")]


def font(size):
    face = ImageFont.truetype(str(ROOT / "assets/fonts/IBMPlexSans-Variable.ttf"), size)
    face.set_variation_by_axes([700, 100][:len(face.get_variation_axes())])
    return face


def icon(d, kind, x, y, s, fg, bg):
    """Знак бренда с центром (x, y) и полуразмером s."""
    def ell(cx, cy, rx, ry, c):
        d.ellipse([x + (cx - rx) * s, y + (cy - ry) * s, x + (cx + rx) * s, y + (cy + ry) * s], fill=c)

    def poly(pts, c):
        d.polygon([(x + px * s, y + py * s) for px, py in pts], fill=c)

    def box(x0, y0, x1, y1, r, c):
        d.rounded_rectangle([x + x0 * s, y + y0 * s, x + x1 * s, y + y1 * s], r * s, fill=c)

    def arc(cx, cy, r, a, b, w):
        d.arc([x + (cx - r) * s, y + (cy - r) * s, x + (cx + r) * s, y + (cy + r) * s], a, b, fill=fg, width=int(w * s))

    if kind == "bowl":
        d.pieslice([x - .85 * s, y - .95 * s, x + .85 * s, y + .75 * s], 0, 180, fill=fg)
        poly([(.3, -.1), (.75, -.95), (.93, -.85), (.55, -.1)], fg)
        for a in (-.55, -.2, .15):
            arc(a, -.5, .18, 100, 280, .09)
    elif kind == "owl":
        poly([(-.7, -.9), (-.2, -.6), (.2, -.6), (.7, -.9), (.75, .3), (.4, .9), (-.4, .9), (-.75, .3)], fg)
        for k in (-.34, .34):
            ell(k, -.15, .3, .3, bg)
            ell(k, -.15, .13, .13, fg)
        poly([(-.12, .15), (.12, .15), (0, .42)], bg)
    elif kind == "bird":
        poly([(-1, .1), (-.2, .05), (-.55, -.85), (.25, -.15), (.6, -.4), (1, -.25), (.7, -.1), (.35, .5), (-.3, .55)], fg)
    elif kind == "pill":
        box(-.95, -.38, .95, .38, .38, fg)
        box(-.86, -.29, .02, .29, .29, bg)
    elif kind == "paw":
        ell(0, .35, .5, .42, fg)
        for cx, cy in ((-.68, -.1), (-.26, -.55), (.26, -.55), (.68, -.1)):
            ell(cx, cy, .2, .27, fg)
    elif kind == "sun":
        ell(0, 0, .48, .48, fg)
        for k in range(10):
            a = k * math.pi / 5
            c, q = math.cos(a), math.sin(a)
            poly([(c * .6 - q * .1, q * .6 + c * .1), (c * .6 + q * .1, q * .6 - c * .1), (c, q)], fg)
    elif kind == "moth":
        for m in (-1, 1):
            poly([(0, -.2), (m * .95, -.8), (m * .85, .1), (0, .25)], fg)
            poly([(0, .1), (m * .65, .2), (m * .45, .85), (0, .45)], fg)
            ell(m * .6, -.38, .14, .14, bg)
        box(-.09, -.45, .09, .7, .09, bg)
    elif kind == "car":
        poly([(-1, .25), (-.9, -.05), (-.5, -.12), (-.15, -.5), (.4, -.5), (.75, -.08), (1, .02), (1, .25)], fg)
        for k in (-.55, .58):
            ell(k, .27, .23, .23, bg)
            ell(k, .27, .14, .14, fg)


def text(d, xy, s, size, fill, limit):
    while size > 8 and d.textlength(s, font=font(size)) > limit:
        size = int(size * .94)
    d.text(xy, s, font=font(size), fill=fill, anchor="mm")


def main():
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else OUT
    img = Image.new("RGB", (SIZE * SS, SIZE * SS), "#05070C")
    for i, (name, kind, bg, fg) in enumerate(BRANDS):
        for tall in (False, True):
            top, w, h, count = ROWS["tall" if tall else ("wide_a" if i < 4 else "wide_b")]
            w, h = w * SS, h * SS
            tile = Image.new("RGB", (w, h), bg)
            d = ImageDraw.Draw(tile)
            if tall:
                icon(d, kind, w / 2, h * .38, w * .4, fg, bg)
                text(d, (w / 2, h * .8), name, int(h * .13), fg, w * .88)
            else:
                icon(d, kind, w * .22, h * .5, h * .36, fg, bg)
                text(d, (w * .68, h * .5), name, int(h * .32), fg, w * .54)
            img.paste(tile, ((i % count) * w, top * SS))
    for i, (name, color) in enumerate(LOGOS):
        top, w, h, count = ROWS["logo_a" if i < 4 else "logo_b"]
        d = ImageDraw.Draw(img)
        text(d, (((i % count) + .5) * w * SS, (top + h / 2) * SS), name, int(h * SS * .8), color, w * SS * .94)
    for i in range(16):
        word, color = BLADES[i % 8]
        top, w, h, _ = ROWS["blade"]
        d = ImageDraw.Draw(img)
        x0, y0, step = i * w * SS, top * SS, h * SS / (len(word) + .4)
        d.rounded_rectangle([x0 + 8, y0 + 8, x0 + w * SS - 8, y0 + h * SS - 8], 24, outline=color, width=10)
        for k, letter in enumerate(word):
            text(d, (x0 + w * SS / 2, y0 + (k + .7) * step), letter, int(min(step, w * SS) * .9), color, w * SS)
    out.parent.mkdir(parents=True, exist_ok=True)
    img.resize((SIZE, SIZE), Image.LANCZOS).save(out)
    print(out)


if __name__ == "__main__":
    main()
