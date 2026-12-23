"""Конструктор домов: призмы с целым числом окон на стене, крыши, огни, щиты. Метры, z вверх, фасад к −Y."""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector
from mathutils.geometry import tessellate_polygon

HERE = Path(__file__).resolve().parent
sys.path += [str(HERE), str(HERE.parent / "blockout")]
import palette  # noqa: E402
from ads_layout import ROWS, SIZE  # noqa: E402
from city_materials import AD, BEACON, FACADE, GLOW, SOLID  # noqa: E402

FLOOR = 4.0


def rgb(name, k=1.0):
    """Цвет палитры игры в линейном виде; k — светлее или темнее."""
    raw = palette.COLORS[name].lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(raw[i:i + 2], 16) / 255
        out.append(min(1.0, k * (c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)))
    return tuple(out)


class Style:
    """Вид фасада: цвет, шаг окна, доля просвета по ширине и высоте, доля горящих, доля тёплых, свет этажами."""

    def __init__(self, color, k=1.0, step=3.6, floor=FLOOR, gap=(0.7, 0.6), lit=0.3, warm=0.3, office=1.0):
        self.tone = (*rgb(color, k), office)
        self.step, self.floor = step, floor
        self.win = (lit, warm, gap[0], gap[1])


def rect(w, d, x=0.0, y=0.0):
    return [(x - w / 2, y - d / 2), (x + w / 2, y - d / 2), (x + w / 2, y + d / 2), (x - w / 2, y + d / 2)]


def cut(w, d, c, x=0.0, y=0.0):
    """Прямоугольник со срезанными углами."""
    a, b = w / 2, d / 2
    return [(x + px, y + py) for px, py in ((-a + c, -b), (a - c, -b), (a, -b + c), (a, b - c), (a - c, b),
                                            (-a + c, b), (-a, b - c), (-a, -b + c))]


def cross(w, d, c, x=0.0, y=0.0):
    """Прямоугольник с входящими углами: уступы дают высотке вертикальные рёбра."""
    a, b = w / 2, d / 2
    return [(x + px, y + py) for px, py in (
        (-a + c, -b), (a - c, -b), (a - c, -b + c), (a, -b + c), (a, b - c), (a - c, b - c), (a - c, b),
        (-a + c, b), (-a + c, b - c), (-a, b - c), (-a, -b + c), (-a + c, -b + c))]


def ngon(r, n, x=0.0, y=0.0, turn=0.0):
    return [(x + r * math.cos(turn + 2 * math.pi * i / n), y + r * math.sin(turn + 2 * math.pi * i / n))
            for i in range(n)]


def grow(ring, k, x=0.0, y=0.0):
    return [(x + (px - x) * k, y + (py - y) * k) for px, py in ring]


