"""Собирает сцену города: рельеф, реки, мосты, дома, свет и камеры (docs/art/city-scene.md).

Запуск:  blender -b --factory-startup -P tools/city/build_scene.py -- [--blend <куда.blend>]

Дома центра — отдельные объекты из dress.py (docs/art/city-models.md), остальной город — один меш.
Город сразу зеркальный, как принятая карта. Свойства сцены: city_clock 0…1 — цикл мерцания, city_light 0…1 — все огни.
"""
import argparse
import gzip
import hashlib
import json
import math
import random
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.geometry import tessellate_polygon

HERE = Path(__file__).parent
sys.path.insert(0, str(HERE))
import relief as R  # noqa: E402
from city_look import CELL_H, CELL_W, apply_look, ground_material, house_material, lamp_material  # noqa: E402
from render_city import WINDOWS, blackout, enlarge, horizon_streets  # noqa: E402

BLEND = HERE.parents[1] / "assets/_source/blockout/city_scene.blend"
WALLS = [(0.40, 0.30, 0.25), (0.46, 0.38, 0.31), (0.34, 0.32, 0.33), (0.42, 0.40, 0.38), (0.30, 0.24, 0.23)]
GLASS = [(0.20, 0.26, 0.34), (0.26, 0.31, 0.38), (0.16, 0.20, 0.28), (0.34, 0.34, 0.36)]
ROOFS = [(0.20, 0.19, 0.20), (0.26, 0.22, 0.20), (0.16, 0.17, 0.20), (0.30, 0.27, 0.25)]
GROUND, GREEN, ROAD = (62, 60, 58), (38, 52, 40), (44, 44, 48)
STREET = {"center": (255, 206, 150), "trade": (255, 170, 96), "home": (255, 186, 112), "study": (246, 220, 180),
          "slums": (255, 146, 74), None: (255, 180, 110)}
# Места, контуры и высоты башен — как на принятой карте: меню, карта и финал показывают один и тот же город.
TOWER_FROM = 75
# Здания центра от этой высоты уходят в center_sites.json: по ним делают модели башен.
SITE_FROM = 40


class Mesh:
    def __init__(self):
        self.verts, self.faces, self.uv, self.color, self.window, self.ident = [], [], [], [], [], []

    def add(self, points, faces, color, window=(0, 0, 0, 0), ident=(0, 0, 0), uvs=None):
        start = len(self.verts)
        self.verts += points
        for k, f in enumerate(faces):
            self.faces.append([start + i for i in f])
            self.uv += uvs[k] if uvs else [(0, 0)] * len(f)
            self.color.append((*color, 1))
            self.window.append(window)
            self.ident.append((*ident, 0, 0)[:3] + (1,))

    def prism(self, ring, z0, z1, color, window, ident, roof=None, base=None):
        """Стены с координатами в метрах (по ним рисуются окна) и плоская крыша. ring — против часовой."""
        n = len(ring)
        base = z0 if base is None else base
        for i in range(n):
            (ax, ay), (bx, by) = ring[i], ring[(i + 1) % n]
            size = math.hypot(bx - ax, by - ay)
            # Целое число окон и этажей на стене: окно не режется углом или крышей, этаж у всех домов около 3,6 м.
            u = max(1, round(size / CELL_W)) * CELL_W
            v0, v1 = (max(round((z - base) / CELL_H), low) * CELL_H for z, low in ((z0, -99), (z1, 1)))
            self.add([(ax, ay, z0), (bx, by, z0), (bx, by, z1), (ax, ay, z1)], [(0, 1, 2, 3)], color, window,
                     (ident[0], ident[1], (i * 0.37 + 0.1) % 1),
                     [[(0, v0), (u, v0), (u, v1), (0, v1)]])
        if roof:
            self.cap(ring, z1, roof, ident)

    def cap(self, ring, z, color, ident):
        flat = [Vector((x, y, 0)) for x, y in ring]
        self.add([(x, y, z) for x, y in ring], [tuple(t) for t in tessellate_polygon([flat])], color, ident=ident)

    def box(self, center, along, size, z0, z1, color, ident=(0, 0, 0), window=(0, 0, 0, 0)):
        ax, ay = along
        ring = [(center[0] + ax * u * size[0] / 2 - ay * v * size[1] / 2, center[1] + ay * u * size[0] / 2 + ax * v * size[1] / 2)
                for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        self.prism(ring, z0, z1, color, window, ident, roof=color)
        return ring

    def build(self, name, material, collection):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        for layer, rows in (("color", self.color), ("window", self.window), ("ident", self.ident)):
            mesh.attributes.new(layer, "FLOAT_COLOR", "FACE").data.foreach_set("color", np.array(rows, np.float32).ravel())
        mesh.uv_layers.new(name="wall").data.foreach_set("uv", np.array(self.uv, np.float32).ravel())
        mesh.materials.append(material)
        obj = bpy.data.objects.new(name, mesh)
        collection.objects.link(obj)
        return obj


def ccw(ring):
    turn = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:] + ring[:1]))
    return ring if turn > 0 else ring[::-1]


