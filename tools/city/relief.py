"""Рельеф, растры земли и мосты для build_scene.py. Чистый numpy, сцену не трогает.

Город зеркальный, как принятая карта: восток исходных данных здесь — минус x.
Холмы вылеплены по опорным точкам (HILLS), а не взяты из съёмки высот: город в игре выдуманный.
"""
import math

import numpy as np
from mathutils.kdtree import KDTree

LON0, LAT0 = -79.998, 40.442
KX, KY = 111320 * math.cos(math.radians(LAT0)), 110950
# Опорные высоты над рекой, метры: долгота, широта, высота, радиус влияния.
HILLS = [
    (-80.010, 40.4305, 95, 700), (-80.020, 40.4350, 95, 700), (-80.030, 40.4370, 100, 900), (-80.000, 40.4230, 110, 900),
    (-79.985, 40.4185, 105, 900), (-79.965, 40.4170, 100, 900), (-80.020, 40.4180, 90, 1500),
    (-79.979, 40.4470, 75, 700), (-79.965, 40.4480, 85, 800), (-79.950, 40.4450, 65, 1200),
    (-80.003, 40.4640, 100, 600), (-79.985, 40.4660, 95, 700), (-80.018, 40.4800, 130, 1500), (-80.035, 40.4680, 90, 1000),
    (-79.920, 40.4370, 100, 2000), (-79.940, 40.4900, 120, 2500), (-79.990, 40.5000, 140, 3000), (-80.060, 40.5000, 130, 3000),
    # Плоские места: центр, берега у стадионов, прибрежный район за рекой, полоса вдоль дальней реки.
    (-80.002, 40.4410, 6, 700), (-79.993, 40.4390, 14, 500), (-80.013, 40.4500, 8, 700), (-80.003, 40.4530, 10, 600),
    (-79.978, 40.4290, 6, 500), (-79.968, 40.4285, 6, 500), (-79.988, 40.4300, 6, 400), (-79.983, 40.4550, 6, 500),
    (-79.985, 40.4370, 22, 500),
]
DRY_EDGE, RISE = 35, 260          # у самой воды плоско, дальше берег поднимается
INNER = dict(x0=-4600.0, y0=-3800.0, step=2.0, n=4200)
OUTER = dict(x0=-24000.0, y0=-20000.0, step=12.0, n=4000)
DECK_Z = 14.0
NEAR = dict(x0=300.0, y0=-1700.0, step=0.5, n=2400)      # ближний берег в меню: видны тротуары и дворы


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def axis(lo, hi, dense_lo, dense_hi, step, grow=1.18):
    """Линии сетки: ровный мелкий шаг посередине, к краям всё крупнее."""
    mid = list(np.arange(dense_lo, dense_hi + step, step))
    right, left, s = [mid[-1]], [mid[0]], step
    while right[-1] < hi or left[-1] > lo:
        s = min(s * grow, 1500)
        right.append(right[-1] + s)
        left.append(left[-1] - s)
    return np.array(left[:0:-1] + mid + right[1:])


def raster(part, grid, value=1, target=None):
    """Заливает треугольники; координаты уже зеркальные."""
    n = grid["n"]
    out = np.zeros((n, n), np.uint8) if target is None else target
    v = (np.array(part["v"], np.float64) * (-1, 1) - (grid["x0"], grid["y0"])) / grid["step"]
    for tri in v[np.array(part["t"])]:
        lo = np.maximum(np.floor(tri.min(0)).astype(int), 0)
        hi = np.minimum(np.ceil(tri.max(0)).astype(int) + 1, n)
        if (hi <= lo).any():
            continue
        x, y = np.arange(lo[0], hi[0]) + 0.5, (np.arange(lo[1], hi[1]) + 0.5)[:, None]
        (ax, ay), (bx, by), (cx, cy) = tri
        d = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
        if abs(d) < 1e-9:
            continue
        u = ((bx - x) * (cy - y) - (by - y) * (cx - x)) / d
        w = ((cx - x) * (ay - y) - (cy - y) * (ax - x)) / d
        out[lo[1]:hi[1], lo[0]:hi[0]][(u >= -1e-6) & (w >= -1e-6) & (u + w <= 1 + 1e-6)] = value
    return out


def noise(x, y, scale, seed):
    """Гладкий шум: случайная сетка с мягкой интерполяцией."""
    grid = np.random.default_rng(seed).random((257, 257))
    u, v = x / scale % 256, y / scale % 256
    i, j = u.astype(int), v.astype(int)
    s, t = smooth(u - i, 0, 1), smooth(v - j, 0, 1)
    return (grid[j, i] * (1 - s) + grid[j, i + 1] * s) * (1 - t) + (grid[j + 1, i] * (1 - s) + grid[j + 1, i + 1] * s) * t


