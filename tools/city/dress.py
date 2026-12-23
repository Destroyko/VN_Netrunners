"""Дома центра на настоящих контурах карты: из пятна и высоты — дом с объёмом.

Место, пятно и высоту задаёт city.json.gz, здесь только архитектура: цоколь, рёбра, ниши, техэтажи, уступы,
карнизы, крыша. Вид выбирается по высоте и площади, у самых высоких — задан в HEROES. Город зеркальный, как в сцене.

build_center() вызывает build_models.py; каждый дом — объект city_b_<номер в city["buildings"]>.
"""
import gzip
import json
import math
import random

import houses
import ring_shapes as S
from building_kit import HERE, Kit, Style, rgb
from city_materials import FACADE, GLOW, SOLID

FLOOR = 4.0
WARM, COLD = (1.0, 0.70, 0.36), (0.60, 0.82, 1.0)
# Камень, кирпич, металл: приглушённые цвета палитры, k — светлее или темнее.
STONE = (("sand_dark", 0.62), ("cream", 0.46), ("sand_mid", 0.5), ("grey", 0.62), ("brown_light", 0.42), ("silver", 0.42))
BRICK = (("red_dark", 0.62), ("brown_dark", 0.7), ("orange_dark", 0.5), ("brown_mid", 0.5), ("sand_dark", 0.5))
METAL = (("steel_dark", 0.8), ("graphite", 0.8), ("silver", 0.5), ("steel_mid", 0.7), ("brown_deep", 0.9), ("grey", 0.5))
GLASS = (("blue_deep", 1.0), ("teal_dark", 0.5), ("steel_dark", 0.6), ("blue_dark", 0.6))


