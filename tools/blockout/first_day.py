"""Одноразовые кадры первого дня: коробки и сумка героя в коридоре и его комната до распаковки (22.12.2026).

Сцену не сохраняет: коробки и пустая комната появляются только на время рендера. Включается переменной
DRESS=boxes|empty у `hybrid_draft/frame.sh` (её читают `hybrid.py` и `contour/la_apartment.py`):

    DRESS=boxes RES=960,540 bash tools/blockout/hybrid_draft/frame.sh frame_corridor_entry day ПАПКА [jane_door_greet]
    DRESS=empty RES=960,540 bash tools/blockout/hybrid_draft/frame.sh frame_main day ПАПКА

Быстрый снимок без гибрида (EEVEE, один проход):

    blender -b assets/_source/blockout/apartment_lit.blend --python tools/blockout/first_day.py -- \
        boxes|empty файл.png [поза]
"""

import math
import os
import sys

import bmesh
import bpy
import mathutils

sys.path.append(os.path.dirname(os.path.abspath(__file__)))

# Коробки — копии той, что потом стоит у героя на стеллаже. Камера входа видит пол только с 2,2 м, а низ
# кадра слева (16 % высоты, 58 % ширины) закрыт окном диалога, поэтому «у ног» — это две стопки, и видно их верх.
# at — центр дна, size — глубина (вдоль коридора), ширина, высота; turn — поворот, градусы.
# Справа свободно: там дверь Джейн и дорога к комнате героя
SOURCE = "box_cardboard_b_body.002"
BOXES = [
    {"at": (5.03, 3.49, 0.012), "size": (0.44, 0.46, 0.40), "turn": 3.0, "mat": "pal_paper_sand_dark"},
    {"at": (5.04, 3.50, 0.412), "size": (0.40, 0.43, 0.32), "turn": -4.0, "mat": "pal_paper_sand_mid"},
    {"at": (5.03, 3.48, 0.732), "size": (0.33, 0.37, 0.25), "turn": 8.0, "mat": "pal_paper_sand_dark"},
    {"at": (4.58, 3.76, 0.012), "size": (0.40, 0.38, 0.36), "turn": -5.0, "mat": "pal_paper_sand_mid"},
    {"at": (4.59, 3.76, 0.372), "size": (0.33, 0.35, 0.27), "turn": 6.0, "mat": "pal_paper_sand_dark"},
]
# Дорожная сумка на колёсиках — между тумбой (x до 5,20, y до 3,00) и стопкой. Стоит, ручка выдвинута: лежачую
# целиком закрыло бы окно диалога. size — глубина, ширина, высота корпуса без колёс; handle — верх ручки
BAG = {"at": (4.97, 3.02, 0.012), "size": (0.30, 0.42, 0.74), "wheel": 0.045, "handle": 1.08, "turn": -6.0,
       "cloth": "pal_fabric_olive_dark", "trim": "pal_fabric_graphite", "hard": "pal_plastic_graphite",
       "metal": "pal_metal_grey"}


def _bounds(ob):
    pts = [ob.matrix_world @ mathutils.Vector(c) for c in ob.bound_box]
    return [mathutils.Vector([f(p[i] for p in pts) for i in range(3)]) for f in (min, max)]


def boxes():
    src = bpy.data.objects[SOURCE]
    parts = [src] + [o for o in src.children if "shadow" not in o.name and "decal" not in o.name]
    lo, hi = _bounds(src)
    base = mathutils.Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    for i, b in enumerate(BOXES):
        depth, width, height = b["size"]
        # лицевая сторона образца смотрит в -Y; к камере входа (+X) её поворачивает четверть оборота
        scale = mathutils.Matrix.Diagonal((width / (hi.x - lo.x), depth / (hi.y - lo.y), height / (hi.z - lo.z), 1))
        move = (mathutils.Matrix.Translation(b["at"]) @ mathutils.Matrix.Rotation(math.radians(90 + b["turn"]), 4, "Z")
                @ scale @ mathutils.Matrix.Translation(-base))
        for part in parts:
            ob = part.copy()
            ob.data = part.data.copy()
            ob.name = "fd_box_%d_%s" % (i, part.name.split(".")[0])
            bpy.context.scene.collection.objects.link(ob)
            ob.parent = None
            ob.matrix_world = move @ part.matrix_world
            if part is src:
                for slot in ob.material_slots:
                    slot.material = bpy.data.materials[b["mat"]]


def _soft_box(name, size, at, mat, power=5.0, bulge=0.0):
    """Мягкий короб: частый куб, стянутый к суперэллипсоиду, — ткань без острых рёбер."""
    bpy.ops.mesh.primitive_cube_add(size=2.0)
    ob = bpy.context.active_object
    ob.name = "fd_bag_" + name
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=15, use_grid_fill=True)
    for v in bm.verts:
        c = v.co.copy()
        r = sum(abs(t) ** power for t in c) ** (1.0 / power)
        c /= r
        # набитая ткань: бока чуть неровные
        c.x += bulge * math.sin(3.1 * c.z + 1.3 * c.y) * (1 - c.y * c.y)
        c.y += bulge * 0.6 * math.sin(4.3 * c.z + 0.7) * (1 - c.x * c.x)
        v.co = [c[i] * size[i] / 2 for i in range(3)]
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(ob.data)
    bm.free()
    return _finish(ob, at, mat)


