"""Книги на навесной полке героя (левая стена) — те же, что на стеллаже: из гостиной.

Разработчик (04.12.2026): на полках слева лежат миниатюрные книги ярких цветов, рядом со стеллажом,
где книги из гостиной крупнее и мягче по цвету, они бросаются в глаза. Прежние книги (коллекции
«Books» и «Books.001», высота 12–15 см) прячутся; на нижнюю доску встаёт ряд копий книг гостиной
(общая сетка, высота 19–25 см — между досками 27,5 см), корешками в комнату, последняя наклонена;
справа от стакана с карандашами — стопка из трёх лежащих.

Копии — в коллекции «Полка · книги» внутри «ГГ · декор»: в пустой комнате их нет, как и других вещей
героя (`hero_empty.py`). Повторный запуск ставит заново; `clear()` убирает копии и возвращает старые.

В открытом Blender: `import shelf_books as S; S.build()`, вернуть — `S.clear()`.
"""

import math

import bpy
import mathutils

OLD = ["Books", "Books.001"]
COLL = "Полка · книги"
PARENT = "ГГ · декор"
PREFIX = "shelf_book_"
PLANK = {"front": 0.35, "top": 1.32}          # передний край книг и верх нижней доски
ROW = (6.075, ["TV Unit.052", "TV Unit.056", "TV Unit.075", "TV Unit.061", "TV Unit.084",
              "TV Unit.063", "TV Unit.059", "TV Unit.053", "TV Unit.065", "TV Unit.077"], 10.0)
STACK = (6.55, ["TV Unit.082", "TV Unit.116", "TV Unit.078"])   # 16,6 см вглубь: доска 21 см, стопка с поворотом


def _coll():
    c = bpy.data.collections.get(COLL)
    if c is None:
        c = bpy.data.collections.new(COLL)
        bpy.data.collections[PARENT].children.link(c)
    return c


def _old_objects():
    out = []
    for name in OLD:
        c = bpy.data.collections.get(name)
        if c is not None:
            out += [o for o in c.all_objects if o.type == "MESH"]
    return out


def clear():
    for ob in [o for o in bpy.data.objects if o.name.startswith(PREFIX)]:
        bpy.data.objects.remove(ob, do_unlink=True)
    for ob in _old_objects():
        ob.hide_render = False
        ob.hide_set(False)


def _copy(src_name, name, rot):
    src = bpy.data.objects[src_name]
    ob = src.copy()                                # сетка общая с книгой гостиной
    ob.name = name
    ob.parent = None
    ob.rotation_mode = "XYZ"
    ob.rotation_euler = rot.to_euler()
    ob.scale = src.scale
    _coll().objects.link(ob)
    return ob


def _box(ob):
    bpy.context.view_layer.update()
    pts = [ob.matrix_world @ mathutils.Vector(c) for c in ob.bound_box]
    return (mathutils.Vector([min(p[i] for p in pts) for i in range(3)]),
            mathutils.Vector([max(p[i] for p in pts) for i in range(3)]))


def _place(ob, y, z):
    """Передний край — к краю доски, левый бок — в y, низ — на z."""
    lo, hi = _box(ob)
    ob.location += mathutils.Vector((PLANK["front"] - hi.x, y - lo.y, z - lo.z))
    return _box(ob)


def build():
    clear()
    for ob in _old_objects():
        ob.hide_render = True
        ob.hide_set(True)
    # в гостиной книги повёрнуты на 180° и корешок смотрит в -x; на левой стене комната в +x — без поворота
    spine = mathutils.Matrix.Identity(3)
    y, names, tilt = ROW
    for k, src in enumerate(names):
        rot = spine
        if k == len(names) - 1 and tilt:
            rot = mathutils.Matrix.Rotation(math.radians(-tilt), 3, "X") @ spine
        lo, hi = _place(_copy(src, PREFIX + "%02d" % k, rot), y, PLANK["top"])
        y = hi.y + 0.001
    y0, names = STACK
    z = PLANK["top"]
    lying = mathutils.Matrix.Rotation(math.radians(90), 3, "X") @ spine
    for k, src in enumerate(names):
        turn = mathutils.Matrix.Rotation(math.radians((3, -4, 2)[k % 3]), 3, "Z")
        lo, hi = _place(_copy(src, PREFIX + "stack_%d" % k, turn @ lying), y0 - 0.005 * (k % 2), z)
        z = hi.z + 0.0005
    return [o.name for o in bpy.data.objects if o.name.startswith(PREFIX)]


if __name__ == "__main__":
    print("[shelf_books] %s" % build())
