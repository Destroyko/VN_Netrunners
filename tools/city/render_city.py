"""Собирает грубую модель города из city.json.gz и рендерит проходы для compose_city.py.

Запуск:  blender -b -P render_city.py -- --out <папка> [--view low] [--width 1920] [--samples 48]
                                         [--variants all,hover:trade] [--blend city.blend] [--night]
Подойдёт и модуль bpy:  python render_city.py --out <папка> ...

--night вместо дневных вариантов рендерит лунную основу, окна и точки фонарей для compose_night.py.
Проба вида: дома — коробки по контурам OpenStreetMap, рельефа нет.
"""
import argparse
import gzip
import json
import math
import random
import sys
from pathlib import Path

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector
from mathutils.geometry import tessellate_polygon

HERE = Path(__file__).parent
# Откуда смотрим: азимут камеры от цели (0 — север, 90 — восток), угол над горизонтом, дальность, цель, фокус.
VIEWS = {
    "northwest": dict(az=318, el=27, dist=5200, target=(420, 250), lens=32),
    "north": dict(az=345, el=27, dist=5400, target=(700, 250), lens=32),
    "southwest": dict(az=222, el=25, dist=5300, target=(400, 330), lens=31),
    # Основной ракурс: горизонт в кадре узкой полосой, все кварталы целиком и не закрыты башнями.
    "low": dict(az=226, el=17.5, dist=5150, target=(390, 380), lens=28),
    "close": dict(az=222, el=23, dist=4700, target=(420, 420), lens=28),
}
GROUND = (0.30, 0.31, 0.33)
WATER = (0.16, 0.30, 0.42)
GREEN = (0.27, 0.42, 0.27)
ROAD = (0.44, 0.43, 0.42)
WALLS = [(0.62, 0.58, 0.54), (0.66, 0.60, 0.52), (0.55, 0.52, 0.52), (0.60, 0.50, 0.45)]
GLASS = [(0.42, 0.52, 0.62), (0.50, 0.58, 0.66), (0.36, 0.44, 0.55), (0.60, 0.62, 0.64)]
TOWER_H = 40
# Низкие дома крупнее настоящих: рядом с башнями в честном масштабе они читаются как спичечные коробки.
LOW_H, LOW_SCALE, KEEP_H = 15, 1.8, 50
SMALL_AREA, SMALL_SCALE = 700, 1.22
# Свет окон: цвета и доля горящих. Ключ — id квартала, None — остальной город.
WINDOWS = {
    "home": dict(colors=[(1.0, 0.66, 0.30), (1.0, 0.74, 0.42)], lit=0.32, power=0.85),
    "center": dict(colors=[(0.62, 0.82, 1.0), (0.80, 0.92, 1.0), (1.0, 0.84, 0.60)], lit=0.40, power=1.25),
    "trade": dict(colors=[(1.0, 0.62, 0.25), (1.0, 0.30, 0.55), (0.30, 0.85, 0.95), (1.0, 0.85, 0.45)],
                  lit=0.50, power=1.15),
    "study": dict(colors=[(0.86, 0.95, 0.88), (0.95, 0.92, 0.78)], lit=0.30, power=0.8),
    "slums": dict(colors=[(1.0, 0.50, 0.20), (0.90, 0.60, 0.35)], lit=0.22, power=0.75),
    None: dict(colors=[(1.0, 0.70, 0.40), (0.95, 0.80, 0.60)], lit=0.27, power=0.75),
}
# Башни: у нескольких вывеска под крышей и светлая кромка, у высоких красный огонь на крыше.
TALL_H, BEACON_FROM_H = 75, 85
# Номера башен центра по росту: на ночных фото светящихся крыш и вывесок единицы, корпуса тёмные.
CROWNS, SIGNED = (0, 3, 6, 11), (0, 3, 5, 6, 9, 11, 14)
LOW_CENTER_POWER = 0.6
SIGNS = [(0.20, 0.75, 1.0), (1.0, 0.25, 0.30), (0.35, 1.0, 0.65), (1.0, 0.72, 0.20), (0.80, 0.45, 1.0), (1.0, 1.0, 1.0)]
# Дальше собранного города, метры от камеры.
FAR_FROM, FAR_TO, FAR_STREETS = 14000, 48000, 1900
WINDOW_W, WINDOW_H = 8.0, 7.5


def mix(a, b, k):
    return tuple(x * (1 - k) + y * k for x, y in zip(a, b))


