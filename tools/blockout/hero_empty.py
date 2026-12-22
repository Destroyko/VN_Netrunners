"""Комната героя без его вещей — кадр заселения (03.12.2026).

Разработчик: первый раз комната показывается пустой — на столе ничего, нет одежды и рюкзака,
кровать накрыта покрывалом. Это `gate.room_settled` закрыты (`docs/art/blender-scenes.md`,
«Два состояния комнаты» и «Одноразовые кадры»): коробки с вещами стоят в коридоре, комната
просто пустая. Кадр один — день, ПК нет.

Скрипт прячет вещи героя (`THINGS`), снимает с кровати одеяло и подушки и кладёт покрывало —
ткань падает на матрас (симуляция, как одеяло в палате). Сцену не сохраняет: в файле комната
остаётся обжитой. **Новая вещь героя в комнате — строка в `THINGS`**, иначе она останется в
пустой комнате.

    & "...\\blender.exe" -b assets\\_source\\blockout\\apartment_lit.blend `
        --python tools\\blockout\\hero_empty.py -- --phase day --pc off --render main

Файл: <папка>/room_main_day_empty.png (папка по умолчанию — renders/room).
"""

import os
import sys

import bpy
import mathutils

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import cel_shader as C  # noqa: E402

# Вещи героя: коллекции целиком (с вложенными) и отдельные объекты. Мебель квартиры остаётся:
# кровать, стол, кресло, шкаф, вешалка, полка, торшер, пробковая доска
THINGS = {
    "collections": [
        # «ГГ · декор» — целиком вещи героя: плакаты, ящик на полке, короба на шкафу и их тени.
        # Новая вещь, положенная туда, уходит из пустой комнаты сама
        "ГГ · декор",
        "PC",                                # компьютер, монитор, клавиатура, колонки, удлинитель
        "Notepad", "Pencil cup", "Books", "Books.001",
        "Red jacket", "ГГ одежда", "Clothes Hanger", "Scool bagpack", "Trash can",
        "Chive / Herbs / Potted plant",         # кактус и травы на столе
        "Shy Bunny Statue", "Easter Bunny Statue", "Easter Bunny Statue.001",
        "Body Female - Primitve (Realistic)",
    ],
    # cloth_jacket.001 висит на вешалке героя, но лежит в коллекции «Коридор · плакаты»
    # плед на спинке кровати — тоже его, появляется, когда он обжился; тень пледа лежит в «ГГ · декор»
    "objects": ["blanket", "Pillow1", "Pillow2", "cloth_jacket.001", "cloth_плед_ГГ"],
}

# Покрывало: ткань падает на матрас и свисает с боков. Цвет — выцветший серо-бежевый: вещь
# хозяина квартиры, а не героя
# Ширина — по каркасу кровати: изголовье x 0,21…1,26. Раньше бралась по одеялу, и постель выступала за изголовье
BED = {"x": (0.235, 1.235), "y": (4.94, 6.95), "top": 0.42, "base": -0.07}
SPREAD = {"rgb": (0.58, 0.56, 0.52), "over": 0.20, "drop": 0.30, "frames": 50, "cuts": (50, 80)}
TAG = "he_"                                     # всё созданное скриптом

# Кресло в пустой комнате стоит ровно и вплотную к столу (разработчик): в обжитой оно развёрнуто
# к кровати, как его оставил герой. Замеры по сцене: центр сиденья и куда кресло смотрит сейчас
# (градусы от +X), стол x 1,39…2,49, передний край y 6,586, подлокотники ниже столешницы
CHAIR = {"object": "Office Chair Black", "seat": (2.087, 6.182), "facing": 133.0,
         "to": (1.94, 6.36), "to_facing": 90.0}


def _hide_collection(coll, hidden):
    for ob in coll.all_objects:
        hidden.append(ob)


def apply():
    """Спрятать вещи героя и застелить кровать покрывалом."""
    hidden = []
    for name in THINGS["collections"]:
        coll = bpy.data.collections.get(name)
        if coll is None:
            print("[empty] нет коллекции: %s" % name)
            continue
        _hide_collection(coll, hidden)
    for name in THINGS["objects"]:
        ob = bpy.data.objects.get(name)
        if ob is not None:
            hidden.append(ob)
    for ob in hidden:
        ob.hide_render = True
    tidy_chair()
    spread()
    return hidden


def tidy_chair():
    """Повернуть кресло к столу и задвинуть: поворот вокруг начала кресла, затем сдвиг сиденья в точку."""
    import math
    ob = bpy.data.objects.get(CHAIR["object"])
    if ob is None:
        return
    turn = math.radians(CHAIR["to_facing"] - CHAIR["facing"])
    origin = mathutils.Vector(ob.location[:2])
    seat = mathutils.Vector(CHAIR["seat"]) - origin
    seat.rotate(mathutils.Matrix.Rotation(turn, 2))
    ob.rotation_euler.z += turn
    shift = mathutils.Vector(CHAIR["to"]) - (origin + seat)
    ob.location.x += shift.x
    ob.location.y += shift.y