class Kit:
    def __init__(self, name):
        self.name = name
        self.verts, self.faces, self.uvs, self.tones, self.wins, self.mats = [], [], [], [], [], []
        self.walls = 0

    def face(self, pts, mat, tone, uv=None, win=(0, 0, 0, 0)):
        start = len(self.verts)
        self.verts += [tuple(p) for p in pts]
        self.faces.append(tuple(range(start, start + len(pts))))
        self.uvs += uv or [(0.0, 0.0)] * len(pts)
        self.tones.append(tone if len(tone) == 4 else (*tone, 1.0))
        self.wins.append(win)
        self.mats.append(mat)

    def cap(self, ring, z, color, mat=SOLID):
        """Горизонтальная крышка; z — число или высота каждой вершины."""
        zs = z if isinstance(z, (list, tuple)) else [z] * len(ring)
        flat = [Vector((x, y, 0)) for x, y in ring]
        for tri in tessellate_polygon([flat]):
            a, b, c = (flat[i] for i in tri)
            if (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x) < 0:
                tri = tri[::-1]
            self.face([(*ring[i], zs[i]) for i in tri], mat, color)

    def walls_of(self, ring, z0, z1, style, top=None):
        """Стены с окнами. z1 — число или высоты вершин (скошенный верх), top — верхний контур (сужение)."""
        top = top or ring
        n = len(ring)
        zs = z1 if isinstance(z1, (list, tuple)) else [z1] * n
        rows = max(1, round((max(zs) - z0) / style.floor))
        per = rows / (max(zs) - z0)
        for i in range(n):
            j = (i + 1) % n
            cols = max(1, round(math.dist(ring[i], ring[j]) / style.step))
            u = self.walls * 200.0         # у каждой стены свои клетки, иначе стороны горят одинаково
            self.walls += 1
            self.face([(*ring[i], z0), (*ring[j], z0), (*top[j], zs[j]), (*top[i], zs[i])], FACADE, style.tone,
                      [(u, 0), (u + cols, 0), (u + cols, (zs[j] - z0) * per), (u, (zs[i] - z0) * per)], style.win)

    def block(self, ring, z0, z1, style, top=None, roof="graphite", rim=1.2):
        """Объём с окнами, крышей и парапетом."""
        self.walls_of(ring, z0, z1, style, top)
        self.cap(top or ring, z1, rgb(roof, 0.7))
        if rim and not isinstance(z1, (list, tuple)):
            self.rim(top or ring, z1, rim, style.tone[:3])

    def rim(self, ring, z, h, color, mat=SOLID):
        for (ax, ay), (bx, by) in zip(ring, ring[1:] + ring[:1]):
            quad = [(ax, ay, z), (bx, by, z), (bx, by, z + h), (ax, ay, z + h)]
            self.face(quad, mat, color)

    def solid(self, ring, z0, z1, color, top=None, mat=SOLID):
        top, n = top or ring, len(ring)
        zs = z1 if isinstance(z1, (list, tuple)) else [z1] * n
        for i in range(n):
            j = (i + 1) % n
            self.face([(*ring[i], z0), (*ring[j], z0), (*top[j], zs[j]), (*top[i], zs[i])], mat, color)
        self.cap(top, z1, color, mat)

    def box(self, w, d, h, x, y, z, color, mat=SOLID):
        self.solid(rect(w, d, x, y), z, z + h, color, mat=mat)

    def cone(self, ring, z0, z1, color, x=0.0, y=0.0, mat=SOLID):
        for a, b in zip(ring, ring[1:] + ring[:1]):
            self.face([(*a, z0), (*b, z0), (x, y, z1)], mat, color)

    def gable(self, w, d, x, y, z, h, color, wall):
        """Двускатная крыша, конёк вдоль x."""
        a, b = w / 2, d / 2 + 0.4
        l, r = x - a, x + a
        self.face([(l, y - b, z), (r, y - b, z), (r, y, z + h), (l, y, z + h)], SOLID, color)
        self.face([(r, y + b, z), (l, y + b, z), (l, y, z + h), (r, y, z + h)], SOLID, color)
        self.face([(r, y - b, z), (r, y + b, z), (r, y, z + h)], SOLID, wall)
        self.face([(l, y + b, z), (l, y - b, z), (l, y, z + h)], SOLID, wall)

    def beam(self, a, b, r, color, mat=SOLID):
        """Брус квадратного сечения между двумя точками."""
        a, b = Vector(a), Vector(b)
        along = (b - a).normalized()
        side = along.cross(Vector((0, 0, 1)))
        side = side.normalized() if side.length > 0.01 else Vector((1, 0, 0))
        up = side.cross(along)
        ring = [side * r + up * r, -side * r + up * r, -side * r - up * r, side * r - up * r]
        for p, q in zip(ring, ring[1:] + ring[:1]):
            self.face([a + q, a + p, b + p, b + q], mat, color)

    def glow(self, ring, z0, z1, color, power=1.0, out=0.3):
        """Светящаяся полоса вокруг контура."""
        cx, cy = sum(p[0] for p in ring) / len(ring), sum(p[1] for p in ring) / len(ring)
        far = max(math.dist(p, (cx, cy)) for p in ring)
        self.rim(grow(ring, 1 + out / far, cx, cy), z0, z1 - z0, (*color, power), GLOW)

    def beacon(self, x, y, z, r=1.6):
        """Красный огонь на крыше: восьмигранник на стойке."""
        self.beam((x, y, z - 3), (x, y, z), 0.25, rgb("graphite"))
        ring = [(x + r, y), (x, y + r), (x - r, y), (x, y - r)]
        self.cone(ring, z + r, z + 2 * r, (1, 0, 0), x, y, BEACON)
        for a, b in zip(ring, ring[1:] + ring[:1]):
            self.face([(*b, z + r), (*a, z + r), (x, y, z)], BEACON, (1, 0, 0))

    def mast(self, x, y, z, h, r=0.9, light=1.6):
        self.solid(ngon(r, 6, x, y), z, z + h, rgb("steel_dark"), ngon(r * 0.35, 6, x, y))
        if light:
            self.beacon(x, y, z + h, light)

    def ad(self, row, cell, w, h, x, y, z, turn=0.0, frame=True, fixed=False):
        """Щит: центр (x, y, z), turn — поворот вокруг вертикали, 0 смотрит на −Y. fixed — картинка не меняется."""
        top, cw, ch, _ = ROWS[row]
        c, s = math.cos(turn), math.sin(turn)
        pts = [(x + px * c, y + px * s, z + pz) for px, pz in ((-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2))]
        # Полточки отступа: иначе по краю щита вылезает соседняя клетка.
        u0, u1 = (cell * cw + 1) / SIZE, ((cell + 1) * cw - 1) / SIZE
        v0, v1 = 1 - (top + ch - 1) / SIZE, 1 - (top + 1) / SIZE
        self.face(pts, AD, (0.0 if fixed else cw / SIZE, 0, 0), [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
        if frame:
            back = [(px - s * 0.08, py + c * 0.08, pz) for px, py, pz in pts]
            deep = [(px - s * 0.7, py + c * 0.7, pz) for px, py, pz in pts]
            dark = rgb("black", 0.8)
            self.face([deep[1], deep[0], deep[3], deep[2]], SOLID, dark)
            for i in range(4):
                j = (i + 1) % 4
                self.face([back[j], back[i], deep[i], deep[j]], SOLID, dark)

    def roof_stuff(self, w, d, z, rng, x=0.0, y=0.0, count=4):
        """Вентиляция и надстройки: с вертолёта крыша видна лучше фасада."""
        color = rgb("grey", 0.45)
        self.box(w * 0.32, d * 0.3, rng.uniform(3, 5), x + rng.uniform(-.12, .12) * w, y + rng.uniform(-.1, .15) * d, z, color)
        for _ in range(count):
            bw, bd = rng.uniform(1.5, 3.5), rng.uniform(1.5, 3.5)
            self.box(bw, bd, rng.uniform(1, 2.2), x + rng.uniform(-.38, .38) * w, y + rng.uniform(-.38, .38) * d, z, color)

    def tank(self, x, y, z, r=2.2):
        """Деревянный водяной бак на ножках — примета старых американских крыш."""
        for px, py in rect(r * 1.3, r * 1.3, x, y):
            self.beam((px, py, z), (px, py, z + 3.5), 0.15, rgb("graphite", 0.6))
        self.solid(ngon(r, 8, x, y), z + 3.5, z + 8, rgb("brown_deep", 0.8))
        self.cone(ngon(r * 1.1, 8, x, y), z + 8, z + 10, rgb("brown_deep", 0.5), x, y)

    def scale(self):
        """Высота этажа и шаг окна в метрах, которые занимают больше всего фасада: у всех домов они почти одинаковы."""
        found, start = {}, 0
        for face, mat in zip(self.faces, self.mats):
            uv, pts = self.uvs[start:start + len(face)], [self.verts[i] for i in face]
            start += len(face)
            if mat != FACADE or uv[2][1] - uv[1][1] < 0.5 or uv[1][0] - uv[0][0] < 0.5:
                continue
            wide, tall = math.dist(pts[0], pts[1]), pts[2][2] - pts[1][2]
            if wide < 6:                            # простенок: целое число окон на нём не показательно
                continue
            key = (round(tall / (uv[2][1] - uv[1][1]), 1), round(wide / (uv[1][0] - uv[0][0]) * 2) / 2)
            found[key] = found.get(key, 0) + wide * tall
        return max(found, key=found.get) if found else (0.0, 0.0)

    def roof(self):
        """Верх самой высокой стены с окнами: без надстроек и мачт."""
        return max([max(self.verts[i][2] for i in f) for f, m in zip(self.faces, self.mats) if m == FACADE], default=0)

    def build(self, mats, collection):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        for m in mats:
            mesh.materials.append(m)
        mesh.polygons.foreach_set("material_index", self.mats)
        for name, rows in (("tone", self.tones), ("win", self.wins)):
            data = mesh.attributes.new(name, "FLOAT_COLOR", "FACE").data
            data.foreach_set("color", [c for row in rows for c in row])
        mesh.uv_layers.new(name="wall").data.foreach_set("uv", [c for uv in self.uvs for c in uv])
        mesh.update()
        obj = bpy.data.objects.new(self.name, mesh)
        collection.objects.link(obj)
        xs, ys, zs = zip(*self.verts)
        floor, window = self.scale()
        obj["city_floors"], obj["city_floor_h"], obj["city_window_w"] = round(self.roof() / floor) if floor else 0, floor, window
        obj["city_scale"] = [0.9, 1.1]              # дальше этажи станут не того размера, что у соседей
        obj["city_size"] = [max(xs) - min(xs), max(ys) - min(ys), max(zs)]
        return obj
