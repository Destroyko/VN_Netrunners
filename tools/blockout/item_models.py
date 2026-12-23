"""Модели предметов инвентаря (docs/art/items.md). Сцена, шейдер и рендер — item_scene.py.

Каждый предмет — функция: возвращает (детали, поза). Размеры настоящие, в метрах. Оси: лицо предмета
смотрит в −y (на камеру), z вверх. Поза — поворот к камере, у каждого предмета свой.
Новый предмет: функция, строка в ITEMS, при вариантах цвета — в VARIANTS.
"""

import math

import bmesh
from mathutils import Matrix, Vector

from item_covers import COVERS
from item_scene import Part


# --- Заготовки --------------------------------------------------------------
def pose(yaw=0.0, roll=0.0, pitch=0.0):
    """yaw — вокруг вертикали, roll — наклон в плоскости лица, pitch — к камере."""
    r = [Matrix.Rotation(math.radians(a), 4, ax) for a, ax in ((yaw, "Z"), (pitch, "X"), (roll, "Y"))]
    return r[0] @ r[1] @ r[2]


def round_rect(w, h, r, n=6, cx=0.0, cz=0.0):
    pts = []
    for sx, sz, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        for i in range(n + 1):
            a = math.radians(a0 + 90 * i / n)
            pts.append((cx + sx * (w / 2 - r) + r * math.cos(a), cz + sz * (h / 2 - r) + r * math.sin(a)))
    return pts


def ellipse(rx, rz, n=32, cx=0.0, cz=0.0):
    return [(cx + rx * math.cos(2 * math.pi * i / n), cz + rz * math.sin(2 * math.pi * i / n)) for i in range(n)]


def slab(pts, y0, y1):
    """Плоский контур в плоскости лица (x, z), вытянутый по толщине от y0 до y1."""
    bm = bmesh.new()
    a = [bm.verts.new((x, y0, z)) for x, z in pts]
    b = [bm.verts.new((x, y1, z)) for x, z in pts]
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    for i in range(len(pts)):
        j = (i + 1) % len(pts)
        bm.faces.new((a[i], b[i], b[j], a[j]))
    return bm


def box(x0, x1, y0, y1, z0, z1):
    return slab([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], y0, y1)


def lathe(profile, n=96, closed=False):
    """Тело вращения вокруг z по точкам (радиус, высота). closed — профиль замкнут (кольцо)."""
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        if r < 1e-6:
            rings.append([bm.verts.new((0, 0, z))])
        else:
            rings.append([bm.verts.new((r * math.cos(2 * math.pi * i / n), r * math.sin(2 * math.pi * i / n), z))
                          for i in range(n)])
    for a, b in list(zip(rings, rings[1:])) + ([(rings[-1], rings[0])] if closed else []):
        for i in range(n):
            j = (i + 1) % n
            if len(a) == 1:
                bm.faces.new((a[0], b[i], b[j]))
            elif len(b) == 1:
                bm.faces.new((a[i], b[0], a[j]))
            else:
                bm.faces.new((a[i], b[i], b[j], a[j]))
    return bm


def moved(bm, m):
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
    return bm


def stroke(points, width):
    """Полоска постоянной ширины вдоль ломаной — контур для slab."""
    left, right = [], []
    for i, p in enumerate(points):
        a, b = Vector(points[max(i - 1, 0)]), Vector(points[min(i + 1, len(points) - 1)])
        t = (b - a).normalized()
        n = Vector((-t.y, t.x)) * width / 2
        left.append(tuple(Vector(p) + n))
        right.append(tuple(Vector(p) - n))
    return left + right[::-1]


