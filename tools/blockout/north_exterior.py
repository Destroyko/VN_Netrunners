"""Вид из окон кухни-гостиной на север: двор, улица, парк, город за парком и горы (03.12.2026).

Окна героя и Джейн смотрят на юг, на плотные ряды многоэтажек (`room_exterior.py`). Окна
кухни-гостиной — на север, и вид там нарочно другой, но всё ещё городской:

    двор      — тротуар, газон с деревьями, проезд с машинами, фонари вдоль улицы;
    улица     — дорога 12 м, за ней по краям вида двух-пятиэтажные дома, между ними ограда
                и вход в парк: город продолжается, парк лишь вписан в него;
    парк      — до 650 м: рощи, луг, пруд, дорожки с фонарями;
    город     — за парком и по его бокам дома 9–25 этажей, с огнями окон по фазе;
    холмы     — лесистые, 1,8–2,3 км;
    горы      — 3,2–3,8 км, со снегом на вершинах, сильно в дымке.

Свет. Материалы излучают сами, как и у южного вида, но деревья, газоны и горы ещё и
освещены солнцем: освещённая сторона (`sun_lit`) и теневая (`sun_shade`) делятся ступенью по
направлению на солнце (`sun_x`, `sun_y`, `sun_z`). Направление и цвета по фазам — таблица
`SUN` в room_exterior.py, их ставит `apply_phase` вместе с остальным. Солнце всегда на южной
половине неба (утро — восток, полдень — юг, вечер — запад), поэтому север виден освещённым
«в лоб», а свой дом бросает тень на двор: она считается в шейдере (коробка дома `HOME`).
Ночью луна тоже на юге, свет от неё слабый. В саму гостиную прямое солнце и луна не попадают.

Север сцены — −Y, восток — −X (компас — room_exterior.py). Всё в коллекции `exterior_north`;
повторный запуск пересоздаёт её. Запуск в открытом Blender (Консоль Python):
    exec(open(r"C:\\PROJECTS\\VN-netrunners\\tools\\blockout\\north_exterior.py", encoding="utf-8").read(), {"bpy": bpy})
или без окна: blender -b <сцена> --python tools\\blockout\\north_exterior.py -- --save [--seed 7]
"""

import importlib
import math
import random
import sys

import bmesh
import bpy

sys.path.append(r"C:\PROJECTS\VN-netrunners\tools\blockout")
import room_exterior as X  # noqa: E402

importlib.reload(X)

COLLECTION = "exterior_north"
NORTH_Y = -1.85                       # северная стена квартиры (наружная грань)
# свой дом для тени во дворе: x от, x до, высота крыши (9 этажей от земли)
HOME = (-25.0, 45.0, X.GROUND_Z + 9 * X.FLOOR_H)
G0 = X.GROUND_Z
SKY_Y = -3900.0                       # задник: ближе дальней плоскости камер (X.CLIP_END)
# Своё небо у севера: задник вдвое дальше южного, и с градиентом юга (зенит с 420 м) над горами
# сразу стоял бы синий зенит, а горы в дымке заката розовые — просветы между пиками выглядели
# тёмными треугольниками (05.12.2026)
SKY_TOP = 2400.0
SKY_POWER = 0.8

# Дома через дорогу у краёв вида: x от, x до, этажи. Между ними — вход в парк
ACROSS = [(-72.0, -24.0, 5), (34.0, 82.0, 4), (-130.0, -78.0, 3), (88.0, 140.0, 5)]
PARK = (-350.0, 400.0, -40.0, -660.0)            # x от, x до, y ближний, y дальний
POND = (-60.0, -260.0, 70.0, 35.0)               # центр x, y, полуоси
GATE = (2.0, 8.0)                                # проём в ограде


# ---------- материалы --------------------------------------------------------------