def enlarge(building):
    """Поднимает и раздвигает низкие дома; башни остаются настоящими."""
    h = building["h"]
    if h < LOW_H:
        height = h * LOW_SCALE
    elif h < KEEP_H:
        height = LOW_H * LOW_SCALE + (h - LOW_H) * (KEEP_H - LOW_H * LOW_SCALE) / (KEEP_H - LOW_H)
    else:
        height = h
    outer = building["r"][0]
    area = abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(outer, outer[1:] + outer[:1]))) / 2
    if area > SMALL_AREA:
        return building["r"], height
    cx, cy = sum(p[0] for p in outer) / len(outer), sum(p[1] for p in outer) / len(outer)
    k = SMALL_SCALE
    return [[(cx + (x - cx) * k, cy + (y - cy) * k) for x, y in ring] for ring in building["r"]], height


def blackout(x, y):
    """Тёмные пятна трущоб: целые куски улиц без света."""
    return math.sin(x / 95 + 1.3) + math.sin(y / 70 - x / 210) < -0.35


class MeshBuilder:
    """Копит грани с цветом для каждого варианта подсветки и служебным цветом id."""

    def __init__(self, variants):
        self.verts, self.faces, self.ids, self.stripes = [], [], [], []
        self.windows, self.uvs = [], []
        self.colors = {v: [] for v in variants}

    def face(self, idx, colors, ident, stripe=0.0, window=(0, 0, 0, 0), uv=None):
        self.faces.append(idx)
        self.windows.append(window)
        self.uvs.append(uv or [(0, 0)] * len(idx))
        self.ids.append(ident)
        self.stripes.append(stripe)
        for v, c in colors.items():
            self.colors[v].append(c)

    def cap(self, rings, z, colors, ident):
        start = len(self.verts)
        for ring in rings:
            self.verts += [(x, y, z) for x, y in ring]
        flat = [Vector((x, y, 0)) for ring in rings for x, y in ring]
        for a, b, c in tessellate_polygon([[Vector((x, y, 0)) for x, y in r] for r in rings]):
            p, q, r = flat[a], flat[b], flat[c]
            if (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x) < 0:
                b, c = c, b
            self.face((start + a, start + b, start + c), colors, ident)

    def flat(self, part, z, colors, ident):
        start = len(self.verts)
        self.verts += [(x, y, z) for x, y in part["v"]]
        for a, b, c in part["t"]:
            self.face((start + a, start + b, start + c), colors, ident)

    def walls(self, rings, z0, z1, colors, ident, stripe, window):
        for ring in rings:
            start, n = len(self.verts), len(ring)
            for x, y in ring:
                self.verts += [(x, y, z0), (x, y, z1)]
            for i in range(n):
                j = (i + 1) % n
                (ax, ay), (bx, by) = ring[i], ring[j]
                side = 0.3 + 0.5 * (math.atan2(by - ay, bx - ax) / (2 * math.pi) + 0.5)
                quad = (start + 2 * i, start + 2 * j, start + 2 * j + 1, start + 2 * i + 1)
                length = math.hypot(bx - ax, by - ay)
                uv = [(0, z0), (length, z0), (length, z1), (0, z1)]
                self.face(quad, colors, (ident[0], ident[1], side), stripe, window, uv)

    def glow_band(self, rings, z0, z1, color):
        """Светящаяся полоса или плашка: uv в одной точке — внутри «горящего окна», поэтому без сетки."""
        for (ax, ay), (bx, by) in rings:
            start = len(self.verts)
            self.verts += [(ax, ay, z0), (bx, by, z0), (bx, by, z1), (ax, ay, z1)]
            self.face((start, start + 1, start + 2, start + 3), {k: color for k in self.colors}, (0.5, self.code, 0.3),
                      0.0, (*color, 2.0), [(0.3, 0.3)] * 4)

    def build(self, name, material):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        layers = [(v, [(*c, 1.0) for c in cs]) for v, cs in self.colors.items()]
        layers.append(("id", [(*c, s) for c, s in zip(self.ids, self.stripes)]))
        layers.append(("window", self.windows))
        for layer, per_face in layers:
            attr = mesh.attributes.new(layer, "FLOAT_COLOR", "FACE")
            attr.data.foreach_set("color", [x for c in per_face for x in c])
        uv = mesh.uv_layers.new(name="wall")
        uv.data.foreach_set("uv", [x for face in self.uvs for pair in face for x in pair])
        mesh.materials.append(material)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)


