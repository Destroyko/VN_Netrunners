"""Ближний берег в меню и финале: частные дома с дворами, машины, столбы и деревья (docs/art/city-scene.md).

Место, контур и высота дома — из данных карты, поправленные планом участков (front_plan.py); выдуманы фасад, крыша и двор. Каждый дом — отдельный объект
`front_<номер в buildings>`: render_layers.py кладёт его ровно в один план.
"""
import math
import random

import bpy
import numpy as np
from mathutils import Matrix, Vector

from building_kit import Kit, ngon, rect, rgb
from city_materials import FACADE, GLOW, SOLID
from front_plan import ring_of

DEPTH = 500             # дальше домов ближнего берега нет: склон и река
TREE_DEPTH = 1300       # деревья видны и на том берегу
CONCRETE = ("grey", .75)
# Цвета сайдинга и кирпича: приглушённые, вечером яркий дом выбивается из ряда.
SIDING = [("cream", .62), ("snow", .55), ("sand_mid", .55), ("blue_mid", .55), ("grey", .7), ("steel_dark", .9),
          ("yellow_dark", .5), ("red_dark", .55), ("brown_mid", .5), ("red_mid", .4)]
ROOF = [("graphite", .75), ("brown_deep", .8), ("steel_dark", .55), ("red_dark", .32), ("grey", .33)]
CARS = [("snow", .6), ("graphite", .5), ("steel_dark", .8), ("red_dark", .7), ("blue_mid", .5), ("silver", .5), ("black", .8)]
TRIM = (.50, .49, .46)


class View:
    """Что попадает в кадр за весь путь камеры меню, с запасом под 21:9."""

    def __init__(self, view):
        (self.x, self.y), look = view["at"], view["look"]
        size = math.dist(view["at"], look)
        self.tx, self.ty = (look[0] - self.x) / size, (look[1] - self.y) / size
        self.half, self.path = 18 / view["lens"] * 1.38, view["path"] / 2

    def place(self, x, y):
        dx, dy = x - self.x, y - self.y
        return dx * self.tx + dy * self.ty, dx * self.ty - dy * self.tx

    def sees(self, x, y, depth, margin=40):
        ahead, side = self.place(x, y)
        return (ahead > 40) & (ahead < depth) & (abs(side) < self.path + ahead * self.half + margin)


