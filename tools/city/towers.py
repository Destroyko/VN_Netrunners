"""Башни корпораций: восемь силуэтов. Самая высокая — meridiane, остальные 220–330 м, основание до 60×60."""
import math

from building_kit import Kit, Style, cross, cut, grow, ngon, rect, rgb

ICE, AMBER, RED = (0.55, 0.82, 1.0), (1.0, 0.66, 0.26), (1.0, 0.18, 0.14)


def meridiane():
    """Главная: две сходящиеся кверху плиты, между ними светящаяся щель; одна выше другой, верх срезан клином."""
    k = Kit("city_tower_meridiane")
    s = Style("black", 1.3, step=3.4, gap=(0.94, 0.62), lit=0.26, warm=0.18)
    k.block(rect(60, 58), 0, 22, Style("graphite", 0.6, gap=(0.9, 0.7), lit=0.5, warm=0.4), rim=2)
    for side, h, cut_top in ((-1, 420, 34), (1, 372, 26)):
        def ring(z, side=side):
            t = z / 420
            inner, outer = 3.0, 27.0 - 7.0 * t
            half = 25.0 - 8.0 * t
            xs = sorted((side * inner, side * outer))
            return [(xs[0], -half), (xs[1], -half), (xs[1], half), (xs[0], half)]
        levels = [22, 110, 200, 290, h - cut_top]
        for a, b in zip(levels, levels[1:]):
            k.walls_of(ring(a), a, b, s, ring(b))
        base, top = ring(levels[-1]), ring(h)
        # Клин поднимается к щели: башня читается как две половины одного клинка.
        zs = [h if abs(x) < 5 else h - cut_top + 6 for x, _ in top]
        k.walls_of(base, levels[-1], zs, s, top)
        k.cap(top, zs, rgb("graphite", 0.4))
        for y in (top[0][1], top[2][1]):
            k.beam((side * 3, y, h), (max(top, key=lambda p: abs(p[0]))[0], y, h - cut_top + 6), 0.7, (*ICE, 1.3), 2)
        k.beacon(side * 4.5, 0, h + 3, 2.4)
    k.box(5.6, 30, 340, 0, 0, 22, (*ICE, 0.9), 2)
    for z in (118, 208, 298):                               # перемычки режут щель на части
        k.box(6.2, 44 - z * 0.03, 9, 0, 0, z, rgb("black", 0.8))
    k.ad("logo_a", 0, 17, 4.25, 12, -19.0, 334, frame=False, fixed=True)
    k.ad("logo_a", 0, 17, 4.25, -12, 19.0, 334, math.pi, False, True)
    k.mast(-6, 0, 418, 34, 1.2, 2.0)
    return k


def castellane():
    """Каменная высотка тридцатых: уступы, вертикальные рёбра, светлая корона и шпиль."""
    k = Kit("city_tower_castellane")
    s = Style("sand_dark", 0.55, step=3.2, gap=(0.5, 0.78), lit=0.3, warm=0.75, office=0.6)
    tiers = [(60, 54, 0, 48), (52, 46, 48, 98), (42, 38, 98, 196), (34, 30, 196, 226), (25, 23, 226, 246)]
    for w, d, a, b in tiers:
        k.block(cross(w, d, w * 0.12), a, b, s, roof="brown_deep", rim=2)
    for w, d, _, b in tiers[2:]:
        k.glow(cross(w, d, w * 0.12), b - 2.5, b - 0.5, AMBER, 0.8)
    for i, r in enumerate((10.5, 8.5, 6.5, 4.5)):
        z = 246 + i * 8
        k.solid(ngon(r, 8, turn=math.pi / 8), z, z + 8, rgb("sand_dark", 0.6))
        k.glow(ngon(r, 8, turn=math.pi / 8), z + 1.5, z + 6, AMBER, 1.2)
    k.cone(ngon(4.4, 8, turn=math.pi / 8), 278, 318, rgb("steel_mid", 0.6))
    k.beacon(0, 0, 317, 1.8)
    return k


