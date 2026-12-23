"""Туман по краям города, низкая дымка и облака — общее для compose_city.py и compose_night.py.

Плотность считается в координатах города, а не кадра: дымка лежит на земле в перспективе, башни из неё торчат.
"""
import json

import numpy as np
from PIL import Image, ImageFilter

# Границы данных (метры от origin): за ними пустая земля, поэтому туман съедает город раньше края.
EDGE = dict(west=-3130, east=4480, south=-2990, north=3650)
EDGE_WIDTH = 1500
CITY_CENTER = np.array([420.0, 300.0])
MIST_HEIGHT = 45
CLOUD_Z = 650
# Доля дымки, которая остаётся над кварталами: их надо видеть и под наведением.
MIST_OVER_DISTRICT, CLOUDS_OVER_DISTRICT = 0.35, 0.12
FAR = 60000


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def cloud_tile(seed, size=512):
    """Бесшовный шум: сумма октав, каждая — растянутая случайная сетка с заворотом краёв."""
    rng = np.random.default_rng(seed)
    total = np.zeros((size, size), np.float32)
    for cells, weight in ((4, 1.0), (8, 0.5), (16, 0.27), (32, 0.14), (64, 0.07)):
        grid = rng.random((cells, cells)).astype(np.float32)
        at = np.arange(size) * cells / size
        i, t = at.astype(int), at % 1
        t = t * t * (3 - 2 * t)
        j = (i + 1) % cells
        rows = grid[i] * (1 - t)[:, None] + grid[j] * t[:, None]
        total += weight * (rows[:, i] * (1 - t) + rows[:, j] * t)
    return (total - total.min()) / (total.max() - total.min())


def sample(tile, x, y, scale):
    """Билинейная выборка из бесшовного шума; scale — метров на один повтор."""
    n = len(tile)
    u, v = (x / scale % 1) * n, (y / scale % 1) * n
    i, j = u.astype(int) % n, v.astype(int) % n
    s, t = u % 1, v % 1
    i1, j1 = (i + 1) % n, (j + 1) % n
    return (tile[j, i] * (1 - s) + tile[j, i1] * s) * (1 - t) + (tile[j1, i] * (1 - s) + tile[j1, i1] * s) * t


def rays(camera, h, w):
    u, v = np.meshgrid((np.arange(w) + 0.5) / w - 0.5, 0.5 - (np.arange(h) + 0.5) / h)
    k = camera["sensor"] / camera["lens"]
    local = np.stack([u * k, v * k * h / w, -np.ones_like(u)], axis=-1)
    local /= np.linalg.norm(local, axis=-1, keepdims=True)
    return (local @ np.array(camera["rotation"]).T).astype(np.float32)


def soft_mask(mask, radius=12):
    """Кварталы с мягким краем, чтобы дырка в дымке не читалась контуром."""
    image = Image.fromarray(((mask > 0) * 255).astype(np.uint8))
    return np.asarray(image.filter(ImageFilter.GaussianBlur(radius))).astype(np.float32) / 255


class Atmosphere:
    """edge — туман по краям (0..1), mist и clouds — непрозрачность двух подвижных слоёв."""

    def __init__(self, camera_path, depth, mask, drift=0.0):
        camera = json.loads(camera_path.read_text(encoding="utf-8"))
        h, w = depth.shape
        origin = np.array(camera["location"], np.float32)
        direction = rays(camera, h, w)
        dist = np.where(depth <= 0, FAR, depth)
        x, y, z = (origin[i] + direction[..., i] * dist for i in range(3))
        big, small = cloud_tile(11), cloud_tile(12)
        districts = soft_mask(mask)
        self.camera, self.x, self.y = camera, x, y

        # Расстояние до края данных, изломанное шумом: прямая граница превращается в клочья.
        ragged = (sample(big, x, y, 5200) - 0.5) * 1500
        inside = [x - EDGE["west"], EDGE["east"] - x, y - EDGE["south"], EDGE["north"] - y]
        cover = np.ones_like(x)
        for gap in inside:
            cover = cover * smooth(gap + ragged, 150, EDGE_WIDTH)
        self.edge = (1 - cover) * (1 - 0.7 * districts)

        noise = 0.6 * sample(big, x + drift, y, 4200) + 0.4 * sample(small, x - drift * 0.5, y, 1700)
        ground = np.exp(-np.clip(z, 0, None) / MIST_HEIGHT)
        # Вдали луч скользит вдоль земли, и шум сжимается в полосы: там хватает краевого тумана.
        near = 1 - smooth(dist, 6500, 9500)
        self.mist = smooth(noise, 0.40, 0.72) * ground * near * 0.62 * (1 - (1 - MIST_OVER_DISTRICT) * districts)

        # Облака висят между камерой и городом: пересечение луча с плоскостью на высоте CLOUD_Z.
        down = np.minimum(direction[..., 2], -1e-4)
        reach = (CLOUD_Z - origin[2]) / down
        cx, cy = origin[0] + direction[..., 0] * reach, origin[1] + direction[..., 1] * reach
        noise = 0.65 * sample(big, cx + drift * 2, cy, 5600) + 0.35 * sample(small, cx + drift * 2, cy, 2100)
        away = np.hypot(cx - CITY_CENTER[0], cy - CITY_CENTER[1])
        self.clouds = (smooth(noise, 0.46, 0.76) * smooth(away, 1500, 3000) * (1 - smooth(reach, 5500, 9000))
                       * (reach < dist) * 0.72 * (1 - (1 - CLOUDS_OVER_DISTRICT) * districts))


def over(image, color, alpha):
    a = alpha[..., None]
    return image * (1 - a) + np.asarray(color, np.float32) * a