class House(Kit):
    """Дом в своих осях: начало в центре контура, z = 0 — земля у центра."""

    def __init__(self, name, rng, ground, lot):
        super().__init__(name)
        self.rng, self.ground, self.lot, self.cells = rng, ground, lot, 0
        self.lit, self.warm = rng.choice((.12, .3, .45, .6, .75)), rng.choice((.75, .9, 1.0))

    def quad(self, at, along, out, w, h, off, mat, tone, uv=None, win=(0, 0, 0, 0)):
        """Прямоугольник на стене: at — середина, along — вдоль стены, out — наружу, off — насколько вынесен."""
        x, y, z = at[0] + out[0] * off, at[1] + out[1] * off, at[2]
        self.face([(x + along[0] * u * w / 2, y + along[1] * u * w / 2, z + v * h / 2)
                   for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1))], mat, tone, uv, win)

    def window(self, at, along, out, w=1.0, h=1.5, cross=True):
        """Наличник, стекло, переплёт и подоконник. Стекло — клетка фасада: мерцает и гаснет, как окна центра."""
        self.quad(at, along, out, w + .34, h + .34, .04, SOLID, TRIM)
        self.cells += 1
        u, v = 3000.0 + self.cells * 6, 40.0
        self.quad(at, along, out, w, h, .08, FACADE, (*TRIM, 0), [(u, v), (u + 1, v), (u + 1, v + 1), (u, v + 1)],
                  (self.lit, self.warm, 1.0, 1.0))
        if cross:
            self.quad(at, along, out, w, .10, .12, SOLID, TRIM)
        if w > 1.3:
            self.quad(at, along, out, .10, h, .12, SOLID, TRIM)
        self.quad((at[0], at[1], at[2] - h / 2 - .2), along, out, w + .5, .12, .16, SOLID, TRIM)

    def wall(self, a, b, z0, z1, tone, base=0, street=1.0):
        """Гладкая стена: материал фасада без окон даёт ей отсвет улицы снизу. street — насколько стена к ней повёрнута."""
        low, high = (4 * (1 - street) + max(z - base, 0) * .9 for z in (z0, z1))
        cols = max(1, round(math.dist(a, b) / 3))
        self.face([(*a, z0), (*b, z0), (*b, z1), (*a, z1)], FACADE, (*tone, 0),
                  [(0, low), (cols, low), (cols, high), (0, high)], (0, 0, 0, 0))

    def slab(self, pts, color, thick=.22):
        """Скат с толщиной: видны свес и торец крыши."""
        low = [(x, y, z - thick) for x, y, z in pts]
        self.face(pts, SOLID, color)
        self.face(low[::-1], SOLID, tuple(c * .5 for c in color))
        for i in range(len(pts)):
            j = (i + 1) % len(pts)
            self.face([low[i], low[j], pts[j], pts[i]], SOLID, TRIM)

    def gable_roof(self, box, z, rise, along_x, color, wall, out=.55):
        x0, y0, x1, y1 = box
        def p(u, v, h):
            return (u, v, h) if along_x else (v, u, h)
        if not along_x:
            x0, y0, x1, y1 = y0, x0, y1, x1
        mid, drop = (y0 + y1) / 2, rise * out / ((y1 - y0) / 2)
        for side in (y0 - out, y1 + out):
            self.slab([p(x0 - out, side, z - drop), p(x1 + out, side, z - drop), p(x1 + out, mid, z + rise),
                       p(x0 - out, mid, z + rise)], color)
        for x in (x0, x1):
            self.face([p(x, y0, z), p(x, y1, z), p(x, mid, z + rise)], SOLID, wall)
        if rise > 2 and y1 - y0 > 6:
            for x, way in ((x0, -1), (x1, 1)):
                at, along, normal = p(x, mid, z + rise * .36), p(0, 1, 0)[:2], p(way, 0, 0)[:2]
                self.window(at, along, normal, .8, 1.0)

    def hip_roof(self, box, z, rise, color, out=.55):
        x0, y0, x1, y1 = box[0] - out, box[1] - out, box[2] + out, box[3] + out
        w, d = x1 - x0, y1 - y0
        k = min(w, d) / 2
        a, b = ((x0 + k, y0 + k), (x1 - k, y0 + k)) if w >= d else ((x0 + k, y0 + k), (x0 + k, y1 - k))
        low, top, base = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z + rise, z - .12
        c = [(*p, base) for p in low]
        a, b = (*a, top), (*b, top)
        faces = ([c[0], c[1], b, a], [c[1], c[2], b], [c[2], c[3], a, b], [c[3], c[0], a]) if w >= d else \
                ([c[0], c[1], a], [c[1], c[2], b, a], [c[2], c[3], b], [c[3], c[0], a, b])
        for f in faces:
            self.face(f, SOLID, color)
        self.rim(low, base - .24, .24, TRIM)

    def chimney(self, x, y, z0, z1):
        brick = rgb("red_dark", .4)
        self.box(.9, .7, z1 - z0, x, y, z0, brick)
        self.box(1.1, .9, .18, x, y, z1, tuple(c * .6 for c in brick))
        self.box(.35, .35, .4, x, y, z1 + .18, rgb("brown_mid", .4))

    def porch(self, box, x, width, z, floor_h, roof):
        """Веранда вдоль улицы: настил, столбы, перила, навес и лампа у двери."""
        y0, deep = box[1], 2.2
        y = y0 - deep / 2
        self.footing((x - width / 2, y0 - deep, x + width / 2, y0), z, (0, 1, 3))
        self.box(width + .2, deep + .1, .12, x, y, z, rgb("brown_mid", .45))
        n = max(2, round(width / 2.4) + 1)
        for i in range(n):
            px = x - width / 2 + .12 + (width - .24) * i / (n - 1)
            self.box(.16, .16, floor_h - .35, px, y0 - deep + .12, z + .1, TRIM)
        gate = 1.4                                  # проём под ступени
        for a, b in ((x - width / 2, x - gate / 2), (x + gate / 2, x + width / 2)):
            if b - a > .5:
                for h in (.35, .95):
                    self.box(b - a, .07, .07, (a + b) / 2, y0 - deep + .12, z + h, TRIM)
                for i in range(int((b - a) / .3)):
                    self.quad((a + .15 + i * .3, y0 - deep + .12, z + .65), (1, 0), (0, -1), .06, .6, 0, SOLID, TRIM)
        for i in range(3):
            self.box(gate, .35, 1.2, x, y0 - deep - .2 - i * .35, z - .22 * (i + 1) - 1, rgb(*CONCRETE))
        top = z + floor_h - .2
        self.slab([(x - width / 2 - .35, y0 - deep - .4, top), (x + width / 2 + .35, y0 - deep - .4, top),
                   (x + width / 2 + .35, y0, top + .75), (x - width / 2 - .35, y0, top + .75)], roof, .18)
        self.entrance(x, y0, z)

    def stoop(self, x, y0, z, roof):
        """Вход без веранды: ступени и козырёк, если до улицы мало места."""
        for i in range(2):
            self.box(1.8, .5, 1.4, x, y0 - .25 - i * .45, z - .05 - .25 * i - 1.4, rgb(*CONCRETE))
        self.slab([(x - 1, y0 - 1, z + 2.45), (x + 1, y0 - 1, z + 2.45), (x + 1, y0, z + 2.75), (x - 1, y0, z + 2.75)], roof, .12)
        self.entrance(x, y0, z)

    def entrance(self, x, y0, z):
        """Дверь, лампа над ней и отсвет на стене."""
        self.quad((x, y0, z + 1.1), (1, 0), (0, -1), 1.25, 2.3, .05, SOLID, TRIM)
        self.quad((x, y0, z + 1.05), (1, 0), (0, -1), .95, 2.05, .08, SOLID,
                  rgb(self.rng.choice(("red_dark", "blue_mid", "brown_deep", "graphite")), .6))
        if self.rng.random() < .6:
            self.box(.22, .22, .28, x + .85, y0 - .18, z + 1.85, (1.0, .66, .32, 1.1), GLOW)
            # Отсвет лампы на стене веранды: настоящих светильников в сцене нет, их не погасить вместе с кварталом.
            self.quad((x + .6, y0, z + 1.35), (1, 0), (0, -1), 2.6, 2.2, .02, GLOW, (1.0, .52, .22, .16))

    def footing(self, box, z, sides=(0, 1, 2, 3)):
        """Бетонный цоколь до земли: освещён, как низ стены, иначе под домом видна тёмная щель."""
        x0, y0, x1, y1 = box
        ring = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
        for k in sides:
            self.wall(ring[k], ring[(k + 1) % 4], -6, z, rgb(*CONCRETE), z, (1, .7, .3, .7)[k])

    def garage(self, box, h, wall, roof):
        x0, y0, x1, y1 = box
        ring = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
        for a, b in zip(ring, ring[1:] + ring[:1]):
            self.wall(a, b, -3, h, wall)
        self.gable_roof(box, h, min(x1 - x0, y1 - y0) * .28, x1 - x0 >= y1 - y0, roof, wall, .3)
        w = min(x1 - x0 - .6, 4.6)
        at = ((x0 + x1) / 2, y0, 1.1)
        self.quad(at, (1, 0), (0, -1), w + .3, 2.4, .04, SOLID, TRIM)
        for i in range(4):
            self.quad((at[0], y0, .3 + i * .54), (1, 0), (0, -1), w, .48, .08, SOLID, tuple(c * .75 for c in TRIM))

    def home(self, boxes, h):
        rng = self.rng
        wall = rgb(*rng.choice(SIDING))
        roof = rgb(*rng.choice(ROOF))
        if self.lot.shed:
            self.eaves, self.storey, self.shed = min(h, 2.9), 0.0, True
            self.garage(boxes[0], self.eaves, wall, roof)
            return
        base = .6 if h > 3.4 else .1
        floors = max(1, int((h - base) / 2.4))
        step = (h - base) / floors
        self.eaves, self.storey, self.shed = h, step, False
        flat, hip = self.lot.flat, rng.random() < .3
        # Кирпичный первый этаж под сайдингом — у трети домов.
        lower = rgb("red_dark", .42) if rng.random() < .33 else wall
        for number, box in enumerate(boxes):
            x0, y0, x1, y1 = box
            w, d = x1 - x0, y1 - y0
            top = h if number == 0 or flat else max(h - step * rng.choice((0, .35, 1)), base + step)
            ring = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
            self.footing((x0 - .08, y0 - .08, x1 + .08, y1 + .08), base)
            levels = max(1, round((top - base) / step))
            for k, (a, b) in enumerate(zip(ring, ring[1:] + ring[:1])):
                size = math.dist(a, b)
                along = ((b[0] - a[0]) / size, (b[1] - a[1]) / size)
                normal = (along[1], -along[0])
                for level in range(levels):
                    z = base + level * step
                    self.wall(a, b, z, min(z + step, top), lower if level == 0 else wall, base, (1, .45, 0, .45)[k])
                    # У большого здания окна ровной сеткой, у частного дома стены разные.
                    count = max(1, int(size / (3.4 if flat else rng.choice((2.3, 2.8, 3.2)))))
                    wide = 1.7 if flat else rng.choice((.95, 1.05, 1.7)) if size / count > 2.6 else .95
                    for i in range(count):
                        t = (i + .5) / count * size
                        x, y = a[0] + along[0] * t, a[1] + along[1] * t
                        if any(m != number and q[0] - .6 < x < q[2] + .6 and q[1] - .6 < y < q[3] + .6
                               for m, q in enumerate(boxes)):
                            continue                # стена упирается в другое крыло
                        door = number == 0 and k == 0 and level == 0 and abs(x - self.lot.door()) < 1.6
                        if size > 1.8 and not door and rng.random() < (1 if flat else .95 if k in (0, 2) else .75):
                            self.window((x, y, z + step * .55), along, normal, wide, min(1.5, step * .55))
                for p in (a, b):
                    self.quad((*p, (base + top) / 2), along, normal, .24, top - base, .03, SOLID, TRIM)
                self.quad(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, top - .12), along, normal, size, .24, .05, SOLID, TRIM)
            if flat:
                self.cap(ring, top, rgb("graphite", .5))
                self.rim(ring, top, .6, wall)
                self.roof_units(box, top)
                continue
            rise = min(min(w, d) * rng.uniform(.34, .48), 5.0)
            if hip:
                self.hip_roof(box, top, rise * .85, roof)
            else:
                self.gable_roof(box, top, rise, w >= d, roof, wall)
            if number == 0:
                self.chimney(x0 + w * rng.choice((.22, .78)), y0 + d * rng.uniform(.45, .62), top, top + rise + 1.1)
                if not hip and w >= d and w > 8 and rng.random() < .6:
                    self.dormers(box, top, rise, wall, roof)
        x, wide = self.lot.porch_span(7.5 if rng.random() < .75 else 2.6)
        if flat or not self.lot.porch:
            self.stoop(self.lot.door(), boxes[0][1], base, roof)
        else:
            self.porch(boxes[0], x, wide, base, step, roof)

    def roof_units(self, box, z):
        """Плоская крыша: выход на неё и ряд одинаковых кондиционеров."""
        x0, y0, x1, y1 = box
        mid, metal = (y0 + y1) / 2, rgb("silver", .35)
        self.box(3.2, 3.2, 2.3, x0 + (x1 - x0) * .22, mid, z, rgb("grey", .45))
        self.box(3.5, 3.5, .15, x0 + (x1 - x0) * .22, mid, z + 2.3, rgb("graphite", .6))
        for i in range(max(1, min(4, int((x1 - x0) * .5 / 4)))):
            self.box(1.8, 1.3, 1.0, x0 + (x1 - x0) * .45 + i * 4, mid, z + .15, metal)

    def dormers(self, box, z, rise, wall, roof):
        x0, y0, x1, y1 = box
        n = 2 if x1 - x0 > 11 else 1
        half = (y1 - y0) / 2
        for i in range(n):
            x = x0 + (x1 - x0) * (i + 1) / (n + 1)
            y, low = y0 + half * .30, z + rise * .30
            top = min(low + 1.6, z + rise - .5)
            back = y0 + half * min(.95, (top - z) / rise)
            self.face([(x - .8, y, low), (x + .8, y, low), (x + .8, y, top), (x - .8, y, top)], SOLID, wall)
            for m in (-.8, .8):
                self.face([(x + m, y, low), (x + m, back, top), (x + m, y, top)], SOLID, wall)
                self.slab([(x + m * 1.3, y - .25, top - .1), (x, y - .25, top + .55), (x, back + .8, top + .55),
                           (x + m * 1.3, back + .3, top - .1)], roof, .1)
            self.face([(x - .8, y, top), (x + .8, y, top), (x, y, top + .5)], SOLID, wall)
            self.window((x, y, (low + top) / 2 + .05), (1, 0), (0, -1), .8, max(.7, top - low - .5))

    def car(self, x, y, z, turn, color):
        """Легковая длиной 4,6 м; turn — куда смотрит."""
        c, s = math.cos(turn), math.sin(turn)
        def put(ring):
            return [(x + px * c - py * s, y + px * s + py * c) for px, py in ring]
        self.solid(put(rect(4.6, 1.8)), z + .35, z + .85, color, put(rect(4.4, 1.7)))
        self.solid(put(rect(2.7, 1.6, -.25)), z + .85, z + 1.4, (.03, .035, .05), put(rect(1.7, 1.35, -.3)))
        self.solid(put(rect(1.7, 1.38, -.3)), z + 1.38, z + 1.44, color)
        for px in (-1.45, 1.4):
            for py in (-.86, .86):
                self.solid(put(rect(.64, .16, px, py)), z + .02, z + .62, (.015, .015, .018))
        for px, tone in ((-2.29, (.25, .02, .02)), (2.29, (.6, .6, .55))):
            for py in (-.6, .6):
                self.solid(put(rect(.06, .36, px, py)), z + .58, z + .74, tone)


