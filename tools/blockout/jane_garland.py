"""Гирлянда Джейн на карнизе штор (30.11.2026).

Прежняя гирлянда шла по периметру под потолком и выглядела чужой (разработчик): свет сверху, как от
люстры, и жёлтый с зелёными обоями давал оливковую грязь. Новая перекинута через карниз: лежит на
штанге в опорах, между ними провисает дугами вперёд и вниз, концы свисают по внешним краям штор.
Это копия прежнего объекта с тем же модификатором лампочек («Christmas Lights»), новая только кривая;
прежняя гирлянда скрывается, а не удаляется.

Запуск в открытом Blender:
    exec(open(r"C:\\PROJECTS\\VN-netrunners\\tools\\blockout\\jane_garland.py", encoding="utf-8").read(), {"bpy": bpy})
Повторный запуск пересобирает кривую с текущими числами.
"""

import bpy
from mathutils import Vector

SRC = "BezierCurve.001"           # прежняя гирлянда под потолком
NAME = "garland_rod"
COLL = "Джейн · свет"

# Карниз: штанга x 4,18…6,33, ось y ≈ 7,33, верх z ≈ 2,515 (объект Clamps, металл)
ROD_X = (4.20, 6.31)
ROD_TOP = 2.53                    # гирлянда лежит на штанге
ROD_Y = 7.33
SUPPORTS = 4                      # опор на штанге, включая крайние
SAG = 0.16                        # провис дуги, м
SAG_FWD = 0.07                    # дуга отходит вперёд от штанги: висит перед шторой, а не в ней
DROP = 0.85                       # левый конец свисает вниз на столько
FRONT = 7.24                      # левый конец висит перед тканью (штора y 7,27…7,32)
# Правый конец: с лампочками свисает на ту же длину, что левый (DROP — по три лампочки с каждой стороны),
# дальше гирлянда переходит в провод без лампочек: по стене вниз и за изголовье кровати к розетке (верх
# изголовья 0,82 м, между ним и стеной зазор y 7,19…7,40). Обрыв посреди стены был непонятен (разработчик)
RIGHT_X = 6.40                    # правый конец висит по стене справа от шторы
RIGHT_Y = 7.25                    # на том же расстоянии от стены, что левый (штора там в 7,24): у самой стены
                                  # лампочки освещали её ярче, и правая сторона казалась светлее
RIGHT_DROP = 0.93                 # чуть длиннее левого: лампочки ставятся от левого конца, и третьей справа не хватало места
WIRE = "garland_rod_wire"
WIRE_PTS = [(6.45, 7.37, 1.20), (6.48, 7.37, 0.70), (6.48, 7.37, 0.35)]
WIRE_R = 0.003                    # радиус провода, м


def points():
    """Точки кривой в мировых координатах: левый конец снизу вверх, дуги по штанге, правый конец вниз."""
    x0, x1 = ROD_X
    pts = []
    # левый конец: свисает по краю шторы, чуть качнувшись от вертикали
    for t in (1.0, 0.66, 0.33):
        pts.append(Vector((x0 - 0.02 + 0.02 * t, FRONT, ROD_TOP - DROP * t)))
    xs = [x0 + (x1 - x0) * i / (SUPPORTS - 1) for i in range(SUPPORTS)]
    for i in range(SUPPORTS - 1):
        a, b = xs[i], xs[i + 1]
        for t in (0.0, 0.25, 0.5, 0.75):
            k = 4.0 * t * (1.0 - t)                  # парабола провиса: 0 на опорах, 1 посередине
            pts.append(Vector((a + (b - a) * t, ROD_Y - SAG_FWD * k, ROD_TOP - SAG * k)))
    pts.append(Vector((x1, ROD_Y, ROD_TOP)))
    for t in (0.33, 0.66, 1.0):
        pts.append(Vector((x1 + (RIGHT_X - x1) * min(1.0, t * 2), RIGHT_Y, ROD_TOP - RIGHT_DROP * t)))
    return pts


def wire(src, coll, start):
    """Провод без лампочек от конца гирлянды до розетки за кроватью: обычная кривая с толщиной."""
    old = bpy.data.objects.get(WIRE)
    if old is not None:
        data = old.data
        bpy.data.objects.remove(old)
        if data.users == 0:
            bpy.data.curves.remove(data)
    cd = bpy.data.curves.new(WIRE, "CURVE")
    cd.dimensions = "3D"
    cd.bevel_depth = WIRE_R
    cd.bevel_resolution = 2
    sp = cd.splines.new("BEZIER")
    pts = [start] + [Vector(p) for p in WIRE_PTS]
    sp.bezier_points.add(len(pts) - 1)
    for bp, p in zip(sp.bezier_points, pts):
        bp.co = p
        bp.handle_left_type = bp.handle_right_type = "AUTO"
    # материал провода гирлянды — последний слот её кривой (лампочки берут свои материалы из Sphere.001)
    if src.data.materials:
        cd.materials.append(src.data.materials[-1])
    ob = bpy.data.objects.new(WIRE, cd)
    coll.objects.link(ob)
    return ob


def main():
    src = bpy.data.objects[SRC]
    old = bpy.data.objects.get(NAME)
    if old is not None:
        data = old.data
        bpy.data.objects.remove(old)
        if data.users == 0:
            bpy.data.curves.remove(data)
    ob = src.copy()
    ob.data = src.data.copy()
    ob.name = ob.data.name = NAME
    coll = bpy.data.collections.get(COLL) or src.users_collection[0]
    coll.objects.link(ob)
    cd = ob.data
    cd.splines.clear()
    sp = cd.splines.new("BEZIER")
    pts = points()
    sp.bezier_points.add(len(pts) - 1)
    inv = ob.matrix_world.inverted()       # трансформация объекта та же, что у прежней: лампочки висят так же
    for bp, p in zip(sp.bezier_points, pts):
        bp.co = inv @ p
        bp.handle_left_type = bp.handle_right_type = "AUTO"
    ob.hide_render = ob.hide_viewport = False
    wire(src, coll, pts[-1])
    src.hide_render = True
    src.hide_viewport = True
    src.hide_set(True)
    print("[jane_garland] %s: %d точек, прежняя %s скрыта" % (NAME, len(pts), SRC))


main()
