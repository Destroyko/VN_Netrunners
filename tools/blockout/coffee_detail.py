"""Кофеварка кухни: упростить до детализации соседей (пилот «одна детализация», 04.12.2026).

Рядом с доработанной микроволновкой (`microwave_detail.py`) кофеварка выглядела плотнее всего
на столешнице. Разработчик: «может тогда кофеварку немного упростить». Что шумело в кадре:
- решётка поддона — около двадцати тонких прутьев (`metal bars`): с расстояния кадра — рябь;
  вместо неё девять широких планок `cm_grate` того же материала;
- две лампочки по 5 мм (`lamps`) — в кадре точки, убраны.
Переключатели, ручка, рожок и паровая трубка остаются: это и есть средняя детализация.

Исходные части не удаляются, а прячутся (окно и рендер); `clear()` возвращает как было.

В открытом Blender: `import coffee_detail as C; C.build()`, вернуть — `C.clear()`.
"""

import bmesh
import bpy
from mathutils import Vector

BODY = "Coffe machine"
COLL = "Coffe machine"
PREFIX = "cm_"
HIDE = ["metal bars", "lamps"]
# решётка: прутья лежат вдоль x (спереди назад), ряд — по y
GRATE = {"x": (0.547, 0.651), "y": (-0.068, 0.143), "z": (0.926, 0.930), "bars": 9, "gap": 0.007}
MAT = "pal_metal_silver"


def clear():
    for ob in [o for o in bpy.data.objects if o.name.startswith(PREFIX)]:
        me = ob.data
        bpy.data.objects.remove(ob, do_unlink=True)
        if me is not None and me.users == 0:
            bpy.data.meshes.remove(me)
    for name in HIDE:
        ob = bpy.data.objects.get(name)
        if ob is not None:
            ob.hide_render = False
            ob.hide_set(False)


def _grate(bm):
    (x0, x1), (y0, y1), (z0, z1) = GRATE["x"], GRATE["y"], GRATE["z"]
    n, gap = GRATE["bars"], GRATE["gap"]
    w = (y1 - y0 - gap * (n - 1)) / n
    for k in range(n):
        ya = y0 + k * (w + gap)
        res = bmesh.ops.create_cube(bm, size=1.0)
        lo, hi = (x0, ya, z0), (x1, ya + w, z1)
        for v in res["verts"]:
            v.co = Vector([lo[i] + (v.co[i] + 0.5) * (hi[i] - lo[i]) for i in range(3)])


def build():
    clear()
    me = bpy.data.meshes.new(PREFIX + "grate")
    bm = bmesh.new()
    _grate(bm)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(bpy.data.materials.get(MAT))
    ob = bpy.data.objects.new(PREFIX + "grate", me)
    (bpy.data.collections.get(COLL) or bpy.context.scene.collection).objects.link(ob)
    body = bpy.data.objects[BODY]
    ob.parent = body
    ob.matrix_parent_inverse = body.matrix_world.inverted()
    bev = ob.modifiers.new("bevel", "BEVEL")
    bev.width = 0.0015
    bev.segments = 2
    bev.use_clamp_overlap = True
    for name in HIDE:
        src = bpy.data.objects.get(name)
        if src is not None:
            src.hide_render = True
            src.hide_set(True)
    return [o.name for o in bpy.data.objects if o.name.startswith(PREFIX)]


if __name__ == "__main__":
    print("[coffee] %s" % build())
