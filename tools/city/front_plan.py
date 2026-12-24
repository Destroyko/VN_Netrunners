"""Планировка ближнего берега: где стоят дома, въезды, заборы, деревья и столбы (docs/art/city-scene.md).

Данные карты грубее, чем видно в кадре: дома заходят на дорогу и друг в друга. Здесь каждый предмет занимает место на сетке
0,5 м вместе с крышей и верандой, и следующий ставится только на свободное. Порядок: дома, въезды с машинами, дорожки,
заборы, деревья. Сами модели строит front_row.py.
"""
import math
import random

import numpy as np

import relief as R

SHED = 40               # площадь, меньше которой это гараж или сарай, м²
FLAT_FROM = 260         # с этой площади крыша плоская: многоквартирный дом или школа
EAVES, PORCH, WALK = .6, 2.6, 1.5       # свес крыши, глубина веранды с навесом, тротуар
PATH, DRIVE = (118, 113, 106), (98, 96, 94)


def frame_of(ring):
    """Поворот дома по самой длинной стене."""
    a, b = max(zip(ring, ring[1:] + ring[:1]), key=lambda s: math.dist(*s))
    return math.atan2(b[1] - a[1], b[0] - a[0])


def rooms(ring, limit=3):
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
    while left and len(out) < limit:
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


def block(ring):
    """Большое здание — один прямоугольник той же площади: ломаный контур карты давал кривые парапеты."""
    p = np.array(ring)
    area = abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:] + ring[:1]))) / 2
    lo, hi = p.min(0), p.max(0)
    k = min(1.0, math.sqrt(area * 1.1 / np.prod(hi - lo)))
    mid, half = (lo + hi) / 2, (hi - lo) / 2 * k
    return [(*map(float, mid - half), *map(float, mid + half))]


def ring_of(b):
    ring = [(-x, y) for x, y in b["r"][0]]
    turn = sum(a[0] * q[1] - q[0] * a[1] for a, q in zip(ring, ring[1:] + ring[:1]))
    return ring if turn > 0 else ring[::-1]


def distance(mask, step, reach):
    """Сколько метров до пятна, не дальше reach."""
    out = np.where(mask, 0, reach).astype(np.float32)
    for k in range(1, int(reach / step)):
        # Крест и квадрат по очереди: вместе почти круг.
        wide = mask.copy()
        wide[1:] |= mask[:-1]
        wide[:-1] |= mask[1:]
        rows = wide.copy() if k % 2 else mask
        wide[:, 1:] |= rows[:, :-1]
        wide[:, :-1] |= rows[:, 1:]
        out[wide & ~mask] = k * step
        mask = wide
    return out


class Lot:
    """Участок одного дома. Оси дома: x вдоль улицы, улица со стороны −y."""

    def __init__(self, number, b):
        self.number, self.height, self.ring = number, b["h"], ring_of(b)
        self.x, self.y = map(float, np.mean(self.ring, axis=0))
        self.porch, self.scale = True, 1.0
        self.drive = self.car = self.parked = self.fence = self.path = None
        self.wood = False

    def face(self, quarter):
        self.turn = frame_of(self.ring) + quarter * math.pi / 2
        c, s = math.cos(self.turn), math.sin(self.turn)
        cx, cy = np.mean(self.ring, axis=0)
        local = [((x - cx) * c + (y - cy) * s, -(x - cx) * s + (y - cy) * c) for x, y in self.ring]
        self.boxes = rooms(local)
        area = sum((b[2] - b[0]) * (b[3] - b[1]) for b in self.boxes)
        self.shed, self.flat = len(self.boxes) == 1 and area < SHED, area > FLAT_FROM
        if self.flat:
            self.boxes = block(local)

    def resize(self, k):
        self.boxes = [tuple(v * k / self.scale for v in b) for b in self.boxes]
        self.scale = k

    def spot(self, x, y):
        c, s = math.cos(self.turn), math.sin(self.turn)
        return self.x + x * c - y * s, self.y + x * s + y * c

    def door(self):
        x0, _, x1, _ = self.boxes[0]
        return x0 + (x1 - x0) * (.3 if self.number % 2 else .5)

    def porch_span(self, wide=7.5):
        """Середина и ширина веранды: дверь всегда под навесом."""
        x0, _, x1, _ = self.boxes[0]
        wide = min(x1 - x0, wide)
        return max(x0 + wide / 2, min(x1 - wide / 2, self.door())), wide

    def parts(self):
        """Что дом накрывает сверху: крылья со свесами и веранда со ступенями."""
        out = [(a - EAVES, b - EAVES, c + EAVES, d + EAVES) for a, b, c, d in self.boxes]
        if not self.shed:
            x, wide = self.porch_span()
            y0 = self.boxes[0][1]
            if self.porch and not self.flat:
                out += [(x - wide / 2 - .4, y0 - PORCH, x + wide / 2 + .4, y0), (x - .8, y0 - 3.5, x + .8, y0)]
            else:
                out.append((self.door() - 1, y0 - 1.3, self.door() + 1, y0))
        return out


