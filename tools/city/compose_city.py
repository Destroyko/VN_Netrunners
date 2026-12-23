"""Сводит проходы render_city.py: линии по граням, дымка, небо, подписи кварталов, маска.

Запуск:  python compose_city.py <папка_рендера> <view> <variant> <куда.png> [--labels] [--mirror]
Нужно:   pip install numpy pillow
Рядом с картинкой кладёт <куда>_mask.png: номер квартала по порядку в districts.json (0 — ничего).
"""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from atmosphere import Atmosphere, over

HERE = Path(__file__).parent
FONT = HERE.parents[1] / "assets" / "fonts" / "IBMPlexSans-Variable.ttf"
SKY_TOP, SKY_LOW = np.array([104, 140, 190.0]), np.array([232, 214, 196.0])
DEPTH_SCALE = 30000
FOG_START, FOG_END = 6300, 12500
HORIZON = 0.2
MIST, CLOUDS = (222, 216, 212), (242, 236, 230)


def edges(ident):
    """Линия там, где у соседнего пикселя другой дом или другая грань."""
    a = ident.astype(np.int16)
    line = np.zeros(a.shape[:2], bool)
    line[:, 1:] |= np.abs(a[:, 1:] - a[:, :-1]).max(axis=2) > 6
    line[1:] |= np.abs(a[1:] - a[:-1]).max(axis=2) > 6
    h, w = line.shape
    return line.reshape(h // 2, 2, w // 2, 2).mean(axis=(1, 3))


def draw_labels(image, mask, districts, only):
    size = image.width // 64
    font = ImageFont.truetype(str(FONT), size)
    draw = ImageDraw.Draw(image)
    for i, d in enumerate(districts, 1):
        ys, xs = np.nonzero(mask == i)
        if not len(xs) or only not in (None, d["id"]):
            continue
        x, top = int(np.median(xs)), int(np.percentile(ys, 1)) - size * 2
        w = draw.textlength(d["title"], font=font)
        x = min(max(x, int(w / 2) + size), image.width - int(w / 2) - size)
        color = tuple(int(c * 255) for c in d["color"])
        draw.line([(x, top + size), (x, int(np.median(ys)))], fill=(250, 250, 250), width=2)
        draw.rectangle([x - w / 2 - size * .6, top - size * .9, x + w / 2 + size * .6, top + size * .9],
                       fill=(24, 27, 38), outline=color, width=3)
        draw.text((x, top), d["title"], font=font, fill=(245, 245, 245), anchor="mm")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder", type=Path)
    ap.add_argument("view")
    ap.add_argument("variant")
    ap.add_argument("target", type=Path)
    ap.add_argument("--labels", action="store_true")
    ap.add_argument("--mirror", action="store_true")
    args = ap.parse_args()
    districts = json.loads((HERE / "districts.json").read_text(encoding="utf-8"))["districts"]

    color = np.asarray(Image.open(args.folder / f"{args.view}_{args.variant.replace(':', '_')}.png").convert("RGB"))
    ident = np.asarray(Image.open(args.folder / f"{args.view}_id.png").convert("RGB"))
    depth = np.asarray(Image.open(args.folder / f"{args.view}_depth.png")).astype(np.float32) / 65535 * DEPTH_SCALE
    h, w = depth.shape

    mask = np.rint(ident[::2, ::2, 1] / 255 * 8).astype(np.uint8)
    air = Atmosphere(args.folder / f"{args.view}_camera.json", depth, mask)
    fog = np.clip((depth - FOG_START) / (FOG_END - FOG_START), 0, 1)
    fog = (1 - (1 - fog) * (1 - air.edge))[..., None]
    line = edges(ident)[..., None] * (1 - fog) ** 2 * 0.45
    image = color * (1 - line) + color * 0.35 * line
    # Небо и дымка — один градиент, чтобы не было видно края модели и земли.
    k = np.clip(np.linspace(0, 1, h) / HORIZON, 0, 1)[:, None, None]
    haze = SKY_TOP * (1 - k) + SKY_LOW * k
    fog = np.where(depth[..., None] <= 0, 1, fog)
    image = image * (1 - fog) + haze * fog
    image = over(over(image, MIST, air.mist), CLOUDS, air.clouds)
    if args.mirror:
        image, mask = image[:, ::-1], mask[:, ::-1]
    result = Image.fromarray(image.clip(0, 255).astype(np.uint8))
    if args.labels:
        draw_labels(result, mask, districts, args.variant.partition(":")[2] or None)
    result.save(args.target)
    Image.fromarray(mask).save(args.target.with_name(args.target.stem + "_mask.png"))


if __name__ == "__main__":
    main()