class Relief:
    def __init__(self, water_outer, water_inner):
        self.xs = axis(-60000, 60000, INNER["x0"], INNER["x0"] + INNER["step"] * INNER["n"], 40)
        self.ys = axis(-22000, 70000, INNER["y0"], INNER["y0"] + INNER["step"] * INNER["n"], 40)
        x, y = np.meshgrid(self.xs, self.ys)
        dist = self.water_distance(x, y, water_outer, water_inner)
        total, height = np.full(x.shape, 0.25), np.full(x.shape, 0.25) * (55 + 60 * noise(x, y, 2600, 5))
        for lon, lat, h, r in HILLS:
            w = np.exp(-(((x + (lon - LON0) * KX) ** 2 + (y - (lat - LAT0) * KY) ** 2) / (2 * (r * 0.75) ** 2))) * 4
            total, height = total + w, height + w * h
        height = height / total + (noise(x, y, 420, 6) - 0.5) * 22 * smooth(height / total, 25, 70)
        self.z = np.maximum(height, 3) * smooth(dist, DRY_EDGE, RISE)

    @staticmethod
    def water_distance(x, y, outer, inner):
        points = []
        for mask, grid, skip in ((outer, OUTER, 6), (inner, INNER, 12)):
            j, i = np.nonzero(mask[::skip, ::skip])
            points.append(np.stack([grid["x0"] + i * skip * grid["step"], grid["y0"] + j * skip * grid["step"]], 1))
        points = np.concatenate(points)
        tree = KDTree(len(points))
        for k, p in enumerate(points):
            tree.insert((p[0], p[1], 0), k)
        tree.balance()
        near = [tree.find((a, b, 0))[2] if abs(a) < 26000 and abs(b) < 29000 else 9999 for a, b in zip(x.flat, y.flat)]
        return np.array(near).reshape(x.shape)

    def at(self, x, y):
        """Высота по той же сетке, что и меш, иначе дома висят или тонут."""
        x, y = np.asarray(x, float), np.asarray(y, float)
        i = np.clip(np.searchsorted(self.xs, x) - 1, 0, len(self.xs) - 2)
        j = np.clip(np.searchsorted(self.ys, y) - 1, 0, len(self.ys) - 2)
        s = np.clip((x - self.xs[i]) / (self.xs[i + 1] - self.xs[i]), 0, 1)
        t = np.clip((y - self.ys[j]) / (self.ys[j + 1] - self.ys[j]), 0, 1)
        z = self.z
        return (z[j, i] * (1 - s) + z[j, i + 1] * s) * (1 - t) + (z[j + 1, i] * (1 - s) + z[j + 1, i + 1] * s) * t


