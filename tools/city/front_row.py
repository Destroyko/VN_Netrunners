"""Ближний берег в меню и финале: частные дома с дворами, машины, столбы и деревья (docs/art/city-scene.md).

Место, контур и высота дома — из данных карты, выдуманы только фасад, крыша и двор. Каждый дом — отдельный объект
`front_<номер в buildings>`: render_layers.py кладёт его ровно в один план.
"""
import math
import random

import bpy
import numpy as np
from mathutils import Matrix, Vector

import relief as R
from building_kit import Kit, ngon, rect, rgb
from city_materials import FACADE, GLOW, SOLID

DEPTH = 500             # дальше домов ближнего берега нет: склон и река
TREE_DEPTH = 1300       # деревья видны и на том берегу
SHED = 40               # площадь, меньше которой это гараж или сарай, м²
FLAT_FROM = 260         # с этой площади крыша плоская: многоквартирный дом или школа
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


class Plot:
    """Занятые клетки двух метров: дороги, вода и дома. Двор ставит предметы только на свободные."""

    def __init__(self, kind, water):
        self.road, self.busy = kind == 2, (kind == 2) | (water > 0)

    @staticmethod
    def cell(x, y):
        g = R.INNER
        return int((y - g["y0"]) / g["step"]), int((x - g["x0"]) / g["step"])

    def free(self, x, y, reach=0):
        j, i = self.cell(x, y)
        return not self.busy[j - reach:j + reach + 1, i - reach:i + reach + 1].any()

    def take(self, x, y, reach=0):
        j, i = self.cell(x, y)
        self.busy[j - reach:j + reach + 1, i - reach:i + reach + 1] = True


def frame_of(ring):
    """Оси дома по самой длинной стене и контур в этих осях."""
    a, b = max(zip(ring, ring[1:] + ring[:1]), key=lambda s: math.dist(*s))
    turn = math.atan2(b[1] - a[1], b[0] - a[0])
    c, s = math.cos(-turn), math.sin(-turn)
    return turn, [(x * c - y * s, x * s + y * c) for x, y in ring]


def rooms(ring):
    """Раскладывает контур на прямоугольники: у углового дома два крыла, каждое под своей крышей."""
    def lines(values):
        out = []
        for v in sorted(values):
            if not out or v - out[-1] > 1.2:
                out.append(v)
        return out

    def inside(x, y):
        hit = False
        for (ax, ay), (bx, by) in zip(ring, ring[1:] + ring[:1]):
            if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
                hit = not hit
        return hit

    xs, ys = lines([p[0] for p in ring]), lines([p[1] for p in ring])
    left = {(i, j) for i in range(len(xs) - 1) for j in range(len(ys) - 1)
            if inside((xs[i] + xs[i + 1]) / 2, (ys[j] + ys[j + 1]) / 2)}
    out = []
    while left and len(out) < 5:
        best = None
        for i, j in left:
            for m in range(i, len(xs) - 1):
                for n in range(j, len(ys) - 1):
                    if all((p, q) in left for p in range(i, m + 1) for q in range(j, n + 1)):
                        size = (xs[m + 1] - xs[i]) * (ys[n + 1] - ys[j])
                        if best is None or size > best[0]:
                            best = (size, i, j, m, n)
        size, i, j, m, n = best
        left -= {(p, q) for p in range(i, m + 1) for q in range(j, n + 1)}
        if not out or (size > 7 and min(xs[m + 1] - xs[i], ys[n + 1] - ys[j]) > 1.8):
            out.append((xs[i], ys[j], xs[m + 1], ys[n + 1]))
    return out


