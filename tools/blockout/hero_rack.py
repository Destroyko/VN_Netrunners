"""Каркасный стеллаж в комнате героя на месте шкафа-купе (03.12.2026).

Разработчик: шкаф закрывал треть кадра глухой плоскостью. Открытый стеллаж — хранилище комнаты
(`room_storage`, `docs/gameplay/inventory.md`): коробки, корзины и книги на виду. Шкаф для одежды
переехал к двери, вне кадра. Каркас — чёрная профильная труба, как ножки стола и кронштейны
настенной полки; полки — то же дерево, что у неё.

Под передним краем полок — алюминиевый профиль светодиодной ленты: вечером и ночью лента подсвечивает
полку под собой (`room_frames.rack_led`, цвет и сила — в `PHASES` и `LED_COLOR` там же). Лента и
профиль — вещи героя: в пустой комнате их нет (`hero_empty.py`).

Скрипт пересобирает коллекцию «Стеллаж» целиком; запускать в окне Blender (через MCP или «Скриптинг»)
или с `-b ... --python`, сохранение файла — руками.
"""

import bmesh
import bpy
import mathutils

COLL = "Стеллаж"
# Стоит у правой стены (x 3,34) в углу у окна: ближняя к камере часть стены в кадр не входит.
# Вешалка с курткой переехала на стену ближе к двери
RACK = {"x": (2.95, 3.33), "y": (6.56, 7.36), "top": 1.78}
SHELVES = (0.10, 0.50, 0.90, 1.30, 1.70)     # верх полки, м
TUBE = 0.03                                  # стойки 30×30
RAIL = (0.03, 0.02)                          # уголок под полкой: высота, толщина
BOARD = 0.018
BRACE = 0.004                                # радиус тяжей крест-накрест на боковинах
# Профиль ленты под передней кромкой: под каждой полкой, кроме нижней (она светит на пол)
LED = {"under": SHELVES[1:], "inset": 0.035, "size": (0.012, 0.008)}
MAT = {"metal": "pal_metal_black", "wood": "pal_wood_brown_mid", "profile": "pal_metal_silver"}


