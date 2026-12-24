"""Дальние огни меню и финала: вдоль дорог полосы, районы пятнами, между ними темнота (docs/art/city-scene.md).

Принятая карта этими огнями не пользуется: у неё прежний набор `lamps_map`.
"""
import math

import numpy as np

import relief as R

FROM = 1900             # ближе огни не меняются: там каждый фонарь виден сам
SODIUM, WHITE, COLD = (1.0, .58, .22), (1.0, .82, .58), (.70, .86, 1.0)


def district(x, y):
    """Насколько место застроено: 0 — парк, холм или промзона без света, 1 — плотный район."""
    big = R.smooth(R.noise(x + 90000, y + 90000, 1700, 21), .42, .62)
    return big * (.35 + .65 * R.smooth(R.noise(x + 90000, y + 90000, 420, 22), .30, .62))


def fade(far):
    """Чем дальше огонь, тем он слабее: у горизонта остаётся общее свечение, а не зерно."""
    return 1 / (1 + (np.maximum(far - FROM, 0) / 5200) ** 1.15)


def thin(x, y, far, rng):
    """Яркость уличных фонарей из данных за FROM: районы пятнами, немногие огни ярче прочих."""
    spread = np.exp(rng.normal(-.75, .75, len(x))).clip(.08, 2.2)
    power = (.03 + .97 * district(x, y) ** 1.5) * spread * fade(far)
    return np.where(far < FROM, 1.0, power)


def net(eye, toward, rng):
    """Город за краем данных: улицы линиями. Отдаёт (x, y, яркость, цвет, видимая толщина) для каждой."""
    look = math.atan2(toward[1] - eye[1], toward[0] - eye[0])
    out = []

    def street(far, length, step, power, color, thick, gate, spread):
        turn = look + rng.uniform(-.8, .8)
        # Два направления сетки: одни улицы уходят к горизонту, другие лежат поперёк взгляда.
        way = look + .22 + (0 if rng.random() < .6 else math.pi / 2) + rng.normal(0, spread)
        n = int(length / step)
        t = (np.arange(n) - n / 2) * step
        bend = np.cumsum(np.cumsum(rng.normal(0, .0012, n))) * step * .3
        x = eye[0] + math.cos(turn) * far + np.cos(way) * t - np.sin(way) * bend
        y = eye[1] + math.sin(turn) * far + np.sin(way) * t + np.cos(way) * bend
        built = district(x, y)
        level = power * fade(np.hypot(x - eye[0], y - eye[1])) * (built if gate else .4 + .6 * built)
        # Улицу перекрывают дома и деревья: полоса рваная, иначе вдали она похожа на провод.
        out.append((x, y, level * np.exp(rng.normal(-.3, .7, n)).clip(0, 1.8) * (rng.random(n) < .62), color, thick))

    for _ in range(80):
        street(4800 * (40000 / 4800) ** rng.random(), rng.uniform(2500, 8000), 60, rng.uniform(.6, 1.4), SODIUM, .00042, False, .10)
    for _ in range(1300):
        color = (SODIUM, WHITE, COLD)[rng.choice(3, p=(.72, .22, .06))]
        street(4500 * (30000 / 4500) ** rng.random(), rng.uniform(300, 1300), 45, rng.uniform(.12, .45), color, .00036, True, .06)
    return out
