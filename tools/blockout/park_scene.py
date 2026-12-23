"""Парк: композиция фона (docs/art/render-list.md). Предметы — park_models.py, здесь расстановка, свет, камера.

Ракурс — по референсу разработчика (23.12.2026): взгляд с высоты человека вдоль дорожки, скамейка слева,
вместо озера зелень. Деревья, плитка, скамейка и фонарь свои.

    blender -b --factory-startup --python tools/blockout/park_scene.py -- --phase evening
Ключи: `--res 960,540`, `--samples 32`, `--save` — сохранить assets/_source/blockout/park.blend.

Оси: камера в начале координат смотрит в +y, x вправо, метры.
"""

import argparse
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import bl_common as B  # noqa: E402
import cel_shader as C  # noqa: E402
import park_models as M  # noqa: E402

BLEND = "assets/_source/blockout/park.blend"
MASKS = "assets/masks/park"
EYE = 1.6
LENS = 26.0
HORIZON_SHIFT = 0.075               # горизонт ниже середины сдвигом, а не наклоном: столбы остаются прямыми

# Осевая дорожки: идёт вглубь чуть вправо и сворачивает за кусты
AXIS = [(0.6, 1.0), (1.9, 6.0), (3.2, 12.0), (4.7, 18.0), (7.6, 24.5), (13.0, 30.0), (22.0, 34.0), (34.0, 36.0)]
HALF = 1.9                          # половина ширины плитки
SIDE_L, SIDE_R = 3.7, 1.9           # боковые полосы, где стоят скамейки

# Время суток: ракурс и расстановка общие, меняются только свет, небо и фонари — маска кликов одна на все.
# Стороны света: запад сзади слева, юг сзади справа, восток впереди справа — солнце за день проходит по кругу.
# Вечер — как за окном кухни (living_frames, room_exterior.PHASES).
PHASES = {
    "morning": {
        "sky": ((1.0, 0.80, 0.58), (0.72, 0.78, 0.86), (0.30, 0.50, 0.80)), "cloud": (1.0, 0.88, 0.76),
        "ambient": ((0.60, 0.68, 0.88), 0.50),
        "sun": {"from": (0.88, 0.30, 0.44), "power": 4.0, "color": (1.0, 0.86, 0.64)},
        "haze": ((0.82, 0.76, 0.70), 60.0, 0.72),
        "lamps": 0.0,
        "response": {"floor": 0.5, "tint": 0.45, "shadow": 0.25, "night": (0.62, 0.70, 0.95), "grad": 0.0},
    },
    "day": {                                                 # приглушён: первый вышел ярким и пёстрым (разработчик, 23.12.2026)
        "sky": ((0.62, 0.72, 0.78), (0.40, 0.55, 0.70), (0.19, 0.33, 0.54)), "cloud": (0.86, 0.88, 0.90),
        "ambient": ((0.66, 0.75, 0.92), 0.40),
        "sun": {"from": (0.52, -0.40, 0.76), "power": 1.75, "color": (1.0, 0.95, 0.86)},
        "haze": ((0.50, 0.60, 0.66), 85.0, 0.66),
        "lamps": 0.0, "saturation": 1.0,
        "response": {"floor": 0.45, "tint": 0.35, "shadow": 0.28, "night": (0.60, 0.70, 0.95), "grad": 0.0},
    },
    "night": {
        "sky": ((0.055, 0.085, 0.19), (0.024, 0.042, 0.12), (0.008, 0.014, 0.05)), "cloud": (0.07, 0.10, 0.20),
        "ambient": ((0.22, 0.34, 0.80), 0.16),
        "sun": {"from": (0.55, -0.35, 0.72), "power": 0.45, "color": (0.55, 0.70, 1.0)},      # луна
        "haze": ((0.030, 0.050, 0.12), 70.0, 0.75),
        "lamps": 650.0, "halo": 0.55, "stars": True,
        "response": {"floor": 0.12, "tint": 0.8, "shadow": 0.6, "night": (0.25, 0.42, 1.0), "grad": 0.0},
    },
    "evening": {
        "sky": ((1.0, 0.56, 0.36), (0.80, 0.42, 0.42), (0.24, 0.24, 0.46)), "cloud": (1.0, 0.66, 0.52),
        "ambient": ((0.62, 0.52, 0.74), 0.42),
        "sun": {"from": (-0.50, -0.78, 0.36), "power": 4.2, "color": (1.0, 0.70, 0.46)},
        "haze": ((0.70, 0.40, 0.42), 80.0, 0.70),          # цвет, дальность, предел
        "lamps": 45.0, "halo": 0.35,                                       # 0 — фонари не горят
        "response": {"floor": 0.5, "tint": 0.6, "shadow": 0.35, "night": (0.55, 0.5, 0.95), "grad": 0.0},
    },
}
HAZE_FROM = 10.0                    # ближе дымки нет: передний план чистый