# --- Книга ------------------------------------------------------------------
def book(design="network", volume=1, ribbon="red_mid"):
    """Твёрдая обложка, лицо и обрез: по светлому обрезу книга узнаётся и в маленькой ячейке.
    Цвет и рисунок — item_covers.COVERS. Том — число чёрточек внизу обложки и толщина. Слов нет."""
    cover, ink, accent, picture = COVERS[design]
    if cover == ribbon:
        ribbon = "yellow_mid"
    thick = 0.030 + 0.005 * (volume - 1)
    w, h, t = 0.142, 0.205, 0.0032              # крышка: ширина, высота, толщина
    hy = thick / 2
    parts = [
        Part("cover_front", box(0.0, w, -hy, -hy + t, 0, h), cover, "card", bevel=0.0011),
        Part("cover_back", box(0.0, w, hy - t, hy, 0, h), cover, "card", bevel=0.0011),
    ]
    # корешок: дуга от крышки до крышки
    n = 10
    arc = [(-0.006 * math.sin(math.pi * i / n), -hy + thick * i / n) for i in range(n + 1)]
    spine = slab([(x, y) for x, y in arc] + [(0.004, hy), (0.004, -hy)], 0, h)
    parts.append(Part("spine", moved(spine, Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))),
                      cover, "card"))
    # блок страниц утоплен под крышки
    ins, py = 0.005, hy - t
    parts.append(Part("pages", box(0.002, w - ins, -py, py, ins, h - ins), "cream", "paper", line=False))
    # тень крышки на обрезе и линии листов
    parts.append(Part("page_shade_top", box(0.002, w - ins, -py, -py + 0.0032, h - ins, h - ins + 0.0002),
                      "cream", "paper", line=False, role="shade"))
    for i, k in enumerate((0.36, 0.58, 0.80)):
        y = -py + 2 * py * k
        a, b = ((0.02, 0.86), (0.10, 1.0), (0.0, 0.72))[i]
        parts.append(Part("leaf_%d" % i, box(w - ins, w - ins + 0.0002, y - 0.0005, y + 0.0005,
                                             ins + (h - 2 * ins) * a, h - ins - (h - 2 * ins) * (1 - b)),
                          "sand_dark", "paper", line=False, role="shade"))
        parts.append(Part("leaf_top_%d" % i, box(0.002 + w * a * 0.5, (w - ins) * b, y - 0.0005, y + 0.0005,
                                                 h - ins, h - ins + 0.0002), "sand_dark", "paper", line=False))
    # ляссе свисает из-под блока
    parts.append(Part("ribbon", slab([(0.092, -0.022), (0.099, -0.016), (0.106, -0.022), (0.106, 0.01), (0.092, 0.01)],
                                     -0.0008, 0.0008), ribbon, "card"))
    # оформление лица: жёлоб у корешка, рамка, сеть, строки названия
    f = -hy - 0.0003
    face = lambda nm, pts, col, role="face": parts.append(  # noqa: E731
        Part(nm, slab(pts, f, -hy + 0.0005), col, "card", line=False, role=role))
    face("hinge", [(0.011, 0.0012), (0.0145, 0.0012), (0.0145, h - 0.0012), (0.011, h - 0.0012)], cover, "shade")
    paint = {"ink": ink, "acc": accent, "bg": cover, "dark": "black"}
    cx, cz, k = 0.0785, 0.134, 0.050
    for i, (pts, col) in enumerate(picture()):
        f -= 0.0001
        face("art_%d" % i, [(cx + x * k, cz + z * k) for x, z in pts], paint[col])
    face("title", round_rect(0.092, 0.0110, 0.002, cx=0.0785, cz=0.055), ink)
    for i in range(volume):
        face("volume_%d" % i, round_rect(0.0070, 0.0200, 0.0015, cx=0.036 + i * 0.0125, cz=0.026), accent)
    return parts, pose(yaw=-30, roll=-9)


# --- Флешка -----------------------------------------------------------------
def slab_hole(outer, inner, y0, y1):
    """То же, что slab, со сквозным вырезом inner."""
    bm = bmesh.new()
    rims = []
    for y in (y0, y1):
        edges, loops = [], []
        for pts in (outer, inner):
            vs = [bm.verts.new((x, y, z)) for x, z in pts]
            edges += [bm.edges.new((vs[i], vs[(i + 1) % len(vs)])) for i in range(len(vs))]
            loops.append(vs)
        bmesh.ops.triangle_fill(bm, edges=edges, use_beauty=True, use_dissolve=False, normal=(0, -1, 0))
        rims.append(loops)
    for a, b in zip(*rims):
        for i in range(len(a)):
            j = (i + 1) % len(a)
            bm.faces.new((a[i], b[i], b[j], a[j]))
    return bm


