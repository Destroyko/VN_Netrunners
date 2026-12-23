"""Обычные высотки (40–110 м) и низкие дома: набор, который не читается повторами за счёт силуэтов и крыш."""
import math
import random

from building_kit import Kit, Style, cross, cut, ngon, rect, rgb

HOME = dict(step=3.4, floor=3.3, gap=(0.45, 0.52), office=0.0)
AMBER, ICE = (1.0, 0.66, 0.26), (0.55, 0.82, 1.0)


def kit(name, seed):
    return Kit("city_" + name), random.Random(seed)


# --- Средний план ------------------------------------------------------------
def slab_ribbon():
    k, rng = kit("mid_slab_ribbon", 1)
    k.block(rect(54, 20), 0, 92, Style("silver", 0.42, gap=(1.0, 0.5), lit=0.3, warm=0.2))
    k.roof_stuff(54, 20, 92, rng)
    k.beacon(24, 7, 96, 1.1)
    return k


def glass_box():
    k, rng = kit("mid_glass_box", 2)
    k.block(rect(36, 36), 0, 12, Style("graphite", 0.6, gap=(0.95, 0.75), lit=0.7, warm=0.6))
    k.block(rect(32, 32), 12, 108, Style("teal_dark", 0.45, step=3.0, gap=(0.9, 0.84), lit=0.3, warm=0.2))
    k.glow(rect(32, 32), 105, 107.5, ICE, 0.6)
    k.roof_stuff(32, 32, 108, rng)
    k.beacon(-13, 13, 112, 1.2)
    return k


def setback_brick():
    k, rng = kit("mid_setback_brick", 3)
    s = Style("red_dark", 0.5, step=3.2, floor=3.6, gap=(0.45, 0.6), lit=0.3, warm=0.8, office=0.2)
    for w, d, a, b in ((42, 32, 0, 38), (34, 26, 38, 60), (24, 18, 60, 78)):
        k.block(rect(w, d), a, b, s, roof="brown_deep")
    k.tank(5, 2, 78)
    k.box(6, 5, 4, -5, 0, 78, rgb("red_dark", 0.4))
    return k


def hotel():
    k, rng = kit("mid_hotel", 4)
    k.block(rect(34, 18), 0, 66, Style("sand_dark", 0.5, step=3.6, floor=3.4, gap=(0.5, 0.6), lit=0.4, warm=0.9, office=0))
    k.glow(rect(35, 19), 5, 6.5, AMBER, 1.0)
    k.ad("blade", 0, 5, 20, 19.8, -9.2, 46, fixed=True)
    k.ad("blade", 0, 5, 20, 19.8, -8.3, 46, math.pi, False, True)
    k.roof_stuff(34, 18, 66, rng)
    return k


def condo():
    """Жилая башня с балконными плитами."""
    k, rng = kit("mid_condo", 5)
    s = Style("cream", 0.4, step=4.2, floor=3.3, gap=(0.7, 0.62), lit=0.34, warm=0.75, office=0)
    k.block(cut(26, 24, 5), 0, 86, s)
    for z in range(13, 84, 7):
        for x in (-13, 13):
            k.box(3, 12, 0.7, x, 0, z, rgb("silver", 0.45))
    k.box(12, 10, 6, 0, 0, 86, rgb("cream", 0.35))
    k.beacon(0, 0, 95, 1.1)
    return k


def u_block():
    k, rng = kit("mid_u_block", 6)
    s = Style("orange_dark", 0.45, lit=0.32, warm=0.8, **HOME)
    ring = [(-24, -17), (-9, -17), (-9, 2), (9, 2), (9, -17), (24, -17), (24, 17), (-24, 17)]
    k.block(ring, 0, 42, s, roof="graphite")
    k.tank(-16, 8, 42)
    k.roof_stuff(30, 14, 42, rng, 4, 10)
    return k


def twin_wing():
    k, rng = kit("mid_twin_wing", 7)
    s = Style("steel_mid", 0.45, gap=(0.8, 0.55), lit=0.28, warm=0.3)
    k.block(rect(20, 34, -11), 0, 62, s)
    k.block(rect(20, 26, 11, 4), 0, 80, s)
    k.roof_stuff(20, 26, 80, rng, 11, 4)
    k.roof_stuff(20, 34, 62, rng, -11)
    k.ad("wide_a", 0, 17, 8.5, -11, -16.2, 69)
    for x in (-17, -5):
        k.beam((x, -15.6, 62), (x, -15.6, 66), 0.3, rgb("graphite", 0.5))
    return k