# --- Дорожка -----------------------------------------------------------------
def _spline(points, step=0.1):
    """Catmull–Rom через точки, затем равномерный шаг по длине."""
    p = [Vector(q) for q in points]
    p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
    raw = []
    for a, b, c, d in zip(p, p[1:], p[2:], p[3:]):
        for i in range(60):
            t = i / 60
            raw.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                              + (3 * b - a - 3 * c + d) * t ** 3))
    out, acc = [raw[0]], 0.0
    for a, b in zip(raw, raw[1:]):
        acc += (b - a).length
        if acc >= step:
            out.append(b)
            acc = 0.0
    return out, step


LINE, STEP = _spline(AXIS)


def on_path(s, t):
    """Точка: s метров вдоль осевой, t метров вправо от неё."""
    i = min(max(s / STEP, 0.0), len(LINE) - 2.001)
    k = int(i)
    p = LINE[k].lerp(LINE[k + 1], i - k)
    d = (LINE[min(k + 4, len(LINE) - 1)] - LINE[max(k - 4, 0)]).normalized()
    return p + Vector((d.y, -d.x)) * t


LENGTH = (len(LINE) - 2) * STEP


def ribbon(name, t0, t1, z, mat):
    bm = bmesh.new()
    rows = [[bm.verts.new((*on_path(i * 0.4, t), z)) for t in (t0, t1)] for i in range(int(LENGTH / 0.4))]
    for a, b in zip(rows, rows[1:]):
        bm.faces.new((a[0], a[1], b[1], b[0]))
    return M.add(name, bm, [mat], (0, 0, 0))


def tiles(name, t0, t1, rows, length, z, colors, seed, gap=0.022):
    """Плитка вперевязку: каждая — своя грань, швы — просвет до полосы под ней."""
    rng = random.Random(seed)
    bm = bmesh.new()
    w = (t1 - t0) / rows
    for r in range(rows):
        s = -length * rng.uniform(0.2, 0.8)
        while s < LENGTH:
            a, b = s + gap / 2, s + length - gap / 2
            u, v = t0 + r * w + gap / 2, t0 + (r + 1) * w - gap / 2
            f = bm.faces.new([bm.verts.new((*on_path(x, y), z)) for x, y in ((a, u), (a, v), (b, v), (b, u))])
            f.material_index = rng.choices(range(len(colors)), [5] + [1] * (len(colors) - 1))[0]
            s += length
    return M.add(name, bm, [M.material("wall", c) for c in colors], (0, 0, 0))


def curb(name, t, wide, high, mat, length=0.9, gap=0.024, bevel=0.012):
    """Бордюр из отдельных камней: брусок с верхом, боком и фаской, между камнями швы."""
    bm = bmesh.new()
    s = 0.0
    while s + length < LENGTH:
        ends = []
        for x in (s + gap / 2, s + length - gap / 2):
            ends.append([bm.verts.new((*on_path(x, t + dt), z)) for dt, z in
                         ((-wide / 2, -0.05), (-wide / 2, high), (wide / 2, high), (wide / 2, -0.05))])
        a, b = ends
        for k in range(4):
            j = (k + 1) % 4
            bm.faces.new((a[k], a[j], b[j], b[k]))
        bm.faces.new(a[::-1])
        bm.faces.new(b)
        s += length
    # раствор в швах: тёмная сердцевина чуть ниже камней, иначе сквозь шов светится соседняя грань
    core = bmesh.new()
    k = 0.012
    rows = [[core.verts.new((*on_path(i * 0.3, t + dt), z)) for dt, z in
             ((-wide / 2 + k, -0.05), (-wide / 2 + k, high - k), (wide / 2 - k, high - k), (wide / 2 - k, -0.05))]
            for i in range(int(LENGTH / 0.3))]
    for a, b in zip(rows, rows[1:]):
        for i in range(3):
            core.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    M.add(name + "_seam", core, [M.material("wall", "graphite")], (0, 0, 0))
    return M.add(name, bm, [mat], (0, 0, 0), bevel=bevel)