def usb(body="blue_vivid", plate="snow"):
    """Прямоугольный корпус, стальной разъём с двумя окошками, ушко — сквозная прорезь
    в корпусе, без кольца (разработчик, 23.12.2026). Цвет корпуса — вариант
    (gameplay/inventory.md: пять-шесть цветов в магазине)."""
    L, W, ty = 0.0440, 0.0176, 0.0040           # корпус: длина, ширина, половина толщины
    end = L / 2
    slot_x = -end + 0.0042
    parts = [
        Part("body", slab_hole(round_rect(L, W, 0.0016, 4), round_rect(0.0034, 0.0084, 0.0015, 4, cx=slot_x),
                               -ty, ty), body, "plastic", bevel=0.0006),
        Part("plug", box(end - 0.001, end + 0.0150, -0.00225, 0.00225, -0.0060, 0.0060), "steel_light", "metal",
             bevel=0.0004),
        Part("plug_shade", box(end, end + 0.0012, -0.0023, 0.0023, -0.00605, 0.00605), "steel_light", "metal",
             line=False, role="shade"),
        Part("plug_mouth", box(end + 0.0149, end + 0.0152, -0.0016, 0.0016, -0.0052, 0.0052), "black", "plastic",
             line=False),
        Part("plug_tongue", box(end + 0.0149, end + 0.0153, 0.0001, 0.0014, -0.0048, 0.0048), "snow", "plastic",
             line=False),
    ]
    for s in (-1, 1):
        parts.append(Part("hole_%d" % s, box(end + 0.0062, end + 0.0088, -0.00235, -0.0018, s * 0.0027 - 0.0012,
                                             s * 0.0027 + 0.0012), "black", "plastic", line=False))
    # лицо: шов колпачка, наклейка, индикатор
    f, f0 = -ty - 0.00015, -ty + 0.0004
    seam = end - 0.0075
    parts.append(Part("seam", slab([(seam - 0.0003, -W / 2 + 0.0006), (seam + 0.0003, -W / 2 + 0.0006),
                                    (seam + 0.0003, W / 2 - 0.0006), (seam - 0.0003, W / 2 - 0.0006)], f, f0),
                      body, "plastic", line=False, role="shade"))
    parts.append(Part("plate", slab(round_rect(0.0190, 0.0104, 0.0005, 2, cx=-0.0010), f, f0), plate, "paper",
                      line=False))
    for nm, w, cz in (("line_1", 0.0140, 0.0018), ("line_2", 0.0090, -0.0018)):
        parts.append(Part(nm, slab(round_rect(w, 0.0011, 0.0002, 1, cx=-0.0085 + w / 2, cz=cz), f - 0.0001, f0),
                          "grey", "paper", line=False))
    parts.append(Part("led", slab(ellipse(0.0008, 0.0008, cx=seam + 0.0038, cz=0.0), f, f0), "lime_vivid", "plastic",
                      line=False, role="glow"))
    return parts, pose(yaw=-24, roll=-42, pitch=-10)


