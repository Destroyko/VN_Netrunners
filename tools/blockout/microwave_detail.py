"""Доработка лоу-поли микроволновки кухни до детализации соседей (кофемашины, холодильника).

Пилот «одна детализация на квартиру» (разработчик 04.12.2026): отчёт `detail_report.py` нашёл у
микроволновки пустой фасад — огромная рамка, чёрное стекло вровень с дверцей, пустая ниша панели.
Фаска на такой модели почти не видна, не хватает элементов формы. Добавляются:
- рамка-ступень вокруг стекла — стекло читается утопленным;
- выпуклая линия по контуру дверцы (штамповка) и тёмный шов между дверцей и корпусом;
- в нише панели — дисплей, две ручки с метками, кнопка открывания.

Детали — отдельные объекты `mw_*`, дети корпуса (двигаются вместе с ним), в коллекции
микроволновки; у каждой фаска модификатором. Координаты — по модели в сцене: фасад смотрит в +x.
Повторный запуск убирает прошлые `mw_*` и ставит заново.

В открытом Blender: `import microwave_detail as M; M.build()`, убрать — `M.clear()`.
"""

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

BODY = "Low Poly Microwave Oven"
COLL = "Low Poly Microwave Oven"
PREFIX = "mw_"
FRONT = 0.527                           # x фасада
DOOR = {"y": (1.378, 1.793), "z": (0.910, 1.206)}
GLASS = {"y": (1.458, 1.747), "z": (0.978, 1.138)}
PANEL = {"y": (1.805, 1.859), "z": (0.958, 1.158)}
MAT = {"dark": "pal_metal_graphite", "black": "pal_plastic_black", "steel": "pal_metal_steel_mid"}


def _mat(key):
    return bpy.data.materials.get(MAT[key])


def _add_box(bm, lo, hi):
    """Прямоугольный брусок в bmesh по углам lo–hi (мир)."""
    res = bmesh.ops.create_cube(bm, size=1.0)
    for v in res["verts"]:
        v.co = Vector([lo[i] + (v.co[i] + 0.5) * (hi[i] - lo[i]) for i in range(3)])


def _add_disc(bm, centre, r, depth, segments=24):
    """Цилиндр осью по x: передний торец на centre.x + depth."""
    res = bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=r, radius2=r, depth=depth)
    rot = Matrix.Rotation(math.radians(90.0), 4, "Y")
    for v in res["verts"]:
        v.co = rot @ v.co + Vector((centre[0] + depth / 2, centre[1], centre[2]))


def _object(name, fill, mat, bevel=0.0015):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    fill(bm)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(_mat(mat))
    ob = bpy.data.objects.new(name, me)
    coll = bpy.data.collections.get(COLL) or bpy.context.scene.collection
    coll.objects.link(ob)
    body = bpy.data.objects[BODY]
    ob.parent = body
    ob.matrix_parent_inverse = body.matrix_world.inverted()
    if bevel > 0.0:
        m = ob.modifiers.new("bevel", "BEVEL")
        m.width = bevel
        m.segments = 2
        m.limit_method = "ANGLE"
        m.use_clamp_overlap = True
    return ob


def _ring(bm, y, z, width, x0, x1):
    """Рамка шириной width вокруг прямоугольника y×z, по x от x0 до x1."""
    (ya, yb), (za, zb) = y, z
    _add_box(bm, (x0, ya - width, za - width), (x1, yb + width, za))
    _add_box(bm, (x0, ya - width, zb), (x1, yb + width, zb + width))
    _add_box(bm, (x0, ya - width, za), (x1, ya, zb))
    _add_box(bm, (x0, yb, za), (x1, yb + width, zb))


def clear():
    for ob in [o for o in bpy.data.objects if o.name.startswith(PREFIX)]:
        me = ob.data
        bpy.data.objects.remove(ob, do_unlink=True)
        if me is not None and me.users == 0:
            bpy.data.meshes.remove(me)


def build():
    clear()
    f = FRONT
    # стекло утоплено: тёмная рамка-ступень 9 мм шириной, выступает на 4 мм
    _object(PREFIX + "glass_bezel", lambda bm: _ring(bm, GLASS["y"], GLASS["z"], 0.009, f, f + 0.004), "dark")
    # штамповка по контуру дверцы: тонкая линия в 14 мм от края, выступ 1,5 мм
    inset = 0.014
    _object(PREFIX + "door_line", lambda bm: _ring(
        bm, (DOOR["y"][0] + inset + 0.003, DOOR["y"][1] - inset - 0.003),
        (DOOR["z"][0] + inset + 0.003, DOOR["z"][1] - inset - 0.003), 0.003, f, f + 0.0015), "dark", bevel=0.0005)
    # шов между дверцей и корпусом
    _object(PREFIX + "seam", lambda bm: _add_box(
        bm, (f, DOOR["y"][1] - 0.0015, DOOR["z"][0] + 0.004), (f + 0.0008, DOOR["y"][1] + 0.0015, DOOR["z"][1] - 0.004)),
        "black", bevel=0.0)
    # панель: дисплей сверху, две ручки, кнопка открывания снизу
    py0, py1 = PANEL["y"]
    pz0, pz1 = PANEL["z"]
    yc = (py0 + py1) / 2
    _object(PREFIX + "display", lambda bm: _add_box(bm, (f, py0 + 0.005, pz1 - 0.038), (f + 0.003, py1 - 0.005, pz1 - 0.010)), "black")
    for k, zc in enumerate((pz1 - 0.075, pz1 - 0.130)):
        _object(PREFIX + "knob_%d" % k, lambda bm, zc=zc: _add_disc(bm, (f, yc, zc), 0.017, 0.014), "steel", bevel=0.002)
        # метка ручки — узкий брусок на торце, повёрнут у каждой по-своему
        def notch(bm, zc=zc, k=k):
            _add_box(bm, (f + 0.014, yc - 0.0015, zc + 0.004), (f + 0.0155, yc + 0.0015, zc + 0.014))
            a = math.radians(-35.0 if k == 0 else 50.0)
            rot = Matrix.Translation((0, yc, zc)) @ Matrix.Rotation(a, 4, "X") @ Matrix.Translation((0, -yc, -zc))
            bmesh.ops.transform(bm, matrix=rot, verts=bm.verts)
        _object(PREFIX + "knob_%d_mark" % k, notch, "black", bevel=0.0)
    _object(PREFIX + "button", lambda bm: _add_box(bm, (f, py0 + 0.006, pz0 + 0.008), (f + 0.006, py1 - 0.006, pz0 + 0.028)), "dark", bevel=0.002)
    return [o.name for o in bpy.data.objects if o.name.startswith(PREFIX)]


if __name__ == "__main__":
    print("[microwave] %s" % build())