def _collider(name, lo, hi, cuts=0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=[(a + b) / 2 for a, b in zip(lo, hi)])
    ob = bpy.context.active_object
    ob.name = TAG + name
    ob.scale = [b - a for a, b in zip(lo, hi)]
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if cuts:
        # о крупные грани ткань проваливается: коробке нужна частая сетка
        mod = ob.modifiers.new("dense", "SUBSURF")
        mod.subdivision_type = "SIMPLE"
        mod.levels = mod.render_levels = cuts
        with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
            bpy.ops.object.modifier_apply(modifier="dense")
    with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
        bpy.ops.object.modifier_add(type="COLLISION")
    ob.collision.thickness_outer = 0.008
    ob.hide_render = True
    return ob


def spread():
    (x0, x1), (y0, y1), top = BED["x"], BED["y"], BED["top"]
    bed = _collider("bed_collider", (x0, y0, BED["base"]), (x1, y1, top), cuts=5)
    over = SPREAD["over"]
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=SPREAD["cuts"][0], y_subdivisions=SPREAD["cuts"][1], size=1.0,
                                    location=((x0 + x1) / 2, (y0 + y1) / 2 - 0.02, top + SPREAD["drop"]))
    ob = bpy.context.active_object
    ob.name = TAG + "bedspread"
    ob.scale = (x1 - x0 + 2 * over, y1 - y0 - 0.06, 1.0)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    cl = ob.modifiers.new("cloth", "CLOTH")
    st = cl.settings
    st.quality = 8
    st.mass = 0.35
    st.tension_stiffness = st.compression_stiffness = 12.0
    st.bending_stiffness = 0.8
    cl.collision_settings.distance_min = 0.005
    cl.point_cache.frame_start = 1
    cl.point_cache.frame_end = SPREAD["frames"]
    # ткань падает в отдельной сцене из двух предметов: в квартире каждый кадр симуляции пересчитывал бы
    # всю сцену, и покрывало ложилось минутами
    home = list(ob.users_collection)
    sim = bpy.data.scenes.new(TAG + "sim")
    for o in (bed, ob):
        for c in list(o.users_collection):
            c.objects.unlink(o)
        sim.collection.objects.link(o)
    for f in range(1, SPREAD["frames"] + 1):
        sim.frame_set(f)
    fallen = bpy.data.meshes.new_from_object(ob.evaluated_get(sim.view_layers[0].depsgraph))
    ob.modifiers.clear()
    ob.data = fallen
    for o in (bed, ob):
        home[0].objects.link(o)
    bpy.data.scenes.remove(sim)
    for p in ob.data.polygons:
        p.use_smooth = True
    m = bpy.data.materials.new(TAG + "bedspread")
    m.use_nodes = True
    C.build(m.node_tree, SPREAD["rgb"], kind="fabric")
    C.surface(m, "fabric")
    ob.data.materials.append(m)
    sol = ob.modifiers.new("thick", "SOLIDIFY")
    sol.thickness = 0.012
    sol.offset = 1.0
    return ob


def clear(hidden=()):
    for ob in hidden:
        ob.hide_render = False
    for ob in [o for o in bpy.data.objects if o.name.startswith(TAG)]:
        bpy.data.objects.remove(ob, do_unlink=True)


def main():
    import room_frames as R
    # room_frames пишет room_<кадр>_<фаза>_pc_off.png — тем же именем, что обжитая комната. Готовый
    # кадр обжитой откладываем на время рендера, иначе пустая затирает его (так и случилось 03.12.2026)
    a = R.B.args(R.extra)
    root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    out = a.out if os.path.isabs(a.out) else os.path.join(root, a.out) if a.out else         os.path.join(root, "assets", "_source", "blockout", "renders", "room")
    names = [n.strip() for n in (a.render or "main").split(",") if n.strip()]
    srcs = [os.path.join(out, "room_%s_%s_pc_off.png" % (n, a.phase)) for n in names]
    kept = [s for s in srcs if os.path.exists(s)]
    for s in kept:
        os.replace(s, s + ".keep")
    try:
        apply()
        R.main()
        for name, src in zip(names, srcs):
            if os.path.exists(src):
                dst = os.path.join(out, "room_%s_%s_empty.png" % (name, a.phase))
                os.replace(src, dst)
                print("[empty] %s" % dst)
    finally:
        for s in kept:
            os.replace(s + ".keep", s)


if __name__ == "__main__":
    main()