class House(Kit):
    """Дом в своих осях: начало в центре контура, z = 0 — земля у центра."""

    def __init__(self, name, rng, ground):
        super().__init__(name)
        self.rng, self.ground, self.cells = rng, ground, 0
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
        self.box(width, deep, z + 1.5, x, y, -1.5, rgb("grey", .35))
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
            self.box(gate, .35, .2, x, y0 - deep - .2 - i * .35, z - .22 * (i + 1), rgb("grey", .5))
        top = z + floor_h - .2
        self.slab([(x - width / 2 - .35, y0 - deep - .4, top), (x + width / 2 + .35, y0 - deep - .4, top),
                   (x + width / 2 + .35, y0, top + .75), (x - width / 2 - .35, y0, top + .75)], roof, .18)
        self.quad((x, y0, z + 1.1), (1, 0), (0, -1), 1.25, 2.3, .05, SOLID, TRIM)
        self.quad((x, y0, z + 1.05), (1, 0), (0, -1), .95, 2.05, .08, SOLID,
                  rgb(self.rng.choice(("red_dark", "blue_mid", "brown_deep", "graphite")), .6))
        if self.rng.random() < .6:
            self.box(.22, .22, .28, x + .85, y0 - .18, z + 1.85, (1.0, .66, .32, 1.1), GLOW)
            # Отсвет лампы на стене веранды: настоящих светильников в сцене нет, их не погасить вместе с кварталом.
            self.quad((x + .6, y0, z + 1.35), (1, 0), (0, -1), 2.6, 2.2, .02, GLOW, (1.0, .52, .22, .16))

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
        if len(boxes) == 1 and (boxes[0][2] - boxes[0][0]) * (boxes[0][3] - boxes[0][1]) < SHED:
            self.eaves, self.storey, self.shed = min(h, 2.9), 0.0, True
            self.garage(boxes[0], self.eaves, wall, roof)
            return
        area = sum((b[2] - b[0]) * (b[3] - b[1]) for b in boxes)
        base = .6 if h > 3.4 else .1
        floors = max(1, int((h - base) / 2.4))
        step = (h - base) / floors
        self.eaves, self.storey, self.shed = h, step, False
        flat, hip = area > FLAT_FROM, rng.random() < .3
        # Кирпичный первый этаж под сайдингом — у трети домов.
        lower = rgb("red_dark", .42) if rng.random() < .33 else wall
        for number, box in enumerate(boxes):
            x0, y0, x1, y1 = box
            w, d = x1 - x0, y1 - y0
            top = h if number == 0 or flat else max(h - step * rng.choice((0, .35, 1)), base + step)
            ring = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
            self.solid(rect(w + .16, d + .16, (x0 + x1) / 2, (y0 + y1) / 2), -6, base, rgb("grey", .33))
            levels = max(1, round((top - base) / step))
            for k, (a, b) in enumerate(zip(ring, ring[1:] + ring[:1])):
                size = math.dist(a, b)
                along = ((b[0] - a[0]) / size, (b[1] - a[1]) / size)
                normal = (along[1], -along[0])
                for level in range(levels):
                    z = base + level * step
                    self.wall(a, b, z, min(z + step, top), lower if level == 0 else wall, base, (1, .45, 0, .45)[k])
                    count = max(1, int(size / rng.choice((2.3, 2.8, 3.2))))
                    wide = rng.choice((.95, 1.05, 1.7)) if size / count > 2.6 else .95
                    for i in range(count):
                        t = (i + .5) / count * size
                        x, y = a[0] + along[0] * t, a[1] + along[1] * t
                        if any(m != number and q[0] - .6 < x < q[2] + .6 and q[1] - .6 < y < q[3] + .6
                               for m, q in enumerate(boxes)):
                            continue                # стена упирается в другое крыло
                        door = number == 0 and k == 0 and level == 0 and abs(x - self.door(box)) < 1.6
                        if size > 1.8 and not door and rng.random() < (.95 if k in (0, 2) else .75):
                            self.window((x, y, z + step * .55), along, normal, wide, min(1.5, step * .55))
                for p in (a, b):
                    self.quad((*p, (base + top) / 2), along, normal, .24, top - base, .03, SOLID, TRIM)
                self.quad(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, top - .12), along, normal, size, .24, .05, SOLID, TRIM)
            if flat:
                self.cap(ring, top, rgb("graphite", .5))
                self.rim(ring, top, .8, wall)
                if w * d > 80:
                    self.roof_stuff(w, d, top, rng, (x0 + x1) / 2, (y0 + y1) / 2, 5)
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
        if not flat:
            box = boxes[0]
            width = box[2] - box[0]
            wide = min(width, 7.5) if rng.random() < .75 else 2.6
            x = max(box[0] + wide / 2, min(box[2] - wide / 2, self.door(box)))
            self.porch(box, x, wide, base, step, roof)

    def door(self, box):
        return box[0] + (box[2] - box[0]) * (.3 if len(self.name) % 2 else .5)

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


