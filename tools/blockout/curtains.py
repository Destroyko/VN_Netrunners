"""Шторы на окна: карниз, тюль и две боковые шторы со складками (02.12.2026).

Без симуляции ткани: складки — синусоида по ширине, к низу шторы чуть расходятся и складки
глубже. Для фона этого хватает, а пересчитать под другое окно — один запуск.

Большая комната (кухня-гостиная, полулофт): карниз под потолком и шторы до пола заполняют стену
вокруг окна — пустая стена с голым окном даёт «аквариум». Тюль закрывает стекло целиком и
смягчает вид наружу, боковые шторы обрамляют окно и почти не заходят на стекло.

Запуск в открытом Blender (Консоль Python):
    exec(open(r"C:\\PROJECTS\\VN-netrunners\\tools\\blockout\\curtains.py", encoding="utf-8").read(), {"bpy": bpy})
Параметры — переменными в том же словаре: WINDOWS (имена объектов окон), COLL (коллекция-родитель),
SIDE_MAT (материал боковых штор). Повторный запуск пересоздаёт шторы этих окон.
"""

import math

import bmesh
import bpy
from mathutils import Vector

WINDOWS = globals().get("WINDOWS", ["l2_window_0", "l2_window_1"])
PARENT = globals().get("COLL", "kitchen-restroom")
SIDE_MAT = globals().get("SIDE_MAT", "pal_fabric_olive_light")
TULLE_MAT = "pal_fabric_snow"
ROD_MAT = "pal_metal_graphite"
SUB = "Кухня · шторы"

ROD_Z = 2.50          # карниз под потолком (2,7): окно визуально выше
ROD_OVER = 0.30       # карниз шире окна с каждой стороны — шторы стоят на стене, стекло открыто
FLOOR_GAP = 0.01
SIDE_W = 0.42         # видимая ширина боковой шторы
SIDE_ON_GLASS = 0.10  # сколько боковая штора заходит на окно
TULLE_ALPHA = 0.55    # доля прозрачности тюля


def material(name: str) -> bpy.types.Material | None:
    mats = [m for m in bpy.data.materials if m.name == name]
    # своя копия в файле важнее связанной из библиотеки: её разработчик мог поправить
    mats.sort(key=lambda m: m.library is not None)
    return mats[0] if mats else None


def sheer_material() -> bpy.types.Material:
    """Тюль — копия палитрового белого с прозрачностью; у палитры прозрачных тканей нет."""
    name = TULLE_MAT + "_sheer"
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    base = material(TULLE_MAT)
    mat = base.copy() if base else bpy.data.materials.new(name)
    mat.name = name
    if not mat.use_nodes:
        mat.use_nodes = True
    nt = mat.node_tree
    out = next(n for n in nt.nodes if n.bl_idname == "ShaderNodeOutputMaterial")
    src = out.inputs["Surface"].links[0].from_socket if out.inputs["Surface"].links else None
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    mix.inputs["Fac"].default_value = TULLE_ALPHA
    tr.location = out.location + Vector((-200, -200))
    mix.location = out.location + Vector((-200, 0))
    out.location += Vector((200, 0))
    if src is not None:
        nt.links.new(src, mix.inputs[1])
    nt.links.new(tr.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    if hasattr(mat, "surface_render_method"):
        mat.surface_render_method = "BLENDED"
    mat.use_backface_culling = False
    return mat


def panel(name, x0, x1, y, z_top, z_bot, period, amp, flare, mat, coll):
    """Полотно со складками: x0..x1 по ширине у карниза, к низу шире на flare с каждой стороны."""
    cols = max(8, int((x1 - x0) / 0.01))
    rows = max(4, int((z_top - z_bot) / 0.08))
    phase = (x0 * 7.3) % (2 * math.pi)       # у соседних штор складки не совпадают
    bm = bmesh.new()
    grid = []
    for r in range(rows + 1):
        t = r / rows                          # 0 — верх, 1 — низ
        z = z_top - (z_top - z_bot) * t
        a0, a1 = x0 - flare * t, x1 + flare * t
        a = amp * (0.75 + 0.5 * t)            # у карниза складки собраны мельче
        row = []
        for c in range(cols + 1):
            s = c / cols
            x = a0 + (a1 - a0) * s
            u = (x0 + (x1 - x0) * s) / period * 2 * math.pi + phase
            dy = a * math.sin(u) + 0.25 * a * math.sin(2.3 * u + 1.1)
            row.append(bm.verts.new((x, y + dy, z)))
        grid.append(row)
    for r in range(rows):
        for c in range(cols):
            bm.faces.new((grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    if mat is not None:
        me.materials.append(mat)
    sol = ob.modifiers.new("Объёмность", "SOLIDIFY")
    sol.thickness = 0.003
    return ob


def rod(name, x0, x1, y, z, mat, coll):
    bpy.ops.mesh.primitive_cylinder_add(radius=0.012, depth=x1 - x0, vertices=16,
                                        location=((x0 + x1) / 2, y, z),
                                        rotation=(0, math.pi / 2, 0))
    ob = bpy.context.active_object
    ob.name = name
    ob.data.name = name
    for c in list(ob.users_collection):
        c.objects.unlink(ob)
    coll.objects.link(ob)
    bpy.ops.object.shade_smooth()
    if mat is not None:
        ob.data.materials.append(mat)
    return ob


def collection() -> bpy.types.Collection:
    coll = bpy.data.collections.get(SUB)
    if coll is None:
        coll = bpy.data.collections.new(SUB)
        parent = bpy.data.collections.get(PARENT)
        (parent or bpy.context.scene.collection).children.link(coll)
    return coll


def clear(prefix: str) -> None:
    for ob in [o for o in bpy.data.objects if o.name.startswith(prefix)]:
        me = ob.data
        bpy.data.objects.remove(ob)
        if me is not None and me.users == 0:
            bpy.data.meshes.remove(me)


def main():
    coll = collection()
    side = material(SIDE_MAT)
    tulle = sheer_material()
    metal = material(ROD_MAT)
    done = []
    for wname in WINDOWS:
        win = bpy.data.objects[wname]
        cs = [win.matrix_world @ Vector(c) for c in win.bound_box]
        wx0, wx1 = min(c.x for c in cs), max(c.x for c in cs)
        # окна на южной стене: внутренняя грань стены — по подоконнику (самый дальний от улицы y)
        sill = bpy.data.objects.get(wname.replace("window", "sill"))
        sc = [sill.matrix_world @ Vector(c) for c in sill.bound_box] if sill else cs
        wall_y = max(c.y for c in sc)
        tag = "curtain_" + wname + "_"
        clear(tag)
        rx0, rx1 = wx0 - ROD_OVER, wx1 + ROD_OVER
        rod(tag + "rod", rx0 - 0.03, rx1 + 0.03, wall_y + 0.08, ROD_Z, metal, coll)
        panel(tag + "tulle", rx0 + 0.05, rx1 - 0.05, wall_y + 0.03, ROD_Z - 0.02, FLOOR_GAP,
              0.10, 0.012, 0.0, tulle, coll)
        panel(tag + "left", rx0, wx0 + SIDE_ON_GLASS, wall_y + 0.10, ROD_Z - 0.02, FLOOR_GAP,
              0.14, 0.035, 0.03, side, coll)
        panel(tag + "right", wx1 - SIDE_ON_GLASS, rx1, wall_y + 0.10, ROD_Z - 0.02, FLOOR_GAP,
              0.14, 0.035, 0.03, side, coll)
        done.append(wname)
    print("[curtains] окна:", ", ".join(done))
    return done


RESULT = main()
