"""Модели парка: скамейка, деревья, куст, фонарь, урна (docs/art/render-list.md, «Парк»).

Здесь только предметы, каждый — функция, которая ставит его в точку сцены. Композиция кадра — отдельно,
по наброску разработчика. Материалы — палитра игры (`palette.py`) и общий шейдер (`cel_shader.py`).

Лист для проверки формы (рядом фигура 175 см):
    blender -b --factory-startup --python tools/blockout/park_models.py -- --out tools/out/park
Ключи: `--only bench,tree` — часть предметов, `--clay` — форма без цвета.
"""

import argparse
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import bl_common as B  # noqa: E402
import cel_shader as C  # noqa: E402
import palette as P  # noqa: E402

CLAY = False


def material(kind, color):
    """Материал палитры: берём из сцены, если он там уже есть."""
    if CLAY:
        kind, color = "wall", "silver"
    name = P.mat_name(kind, color)
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        C.build(m.node_tree, P.srgb(P.COLORS[color]), kind=kind)
    return m


def add(name, bm, mats, at, yaw=0.0, bevel=0.0, smooth=False):
    """Сетка → объект в точке `at`. mats — материалы по индексам граней."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    if smooth:
        me.shade_smooth()
    ob = bpy.data.objects.new(name, me)
    ob.location = at
    ob.rotation_euler.z = math.radians(yaw)
    bpy.context.scene.collection.objects.link(ob)
    if bevel:
        mod = ob.modifiers.new("bevel", "BEVEL")
        mod.width, mod.segments, mod.limit_method = bevel, 2, "ANGLE"
    return ob


def put_box(bm, centre, size, rot=None, mat=0):
    m = Matrix.Translation(centre) @ (rot or Matrix()) @ Matrix.Diagonal((*size, 1.0))
    r = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    for f in {f for v in r["verts"] for f in v.link_faces}:
        f.material_index = mat


def tube(bm, points, radii, segs=10, mat=0):
    """Труба вдоль ломаной с радиусом в каждой точке: ноги скамейки, стволы, ветки."""
    pts = [Vector(p) for p in points]
    side = None
    rings = []
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if side is None:
            side = t.orthogonal().normalized()
        side = (side - t * side.dot(t)).normalized()      # рамка едет вдоль трубы без скрутки
        up = t.cross(side)
        rings.append([bm.verts.new(p + (side * math.cos(a) + up * math.sin(a)) * radii[i])
                      for a in (math.tau * k / segs for k in range(segs))])
    faces = []
    for a, b in zip(rings, rings[1:]):
        for k in range(segs):
            j = (k + 1) % segs
            faces.append(bm.faces.new((a[k], a[j], b[j], b[k])))
    faces.append(bm.faces.new(rings[0][::-1]))
    faces.append(bm.faces.new(rings[-1]))
    for f in faces:
        f.material_index = mat


# --- Скамейка ----------------------------------------------------------------
def curve(points, step=0.012):
    """Плавная линия через точки (Catmull–Rom) с равномерным шагом."""
    p = [Vector(q) for q in points]
    p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
    out = [p[1]]
    for a, b, c, d in zip(p, p[1:], p[2:], p[3:]):
        for i in range(1, 41):
            t = i / 40
            q = 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
            if (q - out[-1]).length >= step:
                out.append(q)
    return out


def cast(bm, points, thick, x, wide=0.045):
    """Литая полоса: линия в плоскости боковины (y, z), толщина в плоскости, ширина вдоль x."""
    line = curve(points)
    rings = []
    for i, q in enumerate(line):
        t = (line[min(i + 1, len(line) - 1)] - line[max(i - 1, 0)]).normalized()
        n = Vector((-t.y, t.x)) * thick / 2
        rings.append([bm.verts.new((x + sx * wide / 2, *(q + n * sn))) for sx, sn in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    for a, b in zip(rings, rings[1:]):
        for k in range(4):
            j = (k + 1) % 4
            bm.faces.new((a[k], a[j], b[j], b[k]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])


# Профиль сбоку (y, z): перед сиденья, прогиб, спинка с завитком. Рейки лежат на этой линии
BENCH_PROFILE = [(-0.30, 0.405), (-0.275, 0.448), (-0.20, 0.456), (0.0, 0.432), (0.15, 0.425), (0.225, 0.465),
                 (0.265, 0.56), (0.315, 0.72), (0.365, 0.865), (0.405, 0.91)]


def bench(at=(0, 0, 0), yaw=0.0, length=1.9):
    """Парковая скамейка: сплошная волна реек от переднего края до верха спинки, литые боковины с
    подлокотником. Сиденье 45 см высотой и 50 глубиной, лицом в −y.

    Рейки лежат между боковинами и упираются в них торцами: подлокотник и ноги стоят снаружи и сквозь дерево
    не проходят (разработчик, 23.12.2026)."""
    side = 0.045                                             # толщина боковины вдоль скамейки
    wood, iron = bmesh.new(), bmesh.new()
    line = curve(BENCH_PROFILE, 0.002)
    dist = [0.0]
    for a, b in zip(line, line[1:]):
        dist.append(dist[-1] + (b - a).length)
    count = 15
    pitch = dist[-1] / count
    for i in range(count):
        s = (i + 0.5) * pitch
        k = min(range(len(dist)), key=lambda j: abs(dist[j] - s))
        t = (line[min(k + 6, len(line) - 1)] - line[max(k - 6, 0)]).normalized()
        put_box(wood, (0, *line[k]), (length - 2 * side + 0.008, pitch - 0.010, 0.032), Matrix.Rotation(math.atan2(t.y, t.x), 4, "X"))
    under = [(y + dy, z + dz) for (y, z), (dy, dz) in zip(BENCH_PROFILE[1:-1], (
        (0.02, -0.04), (0.0, -0.043), (0.0, -0.043), (0.015, -0.042), (0.038, -0.02), (0.042, -0.01), (0.042, -0.01),
        (0.042, -0.015)))]
    cast(iron, under, 0.05, 0.0)                             # средняя опора под рейками
    for x in (-(length - side) / 2, (length - side) / 2):
        cast(iron, BENCH_PROFILE, 0.062, x, side)            # рама идёт по линии реек и закрывает их торцы
        w = side - 0.004                                     # чуть уже рамы: грани не спорят в одной плоскости
        cast(iron, [(-0.23, 0.44), (-0.255, 0.27), (-0.235, 0.13), (-0.30, 0.025)], 0.05, x, w)
        cast(iron, [(0.18, 0.43), (0.215, 0.25), (0.23, 0.13), (0.33, 0.025)], 0.05, x, w)
        cast(iron, [(-0.245, 0.20), (-0.13, 0.30), (0.0, 0.325), (0.12, 0.29), (0.225, 0.19)], 0.034, x, w)   # арка
        for y in (-0.31, 0.34):
            put_box(iron, (x, y, 0.014), (0.075, 0.12, 0.028))
        # подлокотник: выходит из рамы спинки вперёд, спереди завиток вниз к сиденью
        cast(iron, [(0.298, 0.665), (0.18, 0.69), (0.0, 0.672), (-0.16, 0.672), (-0.27, 0.665), (-0.318, 0.61),
                    (-0.285, 0.556), (-0.235, 0.575), (-0.245, 0.612)], 0.036, x, w)
        cast(iron, [(-0.225, 0.45), (-0.19, 0.50), (-0.215, 0.57), (-0.20, 0.665)], 0.034, x, w)
    return [add("park_bench_wood", wood, [material("wood", "brown_mid")], at, yaw, bevel=0.007),
            add("park_bench_iron", iron, [material("metal", "graphite")], at, yaw, bevel=0.005)]


# --- Листва ------------------------------------------------------------------
def foliage(name, blobs, at, leaf, density, color, seed, dark="green_dark"):
    """Листва в аниме-манере: внутри тёмные комки, снаружи отдельные листья с нормалями комка.

    Нормали берём от шара, а не от листа: свет и тень ложатся крупными пятнами по кроне, а край остаётся
    зубчатым. Материал — `fabric`: у `plant` блик, и на кроне он читался серыми пятнами. Будь нормали свои, крона рябила бы. Часть верхних листьев — светлее (`spot`), пучками.
    """
    rng = random.Random(seed)
    spot = "lime_mid" if color.startswith("lime") else "lime_dark"
    core = bmesh.new()
    for c, r in blobs:
        bmesh.ops.create_icosphere(core, subdivisions=3, radius=r * 0.86, matrix=Matrix.Translation(c))
    inner = add(name + "_core", core, [material("fabric", dark)], at, smooth=True)

    verts, faces, normals, mats = [], [], [], []
    for bi, (c, r) in enumerate(blobs):
        c = Vector(c)
        for _ in range(int(density * r * r)):
            n = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
            p = c + n * r * rng.uniform(0.86, 1.14)
            if any(k != bi and (p - Vector(c2)).length < r2 * 0.8 for k, (c2, r2) in enumerate(blobs)):
                continue                                    # лист внутри соседнего комка не виден
            tilt = (n + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * 0.75).normalized()
            u = tilt.orthogonal().normalized()
            u = Matrix.Rotation(rng.uniform(0, math.tau), 3, tilt) @ u
            v = tilt.cross(u)                               # обход вершин наружу: у изнанки рендер переворачивает нормаль
            s = leaf * rng.uniform(0.7, 1.25)
            i = len(verts)
            # лист — вытянутый ромб с широкой серединой
            verts += [p - u * s, p - u * s * 0.1 - v * s * 0.48, p + u * s, p - u * s * 0.1 + v * s * 0.48]
            faces.append((i, i + 1, i + 2, i + 3))
            normals += [n] * 4
            patch = math.sin(p.x * 5.1 / leaf * 0.12 + bi) * math.sin(p.y * 4.3 / leaf * 0.12 + bi * 2)
            mats.append(1 if n.z > 0.25 and patch > 0.35 else 0)
    me = bpy.data.meshes.new(name + "_leaves")
    me.from_pydata(verts, [], faces)
    me.materials.append(material("fabric", color))
    me.materials.append(material("fabric", spot))
    me.polygons.foreach_set("material_index", mats)
    me.shade_smooth()
    me.normals_split_custom_set_from_vertices(normals)
    ob = bpy.data.objects.new(name + "_leaves", me)
    ob.location = at
    bpy.context.scene.collection.objects.link(ob)
    return [inner, ob]


# Породы стволов в долях высоты дерева. limb: (от чего растёт: −1 ствол или номер ветки, где на нём 0…1,
# сторона света °, отклонение от вертикали °, длина, толщина у основания в долях ствола).
# Развилки нарочно на разной высоте и под разным углом (разработчик, 23.12.2026: стволы были одинаковые)
TRUNKS = {
    "leader": {                                              # ствол идёт до макушки, ветки поочерёдно
        "path": [(0, 0, 0), (0.012, 0.0, 0.16), (-0.012, 0.01, 0.34), (0.015, 0.0, 0.52), (0.0, 0.0, 0.72)],
        "limbs": [(-1, 0.36, 200, 58, 0.30, 0.50), (-1, 0.47, 20, 50, 0.27, 0.56), (-1, 0.58, 290, 42, 0.25, 0.46),
                  (-1, 0.66, 110, 38, 0.24, 0.42), (1, 0.45, 60, 25, 0.16, 0.6)],
        "crown": (0.31, 0.25)},
    "twin": {                                                # два ствола от низкой развилки, дальше делятся порознь
        "path": [(0, 0, 0), (0.008, 0.0, 0.10), (0.0, 0.0, 0.20), (-0.045, 0.0, 0.34), (-0.075, 0.01, 0.50), (-0.08, 0.0, 0.68)],
        "limbs": [(-1, 0.26, 5, 33, 0.50, 0.80), (-1, 0.60, 185, 48, 0.24, 0.55), (0, 0.42, 330, 55, 0.24, 0.55),
                  (0, 0.62, 80, 20, 0.20, 0.6), (-1, 0.74, 80, 30, 0.2, 0.5)],
        "cut": 0.485,
        "crown": (0.33, 0.25)},
    "tall": {                                                # длинный чистый ствол с изгибом, развилка высоко
        "path": [(0, 0, 0), (-0.02, 0.0, 0.14), (-0.012, 0.0, 0.28), (0.025, 0.0, 0.42), (0.035, 0.0, 0.56), (0.02, 0.0, 0.74)],
        "limbs": [(-1, 0.55, 175, 38, 0.27, 0.62), (-1, 0.63, 15, 55, 0.24, 0.45), (-1, 0.70, 260, 45, 0.2, 0.45),
                  (0, 0.4, 230, 62, 0.16, 0.6)],
        "crown": (0.27, 0.25)},
    "low": {                                                 # толстая нижняя ветка в сторону, ствол уходит в другую
        "path": [(0, 0, 0), (0.018, 0.0, 0.12), (0.045, 0.0, 0.26), (0.055, 0.0, 0.42), (0.02, 0.0, 0.58), (0.0, 0.0, 0.72)],
        "limbs": [(-1, 0.30, 178, 66, 0.36, 0.66), (0, 0.45, 150, 18, 0.22, 0.65), (-1, 0.54, 350, 46, 0.27, 0.55),
                  (-1, 0.70, 95, 36, 0.2, 0.5), (2, 0.4, 310, 75, 0.16, 0.6)],
        "crown": (0.34, 0.23)},
    "spread": {                                              # раскидистое: три неравные ветки со ступенькой по высоте
        "path": [(0, 0, 0), (-0.01, 0.0, 0.12), (0.012, 0.0, 0.26), (0.0, 0.0, 0.40), (-0.03, 0.0, 0.54), (-0.035, 0.0, 0.70)],
        "limbs": [(-1, 0.40, 350, 44, 0.36, 0.70), (-1, 0.50, 190, 60, 0.28, 0.48), (0, 0.38, 300, 68, 0.18, 0.5),
                  (0, 0.55, 40, 15, 0.18, 0.65), (-1, 0.72, 230, 40, 0.18, 0.5)],
        "crown": (0.34, 0.25)},
}


def _along(path, u):
    """Точка и направление на линии в доле её длины."""
    k = min(int(u * (len(path) - 1)), len(path) - 2)
    f = u * (len(path) - 1) - k
    return path[k].lerp(path[k + 1], f), (path[min(k + 2, len(path) - 1)] - path[max(k - 1, 0)]).normalized()


def _solid(ob, voxel):
    """Трубы → одно тело: перестройка по объёму и сглаживание дают плавный переход ствола в ветку."""
    re = ob.modifiers.new("remesh", "REMESH")
    re.mode, re.voxel_size = "VOXEL", voxel
    sm = ob.modifiers.new("smooth", "SMOOTH")
    sm.factor, sm.iterations = 0.5, 9
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    me.shade_smooth()
    ob.modifiers.clear()
    ob.data = me


def tree(at=(0, 0, 0), height=8.0, seed=1, color="green_mid", shape="leader"):
    """Лиственное дерево: ствол породы `shape` (TRUNKS) и крона из комков вокруг концов веток."""
    rng = random.Random(seed)
    spec = TRUNKS[shape]
    r0 = height * 0.023
    wood = bmesh.new()
    trunk = [v * height for v in curve(spec["path"], 0.02)]
    n = len(trunk)
    thick = lambda u: r0 * (1.0 - 0.62 * u) + r0 * 0.5 * math.exp(-u * 20)      # noqa: E731 — к корням шире
    tube(wood, trunk, [thick(i / (n - 1)) for i in range(n)], 14)
    for i in range(5):                                       # корни-наплывы
        a = math.tau * i / 5 + rng.uniform(-0.4, 0.4)
        d = Vector((math.cos(a), math.sin(a), 0))
        tube(wood, [d * r0 * 0.5 + Vector((0, 0, r0 * 2.4)), d * r0 * 1.15 + Vector((0, 0, r0 * 0.8)),
                    d * r0 * rng.uniform(1.8, 2.6) - Vector((0, 0, r0 * 0.3))], [r0 * 0.45, r0 * 0.36, r0 * 0.24], 8)
    paths, tips = [trunk], [trunk[-1]]
    widths = [thick]
    for parent, u, az, angle, length, k in spec["limbs"]:
        base, along = _along(paths[parent + 1], u)
        az, angle = math.radians(az + rng.uniform(-8, 8)), math.radians(angle)
        aim = Vector((math.cos(az) * math.sin(angle), math.sin(az) * math.sin(angle), math.cos(angle)))
        r1 = widths[parent + 1](u) * k
        side = aim.cross(Vector((0, 0, 1))).normalized() * rng.uniform(-0.05, 0.05) * length * height
        L = length * height
        # выходит почти вдоль ствола, отгибается наружу, к концу тянется вверх к свету
        pts = [base - along * r1 * 1.6, base + along * r1 * 0.6 + aim * L * 0.05,
               base + aim * L * 0.32 + side, base + aim * L * 0.66 + side * 0.4 + Vector((0, 0, L * 0.03)),
               base + aim * L * 0.95 + Vector((0, 0, L * 0.12))]
        path = curve(pts, 0.08)
        width = lambda v, r=r1: r * (1.0 - 0.65 * v) + r * 0.35 * math.exp(-v * 9)     # noqa: E731
        tube(wood, path, [max(width(i / (len(path) - 1)), 0.03) for i in range(len(path))], 10)
        paths.append(path)
        widths.append(width)
        tips.append(path[-1])
    trunk_ob = add("park_tree_trunk", wood, [material("fabric", "brown_dark")], at)
    _solid(trunk_ob, height * 0.0042)
    if "cut" in spec:                                        # выше среза дерево всё равно в листве, а кора протыкает её
        bm = bmesh.new()
        bm.from_mesh(trunk_ob.data)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > spec["cut"] * height], context="VERTS")
        bm.to_mesh(trunk_ob.data)
        bm.free()
    # крона — приплюснутый овал: крупный комок в середине и мелкие по поверхности, внизу их нет
    wide, tall = (k * height for k in spec["crown"])
    centre = Vector((trunk[-1].x * 0.6, trunk[-1].y * 0.6, height * 0.69))
    blobs = [(centre, height * 0.19)]
    for i in range(20):
        z = 1.0 - 1.4 * (i + 0.5) / 20                      # от макушки до чуть ниже середины
        a = i * 2.39996 + rng.uniform(-0.3, 0.3)            # золотой угол: комки ложатся равномерно
        ring = math.sqrt(1.0 - z * z)
        k = rng.uniform(0.62, 0.95)
        c = centre + Vector((math.cos(a) * ring * wide * k, math.sin(a) * ring * wide * k, z * tall * k))
        blobs.append((c, height * rng.uniform(0.075, 0.125)))
    for t in tips[1:]:                                       # у конца ветки гроздь, а не один шар
        inward = (centre - t).normalized()
        blobs.append((t + Vector((0, 0, height * 0.02)), height * rng.uniform(0.075, 0.095)))
        for _ in range(3):
            shift = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.2, 0.7))) * 0.075 + inward * 0.05
            blobs.append((t + shift * height, height * rng.uniform(0.05, 0.08)))
    return [trunk_ob] + foliage("park_tree", blobs, at, height * 0.014, 1500, color, seed)


def fir(at=(0, 0, 0), height=12.0, seed=1, color="green_dark"):
    """Ель для дальнего плана: ярусы-конусы с зубчатым краем, острый силуэт среди круглых крон."""
    rng = random.Random(seed)
    wood, green = bmesh.new(), bmesh.new()
    tube(wood, [(0, 0, -0.1), (0, 0, height * 0.4)], [height * 0.018, height * 0.012], 8)
    tiers, segs = 8, 26
    for i in range(tiers):
        k = i / tiers
        z, r = height * (0.13 + 0.80 * k), height * 0.23 * (1 - k) ** 0.75
        top = green.verts.new((0, 0, min(height, z + height * 0.165)))
        rim = []
        for j in range(segs):
            a = math.tau * (j + rng.uniform(-0.2, 0.2)) / segs
            q = r * (1.0 if j % 2 else 0.74) * rng.uniform(0.9, 1.1)      # зубцы лап
            rim.append(green.verts.new((math.cos(a) * q, math.sin(a) * q, z - (0.03 if j % 2 else 0.0) * height)))
        for j in range(segs):
            green.faces.new((rim[j], rim[(j + 1) % segs], top))
        green.faces.new(rim[::-1])
    return [add("park_tree_trunk", wood, [material("fabric", "brown_dark")], at, smooth=True),
            add("park_tree_fir", green, [material("fabric", color)], at)]


def bush(at=(0, 0, 0), width=1.6, seed=3, color="lime_dark"):
    """Куст: низкие комки у самой земли."""
    rng = random.Random(seed)
    blobs = [(Vector((0, 0, width * 0.24)), width * 0.27)]
    for i in range(13):
        a = i * 2.39996 + rng.uniform(-0.3, 0.3)
        z = 0.95 - 0.9 * (i + 0.5) / 13
        ring = math.sqrt(1.0 - z * z)
        c = Vector((math.cos(a) * ring * width * 0.36, math.sin(a) * ring * width * 0.27, z * width * 0.36 + width * 0.08))
        blobs.append((c, width * rng.uniform(0.11, 0.17)))
    return foliage("park_bush", blobs, at, width * 0.026, 9000, color, seed)


# --- Фонарь и урна -----------------------------------------------------------
def lamp(at=(0, 0, 0), height=3.6, lit=True):
    """Парковый фонарь: тонкий столб и плафон под плоской шляпкой."""
    iron, glass = bmesh.new(), bmesh.new()
    tube(iron, [(0, 0, 0), (0, 0, 0.10), (0, 0, 0.12), (0, 0, 0.75), (0, 0, 0.80), (0, 0, height - 0.45)],
         [0.11, 0.11, 0.065, 0.055, 0.038, 0.034], 16)
    tube(iron, [(0, 0, height - 0.47), (0, 0, height - 0.43)], [0.07, 0.12], 20)
    tube(glass, [(0, 0, height - 0.43), (0, 0, height - 0.10)], [0.105, 0.155], 20)
    tube(iron, [(0, 0, height - 0.10), (0, 0, height - 0.07), (0, 0, height)], [0.24, 0.24, 0.05], 20)
    return [add("park_lamp_iron", iron, [material("metal", "graphite")], at, bevel=0.004),
            add("park_lamp_glass", glass,
                [material("glow", "orange_light") if lit else material("plastic", "cream")], at)]


def bin_(at=(0, 0, 0), yaw=0.0):
    """Урна: деревянные рейки вокруг ведра, под пару к скамейке."""
    wood, iron = bmesh.new(), bmesh.new()
    n = 14
    for i in range(n):
        a = math.tau * i / n
        rot = Matrix.Rotation(a, 4, "Z")
        put_box(wood, (math.cos(a) * 0.20, math.sin(a) * 0.20, 0.37), (0.022, 0.074, 0.58), rot)
    tube(iron, [(0, 0, 0.03), (0, 0, 0.62)], [0.175, 0.185], 24)
    for z in (0.14, 0.60):
        tube(iron, [(0, 0, z - 0.018), (0, 0, z + 0.018)], [0.216, 0.216], 28)
    return [add("park_bin_wood", wood, [material("wood", "brown_mid")], at, yaw, bevel=0.005),
            add("park_bin_iron", iron, [material("metal", "graphite")], at, yaw)]


# --- Лист для проверки формы ---------------------------------------------------
# предмет: (как поставить, точка камеры, куда смотрит, объектив)
SHEET = {
    "bench": (lambda: bench() + bin_((1.45, 0.1, 0)), (2.0, -3.4, 1.6), (0.15, 0, 0.45), 40),
    "bench_front": (bench, (0, -4.2, 1.1), (0, 0, 0.5), 45),
    "bench_side": (bench, (4.0, 0, 0.75), (0, 0, 0.5), 60),
    "bench_arm": (bench, (1.75, -1.15, 1.25), (0.85, 0.05, 0.6), 50),
    "bench_back": (bench, (-2.2, 3.4, 1.6), (0, 0, 0.45), 42),
    "tree": (lambda: [o for i, k in enumerate(TRUNKS) for o in tree((i * 7.0 - 14, 0, 0), 9, 5 + i, "lime_dark", k)],
             (0, -32, 2.2), (0, 0, 4.6), 34),
    "bush": (lambda: bush() + bush((2.1, 0.3, 0), 1.3, 8, "green_mid"), (1.6, -4.6, 1.5), (0.9, 0, 0.4), 40),
    "lamp": (lambda: lamp() + lamp((2.0, 0, 0), lit=False), (1.6, -7.5, 1.6), (1.2, 0, 1.8), 40),
}


def sheet_scene():
    B.reset()
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = 960, 540
    world = bpy.data.worlds.new("park_sheet")
    sc.world = world
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.55, 0.62, 0.78, 1.0)
    bg.inputs[1].default_value = 0.35
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle = 2.4, math.radians(2)
    sun.data.color = (1.0, 0.93, 0.82)
    sun.rotation_euler = (math.radians(48), 0, math.radians(-38))
    sc.collection.objects.link(sun)
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=60)
    add("ground", bm, [material("wall", "olive_light")], (0, 0, 0))
    return sc


def main():
    global CLAY
    p = argparse.ArgumentParser()
    p.add_argument("--only", default=",".join(SHEET))
    p.add_argument("--out", default="tools/out/park")
    p.add_argument("--clay", action="store_true")
    a = p.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    CLAY = a.clay
    for item in a.only.split(","):
        make, loc, target, lens = SHEET[item]
        sc = sheet_scene()
        obs = make()
        # фигура 175 см сбоку: размеры читаются сразу
        x = min((o.matrix_world @ Vector(c)).x for o in obs for c in o.bound_box) - 0.5
        B.mannequin((x if item != "tree" else 3.5, 0.2))
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        cam.data.lens = lens
        cam.location = loc
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(cam)
        sc.camera = cam
        sc.render.filepath = os.path.abspath(os.path.join(a.out, item + ("_clay" if a.clay else "") + ".png"))
        bpy.ops.render.render(write_still=True)
        print("[park]", item, sum(len(o.data.polygons) for o in obs), "граней")


if __name__ == "__main__":
    main()