def orvane():
    """Чёрный обелиск: сужается кверху, на фасадах крупные раскосы, наверху две антенны."""
    k = Kit("city_tower_orvane")
    s = Style("black", 0.9, step=3.4, gap=(0.72, 0.6), lit=0.3, warm=0.4)
    h, steps = 286, 5

    def ring(z):
        t = z / h
        return rect(58 - 24 * t, 46 - 18 * t)
    steel = rgb("steel_dark", 0.55)
    for i in range(steps):
        a, b = h * i / steps, h * (i + 1) / steps
        low, up = ring(a), ring(b)
        k.walls_of(low, a, b, s, up)
        for j in range(4):
            m = (j + 1) % 4
            p, q, r, t = (*low[j], a), (*low[m], a), (*up[m], b), (*up[j], b)
            for ends in ((p, r), (q, t), (t, r)):
                k.beam(*[tuple(c * 1.006 if n < 2 else c for n, c in enumerate(e)) for e in ends], 0.95, steel)
            k.beam(p, t, 1.1, steel)
    k.cap(ring(h), h, rgb("graphite", 0.5))
    k.glow(ring(h), h - 7, h - 1, RED, 0.7)
    k.box(20, 14, 8, 0, 0, h, rgb("graphite", 0.5))
    for x in (-8, 8):
        k.mast(x, 0, h + 8, 46 if x < 0 else 38, 1.3, 2.0)
    k.ad("logo_a", 3, 24, 6, 0, -15.6, h - 16, fixed=True)
    k.ad("logo_a", 3, 24, 6, 0, 15.6, h - 16, math.pi, fixed=True)
    return k


def halvorsen():
    """Связка квадратных стволов разной высоты с тёмными техническими поясами."""
    k = Kit("city_tower_halvorsen")
    s = Style("graphite", 0.5, step=3.3, gap=(0.8, 0.6), lit=0.32, warm=0.3)
    heights = [[150, 244, 150], [244, 310, 282], [196, 282, 110]]
    size = 19.0
    for r, row in enumerate(heights):
        for c, h in enumerate(row):
            x, y = (c - 1) * size, (r - 1) * size
            ring = rect(size - 0.5, size - 0.5, x, y)
            k.block(ring, 0, h, s, rim=1.5)
            for z in (96, 190, h - 9):
                if z < h:
                    k.rim(grow(ring, 1.02, x, y), z, 7, rgb("black", 0.7))
            if h < 250:
                k.box(7, 6, 4, x, y, h, rgb("grey", 0.4))
    k.glow(rect(size, size), 301, 309, (1, 1, 1), 0.7)
    k.ad("logo_b", 1, 18, 4.5, 0, -size * 1.5 - 0.4, 236, fixed=True)
    k.mast(-4, 0, 310, 40, 1.1, 2.0)
    k.mast(5, 0, 310, 28, 0.9, 0)
    k.beacon(size, 0, 285)
    return k


def halcyra():
    """Светлая башня с косо срезанной крышей на высоких опорах."""
    k = Kit("city_tower_halcyra")
    s = Style("silver", 0.6, step=3.6, gap=(1.0, 0.5), lit=0.36, warm=0.15)
    a = 24.0
    for x, y in ((0, -a + 5), (0, a - 5), (-a + 5, 0), (a - 5, 0)):
        k.box(9, 9, 30, x, y, 0, rgb("silver", 0.5))
    k.box(18, 18, 30, 0, 0, 0, rgb("graphite", 0.5))
    k.glow(rect(18, 18), 1, 9, ICE, 0.9)
    ring = rect(2 * a, 2 * a)
    k.cap(ring, 30, rgb("graphite", 0.4))
    zs = [214, 214, 256, 256]
    k.walls_of(ring, 30, zs, s)
    k.cap(ring, zs, rgb("steel_mid", 0.5))
    for x in (-a, a):
        k.beam((x, -a, 214), (x, a, 256), 0.8, (0.45, 0.92, 1.0, 1.4), 2)
    k.beam((-a, -a, 214), (a, -a, 214), 0.8, (0.45, 0.92, 1.0, 1.4), 2)
    k.ad("logo_a", 1, 30, 7.5, 0, -a - 0.4, 205, frame=False, fixed=True)
    k.ad("logo_a", 1, 30, 7.5, 0, a + 0.4, 244, math.pi, False, True)
    k.beacon(-a + 2, a - 2, 258)
    k.beacon(a - 2, a - 2, 258)
    return k


