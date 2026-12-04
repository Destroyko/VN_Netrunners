"""Тени-пятна на полу под мебелью кухни-гостиной: вещи «садятся» на пол (03.12.2026).

Тот же приём, что под рюкзаком в комнате героя (`room_props.blob`): мягкое пятно, плотное в
центре и гаснущее к краю, не зависит от света и не отбрасывает тень. Вместе с ним работают
тёмный градиент у пола (`grad` в `VN_Light`) и проход AO при рендере кадров — пятно добавляет
то, чего они не дают: тень прямо под предметом на открытом полу.

Размер пятна — по тому, чем предмет касается пола (вершины ниже 15 см), а не по всему
габариту: у торшера широкий абажур, но пятно нужно под основанием. На ковре пятно ложится
поверх ковра.

Запуск в открытом Blender (Консоль Python):
    exec(open(r"C:\\PROJECTS\\VN-netrunners\\tools\\blockout\\contact_shadows.py", encoding="utf-8").read(), {"bpy": bpy})
Повторный запуск пересоздаёт пятна. Список — `ITEMS`: (объект или коллекция, плотность,
во сколько раз пятно шире опоры, по одному пятну на каждый объект коллекции или одно общее).
"""

import sys

import bpy
from mathutils import Vector

sys.path.append(r"C:\PROJECTS\VN-netrunners\tools\blockout")
import room_props as RP  # noqa: E402

COLL = "Кухня-гостиная · тени"
PARENT = "kitchen-restroom"
LOW = 0.15            # что ниже — опора
RUGS = ("l2_liv_rug",)

ITEMS = [
    # имя, плотность, расширение, по объектам
    ("Green Sofa Maison du Monde", 0.70, 1.15, False),
    ("l2_liv_coffee_table", 0.55, 1.20, False),
    ("TV Unit.012", 0.60, 1.12, False),
    ("l2_liv_bookcase.001", 0.60, 1.12, False),
    ("Floor Lamp.001", 0.55, 1.60, False),
    ("Monstera plant", 0.60, 1.35, False),
    ("Oslo Dining Table Set", 0.50, 1.20, True),       # стол и каждый стул отдельно
    ("Simple Top Freezer Fridge (Lesser Poly)", 0.60, 1.10, False),
]
SKIP = ("скатерть",)
# нижние шкафы гарнитура: по одному пятну на шкаф
CABINET_PREFIX = "cabinet_ground_"


def meshes_of(name):
    # у ассета коллекция и объект часто зовутся одинаково: коллекция полнее
    coll = bpy.data.collections.get(name)
    if coll is not None:
        return [o for o in coll.all_objects if o.type == "MESH"]
    ob = bpy.data.objects.get(name)
    if ob is None:
        return []
    return [ob] if ob.type == "MESH" else [c for c in ob.children_recursive if c.type == "MESH"]


def footprint(obs):
    """Прямоугольник опоры по вершинам ниже LOW (с модификаторами)."""
    dg = bpy.context.evaluated_depsgraph_get()
    xs, ys = [], []
    for ob in obs:
        if any(s in ob.name for s in SKIP) or not ob.visible_get():
            continue
        corners = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
        if min(c.z for c in corners) > LOW:
            continue
        ev = ob.evaluated_get(dg)
        me = ev.to_mesh()
        mw = ob.matrix_world
        for v in me.vertices:
            p = mw @ v.co
            if p.z < LOW:
                xs.append(p.x)
                ys.append(p.y)
        ev.to_mesh_clear()
    if not xs:
        return None
    return min(xs), max(xs), min(ys), max(ys)


def surface_z(x, y):
    """Пол или ковёр под точкой: пятно чуть выше, чтобы не мерцать."""
    for name in RUGS:
        rug = bpy.data.objects.get(name)
        if rug is None:
            continue
        c = [rug.matrix_world @ Vector(v) for v in rug.bound_box]
        if min(p.x for p in c) <= x <= max(p.x for p in c) and min(p.y for p in c) <= y <= max(p.y for p in c):
            return max(p.z for p in c) + 0.003
    return 0.003


def collection():
    coll = bpy.data.collections.get(COLL)
    if coll is None:
        coll = bpy.data.collections.new(COLL)
        (bpy.data.collections.get(PARENT) or bpy.context.scene.collection).children.link(coll)
    return coll


def place(name, obs, alpha, grow, parent):
    fp = footprint(obs)
    if fp is None:
        return None
    x0, x1, y0, y1 = fp
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    size = (max(0.08, (x1 - x0)) * grow, max(0.08, (y1 - y0)) * grow)
    ob = RP.blob(name, (cx, cy, surface_z(cx, cy)), size, alpha, parent=parent)
    for c in list(ob.users_collection):
        c.objects.unlink(ob)
    collection().objects.link(ob)
    return ob.name


def main():
    for ob in list(collection().objects):          # пересоздание с нуля
        mat = ob.material_slots[0].material if ob.material_slots else None
        me = ob.data
        bpy.data.objects.remove(ob)
        bpy.data.meshes.remove(me)
        if mat is not None and mat.users == 0:
            bpy.data.materials.remove(mat)
    made = []
    for name, alpha, grow, each in ITEMS:
        obs = meshes_of(name)
        single = None if bpy.data.collections.get(name) else bpy.data.objects.get(name)
        if each:
            for ob in obs:
                if any(s in ob.name for s in SKIP):
                    continue
                r = place("shadow_" + ob.name, [ob], alpha, grow, ob)
                if r:
                    made.append(r)
        else:
            r = place("shadow_" + name, obs, alpha, grow, single)
            if r:
                made.append(r)
    for ob in [o for o in bpy.data.objects if o.name.startswith(CABINET_PREFIX) and o.type == "MESH"]:
        r = place("shadow_" + ob.name, [ob], 0.45, 1.05, ob)
        if r:
            made.append(r)
    print("[contact] пятен: %d" % len(made))
    return made


RESULT = main()
