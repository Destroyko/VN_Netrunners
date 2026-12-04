"""Стакан с карандашами на полке героя: упростить до детализации соседей (04.12.2026).

Разработчик: стакан на полке слишком детализирован и выделяется. Отчёт `detail_report.py`: в кадре
комнаты он самый плотный из заметных предметов (≈1000 треугольников на тысячу пикселей). Причины:
- плетёный стакан (`Ratten Pen Cup`, 25 тыс. граней) — каждый прутик смоделирован, в кадре — мелкий
  узор; вместо него простой квадратный стакан `pcup_cup` того же размера и цвета;
- в пучке (`cutter.001`) 22 цвета палитры на пятне в палец толщиной — пестрота; цвета сводятся к
  десяти (таблица REMAP) заменой материала на объекте, сетка и её материалы не трогаются.

Исходный стакан прячется, не удаляется; `clear()` возвращает всё как было.

В открытом Blender: `import pencil_cup_detail as P; P.build()`, вернуть — `P.clear()`.
"""

import bmesh
import bpy
from mathutils import Vector

CUP = "Ratten Pen Cup"
CONTENT = "cutter.001"
PREFIX = "pcup_"
WALL = 0.004
BEVEL = 0.002
# пестрота пучка: 22 цвета → 10 (чёрный, графит, серебро, кремовый, красный, синий, голубая линейка,
# жёлтый, салатовый, оранжевые ножницы)
REMAP = {
    "pal_paper_brown_deep": "pal_paper_black",
    "pal_paper_red_vivid": "pal_paper_red_mid",
    "pal_paper_red_dark": "pal_paper_red_mid",
    "pal_paper_grey": "pal_paper_graphite",
    "pal_paper_orange_light": "pal_paper_cream",
    "pal_paper_steel_light": "pal_paper_silver",
    "pal_paper_snow": "pal_paper_cream",
    "pal_paper_green_light": "pal_paper_lime_mid",
    "pal_paper_lime_light": "pal_paper_lime_mid",
    "pal_paper_lime_vivid": "pal_paper_lime_mid",
    "pal_paper_yellow_light": "pal_paper_yellow_vivid",
    "pal_paper_yellow_dark": "pal_paper_yellow_vivid",
}


def _bounds(ob):
    """Рамка в осях самого объекта: стакан повёрнут, рамка в осях мира была бы шире."""
    pts = [Vector(c) for c in ob.bound_box]
    return [min(p[i] for p in pts) for i in range(3)], [max(p[i] for p in pts) for i in range(3)]


def clear():
    for ob in [o for o in bpy.data.objects if o.name.startswith(PREFIX)]:
        me = ob.data
        bpy.data.objects.remove(ob, do_unlink=True)
        if me is not None and me.users == 0:
            bpy.data.meshes.remove(me)
    cup = bpy.data.objects.get(CUP)
    if cup is not None:
        cup.hide_render = False
        cup.hide_set(False)
    content = bpy.data.objects.get(CONTENT)
    if content is not None:
        for slot in content.material_slots:
            slot.link = "DATA"


def _cup_mesh(lo, hi, wall):
    """Стакан без дна сверху: брусок, верхняя грань вдавлена внутрь на толщину стенки."""
    bm = bmesh.new()
    res = bmesh.ops.create_cube(bm, size=1.0)
    for v in res["verts"]:
        v.co = Vector([lo[i] + (v.co[i] + 0.5) * (hi[i] - lo[i]) for i in range(3)])
    bm.faces.ensure_lookup_table()
    top = max(bm.faces, key=lambda f: f.calc_center_median().z)
    bmesh.ops.inset_individual(bm, faces=[top], thickness=wall)
    bmesh.ops.translate(bm, vec=Vector((0, 0, -(hi[2] - lo[2] - wall))), verts=list(top.verts))
    return bm


def build():
    clear()
    cup = bpy.data.objects[CUP]
    lo, hi = _bounds(cup)
    me = bpy.data.meshes.new(PREFIX + "cup")
    scale = max(abs(v) for v in cup.matrix_world.to_scale()) or 1.0
    bm = _cup_mesh(lo, hi, WALL / scale)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(cup.data.materials[0])
    ob = bpy.data.objects.new(PREFIX + "cup", me)
    for coll in cup.users_collection:
        coll.objects.link(ob)
    ob.parent = cup.parent
    ob.matrix_parent_inverse = cup.matrix_parent_inverse.copy()
    ob.matrix_basis = cup.matrix_basis.copy()        # сетка в осях старого стакана — тот же поворот и место
    bev = ob.modifiers.new("bevel", "BEVEL")
    bev.width = BEVEL / scale
    bev.segments = 2
    bev.use_clamp_overlap = True
    cup.hide_render = True
    cup.hide_set(True)
    content = bpy.data.objects[CONTENT]
    for slot in content.material_slots:
        name = slot.material.name if slot.material else ""
        target = bpy.data.materials.get(REMAP.get(name, name))
        slot.link = "OBJECT"
        slot.material = target
    colours = {s.material.name for s in content.material_slots if s.material}
    return {"objects": [o.name for o in bpy.data.objects if o.name.startswith(PREFIX)], "colours": len(colours)}


if __name__ == "__main__":
    print("[pencil_cup] %s" % build())