def bridges(roads, water, min_length=110):
    """Мосты: связные куски дороги над глубокой водой. Отдаёт (центр, направление, длина над водой, ширина).

    Набережная местами заходит на воду и слипается с мостом, поэтому ось считается только по точкам дальше BANK от берега.
    """
    k, bank = 4, 22.0
    n, step = INNER["n"] // k * k, INNER["step"] * k

    def coarse(mask, how):
        return getattr(mask[:n, :n].reshape(n // k, k, n // k, k), how)(axis=(1, 3))

    wet = coarse(water, "min") > 0
    deep = wet.copy()
    for _ in range(round(bank / step)):
        deep[1:-1, 1:-1] = deep[1:-1, 1:-1] & deep[2:, 1:-1] & deep[:-2, 1:-1] & deep[1:-1, 2:] & deep[1:-1, :-2]
    left = set(zip(*np.nonzero(deep & (coarse(roads, "max") > 0))))
    found = []
    while left:
        stack, part = [left.pop()], []
        while stack:
            j, i = stack.pop()
            part.append((i, j))
            for dj in (-1, 0, 1):
                for di in (-1, 0, 1):
                    if (j + dj, i + di) in left:
                        left.remove((j + dj, i + di))
                        stack.append((j + dj, i + di))
        p = np.array(part, float) * step + (INNER["x0"] + step / 2, INNER["y0"] + step / 2)
        if len(p) < 12:
            continue
        c = p.mean(0)
        _, _, axes = np.linalg.svd(p - c, full_matrices=False)
        along, across = (p - c) @ axes[0], (p - c) @ axes[1]
        c, reach = c + axes[1] * np.median(across), [along.min(), along.max()]
        wide = len(p) * step * step / max(np.ptp(along), 1)
        # От глубокой воды доходим до берега.
        for m, way in ((0, -1), (1, 1)):
            for _ in range(80):
                i, j = ((c + axes[0] * reach[m] - (INNER["x0"], INNER["y0"])) / INNER["step"]).astype(int)
                if not (0 <= i < INNER["n"] and 0 <= j < INNER["n"]) or not water[j, i]:
                    break
                reach[m] += way * 2.0
        length = reach[1] - reach[0]
        if length > min_length and np.ptp(across) < length * 0.45:
            found.append((c + axes[0] * (reach[0] + reach[1]) / 2, axes[0], length, float(np.clip(wide, 12, 34))))
    return found


class Decks:
    """Полотно каждого моста вместе со съездами: ломаная по оси (x, y, z), от земли до земли."""

    STEP, FALL, REACH = 6.0, 0.05, 320.0

    def __init__(self, found, roads, relief):
        self.wide = [b[3] for b in found]
        self.paths = [self.follow(*b, roads, relief) for b in found]

    def follow(self, center, along, length, wide, roads, relief):
        ends = []
        for way in (-1, 1):
            here, turn = center + along * way * length / 2, math.atan2(along[1] * way, along[0] * way)
            line, run = [(*here, DECK_Z)], 0.0
            while run < self.REACH:
                # Съезд идёт по дороге из данных; где дорога теряется — прямо.
                def road(a):
                    seen = [here + np.array((math.cos(a), math.sin(a))) * t + np.array((-math.sin(a), math.cos(a))) * q
                            for t in (10, 18, 26, 34) for q in (-wide * .3, 0, wide * .3)]
                    cells = [((p - (INNER["x0"], INNER["y0"])) / INNER["step"]).astype(int) for p in seen]
                    return sum(bool(roads[j, i]) for i, j in cells if 0 <= i < INNER["n"] and 0 <= j < INNER["n"])
                turn = max((turn + math.radians(d) for d in (0, -3, 3, -6, 6)), key=lambda a: road(a) - abs(a - turn) * 4)
                here, run = here + np.array((math.cos(turn), math.sin(turn))) * self.STEP, run + self.STEP
                z, ground = DECK_Z - max(run - 12, 0) * self.FALL, float(relief.at(*here))
                if z <= ground + .15:
                    line.append((*here, ground + .15))
                    break
                line.append((*here, z))
            ends.append(line)
        n = max(2, round(length / 12))
        middle = [(*(center + along * length * (i / n - .5)), DECK_Z) for i in range(1, n)]
        return np.array(ends[0][::-1] + middle + ends[1])

    def at(self, x, y, margin=0.0):
        """Высота полотна над точками (nan — моста нет) и направление моста там."""
        x, y = np.asarray(x, float), np.asarray(y, float)
        z, way = np.full(x.shape, np.nan), np.zeros(x.shape + (2,))
        for path, wide in zip(self.paths, self.wide):
            half = wide / 2 + margin
            lo, hi = path[:, :2].min(0) - half, path[:, :2].max(0) + half
            near = np.nonzero((x > lo[0]) & (x < hi[0]) & (y > lo[1]) & (y < hi[1]))
            if not len(near[0]):
                continue
            px, py = x[near], y[near]
            best, height, side = np.full(px.shape, half), np.full(px.shape, np.nan), np.zeros(px.shape + (2,))
            for a, b in zip(path, path[1:]):
                v = b[:2] - a[:2]
                t = np.clip(((px - a[0]) * v[0] + (py - a[1]) * v[1]) / (v @ v), 0, 1)
                far = np.hypot(px - a[0] - v[0] * t, py - a[1] - v[1] * t)
                ok = far < best
                best[ok], height[ok], side[ok] = far[ok], (a[2] + (b[2] - a[2]) * t)[ok], v / np.linalg.norm(v)
            ok = ~np.isnan(height)
            into = tuple(k[ok] for k in near)
            z[into], way[into] = height[ok], side[ok]
        return z, way


def blur(image, radius):
    """Три прохода прямоугольного окна — почти гаусс; работает по каналам."""
    r = max(int(radius), 1)
    for _ in range(3):
        for ax in (0, 1):
            pad = np.pad(image, [(r + 1, r) if a == ax else (0, 0) for a in range(image.ndim)], mode="edge")
            c = np.cumsum(pad, axis=ax, dtype=np.float32 if image.max() < 1 else np.float64)
            size = image.shape[ax]
            hi, lo = np.take(c, range(2 * r + 1, 2 * r + 1 + size), ax), np.take(c, range(0, size), ax)
            image = ((hi - lo) / (2 * r + 1)).astype(np.float32)
    return image