def _finish(ob, at, mat):
    ob.location = at
    ob.data.materials.clear()
    ob.data.materials.append(bpy.data.materials[mat])
    return ob


def _tube(name, points, radius, mat):
    cu = bpy.data.curves.new("fd_bag_" + name, "CURVE")
    cu.dimensions, cu.bevel_depth, cu.bevel_resolution = "3D", radius, 4
    sp = cu.splines.new("POLY")
    sp.points.add(len(points) - 1)
    for q, p in zip(sp.points, points):
        q.co = (*p, 1.0)
    tmp = bpy.data.objects.new("tmp", cu)
    bpy.context.scene.collection.objects.link(tmp)
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(tmp)
    ob = bpy.data.objects.new("fd_bag_" + name, me)
    bpy.context.scene.collection.objects.link(ob)
    for f in me.polygons:
        f.use_smooth = True
    return _finish(ob, (0, 0, 0), mat)


def _hit(ob, origin, direction):
    ok, point, _, _ = ob.ray_cast(origin - ob.location, direction)
    if not ok:
        raise RuntimeError("молния не попала на %s" % ob.name)
    return point + ob.location


def bag():
    """Сумка лицом к камере входа (+X), выдвижная ручка — у задней стенки."""
    d, w, h = BAG["size"]
    r = BAG["wheel"]
    z0 = r * 1.2
    mid = z0 + h / 2
    parts = [
        _soft_box("body", (d, w, h), (0, 0, mid), BAG["cloth"], 6.0, 0.03),
        _soft_box("pocket_low", (0.09, w * 0.80, h * 0.40), (d / 2 - 0.01, 0, z0 + h * 0.28), BAG["cloth"], 5.0, 0.03),
        _soft_box("pocket_top", (0.06, w * 0.76, h * 0.26), (d / 2 - 0.01, 0, z0 + h * 0.70), BAG["cloth"], 5.0, 0.03),
        _soft_box("base", (d * 0.98, w * 0.98, 0.07), (0, 0, z0 + 0.03), BAG["hard"], 6.0),
    ]
    bpy.context.view_layer.update()
    # молнии ложатся на саму ткань: точки — лучами на поверхность корпуса и карманов
    body, low, high = parts[:3]
    zip_x = d * 0.26
    loop = []
    for i in range(61):
        a = math.radians(-50 + 280 * i / 60)
        out = mathutils.Vector((0, math.cos(a), math.sin(a)))
        loop.append(_hit(body, mathutils.Vector((zip_x, 0, mid)) + out, -out))
    parts.append(_tube("zip", loop, 0.006, BAG["trim"]))
    for name, pocket, z in (("zip_low", low, z0 + h * 0.43), ("zip_top", high, z0 + h * 0.78)):
        line = [_hit(pocket, mathutils.Vector((d, w * (-0.32 + 0.64 * i / 20), z)), mathutils.Vector((-1, 0, 0)))
                for i in range(21)]
        parts.append(_tube(name, line, 0.005, BAG["trim"]))
    # мягкая ручка сверху — дугой
    top = z0 + h
    parts.append(_tube("grip", [(0.02, 0.085 * math.cos(a), top - 0.012 + 0.045 * math.sin(a))
                                for a in [math.pi * i / 12 for i in range(13)]], 0.011, BAG["trim"]))
    # выдвижная ручка
    x, y, up = -d / 2 + 0.035, w * 0.27, BAG["handle"] - BAG["at"][2]
    for side in (-1, 1):
        parts.append(_tube("rod", [(x, side * y, top - 0.06), (x, side * y, up)], 0.008, BAG["metal"]))
    parts.append(_tube("bar", [(x, -y - 0.012, up), (x, y + 0.012, up)], 0.016, BAG["hard"]))
    for side in (-1, 1):
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=0.035, rotation=(math.pi / 2, 0, 0))
        wheel = bpy.context.active_object
        wheel.name = "fd_bag_wheel"
        parts.append(_finish(wheel, (-d / 2 + 0.05, side * (w / 2 - 0.05), r), BAG["hard"]))
    bpy.context.view_layer.update()
    move = mathutils.Matrix.Translation(BAG["at"]) @ mathutils.Matrix.Rotation(math.radians(BAG["turn"]), 4, "Z")
    for ob in parts:
        ob.matrix_world = move @ ob.matrix_world


def empty():
    import hero_empty
    hero_empty.apply()


def apply(kind):
    {"boxes": lambda: (boxes(), bag()), "empty": empty}[kind]()
    bpy.context.view_layer.update()
    print("[first_day] %s" % kind, flush=True)


def main():
    kind, path = sys.argv[sys.argv.index("--") + 1:][:2]
    pose = (sys.argv[sys.argv.index("--") + 3:] or [""])[0]
    import apartment_light as A
    import corridor_frames as K
    if pose:
        import character
        character.place_pose(pose)
    apply(kind)
    sc = bpy.context.scene
    sc.camera = bpy.data.objects["frame_corridor_entry" if kind == "boxes" else "frame_main"]
    K.POWER["day"] = 50.0                          # коридор без окон: лампы горят и днём
    A.setup("day", A.room_of(sc.camera), 16, False)
    sc.render.resolution_x, sc.render.resolution_y = 960, 540
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