def _haze(g, colour, k=1.0, cap=1.0):
    """Дымка как у южного вида; k < 1 — дымка набирается медленнее (горы видны чётче)."""
    n = g.nt.nodes.new("ShaderNodeCameraData")
    g._loc(n)
    depth = g.math("MULTIPLY", n.outputs["View Z Depth"], k)
    e = g.math("EXPONENT", g.math("MULTIPLY", g.math("DIVIDE", depth, g.value("haze_dist", 300.0)), -1.0))
    fac = g.math("MULTIPLY", g.math("SUBTRACT", 1.0, e), g.value("haze_max", 0.8), clamp=True)
    fac = g.math("MULTIPLY", fac, cap)
    return g.mix(fac, colour, g.rgb("haze", (0.5, 0.5, 0.6)))


def _sunlight(g, pos, nrm):
    """Цвет света: освещённая сторона или теневая; тень своего дома на дворе."""
    px, py, pz = g.sep(pos)
    nx, ny, nz = g.sep(nrm)
    sx, sy, sz = g.value("sun_x", 0.1), g.value("sun_y", 0.7), g.value("sun_z", 0.7)
    dot = g.math("ADD", g.math("ADD", g.math("MULTIPLY", nx, sx), g.math("MULTIPLY", ny, sy)),
                 g.math("MULTIPLY", nz, sz))
    lit = g.math("GREATER_THAN", dot, 0.15)       # скользящий луч — уже тень
    # луч от точки к солнцу пересекает плоскость северной стены дома: попал в стену — тень
    t = g.math("DIVIDE", g.math("SUBTRACT", NORTH_Y, py), g.math("MAXIMUM", sy, 0.01))
    hx = g.math("ADD", px, g.math("MULTIPLY", t, sx))
    hz = g.math("ADD", pz, g.math("MULTIPLY", t, sz))
    inside = g.math("MULTIPLY", g.math("GREATER_THAN", t, 0.0),
                    g.math("MULTIPLY", g.math("MULTIPLY", g.math("GREATER_THAN", hx, HOME[0]),
                                                  g.math("LESS_THAN", hx, HOME[1])),
                           g.math("LESS_THAN", hz, HOME[2])))
    lit = g.math("MULTIPLY", lit, g.math("SUBTRACT", 1.0, inside))
    return g.mix(lit, g.rgb("sun_shade", (0.8, 0.84, 0.92)), g.rgb("sun_lit", (1.15, 1.1, 1.0)))


def lit_material(name, base=None, ramp=None, haze_k=1.0, haze_cap=1.0, snow=None, interp="LINEAR"):
    """Поверхность под солнцем: цвет (или ramp по атрибуту `tint`) × тон фазы × свет, дымка.
    snow — (высота, ширина перехода): выше — снег."""
    mat = X._new_material(name)
    g = X.G(mat.node_tree)
    pos, nrm = g.geometry()
    if ramp is not None:
        at = g.nt.nodes.new("ShaderNodeAttribute")
        at.attribute_type = "GEOMETRY"
        at.attribute_name = "tint"
        g._loc(at)
        col = g.ramp(at.outputs["Fac"], ramp, interp)
    else:
        col = g.rgb("base", base)
    if snow is not None:
        _, _, pz = g.sep(pos)
        _, _, nz = g.sep(nrm)
        h = g.math("DIVIDE", g.math("SUBTRACT", pz, snow[0]), snow[1])
        # снег держится на пологом: на крутых гранях выше
        k = g.math("ADD", g.math("SUBTRACT", h, g.math("MULTIPLY", g.math("SUBTRACT", 1.0, nz), 1.2)), 0.0,
                   clamp=True)
        col = g.mix(g.math("GREATER_THAN", k, 0.3), col, (0.90, 0.92, 0.96))
    col = g.mix(1.0, col, g.rgb("tone", (1.0, 1.0, 1.0)), blend="MULTIPLY")
    col = g.mix(1.0, col, _sunlight(g, pos, nrm), blend="MULTIPLY")
    g.finish(_haze(g, col, haze_k, haze_cap))
    return mat