def _box(name, lo, hi, mat, bevel=0.0, parent=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    c = [(a + b) / 2 for a, b in zip(lo, hi)]
    s = [b - a for a, b in zip(lo, hi)]
    for v in bm.verts:
        v.co = mathutils.Vector((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    ob.location = c
    me.materials.append(bpy.data.materials[MAT[mat]])
    if bevel:
        bv = ob.modifiers.new("bevel", "BEVEL")
        bv.width = bevel
        bv.segments = 2
        bv.limit_method = "ANGLE"
    _link(ob)
    return ob


def _rod(name, a, b, r, mat):
    a, b = mathutils.Vector(a), mathutils.Vector(b)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=r, radius2=r, depth=(b - a).length)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    ob.location = (a + b) / 2
    ob.rotation_euler = (b - a).to_track_quat("Z", "Y").to_euler()
    me.materials.append(bpy.data.materials[MAT[mat]])
    _link(ob)
    return ob


TARGET = [COLL]                              # куда кладёт _link: мебель или вещи героя


def _link(ob):
    bpy.data.collections[TARGET[0]].objects.link(ob)


def _coll(name, parent):
    coll = bpy.data.collections.get(name)
    if coll is None:
        coll = bpy.data.collections.new(name)
        par = bpy.data.collections.get(parent) if parent else None
        (par.children if par else bpy.context.scene.collection.children).link(coll)
    for ob in list(coll.objects):
        me = ob.data
        bpy.data.objects.remove(ob)
        if me is not None and me.users == 0:
            bpy.data.meshes.remove(me)
    return coll


def clear():
    _coll(ITEMS, "ГГ · декор")
    return _coll(COLL, None)


def led_strips():
    """Отрезки ленты: (x, y0, y1, z) — середина профиля по глубине, низ профиля."""
    x1 = RACK["x"][0] + LED["inset"]
    (y0, y1) = RACK["y"]
    return [(x1, y0 + TUBE, y1 - TUBE, z - BOARD - LED["size"][1]) for z in LED["under"]]


def build():
    clear()
    (x0, x1), (y0, y1), top = RACK["x"], RACK["y"], RACK["top"]
    t = TUBE
    for i, (x, y) in enumerate(((x0, y0), (x0, y1 - t), (x1 - t, y0), (x1 - t, y1 - t))):
        _box("rack_post_%d" % i, (x, y, 0.012), (x + t, y + t, top), "metal", bevel=0.003)
        _box("rack_foot_%d" % i, (x + 0.004, y + 0.004, 0.0), (x + t - 0.004, y + t - 0.004, 0.012), "metal")
    rh, rt = RAIL
    for k, z in enumerate(SHELVES):
        zb = z - BOARD
        # уголки по длине (спереди и сзади) и по глубине (на боковинах)
        _box("rack_rail_f%d" % k, (x0, y0 + t, zb - rh), (x0 + rt, y1 - t, zb), "metal")
        _box("rack_rail_b%d" % k, (x1 - rt, y0 + t, zb - rh), (x1, y1 - t, zb), "metal")
        _box("rack_rail_l%d" % k, (x0 + t, y0, zb - rh), (x1 - t, y0 + rt, zb), "metal")
        _box("rack_rail_r%d" % k, (x0 + t, y1 - rt, zb - rh), (x1 - t, y1, zb), "metal")
        _box("rack_shelf_%d" % k, (x0 + 0.004, y0 + 0.004, zb), (x1 - 0.004, y1 - 0.004, z), "wood", bevel=0.002)
    # крест-накрест на обеих боковинах: стеллаж не выглядит хлипким
    lo, hi = SHELVES[0] - BOARD - rh, SHELVES[-1] - BOARD - rh
    for side, y in (("l", y0 + 0.006), ("r", y1 - 0.006)):
        _rod("rack_brace_%s0" % side, (x0 + t, y, lo), (x1 - t, y, hi), BRACE, "metal")
        _rod("rack_brace_%s1" % side, (x0 + t, y, hi), (x1 - t, y, lo), BRACE, "metal")
    TARGET[0] = ITEMS
    try:
        w, h = LED["size"]
        for k, (x, sy0, sy1, z) in enumerate(led_strips()):
            _box("rack_led_profile_%d" % k, (x - w / 2, sy0, z), (x + w / 2, sy1, z + h), "profile")
        fill()
    finally:
        TARGET[0] = COLL
    return bpy.data.collections[COLL]


# ---- вещи на полках ----------------------------------------------------------------------------
ITEMS = "Стеллаж · вещи"                      # вещи героя: внутри «ГГ · декор», в пустой комнате скрыты

# Что стоит на полке: (номер полки, вид, от y, ширина по y, высота, глубина, материал, наклон°).
# y — от ближнего к камере края полки (без стоек). Вид: bin — тканевый короб без крышки,
# crate — пластиковый ящик с крышкой, basket — плетёная корзина (короб с полосами)
FILL = [
    (1, "bin", 0.02, 0.34, 0.24, 0.32, "pal_fabric_graphite", 0),
    (1, "bin", 0.38, 0.34, 0.24, 0.32, "pal_fabric_teal_dark", 0),
    (2, "basket", 0.36, 0.36, 0.20, 0.30, "pal_wood_sand_mid", 0),
    (3, "crate", 0.02, 0.40, 0.22, 0.32, "pal_plastic_graphite", 0),
]
# Книги — копии книг гостиной (`TV Unit.0xx`, коллекция «Гостиная · книжный стеллаж»): той же
# толщины и тех же приглушённых цветов, что и на настенной полке героя. Сетка общая с оригиналом.
# (полка, от y, книги стоя корешком к комнате; последняя завалилась в пустоту на угол наклона)
BOOK_ROW = (2, 0.02, ["TV Unit.050", "TV Unit.047", "TV Unit.035", "TV Unit.049", "TV Unit.032",
                      "TV Unit.066", "TV Unit.060", "TV Unit.033"], 12.0)
# (полка, от y, книги плашмя снизу вверх)
BOOK_STACK = (3, 0.47, ["TV Unit.051", "TV Unit.053", "TV Unit.058"])


def _mat(name, fallback="pal_paper_steel_mid"):
    return bpy.data.materials.get(name) or bpy.data.materials[fallback]


def _open_box(name, lo, hi, mat, wall=0.006):
    """Короб без крышки: куб без верхней грани с толщиной стенок."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    s = [b - a for a, b in zip(lo, hi)]
    for v in bm.verts:
        v.co = mathutils.Vector((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2]))
    top = [f for f in bm.faces if f.normal.z > 0.9]
    bmesh.ops.delete(bm, geom=top, context="FACES")
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    ob.location = [(a + b) / 2 for a, b in zip(lo, hi)]
    me.materials.append(_mat(mat))
    so = ob.modifiers.new("wall", "SOLIDIFY")
    so.thickness = wall
    so.offset = -1.0
    bv = ob.modifiers.new("bevel", "BEVEL")
    bv.width = 0.008
    bv.segments = 3
    bv.limit_method = "ANGLE"
    _link(ob)
    return ob


def _box_mat(name, lo, hi, mat, bevel=0.0):
    ob = _box(name, lo, hi, "wood", bevel)
    ob.data.materials[0] = _mat(mat)
    return ob


def fill():
    x0, x1 = RACK["x"][0] + TUBE, RACK["x"][1] - TUBE
    yb = RACK["y"][0] + TUBE
    for i, (shelf, kind, y, w, h, d, mat, tilt) in enumerate(FILL):
        z = SHELVES[shelf]
        xa = x0 + 0.01                         # к комнате край вещи почти вровень с полкой
        lo, hi = (xa, yb + y, z), (xa + d, yb + y + w, z + h)
        n = "rack_item_%02d_%s" % (i, kind)
        if kind == "bin":
            _open_box(n, lo, hi, mat)
        elif kind == "basket":
            ob = _open_box(n, lo, hi, mat, wall=0.008)
            # плетение — полосы потемнее по высоте
            for k in range(1, 4):
                zz = z + h * k / 4.0
                _box_mat(n + "_band%d" % k, (lo[0] - 0.002, lo[1] - 0.002, zz - 0.006),
                         (hi[0] + 0.002, hi[1] + 0.002, zz + 0.006), "pal_wood_brown_mid")
        elif kind == "crate":
            _box_mat(n, lo, (hi[0], hi[1], hi[2] - 0.02), mat, bevel=0.01)
            _box_mat(n + "_lid", (lo[0] - 0.006, lo[1] - 0.006, hi[2] - 0.022),
                     (hi[0] + 0.006, hi[1] + 0.006, hi[2]), mat, bevel=0.006)
    books()


def _copy(src_name, name, rot):
    """Копия предмета с общей сеткой, повёрнутая матрицей rot (мировые оси)."""
    src = bpy.data.objects[src_name]
    ob = src.copy()
    ob.name = name
    ob.parent = None
    ob.rotation_mode = "XYZ"
    ob.rotation_euler = rot.to_euler()
    ob.scale = src.scale
    _link(ob)
    return ob


def _put(ob, x=None, y=None, z=None):
    """Сдвинуть предмет, чтобы низ его рамки встал в точку (по заданным осям). Возвращает рамку."""
    bpy.context.view_layer.update()
    pts = [ob.matrix_world @ mathutils.Vector(c) for c in ob.bound_box]
    lo = mathutils.Vector([min(p[i] for p in pts) for i in range(3)])
    for i, v in enumerate((x, y, z)):
        if v is not None:
            ob.location[i] += v - lo[i]
    bpy.context.view_layer.update()
    pts = [ob.matrix_world @ mathutils.Vector(c) for c in ob.bound_box]
    return (mathutils.Vector([min(p[i] for p in pts) for i in range(3)]),
            mathutils.Vector([max(p[i] for p in pts) for i in range(3)]))


def books():
    import math
    xa = RACK["x"][0] + TUBE + 0.01
    yb = RACK["y"][0] + TUBE
    # в гостиной книги повёрнуты на 180°: корешок смотрит в -x, к комнате — как и здесь
    spine = mathutils.Matrix.Rotation(math.pi, 3, "Z")
    shelf, y0, names, tilt = BOOK_ROW
    y = yb + y0
    for k, src in enumerate(names):
        rot = spine
        if k == len(names) - 1 and tilt:
            rot = mathutils.Matrix.Rotation(math.radians(-tilt), 3, "X") @ spine
        ob = _copy(src, "rack_book_%02d" % k, rot)
        lo, hi = _put(ob, xa, y, SHELVES[shelf])
        y = hi.y + 0.001
    shelf, y0, names = BOOK_STACK
    z = SHELVES[shelf]
    lying = mathutils.Matrix.Rotation(math.radians(90), 3, "X") @ spine
    for k, src in enumerate(names):
        turn = mathutils.Matrix.Rotation(math.radians((-4, 3, -2)[k % 3]), 3, "Z")
        ob = _copy(src, "rack_book_stack_%d" % k, turn @ lying)
        lo, hi = _put(ob, xa + 0.01 * (k % 2), yb + y0 + 0.012 * (k % 2), z)
        z = hi.z + 0.0005


if __name__ == "__main__":
    build()