def shrink(ring, k):
    cx, cy = sum(p[0] for p in ring) / len(ring), sum(p[1] for p in ring) / len(ring)
    return [(cx + (x - cx) * k, cy + (y - cy) * k) for x, y in ring]


def gable(mesh, ring, z, color, ident):
    """Двускатная крыша на четырёхугольном доме: конёк вдоль длинной стороны."""
    a, b, c, d = ring
    if math.dist(a, b) < math.dist(b, c):
        a, b, c, d = b, c, d, a
    rise = min(math.dist(b, c) * 0.38, 6)
    p, q = [(*[(u + v) / 2 for u, v in zip(s, t)], z + rise) for s, t in ((d, a), (b, c))]
    low = [(*v, z) for v in (a, b, c, d)]
    mesh.add([*low, p, q], [(0, 1, 5, 4), (2, 3, 4, 5), (3, 0, 4), (1, 2, 5)], color, ident=ident)


def dress_roof(mesh, ring, z, color, ident, rng, height):
    """Надстройки, баки и техника на плоской крыше: издалека дом перестаёт быть бруском."""
    side = max(range(len(ring)), key=lambda i: math.dist(ring[i], ring[(i + 1) % len(ring)]))
    (ax, ay), (bx, by) = ring[side], ring[(side + 1) % len(ring)]
    size = math.hypot(bx - ax, by - ay)
    along = ((bx - ax) / size, (by - ay) / size)
    inner = shrink(ring, 0.5)
    for _ in range(rng.randint(1, 3 if height > 25 else 2)):
        p = rng.choice(inner)
        q = rng.choice(inner)
        k = rng.random()
        w = min(size * rng.uniform(0.12, 0.3), 16)
        mesh.box((p[0] * k + q[0] * (1 - k), p[1] * k + q[1] * (1 - k)), along, (w, w * rng.uniform(0.5, 1)), z,
                 z + rng.uniform(2.5, 5.5), tuple(c * 0.85 for c in color), ident)


def window_light(rng, name, spot, tall):
    spec = WINDOWS[name]
    lit = rng.choice((0.06, 0.10, 0.14, 0.19, 0.25)) if tall else spec["lit"] * rng.uniform(0.3, 1.0)
    if name == "slums" and blackout(*spot):
        lit = 0.02
    color = rng.choice(spec["colors"])
    if name == "center":
        lit *= 0.65
    if name == "center" and rng.random() < 0.45:
        color = (1.0, 0.76, 0.46)          # половина домов центра тёплая: одни холодные окна читаются как сетка
    return (*(c * min(spec["power"], 1) for c in color), lit)