def water_material():
    """Пруд: отражает небо фазы, чуть темнее него."""
    mat = X._new_material("ext_n_water")
    g = X.G(mat.node_tree)
    col = g.mix(0.35, g.rgb("sky_h", (0.8, 0.85, 0.95)), g.rgb("sky_z", (0.4, 0.6, 0.9)))
    col = g.mix(0.25, col, (0.10, 0.16, 0.18))
    g.finish(_haze(g, col))
    return mat


def materials():
    get = bpy.data.materials.get
    return {
        "concrete": lit_material("ext_n_concrete", (0.52, 0.52, 0.50)),
        "asphalt": lit_material("ext_n_asphalt", (0.22, 0.23, 0.26)),
        "lawn": lit_material("ext_n_lawn", (0.31, 0.38, 0.27)),
        "grass": lit_material("ext_n_grass", (0.34, 0.44, 0.27)),
        "path": lit_material("ext_n_path", (0.60, 0.55, 0.45)),
        "tree": lit_material("ext_n_tree", ramp=[(0.0, (0.10, 0.20, 0.15)), (0.3, (0.16, 0.30, 0.15)),
                                                 (0.45, (0.22, 0.36, 0.17)), (1.0, (0.42, 0.53, 0.23))]),
        "trunk": lit_material("ext_n_trunk", (0.25, 0.21, 0.17)),
        "fence": lit_material("ext_n_fence", (0.15, 0.17, 0.16)),
        "car": lit_material("ext_n_car", ramp=[(0.0, (0.60, 0.61, 0.62)), (0.2, (0.85, 0.85, 0.83)),
                                               (0.4, (0.16, 0.22, 0.36)), (0.6, (0.55, 0.16, 0.14)),
                                               (0.8, (0.10, 0.10, 0.11))], interp="CONSTANT"),
        "water": water_material(),
        "hills": lit_material("ext_n_hills", ramp=[(0.0, (0.13, 0.22, 0.16)), (1.0, (0.22, 0.32, 0.18))],
                              haze_k=0.55, haze_cap=0.92),
        "mount": lit_material("ext_n_mount", (0.30, 0.35, 0.44), haze_k=0.3, haze_cap=0.62,
                              snow=(G0 + 430.0, 160.0)),
        "facade": get("ext_facade") or X.make_facade(),
        "wall": get("ext_wall") or X.make_facade("ext_wall", windows=False),
        "pole": get("ext_pole") or X.make_flat("ext_pole", (0.18, 0.19, 0.21)),
        "lamp": get("ext_lamp") or X.make_lamp(),
        "sky": get("ext_n_sky") or X.make_sky("ext_n_sky", top=SKY_TOP, power=SKY_POWER),
    }


# ---------- геометрия --------------------------------------------------------------

