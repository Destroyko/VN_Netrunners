"""Ночной город: лунная основа плюс отдельный слой света на каждый квартал.

Запуск:  python compose_night.py <папка_рендера> <view> <куда.png> [--hover trade] [--off center,slums]
                                 [--mirror] [--labels] [--layers <папка>] [--drift 300]
Нужно:   pip install numpy pillow, проходы от render_city.py --night

--layers кладёт основу и слои света по кварталам отдельными PNG: в игре они складываются (режим «Add»),
яркость слоя и есть подсветка при наведении или погасший квартал.
"""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

from atmosphere import Atmosphere, haze_amount, over, sky_gradient, smooth
from compose_city import DEPTH_SCALE, HERE, click_mask, draw_labels, edges
from water import Water

SKY_TOP, SKY_LOW = np.array([9, 12, 28.0]), np.array([66, 54, 84.0])
FOG = (5200, 30000, 0.8)
# Огни дымка гасит слабее, чем землю: у горизонта от города остаётся полоса света.
LIGHT_LOSS = 0.5
# Фонари: цвет, сила и зарево над кварталом. Светится улица, башни над ней тёмные. None — остальной город.
LAMPS = {
    "home": ((255, 184, 104), 0.72, 1.35),
    "center": ((255, 200, 140), 0.85, 0.8),
    "trade": ((255, 170, 88), 1.0, 1.5),
    "study": ((240, 222, 184), 0.6, 0.95),
    "slums": ((255, 142, 66), 0.62, 1.3),
    None: ((255, 178, 104), 0.58, 1.15),
}
HIGHWAY = ((255, 164, 62), 0.42)
# Главные магистрали — сплошные ленты: к нам фары, от нас габариты и фонари.
ARTERY_TO_US, ARTERY_AWAY = np.array([255, 200, 112.0]), np.array([255, 118, 36.0])
ARTERY_POWER = 1.25
CAR_TO_US, CAR_AWAY = (255, 240, 215), (255, 60, 40)
WATER = (11, 15, 32)
BEACON = (255, 45, 35)
MIST, CLOUDS = (58, 60, 92), (44, 47, 74)
HOVER_GAIN, HOVER_OTHERS = 2.6, 0.5
OCCLUSION_GAP = 25