def build_houses(city, districts, relief, eye, honest):
    """honest — настоящие размеры (меню, финал). Иначе низкие дома увеличены, как на принятой карте."""
    size_of = (lambda b: (b["r"], b["h"])) if honest else enlarge
    rng = random.Random(3)
    mesh, beacons, high = Mesh(), [], []
    center = next(i for i, d in enumerate(districts) if d["id"] == "center")
    rows = []
    for b in city["buildings"]:
        rings, height = size_of(b)
        rows.append((ccw([(-x, y) for x, y in rings[0]]), height, b["d"], b["k"], rings[0][0]))
    for x, y, wide, deep, angle, h in city["outskirts"]:
        c, s = math.cos(math.radians(angle)), math.sin(math.radians(angle))
        ring = [(x + c * u * wide / 2 - s * v * deep / 2, y + s * u * wide / 2 + c * v * deep / 2)
                for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        rows.append((ccw([(-px, py) for px, py in ring]), size_of({"r": [ring], "h": h})[1], -1, -1, (x, y)))
    middle = np.array([np.mean(r[0], axis=0) for r in rows])
    ground = relief.at(middle[:, 0], middle[:, 1])
    towers = []
    for (ring, height, d, k, spot), (cx, cy), z in zip(rows, middle, ground):
        tall = height >= TOWER_FROM
        away = math.hypot(cx - eye[0], cy - eye[1])
        wall = [c * rng.uniform(0.8, 1.15) for c in rng.choice(GLASS if height > 45 else WALLS)]
        roof = rng.choice(ROOFS)
        ident = (rng.uniform(0.05, 1), (d + 1) / 8)
        light = window_light(rng, districts[k]["id"] if k >= 0 else None, spot, tall)
        ident3, z, top = (*ident, 0), float(z), float(z) + height
        if d == center and height >= SITE_FROM:
            towers.append(dict(x=round(float(cx), 1), y=round(float(cy), 1), z=round(z, 1), height=round(height, 1),
                               ring=[[round(float(px - cx), 1), round(float(py - cy), 1)] for px, py in ring]))
        if d == center:
            continue                    # эти дома ставит build_center()
        area = abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:] + ring[:1]))) / 2
        if tall:
            # Отдельным мешем: render_layers.py кладёт высокий дом ровно в один план.
            whole, mesh = mesh, Mesh()
            step, narrow = z + height * rng.uniform(0.62, 0.86), shrink(ring, rng.uniform(0.7, 0.86))
            mesh.prism(ring, z - 8, step, wall, light, ident, roof, base=z)
            mesh.prism(narrow, step, top, wall, light, ident, roof, base=z)
            dress_roof(mesh, narrow, top, roof, ident3, rng, height)
            beacons.append((float(cx), float(cy), top + 8, d))
            high.append(mesh)
            mesh = whole
            continue
        mesh.prism(ring, z - 8, top, wall, light, ident, None, base=z)
        if len(ring) == 4 and area < 420 and height < 24 and away < 7000:
            gable(mesh, ring, top, roof, ident3)
            continue
        mesh.cap(ring, top, roof, ident3)
        if area > 260 and away < 4500:
            dress_roof(mesh, ring, top, roof, ident3, rng, height)
    return mesh, beacons, towers, high


def build_center(districts, relief, collections):
    """Дома центра из данных карты: честные размеры для меню и финала, увеличенные низкие — для карты."""
    import city_materials
    import dress

    number = next(i for i, d in enumerate(districts, 1) if d["id"] == "center")
    materials = city_materials.make(BLEND.parent / "city_ads.png")
    for mat in materials:
        # Номер квартала в проход city_pass: библиотека его не знает, он приходит со свойством объекта.
        nodes = mat.node_tree.nodes
        code = next(n for n in nodes if n.bl_idname == "ShaderNodeCombineColor" and any(
            link.to_node.bl_idname == "ShaderNodeEmission" for link in n.outputs[0].links))
        attr, part = nodes.new("ShaderNodeAttribute"), nodes.new("ShaderNodeMath")
        attr.attribute_name, attr.attribute_type = "city_district", "OBJECT"
        part.operation, part.inputs[1].default_value = "DIVIDE", 255.0
        mat.node_tree.links.new(attr.outputs["Fac"], part.inputs[0])
        mat.node_tree.links.new(part.outputs[0], code.inputs[0])
    count = 0
    for name, honest in (("houses", True), ("houses_map", False)):
        for _, house, (x, y), _ in dress.center_houses(honest):
            obj = house.build(materials, collections[name])
            obj.location, obj["city_district"] = (x, y, float(relief.at(x, y))), number
            count += 1
    return count


def build_trees(kind, relief, eye):
    """Кроны на зелёных склонах перед камерой меню: без них ближний берег — голая земля."""
    rng = np.random.default_rng(4)
    mesh, grid = Mesh(), R.INNER
    x, y = eye[0] + rng.uniform(-1500, 1500, 90000), eye[1] + rng.uniform(-900, 1500, 90000)
    i, j = ((x - grid["x0"]) / grid["step"]).astype(int), ((y - grid["y0"]) / grid["step"]).astype(int)
    ok = (i >= 0) & (j >= 0) & (i < grid["n"]) & (j < grid["n"])
    x, y, i, j = x[ok], y[ok], i[ok], j[ok]
    ok = (kind[j, i] == 1) & (R.noise(x, y, 90, 8) > 0.3)
    x, y = x[ok], y[ok]
    ring = [(math.cos(a * math.tau / 6), math.sin(a * math.tau / 6)) for a in range(6)]
    faces = [(k, (k + 1) % 6, 6 + (k + 1) % 6, 6 + k) for k in range(6)] + [(6 + k, 6 + (k + 1) % 6, 12) for k in range(6)]
    for a, b, c in zip(x, y, relief.at(x, y)):
        size, tall, tone = rng.uniform(3, 6), rng.uniform(7, 13), rng.uniform(0.6, 1.2)
        points = [(a + u * size * 0.8, b + v * size * 0.8, c - 1) for u, v in ring]
        points += [(a + u * size, b + v * size, c + tall * 0.6) for u, v in ring] + [(a, b, c + tall)]
        mesh.add(points, faces, (0.07 * tone, 0.10 * tone, 0.07 * tone))
    return mesh