class Mesh:
    """Много мелких тел в одном объекте: деревья, машины, столбы. Атрибут `tint` — оттенок тела."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.tint = self.bm.verts.layers.float.new("tint")

    def _tag(self, verts, tint):
        for v in verts:
            v[self.tint] = tint

    def box(self, x0, x1, y0, y1, z0, z1, tint=0.0):
        r = bmesh.ops.create_cube(self.bm, size=1.0)
        for v in r["verts"]:
            v.co.x = x0 + (v.co.x + 0.5) * (x1 - x0)
            v.co.y = y0 + (v.co.y + 0.5) * (y1 - y0)
            v.co.z = z0 + (v.co.z + 0.5) * (z1 - z0)
        self._tag(r["verts"], tint)

    def blob(self, c, rx, rz, tint, subdiv, rng):
        """Крона лиственного: сплюснутая неровная сфера."""
        r = bmesh.ops.create_icosphere(self.bm, subdivisions=subdiv, radius=1.0)
        for v in r["verts"]:
            j = 1.0 + rng.uniform(-0.12, 0.12)
            v.co.x = c[0] + v.co.x * rx * j
            v.co.y = c[1] + v.co.y * rx * j
            v.co.z = c[2] + v.co.z * rz * j
        self._tag(r["verts"], tint)

    def crown(self, c, rx, rz, tint, subdiv, lumps, lump_sd=1):
        """Крона лиственного из комков (17.12.2026, разработчик: одна сфера читалась шариком): центральный
        комок и `lumps` меньших вокруг, больше вверх и в стороны; у каждого плоское дно и свой оттенок — крона
        получает неровный силуэт, просветы и пятна света и тени. Свой генератор от места, как у ели."""
        lr = random.Random(int(c[0] * 1000.0) * 7919 + int(c[1] * 1000.0) + 17)
        parts = [(0.0, 0.0, -0.1, 0.72, subdiv)]
        for _ in range(lumps):
            a = lr.uniform(0.0, math.tau)
            e = lr.uniform(-0.15, 1.0)                       # угол над горизонтом: комки чаще сверху
            d = lr.uniform(0.38, 0.62)
            parts.append((math.cos(a) * math.cos(e) * d, math.sin(a) * math.cos(e) * d, math.sin(e) * d,
                          lr.uniform(0.38, 0.58), lump_sd))
        for px, py, pz, s, sd in parts:
            r = bmesh.ops.create_icosphere(self.bm, subdivisions=sd, radius=1.0)
            for v in r["verts"]:
                j = 1.0 + lr.uniform(-0.1, 0.1)
                z = max(v.co.z, -0.5) * s * j                # плоское дно: снизу крона ровнее
                v.co.x = c[0] + (px + v.co.x * s * j) * rx
                v.co.y = c[1] + (py + v.co.y * s * j) * rx
                v.co.z = c[2] + (pz + z) * rz
            self._tag(r["verts"], min(1.0, max(0.0, tint + lr.uniform(-0.18, 0.18))))

    def cone(self, c, r, h, tint, segs=8):
        """Ель: конус от основания c вверх на h."""
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, segments=segs, radius1=r, radius2=0.0, depth=h)
        for v in res["verts"]:
            v.co.x += c[0]
            v.co.y += c[1]
            v.co.z += c[2] + h / 2
        self._tag(res["verts"], tint)

    def fir(self, c, r, h, tint, segs=8, tiers=3):
        """Ель ярусами (16.12.2026, разработчик: один конус читался треугольником): конусы друг на друге,
        нижний край каждого — зубцами и чуть провисает. Свой генератор от места, общий rng не сдвигается —
        остальной вид остаётся прежним."""
        lr = random.Random(int(c[0] * 1000.0) * 7919 + int(c[1] * 1000.0))
        for t in range(tiers):
            k = t / tiers
            # ярусы короткие и широкие: низ следующего заметно выступает из-под предыдущего — силуэт ступенями
            # ступени нужны и у макушки: из окна кухни часто видна только верхняя треть ели
            z0 = c[2] + h * (0.8 * k)                        # низ яруса
            th = h * (0.3 if t < tiers - 1 else 1.0 - 0.8 * k)     # высота яруса, верхний — до макушки
            rr = r * (1.0 - 0.62 * k) * lr.uniform(0.92, 1.05)
            res = bmesh.ops.create_cone(self.bm, cap_ends=True, segments=segs * 2, radius1=rr, radius2=0.0, depth=th)
            ring = [v for v in res["verts"] if v.co.z < 0.0]
            ring.sort(key=lambda v: math.atan2(v.co.y, v.co.x))
            for i, v in enumerate(ring):
                if i % 2:                                     # зубец внутрь и вверх
                    v.co.x *= 0.6
                    v.co.y *= 0.6
                    v.co.z += th * 0.16
                else:
                    v.co.z -= th * lr.uniform(0.0, 0.06)
            rot = lr.uniform(0.0, math.tau)
            cs, sn = math.cos(rot), math.sin(rot)
            for v in res["verts"]:
                x, y = v.co.x, v.co.y
                v.co.x = c[0] + x * cs - y * sn
                v.co.y = c[1] + x * sn + y * cs
                v.co.z += z0 + th / 2
            self._tag(res["verts"], tint)

    def finish(self, mat, coll, smooth=False):
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for p in mesh.polygons:
            p.use_smooth = smooth
        ob = bpy.data.objects.new(self.name, mesh)
        coll.objects.link(ob)
        mesh.materials.append(mat)
        ob.visible_shadow = False
        return ob


def ribbon(m, pts, width, z):
    """Полоса заданной ширины вдоль ломаной (дорожки парка)."""
    bm = m.bm
    left, right = [], []
    for i, (x, y) in enumerate(pts):
        a = pts[max(0, i - 1)]
        b = pts[min(len(pts) - 1, i + 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / ln * width / 2, dx / ln * width / 2
        left.append(bm.verts.new((x + nx, y + ny, z)))
        right.append(bm.verts.new((x - nx, y - ny, z)))
    for i in range(len(pts) - 1):
        bm.faces.new((left[i], right[i], right[i + 1], left[i + 1]))


def disk(m, cx, cy, rx, ry, z, segs=40):
    bm = m.bm
    vs = [bm.verts.new((cx + rx * math.cos(2 * math.pi * i / segs),
                        cy + ry * math.sin(2 * math.pi * i / segs), z)) for i in range(segs)]
    bm.faces.new(vs)


def _curve(p0, p1, bend, n=40):
    """Плавная дорожка из p0 в p1 с изгибом bend (м вбок)."""
    pts = []
    for i in range(n + 1):
        t = i / n
        x = p0[0] + (p1[0] - p0[0]) * t
        y = p0[1] + (p1[1] - p0[1]) * t
        dx, dy = p1[0] - p0[0], p1[1] - p0[1]
        ln = math.hypot(dx, dy)
        s = math.sin(math.pi * t) * bend + math.sin(3 * math.pi * t) * bend * 0.25
        pts.append((x - dy / ln * s, y + dx / ln * s))
    return pts


PATHS = [
    # главная: от входа через парк вглубь
    ((5.0, -37.0), (60.0, -660.0), 45.0, 5.0),
    # поперечная
    ((-350.0, -140.0), (400.0, -430.0), -60.0, 3.5),
    ((-350.0, -520.0), (200.0, -660.0), 30.0, 3.0),
]


def _near_path(x, y, polylines, margin):
    for pts, w in polylines:
        for i in range(0, len(pts) - 1):
            ax, ay = pts[i]
            bx, by = pts[i + 1]
            dx, dy = bx - ax, by - ay
            l2 = dx * dx + dy * dy
            t = max(0.0, min(1.0, ((x - ax) * dx + (y - ay) * dy) / l2))
            if math.hypot(x - ax - t * dx, y - ay - t * dy) < w / 2 + margin:
                return True
    return False


def build(seed=7):
    old = bpy.data.collections.get(COLLECTION)
    if old is not None:
        for ob in list(old.objects):
            mesh = ob.data
            bpy.data.objects.remove(ob)
            if mesh is not None and mesh.users == 0:
                bpy.data.meshes.remove(mesh)
        bpy.data.collections.remove(old)
    coll = bpy.data.collections.new(COLLECTION)
    bpy.context.scene.collection.children.link(coll)
    M = materials()
    rng = random.Random(seed)
    W = 6000.0

    # --- двор и улица: полосы от стены на север
    strips = [("concrete", NORTH_Y, -4.5), ("lawn", -4.5, -9.0), ("asphalt", -9.0, -15.0),
              ("lawn", -15.0, -20.0), ("concrete", -20.0, -22.0), ("asphalt", -22.0, -34.0),
              ("concrete", -34.0, -37.5)]
    for i, (key, y0, y1) in enumerate(strips):
        X._plane_z("ext_n_strip%d_%s" % (i, key), -W, W, y1, y0, G0 + 0.01, M[key], coll)
    X._plane_z("ext_n_ground", -W, W, SKY_Y, -37.5, G0, M["lawn"], coll)
    X._plane_z("ext_n_park", PARK[0], PARK[1], PARK[3], PARK[2], G0 + 0.02, M["grass"], coll)

    # фонари вдоль улицы, как у южной дороги
    poles = Mesh("ext_n_poles")
    heads = Mesh("ext_n_lampheads")
    for i in range(-12, 14):
        x = i * 22.0 + 6.0
        poles.box(x, x + 0.25, -20.65, -20.4, G0, G0 + 8.0)
        heads.box(x - 0.4, x + 0.65, -20.9, -20.2, G0 + 8.0, G0 + 8.25)

    # машины: во дворе вдоль проезда и пара на дороге
    cars = Mesh("ext_n_cars")
    x = -60.0
    while x < 70.0:
        if rng.random() < 0.7:
            cars.box(x, x + 4.4, -11.3, -9.5, G0, G0 + 1.45, rng.random())
        x += rng.uniform(5.2, 7.0)
    for cx, cy in ((-40.0, -25.0), (18.0, -31.0), (75.0, -25.5)):
        cars.box(cx, cx + 4.5, cy - 1.8, cy, G0, G0 + 1.45, rng.random())
    cars.finish(M["car"], coll)

    # дома через дорогу у краёв вида
    for i, (x0, x1, fl) in enumerate(ACROSS):
        X._box("ext_n_across%d" % i, x0, x1, -54.0, -40.0, G0, G0 + fl * X.FLOOR_H, M["facade"], coll)

    # ограда парка с проёмом входа, между домами
    fence = Mesh("ext_n_fence")
    taken = sorted([(a[0] - 2, a[1] + 2) for a in ACROSS] + [GATE])
    x = PARK[0]
    for a, b in taken + [(PARK[1], PARK[1])]:
        if a > x:
            # решётка: столбики через 2,5 м и две перекладины — сплошная полоса читалась стеной
            fence.box(x, a, -38.56, -38.44, G0 + 0.95, G0 + 1.05)
            fence.box(x, a, -38.56, -38.44, G0 + 0.15, G0 + 0.22)
            px = x
            while px < a:
                fence.box(px, px + 0.08, -38.58, -38.42, G0, G0 + 1.1)
                px += 2.5
        x = max(x, b)
    fence.finish(M["fence"], coll)

    # --- парк: дорожки, пруд, рощи
    paths = Mesh("ext_n_paths")
    polylines = []
    for p0, p1, bend, w in PATHS:
        pts = _curve(p0, p1, bend)
        ribbon(paths, pts, w, G0 + 0.04)
        polylines.append((pts, w))
    cx, cy, rx, ry = POND
    ring = [(cx + (rx + 8) * math.cos(a), cy + (ry + 8) * math.sin(a))
            for a in [2 * math.pi * i / 48 for i in range(49)]]
    ribbon(paths, ring, 3.0, G0 + 0.04)
    polylines.append((ring, 3.0))
    paths.finish(M["path"], coll)
    water = Mesh("ext_n_pond")
    disk(water, cx, cy, rx, ry, G0 + 0.05)
    water.finish(M["water"], coll)

    # фонари вдоль главной дорожки
    pts = polylines[0][0]
    for i in range(2, len(pts), 3):
        px, py = pts[i]
        poles.box(px + 3.0, px + 3.15, py, py + 0.15, G0, G0 + 4.0)
        heads.box(px + 2.85, px + 3.3, py - 0.15, py + 0.3, G0 + 4.0, G0 + 4.4)
    poles.finish(M["pole"], coll)
    heads.finish(M["lamp"], coll)

    # рощи: деревья гуще у центров рощ, луг у пруда и вдоль дорожек свободен
    groves = [(rng.uniform(PARK[0], PARK[1]), rng.uniform(PARK[3], PARK[2] - 40), rng.uniform(50, 130))
              for _ in range(14)]
    crowns = Mesh("ext_n_trees")
    trunks = Mesh("ext_n_trunks")
    placed = 0
    tries = 0
    while placed < 1500 and tries < 40000:
        tries += 1
        x = rng.uniform(PARK[0] + 5, PARK[1] - 5)
        y = rng.uniform(PARK[3] + 5, PARK[2] - 6)
        dens = 0.12 + sum(math.exp(-((x - gx) ** 2 + (y - gy) ** 2) / (gr * gr)) for gx, gy, gr in groves)
        if rng.random() > min(1.0, dens):
            continue
        if ((x - cx) / (rx + 14)) ** 2 + ((y - cy) / (ry + 14)) ** 2 < 1.0:
            continue
        if _near_path(x, y, polylines, 2.5):
            continue
        near = y > -160
        _tree(crowns, trunks, rng, x, y, near)
        placed += 1

    # деревья во дворе: невысокие, кроны ниже окна
    for x in (-14.0, -5.5, 11.0, 19.0, 28.0):
        _tree(crowns, trunks, rng, x + rng.uniform(-1, 1), -6.8, True, scale=0.8, conifer=False)
    for x in (-30.0, -16.0, 24.0, 40.0):
        _tree(crowns, trunks, rng, x, -17.5, True, scale=0.75, conifer=False)
    crowns.finish(M["tree"], coll, smooth=True)
    trunks.finish(M["trunk"], coll)

    # --- город: по бокам парка и за ним
    n = 0
    for x0, x1, y0, y1, fl in _city_blocks(rng):
        ob = X._box("ext_n_city%03d" % n, x0, x1, y1, y0, G0, G0 + fl * X.FLOOR_H, M["facade"], coll)
        n += 1
        if fl > 8 and rng.random() < 0.6:
            w = rng.uniform(4, 8)
            cx2 = rng.uniform(x0 + 2, x1 - w - 2)
            X._box(ob.name + "_roofbox", cx2, cx2 + w, y1 + 2, y1 + 2 + w, G0 + fl * X.FLOOR_H,
                   G0 + fl * X.FLOOR_H + 3.0, M["wall"], coll)
    # роща-полоса за городом: от города к холмам
    belt = Mesh("ext_n_belt")
    for _ in range(700):
        x = rng.uniform(-2600, 2600)
        y = rng.uniform(-1450, -1750)
        belt.blob((x, y, G0 + 8), rng.uniform(6, 12), rng.uniform(6, 10), rng.uniform(0.0, 0.5), 1, rng)
    belt.finish(M["tree"], coll)

    # --- холмы и горы
    ridge(coll, M["hills"], rng, "ext_n_hills", -1850.0, -2350.0, 50.0, 160.0, 220.0, rows=5, tinted=True)
    # горы убраны (16.12.2026, разработчик): в 3 км от окна они выходили нереально большими, а просветы
    # неба между пиками сквозь тюль читались светлыми треугольниками

    # --- небо
    X._plane_y("ext_n_sky", -8000.0, 8000.0, G0 - 20.0, 1800.0, SKY_Y, M["sky"], coll)
    X.apply_phase("day")
    return {"trees": placed, "city": n}


def _tree(crowns, trunks, rng, x, y, near, scale=1.0, conifer=None):
    if conifer is None:
        conifer = rng.random() < 0.22
    sub = 2 if near else 1
    if conifer:
        h = rng.uniform(10, 17) * scale
        r = h * rng.uniform(0.22, 0.3)
        crowns.fir((x, y, G0 + 1.5), r, h, rng.uniform(0.0, 0.18), 10 if near else 6, 6 if near else 4)
        if near:
            trunks.box(x - 0.2, x + 0.2, y - 0.2, y + 0.2, G0, G0 + 2.0)
        return
    h = rng.uniform(9, 16) * scale              # верх кроны над землёй
    rx = rng.uniform(2.8, 5.0) * scale
    rz = rx * rng.uniform(0.8, 1.1)
    zc = G0 + h - rz
    tint = rng.uniform(0.4, 1.0)
    # прежняя сфера брала разброс каждой вершины из общего rng (42 или 162 вершины): шаги сохраняются,
    # иначе сдвинулись бы все следующие деревья, дома и холмы
    for _ in range(42 if sub == 1 else 162):
        rng.random()
    crowns.crown((x, y, zc), rx, rz, tint, sub, 6 if near else 3)
    if near:
        trunks.box(x - 0.22, x + 0.22, y - 0.22, y + 0.22, G0, zc - rz * 0.5)


def _city_blocks(rng):
    """Кварталы: (x от, x до, y ближний, y дальний, этажи)."""
    out = []
    # бока парка: от улицы вглубь, дома выше к дальнему краю
    for side in (-1, 1):
        y = -70.0
        while y > -650.0:
            d = rng.uniform(14, 22)
            length = rng.uniform(40, 90)
            xa = (PARK[0] - 30 - rng.uniform(0, 40)) if side < 0 else (PARK[1] + 30 + rng.uniform(0, 40))
            x0, x1 = (xa - length, xa) if side < 0 else (xa, xa + length)
            out.append((x0, x1, y, y - d, rng.randint(9, 16)))
            y -= d + rng.uniform(25, 60)
    # за парком: несколько рядов, к центру выше
    for row, (ya, fl) in enumerate([(-700.0, (9, 16)), (-820.0, (12, 22)), (-980.0, (14, 26)), (-1200.0, (16, 30))]):
        x = -2200.0 + rng.uniform(0, 60)
        while x < 2200.0:
            length = rng.uniform(30, 80)
            lo, hi = fl
            if abs(x) < 600 and row >= 1:
                hi += 4
            out.append((x, x + length, ya - rng.uniform(0, 30), ya - rng.uniform(45, 70), rng.randint(lo, hi)))
            x += length + rng.uniform(20, 70)
    return out


def ridge(coll, mat, rng, name, y_front, y_back, h_lo, h_hi, width, rows=6, tinted=False):
    """Хребет: сетка вдоль x, высоты — наложенные пики; передний ряд на земле."""
    span = 9000.0
    step = 60.0 if tinted else 80.0
    xs = [-span + i * step for i in range(int(2 * span / step) + 1)]
    peaks = []
    x = -span
    while x < span:
        peaks.append((x, rng.uniform(h_lo, h_hi), rng.uniform(0.5, 1.4) * width))
        x += rng.uniform(0.35, 0.9) * width

    def height(px):
        h = 0.0
        for cx, ph, w in peaks:
            d = abs(px - cx) / w
            if d < 1.0:
                h = max(h, ph * (1.0 - d) ** 1.25)
        return h

    bm = bmesh.new()
    tint = bm.verts.layers.float.new("tint")
    grid = []
    for r in range(rows):
        t = r / (rows - 1)
        y = y_front + (y_back - y_front) * t
        # профиль поперёк: от земли к гребню и чуть вниз за ним
        k = math.sin(min(1.0, t * 1.35) * math.pi / 2) * (1.0 - 0.25 * max(0.0, t - 0.75) / 0.25)
        row = []
        for px in xs:
            h = height(px + (r - rows / 2) * 25.0) * k
            if r:
                h *= rng.uniform(0.92, 1.06)
            v = bm.verts.new((px + rng.uniform(-step, step) * 0.3 * (r > 0), y, G0 + h))
            v[tint] = rng.random()
            row.append(v)
        grid.append(row)
    for r in range(rows - 1):
        for i in range(len(xs) - 1):
            bm.faces.new((grid[r][i], grid[r][i + 1], grid[r + 1][i + 1], grid[r + 1][i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    ob = bpy.data.objects.new(name, mesh)
    coll.objects.link(ob)
    mesh.materials.append(mat)
    ob.visible_shadow = False
    # нормали наружу — к небу: если перевернулись, развернуть
    if sum(p.normal.z for p in mesh.polygons) < 0:
        mesh.flip_normals()
    return ob


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    seed = int(argv[argv.index("--seed") + 1]) if "--seed" in argv else 7
    res = build(seed)
    print("[north] деревьев: %d, домов: %d" % (res["trees"], res["city"]))
    if "--save" in argv:
        bpy.ops.wm.save_mainfile()
    return res


RESULT = main()