def yard(k, boxes, plot, spot, rng, curb):
    """Двор: машина у тротуара и на подъезде, забор сзади, дорожка. spot переводит оси дома в оси города."""
    x0, y0 = min(b[0] for b in boxes), min(b[1] for b in boxes)
    x1, y1 = max(b[2] for b in boxes), max(b[3] for b in boxes)
    floor = lambda x, y: k.ground(*spot(x, y)) + .02
    paving = rgb("grey", .42)
    if curb:
        for m in range(int(curb - 1)):
            y = y0 - 2.6 - m
            if y < y0 - curb:
                break
            x = k.door(boxes[0])
            k.box(1.2, 1.02, .1, x, y, floor(x, y), paving)
        for _ in range(2):
            x = rng.uniform(x0 - 3, x1 + 3)
            if rng.random() < .5 and plot.road[plot.cell(*spot(x, y0 - curb - 1.2))]:
                k.car(x, y0 - curb - 1.2, floor(x, y0 - curb - 1.2), rng.choice((0, math.pi)), rgb(*rng.choice(CARS)))
                break
    side = rng.choice((x0 - 2.4, x1 + 2.4))
    if all(plot.free(*spot(side, y0 + t)) for t in (-1, 2, 5)):
        for t in range(-6, 7):
            if plot.free(*spot(side, y0 + t)):
                k.box(2.6, 1.02, .08, side, y0 + t, floor(side, y0 + t), paving)
        if rng.random() < .7:
            k.car(side, y0 + 2, floor(side, y0 + 2) + .08, math.pi / 2, rgb(*rng.choice(CARS)))
            for t in (-1, 2, 5):
                plot.take(*spot(side, y0 + t))
    if rng.random() < .72:
        wood = rng.random() < .55
        tone = rgb("brown_mid", rng.uniform(.3, .5)) if wood else TRIM
        a, b, c = x0 - 4, x1 + 4, y1 + rng.uniform(7, 11)
        path = [(a, y1 - 1), (a, c), (b, c), (b, y1 - 1)]
        for p, q in zip(path, path[1:]):
            n = max(1, round(math.dist(p, q) / 2.4))
            for i in range(n):
                u, v = ([p[m] + (q[m] - p[m]) * (i + t) / n for m in (0, 1)] for t in (0, 1))
                if not (plot.free(*spot(*u)) and plot.free(*spot(*v))):
                    continue
                zu, zv, tall = floor(*u), floor(*v), 1.7 if wood else 1.05
                k.box(.12, .12, tall + .5, *u, zu - .4, tone)
                if wood:
                    k.face([(*u, zu + .08), (*v, zv + .08), (*v, zv + tall), (*u, zu + tall)], SOLID, tone)
                else:
                    for h in (.35, .9):
                        k.beam((*u, zu + h), (*v, zv + h), .05, tone)
                    for m in range(8):
                        t = (m + .5) / 8
                        at = [u[0] + (v[0] - u[0]) * t, u[1] + (v[1] - u[1]) * t]
                        k.beam((*at, zu + (zv - zu) * t + .1), (*at, zu + (zv - zu) * t + 1.05), .045, tone)


def ring_of(b):
    ring = [(-x, y) for x, y in b["r"][0]]
    turn = sum(a[0] * q[1] - q[0] * a[1] for a, q in zip(ring, ring[1:] + ring[:1]))
    return ring if turn > 0 else ring[::-1]


def pick(city, view):
    """Номера зданий ближнего берега, которые камера меню видит вблизи."""
    out = []
    for n, b in enumerate(city["buildings"]):
        x, y = np.mean(ring_of(b), axis=0)
        if b["d"] < 0 and view.sees(x, y, DEPTH):
            out.append(n)
    return out