# --- Зелень ------------------------------------------------------------------
class Stamp:
    """Одна модель — много копий: копии делят сетку, сцена остаётся лёгкой."""

    def __init__(self, obs):
        self.obs = obs
        for o in obs:
            o.hide_render = o.hide_viewport = True

    def put(self, x, y, scale=1.0, yaw=0.0, z=0.0, flat=1.0):
        for o in self.obs:
            c = bpy.data.objects.new(o.name, o.data)
            c.location = (x, y, z)
            c.rotation_euler.z = yaw
            c.scale = (scale, scale, scale * flat)
            if "unlit" in o:
                c["unlit"] = True
            bpy.context.scene.collection.objects.link(c)


def grass(rng, clear):
    """Пучки травы у ближних краёв: газон не выглядит крашеной плоскостью."""
    verts, faces = [], []
    for _ in range(9000):
        y = 4.5 + 26 * rng.random() ** 1.7
        x = rng.uniform(-0.85, 0.85) * y
        if clear(x, y):
            continue
        for _ in range(4):
            a, h = rng.uniform(0, math.tau), rng.uniform(0.05, 0.12)
            p = Vector((x + rng.uniform(-0.05, 0.05), y + rng.uniform(-0.05, 0.05), 0))
            u = Vector((math.cos(a), math.sin(a), 0)) * 0.012
            i = len(verts)
            verts += [p - u, p + u, p + Vector((rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), h))]
            faces.append((i, i + 1, i + 2))
    me = bpy.data.meshes.new("park_grass")
    me.from_pydata(verts, [], faces)
    me.normals_split_custom_set_from_vertices([(0, 0, 1)] * len(verts))
    me.materials.append(M.material("fabric", "lime_mid"))
    bpy.context.scene.collection.objects.link(bpy.data.objects.new("park_grass", me))


def low_fence(points):
    """Низкая оградка клумбы: столбики и две трубы."""
    bm = bmesh.new()
    for a, b in zip(points, points[1:]):
        for z in (0.17, 0.33):
            M.tube(bm, [(*a, z), (*b, z)], [0.012] * 2, 8)
    for p in points:
        M.tube(bm, [(*p, 0), (*p, 0.38)], [0.018] * 2, 8)
    return M.add("park_low_fence", bm, [M.material("metal", "graphite")], (0, 0, 0))