def yard(k, lot, rng):
    """Машины и забор по плану участка."""
    floor = lambda x, y: k.ground(*lot.spot(x, y)) + .02
    for at in (lot.car, lot.parked):
        if at:
            k.car(at[0], at[1], floor(*at[:2]), at[2], rgb(*rng.choice(CARS)))
    if not lot.fence:
        return
    tone = rgb("brown_mid", rng.uniform(.4, .6)) if lot.wood else TRIM
    for p, q in zip(lot.fence, lot.fence[1:]):
        n = max(1, round(math.dist(p, q) / 2.4))
        for i in range(n):
            u, v = ([p[m] + (q[m] - p[m]) * (i + t) / n for m in (0, 1)] for t in (0, 1))
            zu, zv, tall = floor(*u), floor(*v), 1.7 if lot.wood else 1.05
            for at, z in ((u, zu), (v, zv)):
                k.box(.12, .12, tall + .5, *at, z - .4, tone)
            if lot.wood:
                k.face([(*u, zu - .1), (*v, zv - .1), (*v, zv + tall), (*u, zu + tall)], SOLID, tone)
                k.beam((*u, zu + tall), (*v, zv + tall), .09, tuple(c * 1.3 for c in tone))
                continue
            for h in (.35, .9):
                k.beam((*u, zu + h), (*v, zv + h), .05, tone)
            for m in range(8):
                t = (m + .5) / 8
                at = [u[0] + (v[0] - u[0]) * t, u[1] + (v[1] - u[1]) * t]
                k.beam((*at, zu + (zv - zu) * t + .1), (*at, zu + (zv - zu) * t + 1.05), .045, tone)