class House(Kit):
    """Kit с приёмами фасада. Высота окон считается от земли, поэтому этажи ярусов совпадают."""

    def shaft(self, ring, z0, z1, style):
        """Стены с окнами; клетки идут по кругу сквозь углы — горящий этаж огибает дом."""
        u = 0.0
        for a, b, size, _, _ in S.edges(ring):
            cols = max(1, round(size / style.step))
            v0, v1 = z0 / style.floor, z1 / style.floor
            self.face([(*a, z0), (*b, z0), (*b, z1), (*a, z1)], FACADE, style.tone,
                      [(u, v0), (u + cols, v0), (u + cols, v1), (u, v1)], style.win)
            u += cols

    def plain(self, ring, z0, z1, color, mat=SOLID):
        self.rim(ring, z0, z1 - z0, color, mat)

    def ribs(self, ring, z0, z1, step, wide, deep, color, power=1.0):
        """Вертикальные рёбра по стенам и углам: от них на фасаде тени, а силуэт перестаёт быть гладким."""
        for a, b, size, u, n in S.edges(ring):
            if size < step * 0.8:
                continue
            count = max(1, round(size / step))
            for i in range(count + 1):
                t = min(max(size * i / count, wide / 2), size - wide / 2)
                p = [(a[0] + u[0] * (t + s * wide / 2) + n[0] * d, a[1] + u[1] * (t + s * wide / 2) + n[1] * d)
                     for s, d in ((-1, 0), (-1, deep), (1, deep), (1, 0))]
                for q, r in zip(p, p[1:]):
                    self.face([(*q, z0), (*r, z0), (*r, z1), (*q, z1)], SOLID, (*color, power))
                self.face([(*q, z1) for q in p], SOLID, color)

    def ledge(self, ring, z, h, deep, color, mat=SOLID):
        """Выступающий пояс: карниз, межэтажная плита."""
        out = S.offset(ring, deep)
        if not out:
            return
        self.rim(out, z, h, color, mat)
        for z1, flip in ((z + h, False), (z, True)):
            for a, b, p, q in zip(ring, ring[1:] + ring[:1], out, out[1:] + out[:1]):
                quad = [(*p, z1), (*q, z1), (*b, z1), (*a, z1)]
                self.face(quad[::-1] if flip else quad, SOLID, color)

    def service(self, ring, z, h, color):
        """Технический этаж: утопленная тёмная полоса с решётками."""
        deep = S.offset(ring, 0.25) or ring
        self.rim(deep, z, h, tuple(c * 0.22 for c in color))
        for k in range(1, int(h / 2)):
            self.rim(S.offset(ring, 0.55) or ring, z + k * 2 - 0.35, 0.7, tuple(c * 0.55 for c in color))

    def terrace(self, ring, z, color, rim=1.4):
        self.cap(ring, z, rgb("graphite", 0.75))
        if rim:
            self.rim(ring, z, rim, color)
            inner = S.offset(ring, -0.6)
            if inner:                                   # толщина парапета видна сверху
                self.rim(inner[::-1], z, rim, tuple(c * 0.6 for c in color))
                for a, b, p, q in zip(ring, ring[1:] + ring[:1], inner, inner[1:] + inner[:1]):
                    self.face([(*a, z + rim), (*b, z + rim), (*q, z + rim), (*p, z + rim)], SOLID, color)

    def machines(self, ring, z, rng, count):
        """Градирни, короба и трубы на крыше, вдоль стен дома."""
        inner = S.offset(ring, -3) or ring
        _, _, _, u, n = max(S.edges(ring), key=lambda e: e[2])
        xs, ys = zip(*inner)
        placed = 0
        for _ in range(count * 6):
            p = (rng.uniform(min(xs), max(xs)), rng.uniform(min(ys), max(ys)))
            w, d, h = rng.uniform(2, 6), rng.uniform(2, 4), rng.uniform(1.4, 3.4)
            pts = [(p[0] + u[0] * s * w / 2 + n[0] * t * d / 2, p[1] + u[1] * s * w / 2 + n[1] * t * d / 2)
                   for s, t in ((-1, 1), (1, 1), (1, -1), (-1, -1))]
            pts = S.ccw(pts)
            if not all(S.inside(q, inner) for q in pts):
                continue
            self.solid(pts, z, z + h, rgb("grey", rng.uniform(0.35, 0.7)))
            if w > 4:                                   # вентилятор градирни
                c = S.middle(pts)
                r = min(w, d) * 0.32
                self.solid([(c[0] + r * math.cos(k * math.pi / 4), c[1] + r * math.sin(k * math.pi / 4)) for k in range(8)],
                           z + h, z + h + 0.7, rgb("black", 0.8))
            placed += 1
            if placed == count:
                return

    def penthouse(self, ring, z, color, rng, deep=6.0, h=7.0):
        """Надстройка с лифтами: без неё верх башни — ровный срез."""
        core = S.inset(ring, deep)
        if not core:
            return z
        self.plain(core, z, z + h, tuple(c * 0.6 for c in color))
        self.ribs(core, z, z + h - 0.8, 3.2, 0.6, 0.5, tuple(c * 0.85 for c in color))
        self.terrace(core, z + h, color, 0.8)
        self.machines(core, z + h, rng, 3)
        return z + h

    def hip(self, ring, z, h, color, keep=0.12):
        """Шатровая крыша: стены сходятся к середине."""
        c = S.middle(ring)
        top = [(c[0] + (x - c[0]) * keep, c[1] + (y - c[1]) * keep) for x, y in ring]
        self.solid(ring, z, z + h, color, top)
        return c


def tone(pick, rng):
    name, k = rng.choice(pick) if isinstance(pick, tuple) and isinstance(pick[0], tuple) else pick
    return name, k * rng.uniform(0.9, 1.12)


def lobby(k, ring, h, color, light=WARM):
    """Стилобат: утопленное светящееся стекло первого этажа за колоннами и пояс над ним."""
    glass = S.offset(ring, -1.6) or ring
    k.plain(glass, 0, h, (*light, 0.42), GLOW)
    k.ribs(glass, 0, h, 7, 1.4, 1.5, color)
    k.ledge(glass, h, 2.2, 1.9, color)


# --- Виды домов ---------------------------------------------------------------------
def masonry(k, ring, h, rng, skin=None, roof=None):
    """Каменная высотка: частые пилястры, уступы в верхней трети, карниз на каждом ярусе."""
    name, dim = skin or tone(STONE if rng.random() < 0.6 else BRICK, rng)
    color, dark = rgb(name, dim), rgb(name, dim * 0.62)
    s = Style(name, dim * 0.8, step=2.7, gap=(0.62, 0.62), lit=0.30, warm=0.8, office=0.8)
    base = min(16.0, h * 0.16)
    k.shaft(ring, 0, base, Style(name, dim, step=4.5, floor=5.3, gap=(0.72, 0.74), lit=0.6, warm=0.9))
    k.ribs(ring, 0, base, 9, 1.8, 0.9, color)
    k.ledge(ring, base, 1.6, 1.4, color)
    cuts = [0.64, 0.80, 0.91] if h > 110 else [0.74, 0.9] if h > 60 else [0.86]
    levels, z, body = [base + 1.6] + [h * c for c in cuts] + [h], base, S.notch(ring, 0.2, 3.5, 34)
    for i, (a, b) in enumerate(zip(levels, levels[1:])):
        k.shaft(body, a, b, s)
        k.ribs(body, a, b + 1.5, 5.4, 1.3, 1.0, color)
        k.ledge(body, b - 2.4, 1.2, 1.5, dark)
        k.terrace(body, b, color, 1.8)
        z = b
        if i == len(levels) - 2:
            break
        body = S.inset(S.clean(body), 4.5) or body
    k.crown(body, z, color, rng, roof)


