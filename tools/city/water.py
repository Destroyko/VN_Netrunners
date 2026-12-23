"""Отражения огней на ряби — по геометрии, а не размазыванием картинки вниз.

Точка воды блестит, если волна в ней наклонена так, чтобы отбросить огонь в камеру. Чем больше нужный наклон
против обычной ряби, тем слабее блик. Отсюда всё само: дорожка тянется к зрителю, у высокой башни она длинная,
у фонаря — несколько метров у берега, а в стороне от огней вода тёмная.
"""
import gzip
import json
from pathlib import Path

import numpy as np

from atmosphere import cloud_tile, sample, smooth

HERE = Path(__file__).parent
# Средний наклон ряби на реке в слабый ветер. Больше — дорожки длиннее, шире и бледнее.
SLOPE = 0.085
TOWER_FROM_H, TOWER_LEVELS = 45, (0.45, 0.7, 0.93)
TOWER_REACH = 1300
TOWER_GAIN, LAMP_GAIN = 2.4, 0.5
LAMP_Z = 9
LAMP_STEPS = np.linspace(8, 52, 12)


def project(camera, points):
    """Точки города -> доли кадра и расстояние."""
    local = (points - np.array(camera["location"])) @ np.array(camera["rotation"])
    ahead = np.maximum(-local[:, 2], 1e-3)
    k = camera["lens"] / camera["sensor"]
    u = local[:, 0] / ahead * k + 0.5
    v = 0.5 - local[:, 1] / ahead * k * 16 / 9
    return u, v, np.linalg.norm(local, axis=1)


def glint(px, py, source, eye):
    """Доля света источника, которую рябь в точках (px, py) отбрасывает в камеру."""
    to_light = np.stack([source[0] - px, source[1] - py, np.full_like(px, source[2])], axis=1)
    to_eye = np.stack([eye[0] - px, eye[1] - py, np.full_like(px, eye[2])], axis=1)
    r = np.linalg.norm(to_light, axis=1, keepdims=True)
    half = to_light / r + to_eye / np.linalg.norm(to_eye, axis=1, keepdims=True)
    slope2 = (half[:, 0] ** 2 + half[:, 1] ** 2) / half[:, 2] ** 2
    return np.exp(-slope2 / (2 * SLOPE ** 2)) * (120 / np.maximum(r[:, 0], 60)) ** 2


class Water:
    def __init__(self, air, mask):
        self.air, self.mask = air, mask
        with gzip.open(HERE / "city.json.gz", "rt", encoding="utf-8") as f:
            city = json.load(f)
        self.towers = [(np.mean(b["r"][0], axis=0), b["h"], b["d"]) for b in city["buildings"] if b["h"] >= TOWER_FROM_H]
        self.lamps = np.array(city["lamps"], np.float32)
        self.rows, self.cols = np.nonzero(mask)
        self.px, self.py = air.x[mask].astype(np.float32), air.y[mask].astype(np.float32)
        # Рябь рвёт дорожку на куски: мелкая — на штрихи, крупная — на пятна ветра.
        fine = sample(cloud_tile(21), self.px, self.py, 300)
        gusts = sample(cloud_tile(22), self.px, self.py, 2600)
        self.broken = smooth(fine, 0.34, 0.66) * (0.45 + 0.9 * gusts)

    def ripples(self):
        """Пятна ветра на тёмной воде: без них река читается ровной заливкой."""
        shade = np.ones(self.mask.shape, np.float32)
        patches = 0.6 * sample(cloud_tile(23), self.px, self.py, 1500) + 0.4 * sample(cloud_tile(21), self.px, self.py, 380)
        shade[self.rows, self.cols] = 0.7 + 0.6 * patches
        return shade[..., None]

    def reflections(self, district, windows, lamp_color):
        """Слой отражений одного квартала (-1 — остальной город); цвет берётся у самих огней в кадре."""
        h, w = self.mask.shape
        found = np.zeros((len(self.px), 3), np.float32)
        camera = self.air.camera
        eye = np.array(camera["location"])
        for (x, y), height, own in self.towers:
            if own != district:
                continue
            near = np.nonzero((self.px - x) ** 2 + (self.py - y) ** 2 < TOWER_REACH ** 2)[0]
            if not len(near):
                continue
            for level in TOWER_LEVELS:
                source = np.array([x, y, height * level])
                u, v, _ = project(camera, source[None])
                col, row = int(u[0] * w), int(v[0] * h)
                patch = windows[max(row - 5, 0):row + 6, max(col - 6, 0):col + 7]
                if patch.size:
                    color = patch.mean(axis=(0, 1))
                    found[near] += glint(self.px[near], self.py[near], source, eye)[:, None] * color
        light = np.zeros((h, w, 3), np.float32)
        light[self.rows, self.cols] = found * self.broken[:, None] * TOWER_GAIN
        self.add_lamps(light, self.lamps[self.lamps[:, 2] == district], lamp_color, eye)
        return light

    def add_lamps(self, light, lamps, color, eye):
        h, w = self.mask.shape
        toward = eye[:2] - lamps[:, :2]
        toward /= np.linalg.norm(toward, axis=1, keepdims=True)
        for step in LAMP_STEPS:
            spot = lamps[:, :2] + toward * step
            points = np.column_stack([spot, np.zeros(len(spot))])
            u, v, _ = project(self.air.camera, points)
            ok = (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
            col, row = (u[ok] * w).astype(int), (v[ok] * h).astype(int)
            wet = self.mask[row, col]
            need = (np.arctan2(LAMP_Z, step) - np.arctan2(eye[2], 4300)) / 2
            power = np.exp(-need ** 2 / (2 * SLOPE ** 2)) * LAMP_GAIN
            np.add.at(light, (row[wet], col[wet]), np.array(color, np.float32) * power)
