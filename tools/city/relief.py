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
    """Мосты: связные куски дороги над водой. Отдаёт (центр, направление, длина, ширина)."""
    k = 4
    n = INNER["n"] // k * k
    both = (roads[:n, :n] & water[:n, :n]).reshape(n // k, k, n // k, k).max(axis=(1, 3))
    left = set(zip(*np.nonzero(both)))
    found, step = [], INNER["step"] * k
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
        length = np.ptp(along)
        wide = len(p) * step * step / max(length, 1)
        if length > min_length and np.ptp(across) < length * 0.45:
            c = c + axes[0] * (along.max() + along.min()) / 2
            found.append((c, axes[0], length, float(np.clip(wide, 12, 34))))
    return found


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