def tower_ribs(k, ring, h, rng, skin=None, roof=None):
    """Послевоенная башня: крупные рёбра во всю высоту, техэтажи делят корпус на части."""
    name, dim = skin or tone(METAL, rng)
    color = rgb(name, dim)
    s = Style(name, dim * 0.45, step=2.6, gap=(0.86, 0.60), lit=0.30, warm=0.35)
    lobby(k, ring, 10, color)
    body = S.corners(ring, 4.5)
    bands = [h * f for f in ((0.36, 0.70) if h > 120 else (0.55,) if h > 70 else ())]
    z, last = 12.2, min(9.0, h * 0.1)
    for b in bands + [h - last]:
        k.shaft(body, z, b, s)
        k.service(body, b, 7 if b < h - last else last, color)
        z = b + 7
    k.ribs(body, 12.2, h + 1.2, rng.choice((5.2, 7.8)), 1.3, 1.6, color)
    k.terrace(body, h, color, 1.2)
    k.crown(body, h, color, rng, roof)


def tower_glass(k, ring, h, rng, skin=None, roof=None):
    """Стеклянная башня: глубокая ниша по середине стен, срезанные углы, верх отступает двумя ступенями."""
    name, dim = skin or tone(GLASS, rng)
    color, metal = rgb(name, dim), rgb("steel_mid", 0.6)
    s = Style(name, dim, step=2.4, gap=(0.94, 0.84), lit=0.28, warm=0.25)
    lobby(k, ring, 11, metal, COLD)
    body = S.notch(S.chamfer(ring, 5), 0.2, 5)
    steps = [h * 0.80, h * 0.92, h]
    z = 13.2
    for i, b in enumerate(steps):
        k.shaft(body, z, b, s)
        for f in range(int(z / 24) + 1, int(b / 24) + 1):   # пояс каждые шесть этажей держит масштаб
            if f * 24 < b - 3:
                k.ledge(body, f * 24, 1.0, 0.7, metal)
        k.terrace(body, b, metal, 1.0)
        z = b
        if i < 2:
            body = S.inset(S.chamfer(ring, 5), 5 * (i + 1)) or body
    k.crown(body, h, metal, rng, roof)


def bands(k, ring, h, rng, skin=None, roof=None):
    """Ленточные окна между выступающими плитами, глухая лестничная башня сбоку."""
    name, dim = skin or tone((("silver", 0.5), ("cream", 0.42), ("grey", 0.6), ("sand_mid", 0.45)), rng)
    color = rgb(name, dim)
    s = Style(name, dim * 0.5, step=3.0, gap=(1.0, 0.62), lit=0.32, warm=0.35)
    lobby(k, ring, 7, color)
    k.shaft(ring, 9.2, h, s)
    for f in range(3, int(h / FLOOR) + 1):
        k.ledge(ring, f * FLOOR - 0.8, 1.5, 0.9, color)
    a, b, size, u, n = max(S.edges(ring), key=lambda e: e[2])
    t = size * rng.choice((0.18, 0.82))
    core = [(a[0] + u[0] * (t + p) + n[0] * q, a[1] + u[1] * (t + p) + n[1] * q) for p, q in ((-4, -5), (-4, 1.8), (4, 1.8), (4, -5))]
    k.solid(S.ccw(core), 0, h + 5, tuple(c * 0.8 for c in color))
    k.terrace(ring, h, color, 1.4)
    k.crown(ring, h, color, rng, roof)


