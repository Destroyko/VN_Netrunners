"""Обложки книг инвентаря (docs/art/items.md): цвет и технический рисунок у каждой книги свой.

Рисунок — плоские фигуры слоями, снизу вверх: (контур, краска). Координаты от −1 до 1, центр рисунка — ноль.
Краски: ink — основная, acc — акцент, bg — цвет обложки (вырез), dark — тёмный экран.
Линии толще 0,1 и мало частей: в ячейке рисунок шириной около 20 точек.
Новая обложка: функция рисунка и строка в COVERS.
"""

import math


def rect(w, h, x=0.0, z=0.0, turn=0.0):
    a = math.radians(turn)
    return [(x + px * math.cos(a) - pz * math.sin(a), z + px * math.sin(a) + pz * math.cos(a))
            for px, pz in ((w / 2, h / 2), (-w / 2, h / 2), (-w / 2, -h / 2), (w / 2, -h / 2))]


def disc(r, x=0.0, z=0.0, n=36):
    return [(x + r * math.cos(2 * math.pi * i / n), z + r * math.sin(2 * math.pi * i / n)) for i in range(n)]


def line(a, b, w=0.12):
    dx, dz = b[0] - a[0], b[1] - a[1]
    return rect(math.hypot(dx, dz), w, (a[0] + b[0]) / 2, (a[1] + b[1]) / 2, math.degrees(math.atan2(dz, dx)))


def network():
    pts = [(-0.85, 0.25), (0.0, 0.85), (0.85, 0.2), (0.5, -0.75), (-0.5, -0.75)]
    out = [(line(pts[i], pts[(i + 1) % 5]), "ink") for i in range(5)]
    out += [(line((0, 0), pts[i]), "ink") for i in (0, 1, 3)]
    out += [(disc(0.19, *p), "acc" if i in (1, 3) else "ink") for i, p in enumerate(pts)]
    return out + [(disc(0.28), "acc")]


def monitor():
    return [(rect(0.32, 0.4, 0, -0.62), "ink"), (rect(1.0, 0.18, 0, -0.84), "ink"),
            (rect(2.0, 1.45, 0, 0.2), "ink"), (rect(1.68, 1.13, 0, 0.2), "dark"),
            (line((-0.60, 0.50), (-0.26, 0.22), 0.15), "acc"), (line((-0.60, -0.06), (-0.26, 0.22), 0.15), "acc"),
            (rect(0.52, 0.14, 0.24, -0.06), "acc")]


def chip():
    out = []
    for k in (-0.42, 0.0, 0.42):
        out += [(rect(1.9, 0.15, 0, k), "ink"), (rect(0.15, 1.9, k, 0), "ink")]
    return out + [(rect(1.36, 1.36), "ink"), (rect(1.08, 1.08), "bg"), (rect(0.60, 0.60), "acc")]


def server():
    out = []
    for z in (0.66, 0.0, -0.66):
        out += [(rect(1.9, 0.54, 0, z), "ink"), (disc(0.12, -0.66, z), "acc"), (rect(0.80, 0.12, 0.36, z), "bg")]
    return out


def flow():
    return [(line((0, 0.7), (0, 0)), "ink"), (line((-0.62, 0), (0.62, 0)), "ink"),
            (line((-0.62, 0.06), (-0.62, -0.7)), "ink"), (line((0.62, 0.06), (0.62, -0.7)), "ink"),
            (rect(1.1, 0.38, 0, 0.76), "ink"), (rect(0.62, 0.62, 0, 0.02, 45), "acc"),
            (rect(0.74, 0.38, -0.62, -0.74), "ink"), (rect(0.74, 0.38, 0.62, -0.74), "ink")]


def key():
    out = [(rect(1.3, 0.2, 0.30, 0.34), "ink"), (rect(0.17, 0.42, 0.86, 0.14), "ink"),
           (rect(0.17, 0.34, 0.52, 0.18), "ink"), (disc(0.48, -0.50, 0.34), "ink"), (disc(0.22, -0.50, 0.34), "bg")]
    return out + [(disc(0.15, x, -0.66), "acc") for x in (-0.72, -0.24, 0.24, 0.72)]      # точки пароля


def matrix():
    path = {(0, 1), (1, 1), (1, 2), (2, 2), (2, 3), (3, 3)}
    return [(rect(0.40, 0.40, -0.78 + 0.52 * i, -0.78 + 0.52 * j), "acc" if (i, j) in path else "ink")
            for i in range(4) for j in range(4)]


def steps():
    out = [(rect(0.49, 0.36 + 0.36 * i, -0.72 + 0.48 * i, -0.90 + (0.36 + 0.36 * i) / 2), "ink") for i in range(4)]
    return out + [(line((-0.80, 0.0), (-0.05, 0.62), 0.17), "acc"),
                  ([(0.26, 0.90), (-0.30, 0.74), (0.04, 0.32)], "acc")]


def wipe():
    out = [(rect(1.36, 1.86, -0.14, 0), "ink")]
    out += [(rect(w, 0.12, -0.66 + w / 2, z), "bg") for w, z in ((0.96, 0.62), (0.72, 0.32), (0.44, 0.02))]
    return out + [(rect(1.02, 0.60, 0.42, -0.42, 40), "bg"), (rect(0.86, 0.44, 0.42, -0.42, 40), "acc"),
                  (rect(0.24, 0.44, 0.18, -0.62, 40), "dark")]          # ластик стирает строки журнала


def radar():
    out = []
    for r in (0.96, 0.62, 0.28):
        out += [(disc(r, n=48), "ink"), (disc(r - 0.11, n=48), "bg")]
    wedge = [(0.0, 0.0)] + [(0.90 * math.cos(math.radians(a)), 0.90 * math.sin(math.radians(a)))
                            for a in range(30, 81, 5)]
    return out + [(wedge, "acc"), (disc(0.13, -0.45, 0.12), "acc"), (disc(0.13, 0.30, -0.48), "acc")]


# обложка, основная краска, акцент, рисунок. Соседние по списку цвета далеко друг от друга
COVERS = {
    # общие книги
    "network": ("blue_mid", "cream", "orange_light", network),
    "monitor": ("orange_dark", "cream", "lime_light", monitor),
    "chip": ("green_mid", "cream", "yellow_vivid", chip),
    "server": ("magenta_dark", "cream", "teal_vivid", server),
    "flow": ("teal_dark", "cream", "orange_mid", flow),
    # книги программ
    "passhound": ("yellow_mid", "brown_deep", "red_dark", key),
    "gridrunner": ("violet_mid", "cream", "yellow_vivid", matrix),
    "rootstep": ("red_mid", "cream", "yellow_vivid", steps),
    "logwipe": ("sand_mid", "blue_dark", "red_mid", wipe),
    "deepscan": ("blue_deep", "teal_light", "lime_vivid", radar),
}