def build_bridges(found, relief):
    """Американские мосты: настил, быки и дуги ферм над ним."""
    mesh, steel = Mesh(), (0.50, 0.42, 0.24)
    for c, d, length, wide in found:
        n = (-d[1], d[0])
        full = length + 90
        mesh.box(c, d, (full, wide), R.DECK_Z - 3, R.DECK_Z, (0.20, 0.20, 0.22))
        spans = max(1, round(length / 190))
        for i in range(spans + 1):
            at = c + d * (i / spans - 0.5) * length
            mesh.box(at, d, (9, wide * 0.9), -5, R.DECK_Z - 3, (0.34, 0.32, 0.30))
        span = length / spans
        for s in range(spans):
            for side in (-1, 1):
                pts = []
                for k in range(13):
                    t = k / 12
                    p = c + d * ((s + t) / spans - 0.5) * length + np.array(n) * side * wide * 0.5
                    pts.append((p, R.DECK_Z + 4 * t * (1 - t) * span * 0.17))
                for (p, za), (q, zb) in zip(pts, pts[1:]):
                    mesh.add([(*p, za), (*q, zb), (*q, zb + 3), (*p, za + 3)], [(0, 1, 2, 3)], steel)
                    mesh.box((p + q) / 2, d, (1.2, 1.2), R.DECK_Z, (za + zb) / 2 + 1, steel)
    return mesh


def paint(city, grid, water):
    """Цвет земли и её свет сверху: дороги, парки, лужи фонарей, ленты магистралей."""
    n = grid["n"]
    kind = R.raster(city["green"], grid, 1)
    R.raster(city["roads"], grid, 2, kind)
    base = np.array([GROUND, GREEN, ROAD], np.float32)[kind]
    light = np.zeros((n, n, 3), np.float32)

    def splat(rows, colors, power):
        i = ((-rows[:, 0] - grid["x0"]) / grid["step"]).astype(int)
        j = ((rows[:, 1] - grid["y0"]) / grid["step"]).astype(int)
        ok = (i >= 0) & (j >= 0) & (i < n) & (j < n)
        np.add.at(light, (j[ok], i[ok]), (colors * power)[ok])

    cell = 1 / grid["step"] ** 2
    lamps = np.array(city["lamps"], np.float32)
    looks = np.array([STREET[None]] + [STREET[d["id"]] for d in DISTRICTS], np.float32)
    dark = np.array([r[4] == SLUMS and blackout(r[0], r[1]) for r in city["lamps"]])
    splat(lamps, looks[lamps[:, 4].astype(int) + 1] * np.where(dark, 0.05, 1)[:, None], 260 * cell)
    roads = np.array(city["arteries"], np.float32)
    splat(roads, np.tile(np.array([(255, 150, 62)], np.float32), (len(roads), 1)), 110 * cell)
    # Два радиуса: лужа под фонарём и слабый общий отсвет улицы.
    light = R.blur(light, 6 / grid["step"]) * 0.75 + R.blur(light, 26 / grid["step"]) * 0.8
    # Там, где сходятся съезды и набережная, света слишком много: прижимаем, сохраняя цвет.
    light /= (1 + light.max(axis=2, keepdims=True) / 130)
    light *= np.array([0.7, 1.0, 1.25], np.float32)[kind][..., None]
    light[water > 0] = 0
    return base, light.clip(0, 255), kind