def pick(city, view):
    """Номера зданий ближнего берега, которые камера меню видит вблизи."""
    out = []
    for n, b in enumerate(city["buildings"]):
        x, y = np.mean(ring_of(b), axis=0)
        if b["d"] < 0 and view.sees(x, y, DEPTH):
            out.append(n)
    return out


def build_houses(plan, relief, materials, collection):
    for lot in plan.lots:
        rng = random.Random(lot.number)
        z = float(relief.at(lot.x, lot.y))
        k = House(f"front_{lot.number}", rng, lambda x, y, z=z: float(relief.at(x, y)) - z, lot)
        k.home(lot.boxes, lot.height)
        top = max(v[2] for v in k.verts)            # до двора: забор на склоне бывает выше крыши
        yard(k, lot, rng)
        obj = k.build(materials, collection)
        obj.matrix_world = Matrix.Translation((lot.x, lot.y, z)) @ Matrix.Rotation(lot.turn, 4, "Z")
        obj["city_eaves"], obj["city_storey"], obj["city_shed"], obj["city_top"] = k.eaves, k.storey, k.shed, top


def tree_mesh(number, material, leaves):
    """Крона из листовых пятен на нескольких шарах: издалека край рваный, а не гранёный. Высота 1, корень в нуле."""
    rng = random.Random(100 + number)
    verts, faces, tones = [], [], []

    def add(pts, tone):
        faces.append(range(len(verts), len(verts) + len(pts)))
        verts.extend(pts)
        tones.append((*tone, 1))

    pine = number % 4 == 3
    trunk = ngon(.022, 5)
    for a, b in zip(trunk, trunk[1:] + trunk[:1]):
        add([(*a, -.05), (*b, -.05), (*b, .5), (*a, .5)], (.05, .035, .025))
    if pine:
        balls = [(0, 0, .12 + i * .055, .235 * (1 - i / 16.5)) for i in range(16)]
        leaves = leaves // 2
    else:
        balls = [(0, 0, .62, .27)] + [(math.cos(a) * .19, math.sin(a) * .19, rng.uniform(.42, .74), rng.uniform(.15, .21))
                                      for a in (rng.uniform(0, 1) + i * math.tau / 6 for i in range(6))]
    base = (.05, .09, .06) if pine else rng.choice(((.08, .12, .055), (.105, .12, .05), (.065, .115, .06)))
    for x, y, z, r in balls:
        for _ in range(leaves):
            d = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(.15, .8))).normalized()
            p = Vector((x, y, z)) + Vector((d.x, d.y, d.z * (.25 if pine else .85))) * r * rng.uniform(.72, 1.04)
            n = (d + Vector((rng.gauss(0, .5), rng.gauss(0, .5), rng.gauss(0, .5)))).normalized()
            u = n.orthogonal().normalized()
            u.rotate(Matrix.Rotation(rng.uniform(0, 6.28), 3, n))
            v = n.cross(u)
            size = rng.uniform(.030, .055)
            k = (.45 + .75 * (p.z - .25)) * rng.uniform(.75, 1.25) * (1.15 if d.z > .2 else .8)
            add([p + u * size, p + v * size * .7, p - u * size, p - v * size * .7], tuple(c * k for c in base))
    mesh = bpy.data.meshes.new(f"front_tree_{number}")
    mesh.from_pydata(verts, [], [tuple(f) for f in faces])
    mesh.attributes.new("tone", "FLOAT_COLOR", "FACE").data.foreach_set("color", [c for t in tones for c in t])
    mesh.materials.append(material)
    mesh["city_reach"] = max(math.hypot(v[0], v[1]) for v in verts)
    return mesh