def round_corner():
    """Угловой дом со скруглением: на перекрёстке читается совсем иначе, чем коробка."""
    k, rng = kit("mid_round_corner", 8)
    arc = [(15 * math.cos(a), -1 + 15 * math.sin(a)) for a in [-math.pi / 2 + i * math.pi / 16 for i in range(9)]]
    ring = [(-17, -16)] + arc + [(15, 16), (-17, 16)]
    k.block(ring, 0, 52, Style("olive_mid", 0.45, gap=(1.0, 0.5), lit=0.3, warm=0.5))
    k.glow(ring, 4, 5.5, (1.0, 0.45, 0.6), 0.8)
    k.roof_stuff(26, 24, 52, rng, -2, 2)
    return k


def screen_block():
    """Торговый дом с большим экраном на фасаде."""
    k, rng = kit("mid_screen_block", 9)
    k.block(rect(40, 30), 0, 44, Style("violet_dark", 0.4, gap=(0.7, 0.55), lit=0.3, warm=0.5))
    k.ad("wide_b", 2, 32, 16, 0, -16.0, 27)
    k.glow(rect(40.5, 30.5), 4, 6, AMBER, 1.1)
    k.roof_stuff(40, 30, 44, rng)
    return k


def hospital():
    k, rng = kit("mid_hospital", 10)
    s = Style("snow", 0.45, step=3.6, gap=(0.75, 0.5), lit=0.5, warm=0.25, office=0.4)
    k.block(cross(50, 40, 12), 0, 40, s)
    k.solid(ngon(8, 12), 40, 42, rgb("graphite", 0.7))
    k.glow(ngon(8, 12), 41, 42, (0.4, 1.0, 0.6), 0.8)
    for y in (-20.4, 20.4):
        k.box(7, 0.4, 2.2, 0, y, 33, (1.0, 0.16, 0.14, 1.3), 2)
        k.box(2.2, 0.5, 7, 0, y, 30.6, (1.0, 0.16, 0.14, 1.3), 2)
    return k


def parking():
    k, rng = kit("mid_parking", 11)
    k.block(rect(40, 32), 0, 24, Style("grey", 0.4, step=8, floor=3.4, gap=(0.92, 0.42), lit=0.85, warm=0.55, office=0), roof="graphite")
    k.box(7, 7, 6, 14, 10, 24, rgb("grey", 0.4))
    for x in (-12, 0, 12):
        k.box(1.2, 1.2, 0.8, x, -6, 28, (*AMBER, 1.3), 2)
        k.beam((x, -6, 24), (x, -6, 28), 0.15, rgb("graphite"))
    return k


def projects():
    """Типовая социальная многоэтажка — для трущоб: пустые стены, мало света."""
    k, rng = kit("mid_projects", 12)
    k.block(cross(34, 26, 8), 0, 47, Style("brown_dark", 0.38, lit=0.2, warm=0.8, **HOME))
    k.box(9, 7, 4, 0, 0, 47, rgb("brown_dark", 0.3))
    return k


# --- Низкие дома ---------------------------------------------------------------
def house(name, seed, w, d, h, color, roof, lit=0.35):
    k, rng = kit(name, seed)
    s = Style(color, 0.5, step=2.6, floor=3.0, gap=(0.42, 0.5), lit=lit, warm=0.92, office=0)
    k.walls_of(rect(w, d), 0, h, s)
    k.gable(w, d, 0, 0, h, d * 0.36, rgb(roof, 0.5), s.tone[:3])
    k.box(1.1, 1.1, d * 0.36 + 1.4, w * 0.28, d * 0.15, h, rgb("red_dark", 0.4))
    k.box(w * 0.5, 2.2, 0.3, 0, -d / 2 - 1.1, 2.8, rgb(roof, 0.45))
    return k


def house_a():
    return house("low_house_a", 21, 9, 11, 6.2, "cream", "steel_dark")


def house_b():
    return house("low_house_b", 22, 12, 9, 6.2, "blue_mid", "brown_deep")


def house_c():
    k = house("low_house_c", 23, 8, 12, 9.2, "yellow_dark", "graphite")
    k.box(4.2, 5, 4, 6, 2, 0, rgb("yellow_dark", 0.4))
    return k


def rowhouses():
    k, rng = kit("low_rowhouses", 24)
    for i, (color, h) in enumerate((("red_dark", 10), ("brown_mid", 11), ("orange_dark", 10), ("red_mid", 12), ("brown_dark", 10.6))):
        x = (i - 2) * 6.4
        k.block(rect(6.3, 13, x), 0, h, Style(color, 0.42, step=2.1, lit=0.34, warm=0.9, floor=3.4, gap=(0.45, 0.56), office=0), rim=0.7)
        k.box(6.3, 0.7, 0.8, x, -6.7, h - 0.4, rgb(color, 0.28))
        k.box(1.2, 1.2, 2, x + 2, 4, h, rgb("red_dark", 0.3))
    return k