def aster_vane():
    """Стеклянный «собор»: квадратный ствол, угловые башенки, острые прозрачные пирамиды."""
    k = Kit("city_tower_aster_vane")
    s = Style("blue_deep", 1.2, step=3.0, gap=(0.88, 0.8), lit=0.3, warm=0.35)
    glass = rgb("blue_dark", 0.5)
    k.block(rect(58, 56), 0, 26, s)
    body = cut(40, 40, 5)
    k.block(body, 26, 204, s)
    for x in (-1, 1):
        for y in (-1, 1):
            k.block(rect(11, 11, x * 17, y * 17), 26, 212, s, rim=0)
            k.cone(rect(11, 11, x * 17, y * 17), 212, 236, glass, x * 17, y * 17)
            k.glow(rect(11, 11, x * 17, y * 17), 208, 212, (0.62, 0.7, 1.0), 1.0)
            k.block(rect(9, 9, x * 25, y * 24), 26, 52, s, rim=0)
            k.cone(rect(9, 9, x * 25, y * 24), 52, 66, glass, x * 25, y * 24)
    k.cone(rect(24, 24), 204, 250, (*[c * 1.0 for c in (0.5, 0.62, 1.0)], 0.35), mat=2)
    for x, y in rect(24, 24):
        k.beam((x, y, 204), (0, 0, 250), 0.5, glass)
    k.beacon(0, 0, 252, 1.7)
    return k


def tessium():
    """Круглая башня с ленточными окнами и широким светящимся диском наверху."""
    k = Kit("city_tower_tessium")
    s = Style("steel_mid", 0.55, step=4.0, gap=(1.0, 0.55), lit=0.34, warm=0.3)
    n = 28
    k.block(ngon(29, n), 0, 14, Style("steel_dark", 0.6, gap=(1.0, 0.7), lit=0.6, warm=0.6))
    k.block(ngon(21, n), 14, 206, s, rim=0)
    k.solid(ngon(21, n), 206, 214, rgb("steel_dark", 0.5), ngon(29, n))
    k.glow(ngon(29, n), 214, 219, (0.42, 1.0, 0.62), 1.1)
    k.solid(ngon(29, n), 214, 224, rgb("steel_dark", 0.5))
    k.solid(ngon(20, n), 224, 231, rgb("steel_dark", 0.6), ngon(12, n))
    k.mast(0, 0, 231, 42, 1.4, 2.0)
    for i in range(4):
        x, y = ngon(28, 4, turn=math.pi / 4)[i]
        k.beacon(x, y, 226, 1.1)
    return k


def gildstone():
    """Банк: две одинаковые башни на общем цоколе, наверху их держит горящий мост."""
    k = Kit("city_tower_gildstone")
    s = Style("brown_deep", 0.9, step=3.2, gap=(0.62, 0.72), lit=0.34, warm=0.7)
    k.block(rect(60, 44), 0, 24, Style("brown_deep", 0.8, gap=(0.7, 0.75), lit=0.55, warm=0.8))
    for x in (-18, 18):
        k.block(cut(23, 32, 4, x), 24, 214, s)
        k.solid(cut(17, 25, 3, x), 214, 228, rgb("brown_deep", 0.6), cut(6, 12, 1, x))
        k.glow(cut(23, 32, 4, x), 209, 213, AMBER, 1.2)
        k.beacon(x, 0, 231, 1.6)
    k.block(rect(16, 16), 158, 178, Style("sand_dark", 0.5, gap=(0.95, 0.8), lit=0.9, warm=0.9, office=0))
    k.cap(rect(16, 16)[::-1], 158, rgb("brown_deep", 0.4))
    k.glow(rect(15.5, 16), 156.5, 158, AMBER, 1.2)
    k.ad("logo_a", 2, 28, 7, 0, -16.6, 196, fixed=True)
    k.ad("logo_a", 2, 28, 7, 0, 16.6, 196, math.pi, fixed=True)
    return k


ALL = (meridiane, castellane, orvane, halvorsen, halcyra, aster_vane, tessium, gildstone)
