"""Лук в горшках на подоконнике героя: упростить до детализации соседей (04.12.2026).

Отчёт `detail_report.py`: растение — самое плотное из заметного в кадре комнаты (≈1400 треугольников
на тысячу пикселей). Перья лука — 7 тыс. граней, и подразделение в рендере (уровень 2) дробит их ещё
в 16 раз. Рябь при этом дают не грани, а число перьев: десятки тонких перьев сливаются в шум
(уровень подразделения на вид почти ничего не меняет — проверено рендером вблизи). Поэтому:
- пучок прореживается: модификатор `style_thin` (Geometry Nodes) убирает долю KEEP перьев — случайно,
  по острову сетки, только у материала зелени; горшок и земля не трогаются;
- подразделение перьев в рендере снижается до LEAF_LEVEL — рендер легче.

Исходный уровень запоминается в свойстве объекта `_render_levels`; `clear()` возвращает всё.

В открытом Blender: `import plant_detail as P; P.build()`, вернуть — `P.clear()`.
"""

import bpy

LEAVES = ["Chive / Herbs / Potted plant", "Chive / Herbs / Potted plant.003"]
LEAF_LEVEL = 1
KEEP = 0.5                         # доля перьев, которая остаётся
LEAF_MAT = "pal_plant_green_dark.001"
KEY = "_render_levels"
THIN = "style_thin"


def _thin_group(keep):
    """Узлы: удалить грани зелени у островов, которым выпало «убрать». Доля и материал — прямо в узлах."""
    name = "style_thin_islands"
    ng = bpy.data.node_groups.get(name)
    if ng is not None:
        bpy.data.node_groups.remove(ng)
    ng = bpy.data.node_groups.new(name, "GeometryNodeTree")
    ng.interface.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    ng.interface.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    n = ng.nodes
    gin, gout = n.new("NodeGroupInput"), n.new("NodeGroupOutput")
    island = n.new("GeometryNodeInputMeshIsland")
    rnd = n.new("FunctionNodeRandomValue")
    rnd.data_type = "BOOLEAN"
    rnd.inputs["Probability"].default_value = 1.0 - keep
    sel = n.new("GeometryNodeMaterialSelection")
    sel.inputs["Material"].default_value = bpy.data.materials.get(LEAF_MAT)
    both = n.new("FunctionNodeBooleanMath")
    both.operation = "AND"
    delete = n.new("GeometryNodeDeleteGeometry")
    delete.domain = "FACE"
    L = ng.links
    L.new(island.outputs["Island Index"], rnd.inputs["ID"])
    out_bool = [s for s in rnd.outputs if s.type == "BOOLEAN"] or list(rnd.outputs)
    L.new(out_bool[0], both.inputs[0])
    L.new(sel.outputs["Selection"], both.inputs[1])
    L.new(gin.outputs["Geometry"], delete.inputs["Geometry"])
    L.new(both.outputs[0], delete.inputs["Selection"])
    L.new(delete.outputs[0], gout.inputs["Geometry"])
    return ng


def _subsurf(ob):
    return [m for m in ob.modifiers if m.type == "SUBSURF"]


def clear():
    for name in LEAVES:
        ob = bpy.data.objects.get(name)
        if ob is None or KEY not in ob:
            continue
        for m in _subsurf(ob):
            m.render_levels = int(ob[KEY])
        del ob[KEY]
    for name in LEAVES:
        ob = bpy.data.objects.get(name)
        if ob is not None and THIN in ob.modifiers:
            ob.modifiers.remove(ob.modifiers[THIN])


def build(level=None, keep=None):
    clear()
    level = LEAF_LEVEL if level is None else level
    keep = KEEP if keep is None else keep
    group = _thin_group(keep)
    done = []
    for name in LEAVES:
        ob = bpy.data.objects.get(name)
        if ob is None:
            continue
        for m in _subsurf(ob):
            ob[KEY] = m.render_levels
            m.render_levels = level
        mod = ob.modifiers.new(THIN, "NODES")
        mod.node_group = group
        ob.modifiers.move(len(ob.modifiers) - 1, 0)     # прореживать до подразделения
        done.append(name)
    return {"leaves": done, "render_levels": level, "keep": keep}


if __name__ == "__main__":
    print("[plant] %s" % build())