def zones(grid):
    """Номер квартала для каждой точки земли: 0 — остальной город, дальше по порядку districts.json."""
    n, out = grid["n"], np.zeros((grid["n"], grid["n"]), np.uint8)
    x = grid["x0"] + (np.arange(n) + 0.5) * grid["step"]
    y = (grid["y0"] + (np.arange(n) + 0.5) * grid["step"])[:, None]
    for number, d in enumerate(DISTRICTS, 1):
        ring = [(-(a - R.LON0) * R.KX, (b - R.LAT0) * R.KY) for a, b in d["outline"]]
        inside = np.zeros((n, n), bool)
        for (ax, ay), (bx, by) in zip(ring, ring[1:] + ring[:1]):
            if ay != by:
                inside ^= ((ay > y) != (by > y)) & (x < (bx - ax) * (y - ay) / (by - ay) + ax)
        out[inside] = number
    return out


def painted_ground(city, folder):
    """Растры земли считаются полминуты, поэтому лежат в кеше, пока не изменились данные или этот код."""
    sources = [HERE / n for n in ("city.json.gz", "districts.json", "relief.py")]
    key = hashlib.md5(b"".join(p.read_bytes() for p in sources) + repr((GROUND, GREEN, ROAD, STREET, 130, 2)).encode()).hexdigest()
    cache = folder / f"ground_{key[:10]}.npz"
    if cache.exists():
        with np.load(cache) as data:
            return dict(data)

    def one(item):
        name, grid = item
        water = R.raster(city["water"], grid)
        base, light, kind = paint(city, grid, water)
        return {f"{name}_water": water, f"{name}_base": base.astype(np.uint8), f"{name}_light": light.astype(np.uint8),
                f"{name}_kind": kind, f"{name}_zone": zones(grid)}

    with ThreadPoolExecutor(2) as pool:
        parts = list(pool.map(one, (("inner", R.INNER), ("outer", R.OUTER))))
    result = {**parts[0], **parts[1]}
    np.savez(cache, **result)
    return result


def make_image(name, rgb, alpha, folder):
    n = len(rgb)
    image = bpy.data.images.new(name, n, n, alpha=True)
    image.alpha_mode = "CHANNEL_PACKED"
    data = np.dstack([rgb.astype(np.float32) / 255, alpha]).astype(np.float32)
    image.pixels.foreach_set(data.ravel())
    image.filepath_raw, image.file_format = str(folder / f"{name}.png"), "PNG"
    image.save()
    return image


def build_lamps(city, relief, eye, water):
    """Огоньки фонарей: крупнее с расстоянием, иначе вдали они меньше точки кадра."""
    mesh = Mesh()
    rows = [(x, y, d, k) for x, y, d, _, k in city["lamps"]]
    rows = [r for r in rows if not (r[3] == SLUMS and blackout(r[0], r[1]))]
    rows += [(x, y, -1, -1) for x, y, *_ in far_points()]
    x, y = -np.array([r[0] for r in rows], float), np.array([r[1] for r in rows], float)
    z = relief.at(x, y)
    i, j = ((x - R.INNER["x0"]) / R.INNER["step"]).astype(int), ((y - R.INNER["y0"]) / R.INNER["step"]).astype(int)
    n = R.INNER["n"]
    ok = (i >= 0) & (j >= 0) & (i < n) & (j < n)
    wet = np.zeros(len(rows), bool)
    wet[ok] = water[j[ok], i[ok]] > 0
    z = np.where(wet, R.DECK_Z, z) + 9
    size = np.maximum(0.8, np.hypot(x - eye[0], y - eye[1]) * 0.00042)
    shape = [(1, 0, 0), (0, 1, 0), (-1, 0, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)]
    faces = [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5)]
    for (_, _, d, k), a, b, c, s in zip(rows, x, y, z, size):
        color = [v / 255 for v in STREET[DISTRICTS[k]["id"] if k >= 0 else None]]
        mesh.add([(a + s * u, b + s * v, c + s * w) for u, v, w in shape], faces, color, ident=(0.5, (d + 1) / 8, 0))
    return mesh


def far_points():
    """Выдуманные улицы до горизонта: берём из пробы карты, ей нужна камера в исходных координатах."""
    cam = bpy.data.objects.new("tmp", None)
    cam.location = (-3240, -3040, 0)
    return horizon_streets(cam, random.Random(9))