def blur(image, radius):
    """Размытие на четверти размера: свечение мягкое, разницы не видно."""
    h, w = image.shape[:2]
    small = Image.fromarray(image.clip(0, 255).astype(np.uint8)).resize((w // 4, h // 4), Image.BOX)
    small = small.filter(ImageFilter.GaussianBlur(radius / 4)).resize((w, h), Image.BILINEAR)
    return np.asarray(small).astype(np.float32)


def soften(light, amount=0.7):
    """Лёгкая мыльность: точка расплывается на 2–3 пикселя, общая яркость почти не падает."""
    kernel = np.array([0.06, 0.24, 0.40, 0.24, 0.06], np.float32)
    soft = light
    for axis in (0, 1):
        # Края повторяем, а не заворачиваем: иначе огни нижней кромки вылезут в небе.
        wide = np.pad(soft, [(2, 2) if a == axis else (0, 0) for a in range(3)], mode="edge")
        size = soft.shape[axis]
        soft = sum(k * wide.take(range(i, i + size), axis=axis) for i, k in enumerate(kernel))
    return light * (1 - amount) + soft * amount * 1.5


def compress(light):
    """Прижимает яркое, сохраняя оттенок: иначе вывески и окна башен выгорают в белый."""
    peak = light.max(axis=2, keepdims=True) / 255
    return light / np.maximum(1, (peak + 0.35) / 1.2)


def splat(layer, u, v, colors):
    """Точка света с дробной позицией: раскладываем на четыре соседних пикселя."""
    h, w = layer.shape[:2]
    x, y = u * w - 0.5, v * h - 0.5
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    for dx in (0, 1):
        for dy in (0, 1):
            weight = (1 - np.abs(x - x0 - dx)) * (1 - np.abs(y - y0 - dy))
            px, py = (x0 + dx).clip(0, w - 1), (y0 + dy).clip(0, h - 1)
            np.add.at(layer, (py, px), colors * weight[:, None])


def visible(points, depth):
    h, w = depth.shape
    x, y = (points[:, 0] * w).astype(int).clip(0, w - 1), (points[:, 1] * h).astype(int).clip(0, h - 1)
    seen = depth[y, x]
    return points[(seen <= 0) | (seen >= DEPTH_SCALE * 0.99) | (points[:, 2] < seen + OCCLUSION_GAP)]


def water_mask(ident):
    """Вода в служебном проходе: синий канал 0.05, у домов красный больше нуля."""
    return (ident[::2, ::2, 2] == 13) & (ident[::2, ::2, 0] == 0)


def light_layers(folder, view, depth, ident, base, districts, mask, air, water):
    """Свет каждого квартала и остального города; порядок — остальной, затем districts.json."""
    windows = np.asarray(Image.open(folder / f"{view}_windows.png").convert("RGB")).astype(np.float32)
    points = json.loads((folder / f"{view}_points.json").read_text(encoding="utf-8"))
    lamps = visible(np.array(points["lamps"], np.float32), depth)
    cars = visible(np.array(points["cars"], np.float32), depth)
    h, w = depth.shape
    # Свет фонарей на воду не ложится пятном, а воздух над ней светится слабее.
    # Вдали воздух между нами и рекой светится сам, и чёрной она уже не бывает.
    dry = np.where(water.mask, smooth(depth, 6500, 12000), 1.0)[..., None]
    fade = np.where(depth <= 0, 1, 1 - haze_amount(depth, *FOG) * LIGHT_LOSS)[..., None]
    albedo = 0.25 + base / 110

    looks = np.array([np.array(LAMPS[n][0]) * LAMPS[n][1] for n in [None] + [d["id"] for d in districts]])
    roads = visible(np.array(points["arteries"], np.float32), depth)

    layers = []
    for i in range(len(districts) + 1):
        name = districts[i - 1]["id"] if i else None
        light = np.zeros((h, w, 3), np.float32)
        light += windows * (mask == i)[..., None] * 1.8
        street = np.zeros_like(light)
        own = lamps[lamps[:, 3] == i - 1]
        color, power, haze = LAMPS[name]
        colors = np.where(own[:, 4:5] > 0, np.array(HIGHWAY[0]) * HIGHWAY[1], looks[own[:, 5].astype(int) + 1])
        # Ближние фонари крупнее: иначе передний план и горизонт светят одинаково.
        splat(street, own[:, 0], own[:, 1], colors * (4300 / own[:, 2:3]) ** 1.3 * 1.7)
        if i == 0:
            colors = np.where(cars[:, 3:4] > 0, CAR_TO_US, CAR_AWAY) * 0.35
            splat(street, cars[:, 0], cars[:, 1], colors * (4300 / cars[:, 2:3]))
            colors = np.where(roads[:, 3:4] > 0, ARTERY_TO_US, ARTERY_AWAY) * ARTERY_POWER
            splat(street, roads[:, 0], roads[:, 1], colors * np.minimum(4300 / roads[:, 2:3], 2) ** 2)
        # Лужи света на земле и стенах, потом общее зарево над кварталом.
        ground = blur(street * 3, 9) * 2.4 * albedo * dry
        sharp = compress(soften(light, 0.45)) + soften(street)
        glow = (blur(sharp, 6) * 0.75 + blur(sharp, 60) * 1.1) * haze * (0.3 + 0.7 * dry)
        total = (sharp + ground + glow) * fade
        shine = water.reflections(i - 1, windows * (mask == i)[..., None], np.array(color) * power)
        layers.append(total + soften(shine, 0.6) * fade)
    red = np.zeros((h, w, 3), np.float32)
    beacons = visible(np.array(points["beacons"], np.float32), depth)
    splat(red, beacons[:, 0], beacons[:, 1], np.tile(np.array(BEACON, np.float32) * 7, (len(beacons), 1)))
    red = soften(soften(red, 1.0), 1.0)
    layers.append((red + blur(red * 2, 6) * 2.5) * fade)
    return layers


def night_base(folder, view, ident, depth, air, water):
    color = np.asarray(Image.open(folder / f"{view}_night.png").convert("RGB")).astype(np.float32)
    line = edges(ident)[..., None] * 0.35
    image = color * np.array([0.34, 0.40, 0.54]) * (1 - line)
    # Вода темнее берега: сверху она отражает почти чёрное ночное небо.
    image = np.where(water.mask[..., None], (image * 0.45 + np.array(WATER) * 0.55) * water.ripples(), image)
    fog = haze_amount(depth, *FOG)[..., None]
    image = image * (1 - fog) + sky_gradient(depth, SKY_TOP, SKY_LOW) * fog
    return image.astype(np.float32)


def to_image(array, mirror):
    if mirror:
        array = array[:, ::-1]
    return Image.fromarray(array.clip(0, 255).astype(np.uint8))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder", type=Path)
    ap.add_argument("view")
    ap.add_argument("target", type=Path)
    ap.add_argument("--hover")
    ap.add_argument("--off", default="")
    ap.add_argument("--mirror", action="store_true")
    ap.add_argument("--labels", action="store_true")
    ap.add_argument("--drift", type=float, default=0.0, help="сдвиг дымки в метрах: проверить движение")
    ap.add_argument("--layers", type=Path)
    args = ap.parse_args()
    districts = json.loads((HERE / "districts.json").read_text(encoding="utf-8"))["districts"]
    ident = np.asarray(Image.open(args.folder / f"{args.view}_id.png").convert("RGB"))
    depth = np.asarray(Image.open(args.folder / f"{args.view}_depth.png")).astype(np.float32) / 65535 * DEPTH_SCALE

    h, w = depth.shape
    mask = np.rint(ident[..., 1] / 255 * 8).astype(np.uint8).reshape(h, 2, w, 2).max(axis=(1, 3))
    air = Atmosphere(args.folder / f"{args.view}_camera.json", depth, mask, args.drift)
    water = Water(air, water_mask(ident))
    base = night_base(args.folder, args.view, ident, depth, air, water)
    layers = light_layers(args.folder, args.view, depth, ident, base, districts, mask, air, water)
    image = base.copy()
    names = ["rest"] + [d["id"] for d in districts] + ["beacons"]
    for name, layer in zip(names, layers):
        gain = 0.0 if name in args.off.split(",") else 1.0
        if args.hover:
            gain *= HOVER_GAIN if name == args.hover else HOVER_OTHERS
        image += layer * gain
    image = over(over(image, MIST, air.mist), CLOUDS, air.clouds)
    result = to_image(image, args.mirror)
    if args.labels:
        draw_labels(result, mask[:, ::-1] if args.mirror else mask, districts, args.hover)
    result.save(args.target)
    if args.layers:
        args.layers.mkdir(parents=True, exist_ok=True)
        to_image(base, args.mirror).save(args.layers / "base.png")
        to_image(click_mask(air, mask, districts), args.mirror).save(args.layers / "mask.png")
        for name, color, alpha in (("mist", MIST, air.mist), ("clouds", CLOUDS, air.clouds)):
            flat = np.broadcast_to(np.array(color, np.uint8), (h, w, 3))
            picture = np.dstack([flat, (alpha * 255).astype(np.uint8)])
            to_image(picture, args.mirror).save(args.layers / f"{name}.png")
        for name, layer in zip(names, layers):
            to_image(layer, args.mirror).save(args.layers / f"light_{name}.png")


if __name__ == "__main__":
    main()