def make_material():
    """Один материал на город: выходом управляет режим (цвет, id, глубина)."""
    mat = bpy.data.materials.new("city")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    new = nt.nodes.new
    color, ident = new("ShaderNodeAttribute"), new("ShaderNodeAttribute")
    color.name, ident.attribute_name = "color", "id"
    # Полосы этажей только на башнях: иначе высотки читаются как гладкие бруски.
    geo, sep = new("ShaderNodeNewGeometry"), new("ShaderNodeSeparateXYZ")
    wave, less, mul = new("ShaderNodeMath"), new("ShaderNodeMath"), new("ShaderNodeMath")
    wave.operation, wave.inputs[1].default_value = "PINGPONG", 5.4
    less.operation, less.inputs[1].default_value = "LESS_THAN", 2.4
    mul.operation = "MULTIPLY"
    dark = new("ShaderNodeMix")
    dark.data_type, dark.blend_type = "RGBA", "MULTIPLY"
    diffuse, emit, out = new("ShaderNodeBsdfDiffuse"), new("ShaderNodeEmission"), new("ShaderNodeOutputMaterial")
    emit.name, diffuse.name, out.name = "emit", "diffuse", "out"
    cam, depth = new("ShaderNodeCameraData"), new("ShaderNodeMath")
    depth.name, depth.operation, depth.inputs[1].default_value = "depth", "DIVIDE", 30000
    link = nt.links.new
    link(geo.outputs["Position"], sep.inputs[0])
    link(sep.outputs["Z"], wave.inputs[0])
    link(wave.outputs[0], less.inputs[0])
    link(less.outputs[0], mul.inputs[0])
    link(ident.outputs["Alpha"], mul.inputs[1])
    link(mul.outputs[0], dark.inputs["Factor"])
    link(color.outputs["Color"], dark.inputs[6])
    dark.inputs[7].default_value = (0.55, 0.60, 0.70, 1)
    link(dark.outputs[2], diffuse.inputs["Color"])
    link(cam.outputs["View Distance"], depth.inputs[0])
    ident.name = "ident"
    add_windows(nt)
    return mat


def add_windows(nt):
    """Сетка окон по стенам: клетка горит, если её случайное число меньше доли из атрибута window."""
    new, link = nt.nodes.new, nt.links.new

    def math_node(op, a, b=None):
        node = new("ShaderNodeMath")
        node.operation = op
        link(a, node.inputs[0])
        if isinstance(b, (int, float)):
            node.inputs[1].default_value = b
        elif b is not None:
            link(b, node.inputs[1])
        return node.outputs[0]

    uv, sep, cell, window = (new("ShaderNodeUVMap"), new("ShaderNodeSeparateXYZ"), new("ShaderNodeCombineXYZ"),
                             new("ShaderNodeAttribute"))
    uv.uv_map, window.attribute_name = "wall", "window"
    link(uv.outputs[0], sep.inputs[0])
    frame = None
    for axis, size, gap in ((0, WINDOW_W, 0.72), (1, WINDOW_H, 0.62)):
        scaled = math_node("DIVIDE", sep.outputs[axis], size)
        link(math_node("FLOOR", scaled), cell.inputs[axis])
        open_part = math_node("LESS_THAN", math_node("FRACT", scaled), gap)
        frame = open_part if frame is None else math_node("MULTIPLY", frame, open_part)
    noise = new("ShaderNodeTexWhiteNoise")
    noise.noise_dimensions = "4D"
    house = new("ShaderNodeSeparateColor")
    link(nt.nodes["ident"].outputs["Color"], house.inputs[0])
    link(cell.outputs[0], noise.inputs["Vector"])
    # Сторона дома (синий канал) входит в число, иначе все стены горят одинаково.
    link(math_node("ADD", math_node("MULTIPLY", house.outputs[0], 977.0), math_node("MULTIPLY", house.outputs[2], 91.0)),
         noise.inputs["W"])
    lit = math_node("LESS_THAN", noise.outputs["Value"], window.outputs["Alpha"])
    split = new("ShaderNodeSeparateColor")
    link(noise.outputs["Color"], split.inputs[0])
    bright = math_node("ADD", math_node("MULTIPLY", split.outputs[1], 0.65), 0.35)
    power = math_node("MULTIPLY", math_node("MULTIPLY", frame, lit), bright)
    scale = new("ShaderNodeVectorMath")
    scale.name, scale.operation = "windows", "SCALE"
    link(window.outputs["Color"], scale.inputs[0])
    link(power, scale.inputs["Scale"])