def main():
    global DISTRICTS, SLUMS
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--blend", type=Path, default=BLEND)
    args = ap.parse_args(argv)
    started = time.time()

    def done(what):
        print(f"[{time.time() - started:5.1f} с] {what}", flush=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene["city_clock"], scene["city_light"] = 0.0, 1.0
    DISTRICTS = json.loads((HERE / "districts.json").read_text(encoding="utf-8"))["districts"]
    SLUMS = next(i for i, d in enumerate(DISTRICTS) if d["id"] == "slums")
    with gzip.open(HERE / "city.json.gz", "rt", encoding="utf-8") as f:
        city = json.load(f)
    eye = (1240, -1180)
    folder = args.blend.with_suffix("")
    folder.mkdir(parents=True, exist_ok=True)
    collections = {}
    for name in ("ground", "houses", "houses_map", "bridges", "lamps", "cameras"):
        collections[name] = bpy.data.collections.new(name)
        scene.collection.children.link(collections[name])

    painted = painted_ground(city, folder)
    water = {name: painted[f"{name}_water"] for name in ("inner", "outer")}
    done("земля раскрашена")
    relief = R.Relief(water["outer"], water["inner"])
    done("рельеф")
    images = {name: (make_image(f"ground_{name}", painted[f"{name}_base"], 1.0 - water[name], folder),
                     # Номер квартала едет в прозрачности картинки света: ещё одна текстура не нужна.
                     make_image(f"light_{name}", painted[f"{name}_light"], painted[f"{name}_zone"] / 255, folder))
              for name in ("inner", "outer")}
    done("картинки земли")

    x, y = np.meshgrid(relief.xs, relief.ys)
    w, h = len(relief.xs), len(relief.ys)
    k = (np.arange(h - 1)[:, None] * w + np.arange(w - 1)).ravel()
    mesh = bpy.data.meshes.new("ground")
    mesh.from_pydata(np.stack([x, y, relief.z], -1).reshape(-1, 3), [], np.stack([k, k + 1, k + w + 1, k + w], 1))
    mesh.materials.append(ground_material(images, R.INNER, R.OUTER))
    mesh.shade_smooth()
    collections["ground"].objects.link(bpy.data.objects.new("ground", mesh))

    found = R.bridges((painted["inner_kind"] == 2).astype(np.uint8), water["inner"])
    done(f"мостов {len(found)}")
    material = house_material()
    for name, honest in (("houses_map", False), ("houses", True)):
        houses, beacons, towers, high = build_houses(city, DISTRICTS, relief, eye, honest)
        houses.build(name, material, collections[name])
        for k, tower in enumerate(high):
            tower.build(f"{name}_high_{k}", material, collections[name])
        done(f"{name}: граней {len(houses.faces)}")
    collections["houses_map"].hide_render = True
    done(f"домов центра в двух наборах: {build_center(DISTRICTS, relief, collections)}")
    build_trees(painted["inner_kind"] * (1 - water["inner"]), relief, eye).build("trees", material, collections["ground"])
    build_bridges(found, relief).build("bridges", material, collections["bridges"])
    lamps = build_lamps(city, relief, eye, water["inner"])
    lamps.build("lamps", lamp_material("lamps", 1.1), collections["lamps"])
    red = Mesh()
    for a, b, c, d in beacons:
        red.box((a, b), (1, 0), (3.5, 3.5), c - 2, c + 1.5, (1.0, 0.10, 0.06), (0.5, (d + 1) / 8, 0))
    red.build("beacons", lamp_material("beacons", 5.0, blink=True), collections["lamps"])
    apply_look(scene, "dusk")
    # Осевые магистралей с высотой: render_layers.py делает из них дороги для едущих машин.
    roads = np.array(city["arteries"], float)
    x, y = -roads[:, 0], roads[:, 1]
    i, j = (((v - R.INNER[k]) / R.INNER["step"]).astype(int).clip(0, R.INNER["n"] - 1) for v, k in ((x, "x0"), (y, "y0")))
    z = np.where(water["inner"][j, i] > 0, R.DECK_Z, relief.at(x, y)) + 1.5
    (folder / "roads.json").write_text(json.dumps(np.stack([x, y, z, -roads[:, 2], roads[:, 3]], 1).round(2).tolist()),
                                       encoding="utf-8")
    rows = ",\n".join(json.dumps(t) for t in sorted(towers, key=lambda t: -t["height"]))
    (HERE / "center_sites.json").write_text(f"[\n{rows}\n]\n", encoding="utf-8", newline="\n")
    bpy.ops.wm.save_as_mainfile(filepath=str(args.blend.resolve()), compress=True)
    done("сохранено")


if __name__ == "__main__":
    main()