def block(k, ring, h, rng, skin=None, roof=None):
    """Старый квартальный дом: витрины, частые простенки, тяжёлый карниз, бак на крыше."""
    name, dim = skin or tone(BRICK if rng.random() < 0.6 else STONE, rng)
    color = rgb(name, dim)
    if h < 9:                                               # один-два этажа: витрина и есть весь дом
        floor = h / max(1, round(h / 3.8))
        k.shaft(ring, 0, h, Style(name, dim, step=3.2, floor=floor, gap=(0.6, 0.6), lit=0.3, warm=0.85, office=0.3))
        k.ledge(ring, h - 0.7, 0.7, 0.6, tuple(c * 0.75 for c in color))
        k.terrace(ring, h, color, 0.8)
        k.crown(ring, h, color, rng, roof)
        return
    front = min(5.5, h * 0.3)
    k.shaft(ring, 0, front, Style("graphite", 0.7, step=5, floor=front, gap=(0.86, 0.7), lit=0.55, warm=0.85, office=0))
    k.ledge(ring, front, 0.9, 0.9, tuple(c * 0.8 for c in color))
    body = S.notch(ring, 0.24, 6, 40) if h > 22 else ring
    k.shaft(body, front, h, Style(name, dim, step=2.8, floor=3.8, gap=(0.5, 0.58), lit=0.24, warm=0.85, office=0.4))
    if h > 14:
        k.ribs(body, front + 0.9, h - 1.5, 8.4, 1.1, 0.5, color)
    k.ledge(body, h - 1.6, 1.6, 1.3, tuple(c * 0.75 for c in color))
    k.terrace(body, h, color, 1.2)
    k.crown(body, h, color, rng, roof)


# --- Верх дома --------------------------------------------------------------------
# Сколько высоты занимает крыша: дом вместе с ней равен высоте на карте, сверху остаётся только мачта.
ROOF_H = {"pyramid": 35, "spire": 34, "frame": 11}


def crown(k, ring, z, color, rng, kind):
    k.top = ring                                           # вывеске нужен верхний контур: он уже нижнего
    big = abs(S.area(ring))
    if kind == "pyramid":                                  # ступенчатый шатёр
        for _ in range(4):
            step = S.inset(S.clean(ring), 3.2)
            if not step:
                break
            ring = step
            k.solid(ring, z, z + 5.5, color)
            k.ledge(ring, z + 4.6, 0.9, 0.5, (*WARM, 0.5), GLOW)
            z += 5.5
        c = k.hip(ring, z, 13, tuple(v * 0.7 for v in color))
        k.mast(*c, z + 12, 16, 0.8, 1.6)
        return
    if kind == "spire":                                    # крутая крыша с мачтой
        core = S.inset(S.clean(ring), 5) or ring
        k.plain(core, z, z + 8, tuple(v * 0.8 for v in color))
        k.ledge(core, z + 7, 1.2, 0.8, (*COLD, 0.6), GLOW)
        c = k.hip(core, z + 8, 26, rgb("steel_dark", 0.6))
        k.mast(*c, z + 32, 26, 1.1, 1.9)
        return
    if kind == "frame":                                    # открытая рама над крышей
        top = k.penthouse(ring, z, color, rng, 9, 9)
        k.ribs(ring, z, z + 10, 9, 1.6, 0.2, color)
        k.ledge(ring, z + 9, 2.4, 0.9, color)
        k.ledge(ring, z + 11.4, 0.7, 0.9, (*COLD, 0.7), GLOW)
        c = S.middle(ring)
        k.mast(c[0], c[1], top, 26, 1.0, 1.9)
        return
    if big < 160:
        return
    if z > 34 or (rng.random() < 0.5 and z > 12):          # на одно-трёхэтажном доме лифтовая надстройка выше самого дома
        top = k.penthouse(ring, z, color, rng, max(3.5, math.sqrt(big) * 0.16), min(rng.uniform(4.5, 8), z * 0.3))
    else:
        top = z
    k.machines(ring, z, rng, min(9, 2 + int(big / 350)))
    c = S.middle(ring)
    if z > 80:
        k.mast(c[0], c[1], top, rng.uniform(9, 24), 0.7, 1.5)
        k.glow(S.offset(ring, 0.3) or ring, z - 1.2, z - 0.2, rng.choice((WARM, COLD)), 0.8 if rng.random() < 0.35 else 0.0)
    elif 18 < z < 60 and rng.random() < 0.4:
        p = S.edges(ring)[0]
        q = (c[0] * 0.45 + p[0][0] * 0.55, c[1] * 0.45 + p[0][1] * 0.55)
        if S.inside(q, S.offset(ring, -3) or ring):
            k.tank(q[0], q[1], z)