def build_trees(points, relief, plan, view, materials, collection):
    """Склон — на тех же местах, что старые деревья; плюс деревья и кусты во дворах."""
    near = [tree_mesh(i, materials[SOLID], 130) for i in range(8)]
    far = [tree_mesh(i + 20, materials[SOLID], 40) for i in range(4)]
    rng, count = random.Random(8), 0

    def put(x, y, tall, wide=1.0):
        nonlocal count
        mesh = rng.choice(near if view.place(x, y)[0] < 520 else far)
        half = mesh["city_reach"] * wide
        # Не помещается большое дерево — пробуем меньше: пустое место у дороги заметнее низкой кроны.
        for k in (1, .8, .6):
            spot = plan.tree(x, y, half * tall * k, tall < 3)
            if spot:
                break
        else:
            return
        tall *= k
        obj = bpy.data.objects.new(f"front_tree_{count}", mesh)
        collection.objects.link(obj)
        obj.location, obj.rotation_euler = (*spot, float(relief.at(*spot))), (0, 0, rng.uniform(0, 6.28))
        obj.scale = (tall * wide, tall * wide, tall)
        count += 1

    for x, y in points:
        put(x, y, rng.uniform(8, 14), rng.uniform(.85, 1.15))
    for lot in plan.lots:
        for _ in range(4):
            a, r = rng.uniform(0, 6.28), rng.uniform(8, 17)
            bush = rng.random() < .6
            put(lot.x + math.cos(a) * r, lot.y + math.sin(a) * r, rng.uniform(1.2, 2.2) if bush else rng.uniform(5, 9),
                1.5 if bush else 1.0)
    return count