class Plan:
    def __init__(self, city, picked, near_kind, near_water, inner_kind):
        self.grid, self.n = R.NEAR, R.NEAR["n"]
        self.road = near_kind == 2
        self.to_road = distance(self.road, self.grid["step"], 12)
        self.inner_road = distance(inner_kind == 2, R.INNER["step"], 12)
        self.closed = (self.to_road < WALK) | (near_water > 0)
        self.busy = np.zeros((self.n, self.n), np.uint8)        # дома: сколько крыш над клеткой
        self.used = np.zeros((self.n, self.n), bool)            # въезды, машины, заборы
        self.paint = []                                         # (клетки, цвет) — дорожки прямо на земле
        chosen = set(picked)
        for k, b in enumerate(city["buildings"]):
            x, y = -b["r"][0][0][0], b["r"][0][0][1]
            if k not in chosen and self.inside(x, y):
                self.busy[self.cells(ring_of(b))] += 1
        self.lots, self.moved, self.dropped = [], 0, []
        for k in picked:
            lot = Lot(k, city["buildings"][k])
            lot.face(0)
            if lot.boxes:
                self.look_at_street(lot)
                self.lots.append(lot)
        self.settle()
        for lot in self.lots:
            self.park(lot)
        for lot in self.lots:
            self.enclose(lot)
        self.to_house = distance(self.busy > 0, self.grid["step"], 8)
        self.to_yard = distance(self.used, self.grid["step"], 4)

    # --- сетка ---
    def inside(self, x, y, edge=0):
        g = self.grid
        return edge <= (x - g["x0"]) / g["step"] < self.n - edge and edge <= (y - g["y0"]) / g["step"] < self.n - edge

    def cell(self, x, y):
        g = self.grid
        return int((y - g["y0"]) / g["step"]), int((x - g["x0"]) / g["step"])

    def cells(self, ring):
        """Клетки многоугольника, заданного в осях города."""
        g = self.grid
        p = (np.asarray(ring, float) - (g["x0"], g["y0"])) / g["step"]
        lo = np.clip(np.floor(p.min(0)).astype(int), 0, self.n)
        hi = np.clip(np.ceil(p.max(0)).astype(int) + 1, 0, self.n)
        x, y = np.arange(lo[0], hi[0]) + .5, (np.arange(lo[1], hi[1]) + .5)[:, None]
        hit = np.zeros((len(y), len(x)), bool)
        for a, b in zip(p, np.roll(p, -1, 0)):
            if a[1] != b[1]:
                hit ^= ((a[1] > y) != (b[1] > y)) & (x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0])
        j, i = np.nonzero(hit)
        return j + lo[1], i + lo[0]

    def box(self, lot, x0, y0, x1, y1):
        return self.cells([lot.spot(*p) for p in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))])

    def roof(self, lot):
        """Клетки под всем домом, каждая один раз."""
        flat = np.unique(np.concatenate([j * self.n + i for j, i in (self.box(lot, *p) for p in lot.parts())]))
        return flat // self.n, flat % self.n

    # --- дома ---
    def look_at_street(self, lot):
        """Фасад — к ближайшей улице: от каждой стены идём наружу, пока не встретим дорогу."""
        def far(q):
            a = lot.turn + q * math.pi / 2 - math.pi / 2
            for t in np.arange(3, 60, .5):
                x, y = lot.x + math.cos(a) * t, lot.y + math.sin(a) * t
                if self.inside(x, y) and self.road[self.cell(x, y)]:
                    return t
            return 99
        lot.face(min(range(4), key=far))

    def settle(self):
        """Разводит дома: сдвиг до 14 м, потом без веранды, потом меньше; кому места нет — убираем."""
        for lot in self.lots:
            lot.roofed = self.roof(lot)
            self.busy[lot.roofed] += 1
        steps = np.arange(-28, 29)
        dj, di = (v.ravel() for v in np.meshgrid(steps, steps, indexing="ij"))
        size = np.hypot(dj, di)
        order = np.argsort(size, kind="stable")
        order = order[size[order] <= 28]
        dj, di = dj[order], di[order]
        ways = [(True, 1), (False, 1), (False, .9), (False, .8), (False, .7)]
        for stage in range(3):
            # Маленький дом уступает большому: сдвинуть сарай незаметнее, чем школу.
            for lot in sorted(self.lots, key=lambda l: len(l.roofed[0])):
                self.busy[lot.roofed] -= 1
                bad = self.closed | (self.busy > 0)
                if bad[lot.roofed].any():
                    for porch, k in ways[:(1, 2, 5)[stage]]:
                        lot.porch = porch
                        lot.resize(k)
                        j, i = self.roof(lot)
                        ok = (j.min() + dj >= 0) & (i.min() + di >= 0) & (j.max() + dj < self.n) & (i.max() + di < self.n)
                        found = None
                        for part in np.array_split(np.nonzero(ok)[0], 12):
                            free = ~bad[j + dj[part][:, None], i + di[part][:, None]].any(axis=1)
                            if free.any():
                                found = part[np.argmax(free)]
                                break
                        if found is not None:
                            lot.x += di[found] * self.grid["step"]
                            lot.y += dj[found] * self.grid["step"]
                            self.moved += 1
                            break
                    else:
                        if stage == 2:
                            self.dropped.append(lot)
                            continue
                        lot.porch = True
                        lot.resize(1)
                    lot.roofed = self.roof(lot)
                self.busy[lot.roofed] += 1
            self.lots = [l for l in self.lots if l not in self.dropped]

    # --- двор ---
    def to_curb(self, lot, x, y, limit=16):
        """Сколько метров от точки фасада до дороги, если путь свободен."""
        for t in np.arange(0, limit, .5):
            at = lot.spot(x, y - t)
            if not self.inside(*at):
                return None
            c = self.cell(*at)
            if self.road[c]:
                return t
            if t > 1 and (self.busy[c] or self.used[c]):
                return None
        return None

    def park(self, lot):
        """Дорожка к двери, въезд сбоку от дома и машина: на въезде или у бордюра."""
        if lot.shed:
            return
        rng = random.Random(lot.number + 7000)
        x0, x1 = min(b[0] for b in lot.boxes), max(b[2] for b in lot.boxes)
        y0 = lot.boxes[0][1]
        front = y0 - (3.5 if lot.porch and not lot.flat else 1.3)
        run = self.to_curb(lot, lot.door(), front - .5)
        if run is not None:
            self.paint.append((self.box(lot, lot.door() - .6, front - run - .5, lot.door() + .6, front + .5), PATH))
        sides = [x0 - EAVES - 1.6, x1 + EAVES + 1.6]
        rng.shuffle(sides)
        for side in sides:
            run = self.to_curb(lot, side, y0 + 1)
            if run is None or run < 5.5:
                continue
            strip = self.box(lot, side - 1.4, y0 + 1 - run, side + 1.4, y0 + 3.4)
            inner = ~self.road[strip]
            strip = strip[0][inner], strip[1][inner]
            if self.busy[strip].any() or self.used[strip].any():
                continue
            self.used[strip] = True
            self.paint.append((strip, DRIVE))
            lot.drive = side
            if rng.random() < .7:
                lot.car = (side, y0 + .9 - rng.uniform(0, max(0, run - 6)), rng.choice((1, -1)) * math.pi / 2)
            break
        for _ in range(3):
            x = rng.uniform(x0 - 2, x1 + 2)
            if rng.random() < .5 and self.curbside(lot, x, y0):
                break

    def curbside(self, lot, x, y0):
        """Машина у бордюра: стоит вдоль него, а рядом остаётся проезд."""
        ends = []
        for u in (x - 2.3, x + 2.3):
            t = next((t for t in np.arange(0, 22, .25) if self.inside(*lot.spot(u, y0 - t))
                      and self.road[self.cell(*lot.spot(u, y0 - t))]), None)
            if t is None:
                return False
            ends.append(t)
        if abs(ends[0] - ends[1]) > .9:
            return False
        y = y0 - max(ends) - 1.25
        car = self.box(lot, x - 2.5, y - 1, x + 2.5, y + 1)
        lane = self.box(lot, x - 3, y - 4.2, x + 3, y - 1)
        if not self.road[car].all() or not self.road[lane].all() or self.used[car].any() or self.used[lane].any():
            return False
        self.used[car] = True
        lot.parked = (x, y, math.atan2(ends[0] - ends[1], 4.6))
        return True

    def enclose(self, lot):
        """Забор заднего двора: от стены до стены вокруг пустого места. Машины и въезды остаются снаружи."""
        rng = random.Random(lot.number + 9000)
        if lot.shed or lot.flat or rng.random() > .72:
            return
        left, right = min(lot.boxes, key=lambda b: b[0]), max(lot.boxes, key=lambda b: b[2])
        back = max(b[3] for b in lot.boxes)
        for deep in (10, 8, 6, 4.5):
            for side in (3.5, 2, 1):
                a, b, c = left[0] - side, right[2] + side, back + deep
                yards = (a, left[3] - .6, left[0] - .7, c), (right[2] + .7, right[3] - .6, b, c), (a, back + .8, b, c)
                spots = [self.box(lot, u0 - .4 * (u0 == a), v0 - .4, u1 + .4 * (u1 == b), v1 + .4) for u0, v0, u1, v1 in yards]
                if any(self.closed[s].any() or self.used[s].any() for s in spots):
                    continue
                self.busy[lot.roofed] -= 1
                clash = any(self.busy[s].any() for s in spots)
                self.busy[lot.roofed] += 1
                if clash:
                    continue
                lot.fence = [(left[0], left[3] - .5), (a, left[3] - .5), (a, c), (b, c), (b, right[3] - .5), (right[2], right[3] - .5)]
                lot.wood = rng.random() < .55
                for (px, py), (qx, qy) in zip(lot.fence, lot.fence[1:]):
                    strip = self.box(lot, min(px, qx) - .4, min(py, qy) - .4, max(px, qx) + .4, max(py, qy) + .4)
                    self.used[strip] = True
                return

    # --- деревья и столбы ---
    def tree(self, x, y, reach, bush=False):
        """Место дерева с кроной радиуса reach: рядом с заданным, но не над дорогой и не в доме. None — места нет."""
        def good(u, v):
            if not self.inside(u, v, 2):
                i, j = (int((a - R.INNER[k]) / R.INNER["step"]) for a, k in ((u, "x0"), (v, "y0")))
                return self.inner_road[j, i] >= min(reach + 1.5, 11)
            c = self.cell(u, v)
            return self.to_road[c] >= min(reach + (.8 if bush else 2), 11) and self.to_house[c] >= min(reach + .3, 7) \
                and self.to_yard[c] >= (.6 if bush else 1.5)
        for r in (0, 1.5, 3, 4.5, 6, 8):
            for k in range(1 if r == 0 else 12):
                a = k * math.tau / 12
                u, v = x + math.cos(a) * r, y + math.sin(a) * r
                if good(u, v):
                    return u, v
        return None

    def pole(self, x, y, last):
        """Столб — за бордюр, по возможности на ту же сторону, что предыдущий: провода идут вдоль улицы."""
        best = None
        for r in np.arange(0, 14, .5):
            for k in range(1 if r == 0 else 16):
                a = k * math.tau / 16
                dx, dy = math.cos(a) * r, math.sin(a) * r
                if not self.inside(x + dx, y + dy, 2):
                    continue
                c = self.cell(x + dx, y + dy)
                if .5 <= self.to_road[c] and not self.busy[c] and not self.used[c]:
                    cost = r + .6 * math.dist((dx, dy), last)
                    if best is None or cost < best[0]:
                        best = (cost, dx, dy)
            if best and r > best[0]:
                break
        return best[1:] if best else None

    def color(self, base):
        """Дорожки и въезды — краской на земле: отдельные плиты не ловили свет фонарей и казались просветом под домом."""
        for (j, i), tone in self.paint:
            ok = ~self.road[j, i]
            base[j[ok], i[ok]] = tone
        return base

    def outline(self):
        """Контуры домов по новым местам: по ним render_layers.py гасит дом целиком. Пустой контур — дома нет."""
        out = {str(lot.number): [] for lot in self.dropped}
        for lot in self.lots:
            x0, y0 = (min(b[k] for b in lot.parts()) for k in (0, 1))
            x1, y1 = (max(b[k] for b in lot.parts()) for k in (2, 3))
            out[str(lot.number)] = [lot.spot(*p) for p in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
        return out