def set_mode(mat, mode, variant=None):
    nt = mat.node_tree
    n = nt.nodes
    if mode == "beauty":
        n["color"].attribute_name = "c_" + variant
        nt.links.new(n["diffuse"].outputs[0], n["out"].inputs[0])
        return
    source = {"id": n["ident"].outputs["Color"], "depth": n["depth"].outputs[0], "windows": n["windows"].outputs[0]}[mode]
    nt.links.new(source, n["emit"].inputs["Color"])
    nt.links.new(n["emit"].outputs[0], n["out"].inputs[0])


def tint(base, variants, district, districts):
    """Цвет дома в каждом варианте: «all» красит все кварталы, «hover:x» — только один."""
    colors = {}
    for v in variants:
        strength = 0.0
        if district >= 0:
            if v == "all":
                strength = 0.62
            elif v == "hover:" + districts[district]["id"]:
                strength = 0.72
        colors["c_" + v] = mix(base, districts[district]["color"], strength) if strength else base
    return colors


def sign_wall(ring, toward):
    """Самая широкая стена, повёрнутая к камере: отрезок вывески, чуть вынесенный наружу."""
    turn = 1 if sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:] + ring[:1])) > 0 else -1
    best, best_width = None, 12
    for (ax, ay), (bx, by) in zip(ring, ring[1:] + ring[:1]):
        length = math.hypot(bx - ax, by - ay)
        if length < 1:
            continue
        nx, ny = (by - ay) / length * turn, -(bx - ax) / length * turn
        width = length * (nx * toward[0] + ny * toward[1])
        if width > best_width:
            at = [(ax + (bx - ax) * k + nx * 1.5, ay + (by - ay) * k + ny * 1.5) for k in (0.14, 0.86)]
            best, best_width = at, width
    return best


def dress_tower(houses, rng, ring, height, toward, rank):
    color = rng.choice(SIGNS)
    if rank in CROWNS:
        houses.glow_band(list(zip(ring, ring[1:] + ring[:1])), height, height + 5, color)
    wall = sign_wall(ring, toward)
    if wall and rank in SIGNED:
        houses.glow_band([wall], height - 22, height - 8, color)


def window_light(rng, district, center, tall):
    spec = WINDOWS[district]
    lit = spec["lit"] * rng.uniform(0.5, 1.4)
    dim = 1.0
    if tall:
        lit = rng.choice((0.12, 0.2, 0.3, 0.42, 0.55))
    elif district == "center":
        dim = LOW_CENTER_POWER
    if district == "slums" and blackout(*center):
        lit = 0.0
    return (*(c * spec["power"] * dim / 1.25 for c in rng.choice(spec["colors"])), lit)