def walkup():
    k, rng = kit("low_walkup", 25)
    k.block(rect(20, 16), 0, 17, Style("red_dark", 0.42, lit=0.34, warm=0.85, **HOME))
    k.glow(rect(20.4, 16.4), 3.2, 4, AMBER, 0.5)
    k.tank(-5, 3, 17, 1.7)
    k.roof_stuff(20, 16, 17, rng, count=3)
    return k


def shops():
    k, rng = kit("low_shops", 26)
    k.block(rect(38, 14), 0, 6.5, Style("sand_mid", 0.45, step=4.7, floor=6.5, gap=(0.85, 0.5), lit=0.8, warm=0.7, office=0))
    for i, c in enumerate(((1.0, 0.3, 0.3), (0.35, 0.85, 1.0), (1.0, 0.75, 0.3), (0.5, 1.0, 0.55))):
        k.box(7, 0.4, 1.2, -14.2 + i * 9.5, -7.3, 5.2, (*c, 1.2), 2)
    k.roof_stuff(38, 14, 6.5, rng, count=6)
    return k


def market():
    """Рыночный зал с пилообразной крышей: полосы верхнего света видны с воздуха."""
    k, rng = kit("low_market", 27)
    s = Style("brown_mid", 0.4, step=4, floor=7, gap=(0.7, 0.6), lit=0.7, warm=0.9, office=0)
    k.block(rect(44, 28), 0, 7, s, rim=0)
    for i in range(4):
        y = -14 + i * 7
        k.face([(-22, y, 7), (22, y, 7), (22, y, 10), (-22, y, 10)], 2, (*AMBER, 0.3))
        k.face([(-22, y, 10), (22, y, 10), (22, y + 7, 7), (-22, y + 7, 7)], 1, rgb("graphite", 0.6))
        for x in (22, -22):
            tri = [(x, y, 7), (x, y + 7, 7), (x, y, 10)]
            k.face(tri if x > 0 else tri[::-1], 1, rgb("brown_mid", 0.35))
    return k


def warehouse():
    k, rng = kit("low_warehouse", 28)
    k.block(rect(46, 24), 0, 10, Style("steel_dark", 0.6, step=7.6, floor=10, gap=(0.35, 0.18), lit=0.3, warm=0.6, office=0))
    k.roof_stuff(46, 24, 10, rng, count=8)
    for x in (-14, 0, 14):
        k.box(5, 0.3, 4.5, x, -12.2, 0.4, rgb("grey", 0.35))
        k.box(1.4, 0.5, 0.4, x, -12.4, 5.6, (*AMBER, 1.4), 2)
    return k


def church():
    k, rng = kit("low_church", 29)
    s = Style("grey", 0.4, step=4, floor=10, gap=(0.3, 0.6), lit=0.6, warm=1.0, office=0)
    k.walls_of(rect(12, 26, 0, 4), 0, 10, s)
    # Конёк вдоль x у gable, поэтому скаты нефа — вручную.
    for m in (-1, 1):
        q = [(m * 6.4, -9, 10), (m * 6.4, 17, 10), (0, 17, 17), (0, -9, 17)]
        k.face(q if m > 0 else q[::-1], 1, rgb("graphite", 0.6))
    k.face([(6, 17, 10), (-6, 17, 10), (0, 17, 17)], 1, rgb("grey", 0.4))
    k.face([(-6, -9, 10), (6, -9, 10), (0, -9, 17)], 1, rgb("grey", 0.4))
    k.block(rect(6, 6, 0, -11), 0, 22, s, rim=0)
    k.cone(rect(6.6, 6.6, 0, -11), 22, 38, rgb("graphite", 0.6), 0, -11)
    k.glow(rect(6, 6, 0, -11), 17, 20, AMBER, 0.7)
    return k


def gas_station():
    k, rng = kit("low_gas_station", 30)
    k.block(rect(16, 8, 0, 9), 0, 4.5, Style("snow", 0.45, step=4, floor=4.5, gap=(0.9, 0.6), lit=1.0, warm=0.4, office=0))
    k.box(20, 11, 1.1, 0, -4, 5.5, rgb("snow", 0.5))
    k.glow(rect(20, 11, 0, -4), 5.6, 6.5, (1.0, 0.25, 0.2), 1.2)
    k.cap(rect(18, 9, 0, -4)[::-1], 5.45, (1.0, 0.95, 0.85, 1.0), 2)
    for x in (-7, 7):
        k.box(0.8, 0.8, 5.5, x, -4, 0, rgb("silver", 0.5))
    return k