House.crown = crown
# Самые высокие по порядку роста: вид, отделка, верх.
HEROES = {
    0: (tower_ribs, ("brown_deep", 1.0), "frame"), 1: (masonry, ("grey", 0.6), "frame"), 2: (tower_glass, ("blue_deep", 1.1), "spire"),
    3: (masonry, ("sand_dark", 0.72), "pyramid"), 4: (tower_glass, ("teal_dark", 0.55), None), 5: (tower_ribs, ("silver", 0.6), None),
    6: (tower_glass, ("steel_dark", 0.7), "frame"), 7: (tower_ribs, ("graphite", 0.7), None), 8: (bands, ("cream", 0.5), None),
    9: (tower_ribs, ("steel_mid", 0.8), None), 10: (masonry, ("cream", 0.5), "pyramid"), 12: (tower_glass, ("blue_dark", 0.6), None),
}


SIGNS = {0: ("logo_a", 0), 1: ("logo_b", 1), 2: ("logo_b", 2), 4: ("logo_a", 1), 5: ("logo_a", 3), 6: ("logo_b", 0),
         7: ("logo_a", 2), 8: ("logo_b", 3)}
# Откуда смотрят и меню, и карта: туда поворачиваем вывески и щиты.
EYE = (0.70, -0.71)
# Модели с листа (houses.py), которым место в деловом центре.
FIT_MID = (houses.slab_ribbon, houses.glass_box, houses.setback_brick, houses.hotel, houses.condo, houses.u_block, houses.twin_wing,
           houses.round_corner, houses.screen_block, houses.parking)
FIT_LOW = (houses.walkup, houses.parking, houses.round_corner, houses.screen_block, houses.u_block)


def facing(ring):
    """Стена, лучше всего видная камере: (середина, длина, поворот щита, наружу)."""
    a, b, size, _, n = max(S.edges(ring), key=lambda e: e[2] * max(0.0, e[4][0] * EYE[0] + e[4][1] * EYE[1]))
    return ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2), size, math.atan2(n[0], -n[1]), n


def sign(k, ring, z, row, cell):
    """Название башни: сторона — по нижнему контуру, место — по верхнему, на всю ширину гранёного фасада."""
    _, _, turn, n = facing(ring)
    u = (-n[1], n[0])
    out = max(x * n[0] + y * n[1] for x, y in k.top)
    front = [x * u[0] + y * u[1] for x, y in k.top if x * n[0] + y * n[1] > out - 5]
    size, mid = max(front) - min(front), (max(front) + min(front)) / 2
    p = (n[0] * out + u[0] * mid, n[1] * out + u[1] * mid)
    w = min(size * 0.72, 44)
    k.ad(row, cell, w, w / 4, p[0] + n[0] * 2.6, p[1] + n[1] * 2.6, z - w / 8 - 3, turn, False, True)


def billboard(k, ring, z, rng):
    """Щит на крыше, лицом к камере."""
    p, size, turn, n = facing(ring)
    w = min(size * 0.8, 26, z * 0.6)                       # щит вместе с опорами не выше половины дома
    x, y = p[0] - n[0] * 3, p[1] - n[1] * 3
    k.ad(rng.choice(("wide_a", "wide_b")), rng.randrange(4), w, w / 2, x, y, z + w / 4 + 3.5, turn)
    for t in (-0.4, 0, 0.4):
        q = (x + math.cos(turn) * w * t - n[0], y + math.sin(turn) * w * t - n[1])
        k.beam((*q, z), (*q, z + w / 2 + 2), 0.25, rgb("graphite", 0.5))