def plant(rng):
    trees = [Stamp(M.tree(height=9.0, seed=n, color=c, shape=k)) for n, c, k in (
        (5, "lime_dark", "twin"), (11, "lime_dark", "leader"), (1, "green_mid", "low"),
        (4, "green_mid", "tall"), (9, "lime_dark", "spread"))]
    fir = Stamp(M.fir(height=12.0, seed=2))
    for o in [o for t in (*trees, fir) for o in t.obs]:
        o["unlit"] = True                                    # до расстановки: копии берут метку; см. spare_trees
    bushes = [Stamp(M.bush(width=1.6, seed=3)), Stamp(M.bush(width=1.6, seed=8)),
              Stamp(M.bush(width=1.6, seed=6, color="green_mid"))]

    def hedge(points, rows=1, size=1.0, spacing=0.95, kinds=(0, 1), depth=0.8):
        for a, b in zip(points, points[1:]):
            a, b = Vector(a), Vector(b)
            n = max(1, int((b - a).length / spacing))
            side = Vector((-(b - a).y, (b - a).x)).normalized()
            for r in range(rows):
                for i in range(n):
                    p = a.lerp(b, (i + 0.5 * (r % 2)) / n) + side * r * depth
                    bushes[rng.choice(kinds)].put(p.x + rng.uniform(-0.12, 0.12), p.y + rng.uniform(-0.12, 0.12),
                                                  size * rng.uniform(0.85, 1.15), rng.uniform(0, math.tau))

    left = lambda s, off: tuple(on_path(s, -HALF - SIDE_L - off))        # noqa: E731
    right = lambda s, off: tuple(on_path(s, HALF + SIDE_R + off))        # noqa: E731
    # слева за скамейкой, до середины; дальше полоса сужается клумбой
    hedge([left(1.5, 1.05), left(5, 1.05), left(9.5, 1.05), left(13.0, 1.05)], rows=3, size=0.95)
    # клумба с круглым деревом: перекрывает боковую полосу
    bed = [on_path(14.0, -HALF - 0.55 - k) for k in (0.5, 1.3, 2.1, 2.9)]
    hedge([tuple(p) for p in bed], rows=3, size=0.8, kinds=(0, 1, 2), depth=-0.85)
    hedge([tuple(on_path(s, -HALF - 1.0)) for s in (14.6, 18, 22, 26, 30)], rows=3, size=0.85, kinds=(0, 2))
    # справа вдоль всей дорожки
    hedge([right(s, 1.05) for s in (2, 8, 14, 20, 26, 32, 38, 44, 50)][::-1], rows=3, size=0.95, kinds=(0, 1, 2))
    # вместо озера — луг с островками кустов
    for x, y, k in ((-9, 19, 1.3), (-7.6, 20, 1.0), (-15, 24, 1.5), (-3.5, 25, 1.2), (-12, 29, 1.6), (-20, 31, 1.7)):
        for _ in range(4):
            bushes[rng.choice((0, 1, 2))].put(x + rng.uniform(-1.2, 1.2), y + rng.uniform(-0.8, 0.8),
                                              k * rng.uniform(0.8, 1.2), rng.uniform(0, 6))

    # деревья: рамка по краям, круглое в середине, средний план
    # (x, y, размер, порода, поворот °): у ближних поворот выбран так, чтобы развилка была видна с дорожки
    for x, y, h, k, turn in ((-6.3, 10.2, 1.0, 0, 0), (0.6, 21.0, 0.98, 4, 0), (10.9, 14.5, 1.05, 2, 50),
                             (-9.5, 22.0, 0.85, 3, 20), (-15.5, 19.5, 1.05, 1, 140), (13.5, 21.0, 1.1, 1, 30),
                             (4.0, 31.0, 0.9, 3, 200), (18.0, 27.5, 1.05, 0, 160), (-4.5, 32.0, 0.95, 2, 180)):
        trees[k].put(x, y, h, math.radians(turn))
    # дальняя стена; за ней тёмная чаща, чтобы между стволами не светилось небо
    bm = bmesh.new()
    arc = [(math.sin(a) * 78, math.cos(a) * 78) for a in (math.radians(-65 + 5 * i) for i in range(27))]
    low, high = ([bm.verts.new((x, y, z)) for x, y in arc] for z in (0.0, 8.5))
    for i in range(len(arc) - 1):
        bm.faces.new((low[i], low[i + 1], high[i + 1], high[i]))
    M.add("park_thicket", bm, [M.material("fabric", "green_dark")], (0, 0, 0))
    far = random.Random(21)                                  # свой генератор: правки ближнего плана не сдвигают даль
    for row, y in enumerate((40, 46, 53, 62)):
        x = -58.0 - row * 6
        while x < 62 + row * 6:
            # высота и ширина порознь, шаг неровный: верхний край леса должен быть ломаным
            tall = far.choice((0.6, 0.75, 0.9, 1.05, 1.25, 1.5)) * far.uniform(0.92, 1.08) + row * 0.05
            wide = tall ** 0.6 * far.uniform(0.8, 1.2)
            yy, turn = y + far.uniform(-3, 3), far.uniform(0, math.tau)
            if far.random() < 0.16:
                k = tall * far.uniform(0.85, 1.0)
                fir.put(x, yy, k, turn, flat=1.1)
                x += far.uniform(2.0, 4.5)
            else:
                trees[far.randrange(5)].put(x, yy, wide, turn, flat=tall / wide)
                x += far.choice((2.6, 3.6, 5.0, 7.5)) * wide
        for i in range(48):                                   # подлесок закрывает просвет под кронами
            bushes[2].put(-55 + i * 2.4 + rng.uniform(-0.6, 0.6), y - 3, rng.uniform(1.4, 2.2), rng.uniform(0, 6))