# --- Бумажный стаканчик кофе ------------------------------------------------
def coffee(paper="cream", sleeve="brown_mid", lid="snow", mark="cream"):
    """Стакан на вынос: белая крышка с бортиком, картонный пояс с зерном. Силуэт держат крышка и конус."""
    z0, z1, r0, r1 = 0.0, 0.108, 0.0285, 0.0420
    rad = lambda z: r0 + (r1 - r0) * (z - z0) / (z1 - z0)   # noqa: E731  радиус стенки на высоте
    sl0, sl1, st = 0.034, 0.080, 0.0011

    def band(a, b, out):
        return lathe([(rad(a) - 0.001, a), (rad(a) + out, a), (rad(b) + out, b), (rad(b) - 0.001, b)], closed=True)

    parts = [
        Part("cup", lathe([(0, 0.004), (r0 - 0.0022, 0.004), (r0 - 0.0014, 0.0), (r0, 0.0), (r1, z1), (0, z1)]),
             paper, "paper"),
        Part("foot_line", band(0.0050, 0.0056, 0.0001), paper, "paper", line=False, role="shade"),
        Part("sleeve", band(sl0, sl1, st), sleeve, "card", bevel=0.0004),
        Part("sleeve_shade", band(sl0 - 0.0035, sl0, 0.0001), paper, "paper", line=False, role="shade"),
        Part("lid_shade", band(z1 - 0.0065, z1, 0.0001), paper, "paper", line=False, role="shade"),
        # крышка: юбка, валик, ступень, приподнятый верх с углублением
        Part("lid", lathe([(r1 - 0.001, z1 - 0.004), (r1 + 0.0030, z1 - 0.004), (r1 + 0.0036, z1 - 0.0015),
                           (r1 + 0.0036, z1 + 0.0015), (r1 + 0.0022, z1 + 0.0036), (r1 - 0.0010, z1 + 0.0040),
                           (r1 - 0.0036, z1 + 0.0130), (r1 - 0.0050, z1 + 0.0142), (r1 - 0.0076, z1 + 0.0142),
                           (r1 - 0.0092, z1 + 0.0108), (0, z1 + 0.0108)]), lid, "plastic", smooth=50),
    ]

    # углубление крышки в тени со стороны света, отверстие для питья
    rr = r1 - 0.0094
    crescent = [(rr * math.cos(math.radians(a)), rr * math.sin(math.radians(a))) for a in range(110, 291, 6)]
    n = len(crescent) - 1
    crescent += [(x * (1 - 0.24 * math.sin(math.pi * i / n)), y * (1 - 0.24 * math.sin(math.pi * i / n)))
                 for i, (x, y) in list(enumerate(crescent))[-2:0:-1]]      # серп: к концам сходит на нет
    flat = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))   # (x, толщина, z) -> плашмя
    parts.append(Part("lid_well", moved(slab(crescent, z1 + 0.0104, z1 + 0.0110), flat), lid, "plastic",
                      line=False, role="shade"))
    # отверстие у дальнего правого края: у ближнего его закрывает бортик
    sip = moved(slab(round_rect(0.0130, 0.0056, 0.0027), z1 + 0.0104, z1 + 0.0112), flat)
    parts.append(Part("sip", moved(sip, Matrix.Rotation(math.radians(-38), 4, "Z") @ Matrix.Translation((0, 0.0245, 0))),
                      "brown_deep", "paper", line=False))

    # зерно на поясе: плоский рисунок, завёрнутый на конус
    def wrap(bm, az, zc, out):
        # плоский рисунок режется на полоски: иначе его середина проваливается под круглую стенку
        for k in range(-12, 13):
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(k * 0.0015, 0, 0),
                                   plane_no=(1, 0, 0))
        for v in bm.verts:
            z = zc + v.co.z
            r = rad(z) + st + (out if v.co.y < 0 else -0.0004)
            a = math.radians(az) + v.co.x / rad(zc)
            v.co = Vector((r * math.cos(a), r * math.sin(a), z))
        return bm

    tilt = math.radians(28)
    rot = lambda pts: [(x * math.cos(tilt) - z * math.sin(tilt), x * math.sin(tilt) + z * math.cos(tilt))  # noqa: E731
                       for x, z in pts]
    az, zc = -97, (sl0 + sl1) / 2
    parts.append(Part("bean", wrap(slab(rot(ellipse(0.0100, 0.0140, 48)), -1, 1), az, zc, 0.0003), mark, "paper",
                      line=False))
    s = [(0.0030 * math.sin(math.pi * k / 8), 0.0142 * k / 8) for k in range(-8, 9)]
    parts.append(Part("bean_cut", wrap(slab(rot(stroke(s, 0.0026)), -1, 1), az, zc, 0.0005), sleeve, "card",
                      line=False))
    return parts, pose(roll=6)


# --- Кружка домашнего кофе ----------------------------------------------------
def tube(path, wide, thick, n=20):
    """Ручка: овальное сечение вдоль плавной линии в плоскости (x, z). wide — по y, thick — поперёк линии."""
    bm = bmesh.new()
    rings = []
    for i, p in enumerate(path):
        a, b = Vector(path[max(i - 1, 0)]), Vector(path[min(i + 1, len(path) - 1)])
        t = (b - a).normalized()
        rings.append([bm.verts.new((p[0] - t.y * thick / 2 * math.cos(2 * math.pi * k / n), wide / 2 * math.sin(2 * math.pi * k / n),
                                    p[1] + t.x * thick / 2 * math.cos(2 * math.pi * k / n))) for k in range(n)])
    for a, b in zip(rings, rings[1:]):
        for k in range(n):
            j = (k + 1) % n
            bm.faces.new((a[k], b[k], b[j], a[j]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1][::-1])
    return bm