def fitted(name, ring, height, rng):
    """Модель с листа, подогнанная под почти прямоугольное пятно; None — если ни одна не ложится."""
    _, _, size, u, n = max(S.edges(ring), key=lambda e: e[2])
    if n[0] * EYE[0] + n[1] * EYE[1] < 0:                   # лицом к камере
        u, n = (-u[0], -u[1]), (-n[0], -n[1])
    along, out = [p[0] * u[0] + p[1] * u[1] for p in ring], [p[0] * n[0] + p[1] * n[1] for p in ring]
    w, d = max(along) - min(along), max(out) - min(out)
    if S.area(ring) < 0.9 * w * d:
        return None
    options = []
    for make in (FIT_MID if height >= 38 else FIT_LOW):
        kit = make()
        # Габарит основания: вывески и карнизы наружу не считаем.
        low = [v for v in kit.verts if v[2] < 0.1]
        mw, md = (max(v[i] for v in low) - min(v[i] for v in low) for i in (0, 1))
        k = (w / mw, d / md, height / (kit.roof()))
        if all(0.88 < v < 1.14 for v in k):               # больше тянуть нельзя: этажи станут не того размера
            options.append((kit, k))
    if not options:
        return None
    kit, k = rng.choice(options)
    cx, cy = (max(along) + min(along)) / 2, (max(out) + min(out)) / 2
    done = House(name)
    done.__dict__.update({key: v for key, v in kit.__dict__.items() if key != "name"})
    done.verts = [(u[0] * (cx + x * k[0]) + n[0] * (cy - y * k[1]), u[1] * (cx + x * k[0]) + n[1] * (cy - y * k[1]), z * k[2])
                  for x, y, z in kit.verts]
    return done


def dress(name, ring, height, seed, rank=None):
    """Контур в метрах вокруг (0, 0) и высота -> House."""
    rng, k = random.Random(seed), House(name)
    ring = S.clean(S.ccw(ring))
    if rank not in HEROES and rng.random() < 0.6:
        model = fitted(name, ring, height, rng)
        if model:
            return model
    if rank in HEROES:
        kind, skin, roof = HEROES[rank]
        kind(k, ring, height - ROOF_H.get(roof, 0), rng, skin, roof)
        if rank in SIGNS:
            sign(k, ring, height - ROOF_H.get(roof, 0), *SIGNS[rank])
    elif height >= 60:
        rng.choice((masonry, tower_ribs, tower_glass, bands))(k, ring, height, rng)
    elif height >= 30:
        rng.choice((masonry, masonry, bands, tower_ribs, block))(k, ring, height, rng)
    else:
        block(k, ring, height, rng)
    if rank not in HEROES and 18 < height < 75 and S.area(ring) > 500 and rng.random() < 0.09:
        billboard(k, ring, height, rng)
    return k


def check(house, height, roof=0):
    """Масштаб: этаж 3–4,6 м, окно 2–4,5 м, верх стен не выше и не намного ниже, чем на карте. Возвращает замечания."""
    floor, window = house.scale()
    out = []
    decks = window > 7                                      # паркинг: вместо окон пролёты между колоннами
    if floor and not (2.8 <= floor <= 4.6 and (decks or 2.0 <= window <= 4.5)):
        out.append(f"этаж {floor} м, окно {window} м")
    if height > 8 and not 0.85 <= (house.roof() + roof) / height <= 1.03:
        out.append(f"стены {house.roof():.0f} м, на карте {height:.0f} м")
    top = max(v[2] for v in house.verts)
    if top > height * 1.35 + 8:                             # надстройки, баки, щиты и мачты
        out.append(f"верх {top:.0f} м, на карте {height:.0f} м")
    return out


def center_houses(honest=True, stretch=()):
    """Все дома центра: (номер, House, место). 

    honest — настоящие размеры для меню и финала. Иначе низкие дома увеличены, как на принятой карте; башни те же.
    stretch — множители высоты самых высоких, по порядку роста.
    """
    districts = json.loads((HERE / "districts.json").read_text(encoding="utf-8"))["districts"]
    center = next(i for i, d in enumerate(districts) if d["id"] == "center")
    with gzip.open(HERE / "city.json.gz", "rt", encoding="utf-8") as f:
        rows = [(i, b) for i, b in enumerate(json.load(f)["buildings"]) if b["d"] == center]
    from render_city import enlarge
    ranks = {i: r for r, (i, _) in enumerate(sorted(rows, key=lambda x: -x[1]["h"]))}
    for i, b in rows:
        rings, height = (b["r"], b["h"]) if honest else enlarge(b)
        ring = [(-x, y) for x, y in rings[0]]
        cx, cy = (sum(p[k] for p in ring) / len(ring) for k in (0, 1))
        r = ranks[i]
        height *= stretch[r] if r < len(stretch) else 1
        house = dress(f"city_b_{i}" + ("" if honest else "_map"), [(x - cx, y - cy) for x, y in ring], height, i, r)
        for note in check(house, height, ROOF_H.get(HEROES[r][2], 0) if r in HEROES else 0):
            print(f"МАСШТАБ {house.name}: {note}")
        yield i, house, (cx, cy), r