# --- Свет, небо, дымка ---------------------------------------------------------
def sky(sc, ph):
    """Камера видит градиент фазы с облаками, предметы — ровный сумеречный свет."""
    low, mid, top = ph["sky"]
    w = bpy.data.worlds.new("park_sky")
    sc.world = w
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    new, link = nt.nodes.new, nt.links.new
    co = new("ShaderNodeTexCoord")
    sep = new("ShaderNodeSeparateXYZ")
    link(co.outputs["Generated"], sep.inputs[0])
    ramp = new("ShaderNodeValToRGB")
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.02, (*low, 1)
    e[1].position, e[1].color = 0.62, (*top, 1)
    m = e.new(0.24)
    m.color = (*mid, 1)
    link(sep.outputs["Z"], ramp.inputs[0])
    # облака: вытянутый шум с мягким порогом
    mp = new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (1.6, 1.6, 7.0)
    link(co.outputs["Generated"], mp.inputs[0])
    noise = new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value, noise.inputs["Detail"].default_value = 1.7, 5.0
    link(mp.outputs[0], noise.inputs["Vector"])
    cut = new("ShaderNodeMapRange")
    cut.inputs["From Min"].default_value, cut.inputs["From Max"].default_value = 0.54, 0.68
    cut.inputs["To Max"].default_value = 0.55
    link(noise.outputs[0], cut.inputs["Value"])
    mix = new("ShaderNodeMix")
    mix.data_type = "RGBA"
    link(cut.outputs[0], mix.inputs[0])
    link(ramp.outputs[0], mix.inputs[6])
    mix.inputs[7].default_value = (*ph["cloud"], 1)
    shown = mix.outputs[2]
    if ph.get("stars"):                                      # редкие точки: ячейки Вороного с близким центром
        vor = new("ShaderNodeTexVoronoi")
        vor.inputs["Scale"].default_value = 70.0
        link(co.outputs["Generated"], vor.inputs["Vector"])
        dot = new("ShaderNodeMapRange")
        dot.inputs["From Min"].default_value, dot.inputs["From Max"].default_value = 0.075, 0.03
        dot.inputs["To Max"].default_value = 0.8
        link(vor.outputs["Distance"], dot.inputs["Value"])
        star = new("ShaderNodeMix")
        star.data_type, star.blend_type = "RGBA", "ADD"
        star.inputs[0].default_value = 1.0
        link(shown, star.inputs[6])
        link(dot.outputs[0], star.inputs[7])
        shown = star.outputs[2]
    seen, amb = new("ShaderNodeBackground"), new("ShaderNodeBackground")
    link(shown, seen.inputs[0])
    amb.inputs[0].default_value, amb.inputs[1].default_value = (*ph["ambient"][0], 1), ph["ambient"][1]
    lp, sh, out = new("ShaderNodeLightPath"), new("ShaderNodeMixShader"), new("ShaderNodeOutputWorld")
    link(lp.outputs["Is Camera Ray"], sh.inputs[0])
    link(amb.outputs[0], sh.inputs[1])
    link(seen.outputs[0], sh.inputs[2])
    link(sh.outputs[0], out.inputs[0])