def build_city(city, districts, variants, toward, cam):
    rng = random.Random(3)
    mat = make_material()
    keys = ["c_" + v for v in variants]
    ground = MeshBuilder(keys)
    big = 100000
    ground.cap([[(-big, -big), (big, -big), (big, big), (-big, big)]], -1.0, {k: GROUND for k in keys}, (0, 0, 0.1))
    for name, z, color, code in [("water", 0.0, WATER, 0.05), ("green", 0.3, GREEN, 0.15), ("roads", 1.2, ROAD, 0.2)]:
        ground.flat(city[name], z, {k: color for k in keys}, (0, 0, code))
    for i, slab in enumerate(city["slabs"]):
        ground.flat(slab, 0.15, tint(GROUND, variants, i, districts), (0, (i + 1) / 8, 0.1))
    ground.build("ground", mat)

    houses = MeshBuilder(keys)
    center = next(i for i, d in enumerate(districts) if d["id"] == "center")
    tallest = sorted((b for b in city["buildings"] if b["d"] == center), key=lambda b: -b["h"])[:max(SIGNED) + 1]
    ranks = {id(b): i for i, b in enumerate(tallest)}
    for b in city["buildings"]:
        tower = b["h"] >= TOWER_H
        rings, height = enlarge(b)
        base = mix(rng.choice(GLASS if tower else WALLS), (0.5, 0.5, 0.5), rng.uniform(0, 0.35))
        wall = tint(base, variants, b["d"], districts)
        roof = tint(mix(base, (0.36, 0.35, 0.37), 0.45), variants, b["d"], districts)
        ident = (rng.uniform(0.1, 1), (b["d"] + 1) / 8, 0.95)
        window = window_light(rng, districts[b["k"]]["id"] if b["k"] >= 0 else None, rings[0][0],
                              height >= TALL_H)
        houses.walls(rings, 0, height, wall, ident, 1.0 if tower else 0.0, window)
        houses.cap(rings, height, roof, ident)
        if id(b) in ranks:
            houses.code = ident[1]
            dress_tower(houses, rng, rings[0], height, toward, ranks[id(b)])
    far = [(x + 25, y + 25, rng.uniform(25, 90), rng.uniform(20, 60), 20, rng.uniform(7, 16))
           for x, y, *_ in horizon_streets(cam, random.Random(9))[::2]]
    for x, y, wide, deep, angle, h in city["outskirts"] + far:
        c, s = math.cos(math.radians(angle)), math.sin(math.radians(angle))
        ring = [(x + c * u * wide / 2 - s * v * deep / 2, y + s * u * wide / 2 + c * v * deep / 2)
                for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        rings, height = enlarge({"r": [ring], "h": h})
        base = mix(rng.choice(WALLS), (0.5, 0.5, 0.5), rng.uniform(0, 0.35))
        ident = (rng.uniform(0.1, 1), 0, 0.95)
        houses.walls(rings, 0, height, {k: base for k in keys}, ident, 0.0, window_light(rng, None, (x, y), False))
        houses.cap(rings, height, {k: mix(base, (0.36, 0.35, 0.37), 0.45) for k in keys}, ident)
    houses.build("houses", mat)
    return mat


def horizon_streets(cam, rng):
    """Город за краем данных: выдуманные улицы, на каждой точке фонарь, у каждой второй дом. К горизонту их сжимает в полосу сама перспектива."""
    bpy.context.view_layer.update()
    look = math.atan2(-cam.location.x, -cam.location.y)
    points = []
    for _ in range(FAR_STREETS):
        turn, far = look + rng.uniform(-0.75, 0.75), FAR_FROM * (FAR_TO / FAR_FROM) ** rng.random()
        x, y = cam.location.x + math.sin(turn) * far, cam.location.y + math.cos(turn) * far
        along, step = rng.choice((0.35, 0.35 + math.pi / 2)) + rng.gauss(0, 0.12), rng.uniform(45, 90)
        for k in range(rng.randint(8, 26)):
            points.append((x + math.sin(along) * step * k, y + math.cos(along) * step * k, -1, 0, -1))
    return points


def save_points(scene, city, districts, path):
    """Фонари и машины в долях кадра с расстоянием: compose_night.py рисует их точками."""
    cam = scene.camera
    slums = next(i for i, d in enumerate(districts) if d["id"] == "slums")
    result = {}
    for name, z in (("lamps", 9), ("cars", 3)):
        rows = []
        extra = horizon_streets(cam, random.Random(9)) if name == "lamps" else []
        for x, y, *rest in city[name] + extra:
            if name == "lamps" and rest[2] == slums and blackout(x, y):
                continue
            point = Vector((x, y, z))
            u, v, ahead = world_to_camera_view(scene, cam, point)
            if ahead > 0 and 0 <= u < 1 and 0 <= v < 1:
                rows.append([round(u, 5), round(1 - v, 5), round((point - cam.location).length), *rest])
        result[name] = rows
    rows = []
    for x, y, dx, dy in city["arteries"]:
        point = Vector((x, y, 6))
        u, v, ahead = world_to_camera_view(scene, cam, point)
        if ahead > 0 and 0 <= u < 1 and 0 <= v < 1:
            to_us = (cam.location.x - x) * dx + (cam.location.y - y) * dy > 0
            rows.append([round(u, 5), round(1 - v, 5), round((point - cam.location).length), int(to_us)])
    result["arteries"] = rows
    rows = []
    for b in city["buildings"]:
        if b["h"] >= BEACON_FROM_H:
            ring = b["r"][0]
            point = Vector((sum(p[0] for p in ring) / len(ring), sum(p[1] for p in ring) / len(ring), b["h"] + 12))
            u, v, ahead = world_to_camera_view(scene, cam, point)
            if ahead > 0 and 0 <= u < 1 and 0 <= v < 1:
                rows.append([round(u, 5), round(1 - v, 5), round((point - cam.location).length)])
    result["beacons"] = rows
    path.write_text(json.dumps(result, separators=(",", ":")), encoding="utf-8")


def save_camera(cam, path):
    """Положение камеры: по нему atmosphere.py переводит глубину обратно в точки города."""
    bpy.context.view_layer.update()
    path.write_text(json.dumps({"location": list(cam.location), "lens": cam.data.lens, "sensor": cam.data.sensor_width,
                                "rotation": [list(r) for r in cam.matrix_world.to_3x3()]}), encoding="utf-8")


def setup_scene(view, width):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.max_bounces = 2
    scene.render.resolution_x, scene.render.resolution_y = width, width * 9 // 16
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.use_persistent_data = True
    scene.render.dither_intensity = 0  # шум дизеринга портит служебные проходы: id читаются по точному значению
    world = bpy.data.worlds.new("sky")
    scene.world = world
    world.use_nodes = True

    v = VIEWS[view]
    az, el = math.radians(v["az"]), math.radians(v["el"])
    target = Vector((*v["target"], 0))
    offset = Vector((math.sin(az) * math.cos(el), math.cos(az) * math.cos(el), math.sin(el))) * v["dist"]
    cam = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    cam.location = target + offset
    cam.rotation_euler = (-offset).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens, cam.data.clip_end = v["lens"], 300000
    scene.collection.objects.link(cam)
    scene.camera = cam

    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle, sun.data.color = 3.2, 0.01, (1.0, 0.86, 0.68)
    # Солнце сбоку от камеры: боковой свет делит дома на светлую и тёмную грань.
    s_az, s_el = az + math.radians(75), math.radians(32)
    toward = Vector((math.sin(s_az) * math.cos(s_el), math.cos(s_az) * math.cos(s_el), math.sin(s_el)))
    sun.rotation_euler = (-toward).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(sun)
    return scene


def render(scene, path, samples, service=False, smooth=False):
    # Служебные проходы — без сглаживания и цветокоррекции, иначе id на границах смешаются.
    scene.cycles.samples = samples
    scene.cycles.use_denoising = not service
    scene.cycles.use_adaptive_sampling = not service
    scene.cycles.pixel_filter_type = "BOX" if service else "BLACKMAN_HARRIS"
    scene.cycles.filter_width = 0.01 if service and not smooth else 1.5
    scene.view_settings.view_transform = "Raw" if service else "Standard"
    background = scene.world.node_tree.nodes["Background"].inputs
    background[0].default_value = (0, 0, 0, 1) if service else (0.55, 0.66, 0.90, 1)
    background[1].default_value = 0.0 if service else 0.55
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--view", default="low", choices=VIEWS)
    ap.add_argument("--width", type=int, default=1920)
    ap.add_argument("--samples", type=int, default=48)
    ap.add_argument("--variants", default="all")
    ap.add_argument("--night", action="store_true")
    ap.add_argument("--blend")
    args = ap.parse_args(argv)
    out = Path(args.out).resolve()
    out.mkdir(parents=True, exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    districts = json.loads((HERE / "districts.json").read_text(encoding="utf-8"))["districts"]
    with gzip.open(HERE / "city.json.gz", "rt", encoding="utf-8") as f:
        city = json.load(f)
    variants = ["night"] if args.night else args.variants.split(",")
    scene = setup_scene(args.view, args.width)
    az = math.radians(VIEWS[args.view]["az"])
    mat = build_city(city, districts, variants, (math.sin(az), math.cos(az)), scene.camera)
    save_camera(scene.camera, out / f"{args.view}_camera.json")

    if args.night:
        sun = bpy.data.objects["sun"].data
        sun.energy, sun.color = 1.1, (0.50, 0.66, 1.0)
        save_points(scene, city, districts, out / f"{args.view}_points.json")
        set_mode(mat, "windows")
        render(scene, out / f"{args.view}_windows.png", 12, service=True, smooth=True)
    for v in variants:
        set_mode(mat, "beauty", v)
        render(scene, out / f"{args.view}_{v.replace(':', '_')}.png", args.samples)
    set_mode(mat, "id")
    scene.render.resolution_percentage = 200
    render(scene, out / f"{args.view}_id.png", 1, service=True)
    scene.render.resolution_percentage = 100
    set_mode(mat, "depth")
    scene.render.image_settings.color_mode, scene.render.image_settings.color_depth = "BW", "16"
    render(scene, out / f"{args.view}_depth.png", 1, service=True)
    if args.blend:
        set_mode(mat, "beauty", variants[0])
        bpy.ops.wm.save_as_mainfile(filepath=str(Path(args.blend).resolve()))


if __name__ == "__main__":
    main()