def build_houses(city, picked, relief, plot, materials, collection):
    for n in picked:
        for x, y in ring_of(city["buildings"][n]):
            plot.take(x, y)
        plot.take(*np.mean(ring_of(city["buildings"][n]), axis=0), 1)
    for n in picked:
        b, rng = city["buildings"][n], random.Random(n)
        ring = ring_of(b)
        cx, cy = map(float, np.mean(ring, axis=0))
        turn, _ = frame_of(ring)
        # Фасад — к ближайшей улице: от каждой стены идём наружу, пока не встретим дорогу.
        ways = []
        for q in range(4):
            a = turn + q * math.pi / 2 - math.pi / 2
            far = next((t for t in range(3, 60) if plot.road[plot.cell(cx + math.cos(a) * t, cy + math.sin(a) * t)]), 99)
            ways.append((far, q))
        far, q = min(ways)
        turn += q * math.pi / 2
        c, s = math.cos(turn), math.sin(turn)
        local = [((x - cx) * c + (y - cy) * s, -(x - cx) * s + (y - cy) * c) for x, y in ring]
        boxes = rooms(local)
        if not boxes:
            continue
        spot = lambda x, y, c=c, s=s, cx=cx, cy=cy: (cx + x * c - y * s, cy + x * s + y * c)
        z = float(relief.at(cx, cy))
        k = House(f"front_{n}", rng, lambda x, y, z=z: float(relief.at(x, y)) - z)
        k.home(boxes, b["h"])
        top = max(v[2] for v in k.verts)            # до двора: забор на склоне бывает выше крыши
        if sum((p[2] - p[0]) * (p[3] - p[1]) for p in boxes) >= SHED:
            yard(k, boxes, plot, spot, rng, far + boxes[0][1] if far < 50 and far + boxes[0][1] > 1 else 0)
        obj = k.build(materials, collection)
        obj.matrix_world = Matrix.Translation((cx, cy, z)) @ Matrix.Rotation(turn, 4, "Z")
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
    return mesh


def build_trees(points, relief, plot, picked, city, view, materials, collection):
    """Склон — на тех же местах, что старые деревья; плюс деревья и кусты во дворах."""
    near = [tree_mesh(i, materials[SOLID], 130) for i in range(8)]
    far = [tree_mesh(i + 20, materials[SOLID], 40) for i in range(4)]
    rng, count = random.Random(8), 0

    def put(x, y, tall, wide=1.0):
        nonlocal count
        depth = view.place(x, y)[0]
        obj = bpy.data.objects.new(f"front_tree_{count}", rng.choice(near if depth < 520 else far))
        collection.objects.link(obj)
        obj.location, obj.rotation_euler = (x, y, float(relief.at(x, y))), (0, 0, rng.uniform(0, 6.28))
        obj.scale = (tall * wide, tall * wide, tall)
        count += 1

    for x, y in points:
        put(x, y, rng.uniform(8, 14), rng.uniform(.85, 1.15))
    for n in picked:
        cx, cy = np.mean(ring_of(city["buildings"][n]), axis=0)
        for _ in range(9):
            a, r = rng.uniform(0, 6.28), rng.uniform(7, 17)
            x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
            if plot.free(x, y, 1):
                bush = rng.random() < .6
                put(x, y, rng.uniform(1.2, 2.2) if bush else rng.uniform(5, 10), 1.5 if bush else 1.0)
                plot.take(x, y, 0 if bush else 1)
    return count


def build_poles(lamps, relief, materials, collection):
    """Столбы с проводами на местах фонарей из данных: ближний фонарь — плафон на кронштейне, а не точка в воздухе."""
    k, wood = Kit("front_poles"), rgb("brown_deep", .6)
    heads, last = [], None
    for x, y, color in lamps:
        z = float(relief.at(x, y))
        k.solid(ngon(.16, 6, x, y), z - 1, z + 9.5, wood, ngon(.11, 6, x, y))
        arm = (1.0, 0.0)
        if last and math.dist(last[:2], (x, y)) < 75:
            size = math.dist(last[:2], (x, y))
            along = ((x - last[0]) / size, (y - last[1]) / size)
            arm = (-along[1], along[0])
            for side in (-.8, .8):
                pts = [(last[0] + (x - last[0]) * t + arm[0] * side, last[1] + (y - last[1]) * t + arm[1] * side,
                        last[2] + (z - last[2]) * t + 9.1 - 4 * t * (1 - t) * size * .025) for t in (0, .25, .5, .75, 1)]
                for a, b in zip(pts, pts[1:]):
                    k.beam(a, b, .03, (.02, .02, .022))
        k.beam((x - arm[0], y - arm[1], z + 9.1), (x + arm[0], y + arm[1], z + 9.1), .07, wood)
        k.beam((x, y, z + 7.6), (x + arm[0] * 1.8, y + arm[1] * 1.8, z + 8.1), .05, rgb("steel_dark", .5))
        heads.append((x + arm[0] * 1.9, y + arm[1] * 1.9, z + 8.0, color))
        last = (x, y, z)
    for x, y, z, color in heads:
        k.box(.75, .5, .16, x, y, z + .02, rgb("steel_dark", .4))
        k.box(.62, .42, .16, x, y, z - .14, (*color, 1.6), GLOW)
    k.build(materials, collection)