def mug(glaze="teal_mid", inside="cream", stripe="cream"):
    """Керамическая кружка с кофе: ручка сбоку и тёмный кофе в светлом нутре. Рядом с бумажным стаканчиком
    отличается силуэтом — ниже, шире, с ручкой — и цветом."""
    r, h, wall, level = 0.0410, 0.0900, 0.0036, 0.0800
    # к верху кружка чуть шире: ровный цилиндр при взгляде сверху и без перспективы кажется сужающимся
    # (заметил разработчик, 23.12.2026)
    foot = 0.0375
    wide = lambda z: foot + (r - foot) * z / h  # noqa: E731
    ri = r - wall
    # ручка: полукруг, прижатый к стенке; концы утоплены в толщину стенки
    c, rx, rz = 0.047, 0.0250, 0.0245
    arc = [(wide(c + rz * math.sin(math.radians(a))) - 0.0028 + rx * math.cos(math.radians(a)) ** 0.8, c + rz * math.sin(math.radians(a)))
           for a in range(-88, 89, 8)]
    f = 0.0001
    ring = lambda a, b: lathe([(wide(a) - 0.001, a), (wide(a) + f, a), (wide(b) + f, b),  # noqa: E731
                               (wide(b) - 0.001, b)], closed=True)
    parts = [
        Part("handle", tube(arc, 0.0125, 0.0080), glaze, "plastic", smooth=80),
        Part("body", lathe([(0, 0.0015), (foot - 0.0070, 0.0015), (foot - 0.0060, 0.0), (foot - 0.0038, 0.0),
                            (foot - 0.0014, 0.0012), (wide(0.0036) - 0.0003, 0.0036), (wide(0.0066), 0.0066),
                            (wide(h - 0.0018), h - 0.0018), (r - 0.0008, h - 0.0004),
                            (r - wall / 2, h)]), glaze, "plastic", smooth=50),
        Part("inside", lathe([(r - wall / 2, h), (ri + 0.0008, h - 0.0004), (ri, h - 0.0018), (wide(level) - wall, level - 0.002)]),
             inside, "plastic", line=False, smooth=50),
        Part("drink", lathe([(0, level), (ri + 0.0005, level)]), "brown_deep", "paper", line=False),
        Part("stripe", ring(0.0200, 0.0260), stripe, "paper", line=False),
        Part("stripe_thin", ring(0.0295, 0.0312), stripe, "paper", line=False),
    ]
    # кофе: тень стенки со стороны света серпом и светлый ободок-отблеск напротив
    flat = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))

    def sickle(a0, a1, ro, deep):
        n = 30
        out = [(ro * math.cos(math.radians(a0 + (a1 - a0) * i / n)), ro * math.sin(math.radians(a0 + (a1 - a0) * i / n)))
               for i in range(n + 1)]
        back = [(x * (1 - deep * math.sin(math.pi * i / n)), y * (1 - deep * math.sin(math.pi * i / n)))
                for i, (x, y) in list(enumerate(out))[-2:0:-1]]
        return moved(slab(out + back, level - 0.0003, level + 0.0003), flat)

    parts.append(Part("drink_shade", sickle(110, 290, ri, 0.24), "brown_deep", "paper", line=False, role="shade"))
    parts.append(Part("drink_light", sickle(5, 80, ri * 0.86, 0.10), "brown_mid", "paper", line=False))
    return parts, pose(yaw=-14, roll=3)


ITEMS = {"book": book, "usb": usb, "coffee": coffee, "mug": mug}
# Варианты одного предмета; имя варианта — конец имени файла: item_book_chip_1.png, item_usb_red.png
VARIANTS = {
    "book": {**{"%s_1" % k: {"design": k} for k in COVERS},
             "network_2": {"design": "network", "volume": 2}},
    "usb": {"blue": {}, "grey": {"body": "grey"}, "orange": {"body": "orange_vivid"}, "red": {"body": "red_vivid"},
            "green": {"body": "green_vivid"}, "black": {"body": "graphite"}},
}