def build_poles(lamps, relief, plan, materials, collection):
    """Столбы с проводами на местах фонарей из данных: ближний фонарь — плафон на кронштейне, а не точка в воздухе."""
    k, wood = Kit("front_poles"), rgb("brown_deep", .6)
    heads, last, shift = [], None, (0, 0)
    for x, y, color in lamps:
        # Фонари в данных стоят на оси улицы: столб уходит за бордюр, а лампа на кронштейне остаётся над дорогой.
        shift = plan.pole(x, y, shift) or (0, 0)
        x, y = x + shift[0], y + shift[1]
        z = float(relief.at(x, y))
        k.solid(ngon(.16, 6, x, y), z - 1, z + 9.5, wood, ngon(.11, 6, x, y))
        arm = lamp = (1.0, 0.0)
        if last and math.dist(last[:2], (x, y)) < 75:
            size = math.dist(last[:2], (x, y))
            along = ((x - last[0]) / size, (y - last[1]) / size)
            arm = (-along[1], along[0])
            lamp = arm
            for side in (-.8, .8):
                pts = [(last[0] + (x - last[0]) * t + arm[0] * side, last[1] + (y - last[1]) * t + arm[1] * side,
                        last[2] + (z - last[2]) * t + 9.1 - 4 * t * (1 - t) * size * .025) for t in (0, .25, .5, .75, 1)]
                for a, b in zip(pts, pts[1:]):
                    k.beam(a, b, .03, (.02, .02, .022))
        k.beam((x - arm[0], y - arm[1], z + 9.1), (x + arm[0], y + arm[1], z + 9.1), .07, wood)
        if math.hypot(*shift) > .4:
            lamp = tuple(-v / math.hypot(*shift) for v in shift)
        k.beam((x, y, z + 7.6), (x + lamp[0] * 1.8, y + lamp[1] * 1.8, z + 8.1), .05, rgb("steel_dark", .5))
        heads.append((x + lamp[0] * 1.9, y + lamp[1] * 1.9, z + 8.0, color))
        last = (x, y, z)
    for x, y, z, color in heads:
        k.box(.75, .5, .16, x, y, z + .02, rgb("steel_dark", .4))
        k.box(.62, .42, .16, x, y, z - .14, (*color, 1.6), GLOW)
    k.build(materials, collection)