def factory():
    k, rng = kit("low_factory", 31)
    s = Style("brown_dark", 0.42, step=4.5, floor=6, gap=(0.7, 0.65), lit=0.3, warm=0.8, office=0)
    k.block(rect(34, 20), 0, 14, s)
    k.block(rect(14, 14, 24, 2), 0, 9, s)
    for x, h in ((-10, 46), (-3, 40)):
        k.solid(ngon(2.0, 10, x, 5), 14, h, rgb("red_dark", 0.4), ngon(1.3, 10, x, 5))
        k.beacon(x, 5, h + 2, 0.8)
    k.roof_stuff(34, 20, 14, rng)
    return k


def school():
    k, rng = kit("low_school", 32)
    s = Style("red_mid", 0.42, step=3.6, floor=4, gap=(0.72, 0.6), lit=0.3, warm=0.6, office=0.5)
    ring = [(-28, -10), (28, -10), (28, 20), (14, 20), (14, 6), (-14, 6), (-14, 20), (-28, 20)]
    k.block(ring, 0, 12, s)
    k.box(12, 6, 5, 0, -8, 12, rgb("red_mid", 0.35))
    k.glow(rect(3, 0.4, 0, -11.2), 13.5, 16.5, (1.0, 0.95, 0.8), 1.0)
    k.roof_stuff(50, 10, 12, rng, 0, -2, 5)
    return k


# --- Реклама отдельными предметами ------------------------------------------------
def truss(k, w, h, y=1.6):
    """Ферма за щитом: с воздуха видна спина, она не должна быть пустой."""
    c = rgb("graphite", 0.5)
    n = max(2, round(w / 5))
    for i in range(n + 1):
        x = -w / 2 + w * i / n
        k.beam((x, 0.8, 0), (x, 0.8, h), 0.18, c)
        k.beam((x, 0.8, h * 0.8), (x, 0.8 + y * 2, 0), 0.16, c)


def ad_roof_large():
    k, _ = kit("ad_roof_large", 41)
    k.ad("wide_a", 0, 24, 12, 0, 0, 9)
    truss(k, 24, 15)
    return k


def ad_roof_small():
    k, _ = kit("ad_roof_small", 42)
    k.ad("wide_b", 0, 14, 7, 0, 0, 5.5)
    truss(k, 14, 9)
    return k


def ad_monopole():
    """Щит на столбе у шоссе, две стороны под углом."""
    k, _ = kit("ad_monopole", 43)
    k.solid(ngon(0.9, 8), 0, 17, rgb("graphite", 0.6))
    k.ad("wide_a", 1, 15, 7.5, 0, -1.6, 20, 0.16)
    k.ad("wide_b", 1, 15, 7.5, 0, 1.6, 20, math.pi - 0.16)
    return k


def ad_wall_tall():
    k, _ = kit("ad_wall_tall", 44)
    k.ad("tall", 0, 13, 26, 0, -0.8, 13)
    return k


def ad_wall_wide():
    k, _ = kit("ad_wall_wide", 45)
    k.ad("wide_b", 0, 30, 15, 0, -0.8, 7.5)
    return k


def ad_corner():
    """Угловой экран: две стороны, ставится на угол дома (угол в начале координат)."""
    k, _ = kit("ad_corner", 46)
    k.ad("wide_a", 2, 22, 11, -11, -0.8, 5.5)
    k.ad("wide_a", 2, 22, 11, 0.8, 11, 5.5, math.pi / 2)
    return k


def ad_blade(name, cell):
    k, _ = kit("ad_blade_" + name, 47 + cell)
    for turn, x in ((math.pi / 2, 0.36), (-math.pi / 2, -0.36)):
        k.ad("blade", cell, 3.4, 13.6, x, -2.2, 6.8, turn, False, True)
    k.box(0.6, 3.4, 13.6, 0, -2.2, 0, rgb("black"))
    return k


def ad_blades():
    return [ad_blade(n, c) for c, n in ((1, "diner"), (2, "coffee"), (3, "cinema"), (4, "market"), (5, "pharma"), (7, "bar"))]


MID = (slab_ribbon, glass_box, setback_brick, hotel, condo, u_block, twin_wing, round_corner, screen_block, hospital,
       parking, projects)
LOW = (house_a, house_b, house_c, rowhouses, walkup, shops, market, warehouse, church, gas_station, factory, school)
ADS = (ad_roof_large, ad_roof_small, ad_monopole, ad_wall_tall, ad_wall_wide, ad_corner)