def haze(ph):
    """Воздух: чем дальше предмет, тем ближе его цвет к небу у горизонта."""
    color, dist, most = ph["haze"]
    for mat in bpy.data.materials:
        nt = mat.node_tree
        out = next((n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"), None) if nt else None
        if out is None or not out.inputs["Surface"].links:
            continue
        src = out.inputs["Surface"].links[0].from_socket
        cam = nt.nodes.new("ShaderNodeCameraData")
        far = nt.nodes.new("ShaderNodeMath")
        far.operation, far.inputs[1].default_value, far.use_clamp = "SUBTRACT", HAZE_FROM, False
        pos = nt.nodes.new("ShaderNodeMath")
        pos.operation, pos.inputs[1].default_value = "MAXIMUM", 0.0
        k = nt.nodes.new("ShaderNodeMath")
        k.operation, k.inputs[1].default_value = "DIVIDE", -dist
        ex = nt.nodes.new("ShaderNodeMath")
        ex.operation = "EXPONENT"
        inv = nt.nodes.new("ShaderNodeMapRange")            # 1 − e^(−d/D), не больше предела
        inv.inputs["From Min"].default_value, inv.inputs["From Max"].default_value = 1.0, 0.0
        inv.inputs["To Max"].default_value = most
        em = nt.nodes.new("ShaderNodeEmission")
        em.inputs[0].default_value = (*color, 1)
        mix = nt.nodes.new("ShaderNodeMixShader")
        nt.links.new(cam.outputs["View Z Depth"], far.inputs[0])
        nt.links.new(far.outputs[0], pos.inputs[0])
        nt.links.new(pos.outputs[0], k.inputs[0])
        nt.links.new(k.outputs[0], ex.inputs[0])
        nt.links.new(ex.outputs[0], inv.inputs["Value"])
        nt.links.new(inv.outputs[0], mix.inputs[0])
        nt.links.new(src, mix.inputs[1])
        nt.links.new(em.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs["Surface"])


def light(sc, ph):
    sun = bpy.data.objects.new("park_sun", bpy.data.lights.new("park_sun", "SUN"))
    sun.data.energy, sun.data.angle, sun.data.color = ph["sun"]["power"], math.radians(1.5), ph["sun"]["color"]
    sun.rotation_euler = Vector(ph["sun"]["from"]).to_track_quat("Z", "Y").to_euler()
    sc.collection.objects.link(sun)
    C.set_light_response(**ph["response"])


def lamp_at(x, y, power):
    iron, glass = M.lamp((x, y, 0), lit=power > 0)
    if power <= 0:
        return
    glass.visible_shadow = False                             # иначе плафон запирает свет внутри себя
    L = bpy.data.lights.new("park_lamp", "POINT")
    L.energy, L.color, L.shadow_soft_size = power, (1.0, 0.74, 0.42), 0.15
    o = bpy.data.objects.new("park_lamp", L)
    o.location = (x, y, 3.25)
    bpy.context.scene.collection.objects.link(o)


def spare_trees(sc):
    """Фонарь светит вниз, на плитку: пятно на стволе и снизу кроны выглядит чужим (разработчик, 23.12.2026)."""
    col = bpy.data.collections.new("park_unlit")
    for o in sc.objects:
        if "unlit" in o:
            col.objects.link(o)
    for link in col.collection_objects:
        link.light_linking.link_state = "EXCLUDE"
    for o in sc.objects:
        if o.type == "LIGHT" and o.name.startswith("park_lamp"):
            o.light_linking.receiver_collection = col


def grade(sc, saturation):
    """Насыщенность всего кадра: палитра на ярком свету пестрит, а менять её ради одной фазы нельзя."""
    if saturation == 1.0:
        return
    nt = bpy.data.node_groups.new("park_grade", "CompositorNodeTree")
    sc.compositing_node_group = nt
    nt.interface.new_socket(name="Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    src, hsv, out = (nt.nodes.new(k) for k in ("CompositorNodeRLayers", "CompositorNodeHueSat", "NodeGroupOutput"))
    hsv.inputs["Saturation"].default_value = saturation
    nt.links.new(src.outputs["Image"], hsv.inputs["Image"])
    nt.links.new(hsv.outputs[0], out.inputs[0])


def halo(strength, color=(1.0, 0.72, 0.38), radius=1.5):
    """Мягкое свечение вокруг горящих фонарей: диск в плоскости кадра, виден только камере. Ставится после дымки."""
    mat = bpy.data.materials.new("park_halo")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    new, link = nt.nodes.new, nt.links.new
    co, dist = new("ShaderNodeTexCoord"), new("ShaderNodeVectorMath")
    dist.operation = "LENGTH"
    link(co.outputs["Object"], dist.inputs[0])
    fall = new("ShaderNodeMapRange")
    fall.inputs["From Min"].default_value, fall.inputs["From Max"].default_value = radius, 0.0
    link(dist.outputs["Value"], fall.inputs["Value"])
    power = new("ShaderNodeMath")
    power.operation, power.inputs[1].default_value = "POWER", 2.6
    link(fall.outputs[0], power.inputs[0])
    gain = new("ShaderNodeMath")
    gain.operation, gain.inputs[1].default_value = "MULTIPLY", strength
    link(power.outputs[0], gain.inputs[0])
    em, clear, both, out = (new("ShaderNodeEmission"), new("ShaderNodeBsdfTransparent"), new("ShaderNodeAddShader"),
                            new("ShaderNodeOutputMaterial"))
    em.inputs[0].default_value = (*color, 1)
    link(gain.outputs[0], em.inputs[1])
    link(em.outputs[0], both.inputs[0])
    link(clear.outputs[0], both.inputs[1])
    link(both.outputs[0], out.inputs[0])
    mat.surface_render_method = "BLENDED"
    for lamp in [o for o in bpy.data.objects if o.name.startswith("park_lamp") and o.type == "LIGHT"]:
        bm = bmesh.new()
        bmesh.ops.create_circle(bm, cap_ends=True, segments=48, radius=radius)
        # центр — на луче из камеры в середину плафона, плоскость — как у кадра: иначе круг сползает и вытягивается
        eye, glass = Vector((0, 0, EYE)), Vector((lamp.location.x, lamp.location.y, 3.335))
        disc = M.add("park_halo", bm, [mat], glass + (eye - glass).normalized() * 0.4)
        disc.rotation_euler = (math.radians(90), 0, 0)
        for ray in ("diffuse", "glossy", "shadow", "transmission", "volume_scatter"):
            setattr(disc, "visible_" + ray, False)


# --- Сборка --------------------------------------------------------------------
def heading(s):
    d = on_path(s + 0.5, 0) - on_path(s - 0.5, 0)
    return math.degrees(math.atan2(d.x, d.y))


def build(phase="evening"):
    sc = bpy.context.scene
    ph = PHASES[phase]
    rng = random.Random(7)
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=200)
    M.add("park_lawn", bm, [M.material("fabric", "lime_dark")], (0, 0, -0.01))
    seam = M.material("wall", "brown_dark")
    ribbon("park_path_base", -HALF, HALF, 0.0, seam)
    ribbon("park_side_l_base", -HALF - SIDE_L, -HALF, 0.0, seam)
    ribbon("park_side_r_base", HALF, HALF + SIDE_R, 0.0, seam)
    tiles("park_path", -HALF, HALF, 5, 1.15, 0.012, ["sand_dark", "brown_light", "orange_light"], 2)
    tiles("park_side_l", -HALF - SIDE_L, -HALF, 6, 0.45, 0.012, ["silver", "steel_light"], 3)
    tiles("park_side_r", HALF, HALF + SIDE_R, 4, 0.45, 0.012, ["silver", "steel_light"], 4)
    stone = M.material("wall", "sand_light")
    for i, t in enumerate((-HALF - SIDE_L - 0.10, HALF + SIDE_R + 0.10)):
        curb("park_curb_%d" % i, t, 0.20, 0.14, stone)
    for i, t in enumerate((-HALF, HALF)):                    # между плиткой: тот же камень, ниже
        curb("park_edge_%d" % i, t, 0.18, 0.055, stone, bevel=0.014)

    # всё стоит спиной к кустам у бордюра, проход свободен. Ближняя скамейка целиком в кадре: по ней кликают
    def by_curb(s, side, gap):
        q = on_path(s, HALF + SIDE_R - gap if side > 0 else -HALF - SIDE_L + gap)
        return q.x, q.y, 0.012
    for o in M.bench(by_curb(3.8, -1, 0.56), 90 - heading(3.8)):
        o["click"] = "bench"
    M.bin_(by_curb(5.6, -1, 0.38), 0)
    lamp_at(*by_curb(7.2, -1, 0.24)[:2], ph["lamps"])
    for s in (11.6, 15.4):
        M.bench(by_curb(s, 1, 0.56), -90 - heading(s))
    lamp_at(*by_curb(18.2, 1, 0.24)[:2], ph["lamps"])
    low_fence([tuple(on_path(13.4, -HALF - SIDE_L + 0.1 + i * 0.65)) for i in range(5)]
              + [tuple(on_path(14.4 + i * 1.6, -HALF - 0.1)) for i in range(8)])
    plant(rng)

    def paved(x, y):
        q = Vector((x, y))
        i = min(range(0, len(LINE), 4), key=lambda k: (LINE[k] - q).length_squared)
        t = (q - LINE[i]).dot((on_path(i * STEP, 1) - on_path(i * STEP, 0)))
        return -HALF - SIDE_L - 0.24 < t < HALF + SIDE_R + 0.24
    grass(rng, paved)
    sky(sc, ph)
    light(sc, ph)
    haze(ph)
    if ph["lamps"] > 0:
        spare_trees(sc)
        halo(ph["halo"])

    cam = bpy.data.objects.new("frame_park", bpy.data.cameras.new("frame_park"))
    cam.location = (0, 0, EYE)
    cam.rotation_euler = (math.radians(90), 0, 0)
    cam.data.lens, cam.data.shift_y, cam.data.clip_end = LENS, HORIZON_SHIFT, 500
    sc.collection.objects.link(cam)
    sc.camera = cam


def masks(sc):
    """Силуэты кликабельного: белое на прозрачном, что стоит впереди — вырезает. Как в room_masks.py."""
    for o in sc.objects:
        if o.name.startswith("park_path"):
            o["click"] = "path"
    white = bpy.data.materials.new("mask_white")
    white.use_nodes = True
    nt = white.node_tree
    nt.nodes.clear()
    em, out = nt.nodes.new("ShaderNodeEmission"), nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(em.outputs[0], out.inputs[0])
    bpy.context.view_layer.material_override = white
    sc.render.film_transparent = True
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.resolution_x, sc.render.resolution_y = 1280, 720
    for o in sc.objects:
        if o.name.startswith("park_halo"):
            o.hide_render = True
    os.makedirs(MASKS, exist_ok=True)
    for name in ("path", "bench"):
        for o in sc.objects:
            o.is_holdout = o.get("click") != name
        sc.render.filepath = os.path.abspath(os.path.join(MASKS, "loc_park_%s.png" % name))
        bpy.ops.render.render(write_still=True)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--phase", choices=list(PHASES), default="evening")
    p.add_argument("--out", default="")
    p.add_argument("--res", default="960,540")
    p.add_argument("--samples", type=int, default=32)
    p.add_argument("--save", action="store_true")
    p.add_argument("--saturation", type=float, default=0.0, help="проба насыщенности вместо числа фазы")
    p.add_argument("--masks", action="store_true", help="маски дорожки и ближней скамейки в assets/masks/park")
    p.add_argument("--top", action="store_true", help="план сверху: проверить расстановку")
    a = p.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    B.reset()
    sc = bpy.context.scene
    build(a.phase)
    sc.render.resolution_x, sc.render.resolution_y = map(int, a.res.split(","))
    sc.eevee.taa_render_samples = a.samples
    sc.eevee.shadow_pool_size = "1024"                       # листва не влезает в обычный запас теней
    if a.masks:
        return masks(sc)
    grade(sc, a.saturation or PHASES[a.phase].get("saturation", 1.0))
    if a.top:
        cam = sc.camera
        cam.data.type, cam.data.ortho_scale, cam.data.shift_y = "ORTHO", 26, 0
        cam.location, cam.rotation_euler = (3, 9, 40), (0, 0, 0)
        for o in sc.objects:                                 # кроны закрывают план
            o.hide_render = o.hide_render or o.name.startswith("park_tree")
    if a.save:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(BLEND))
    sc.render.filepath = os.path.abspath(a.out or "tools/out/park/park_%s.png" % a.phase)
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
