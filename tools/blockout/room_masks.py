"""Маски кликабельных объектов комнат (героя, коридора, кухни): точная форма вместо прямоугольников.

    & "...blender.exe" -b assets\\_source\\blockout\\apartment_lit.blend ^
        --python tools\\blockout\\room_masks.py [-- --frames main,pc,corridor_room,living_kitchen]

    … --python tools\\blockout\\room_masks.py -- --pose jane_bed_book    — силуэт персонажа в позе (таблица POSES)
    … --python tools\\blockout\\room_masks.py -- --frames main,pc --screens    — только углы экрана монитора

Для каждого объекта кадра рендерится силуэт той же камерой, что и фон: белое пятно на прозрачном
фоне, в 1280×720. Остальная сцена на это время «вырезана» (holdout), поэтому то, что стоит
перед предметом (стул перед столом), закрывает его силуэт, а предметы с разных мест не
пересекаются. Силуэты не зависят от времени суток и от состояния ПК: на один кадр один набор.

Маски кладутся в `assets/masks/<место>/<локация>_<объект>.png`; игра берёт их по полю `mask` объекта в
`data/locations/` (`docs/gameplay/locations.md`). Какие предметы входят в объект — таблица GROUPS
ниже: имена корневых объектов сцены, дочерние входят сами. Проём без двери (арка) — плоскость в нём
(OPENINGS): стены вокруг закрывают лишнее.

Для кадров с монитором героя печатаются углы экрана в долях кадра — поле `screen` объекта.

Сцену скрипт не сохраняет.
"""

import os
import sys

import bpy
import numpy as np
from bpy_extras.object_utils import world_to_camera_view

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import room_frames as R  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "masks")
SIZE = (1280, 720)

# кадр → локация игры
LOCATION = {"main": "loc_room", "pc": "loc_room_desk", "corridor_room": "loc_corridor", "living_kitchen": "loc_kitchen"}
# кадр → папка масок
FOLDER = {"main": "room", "pc": "room", "corridor_room": "corridor", "living_kitchen": "kitchen"}

# Объекты кадра (разработчик, 03.12.2026; окно на MVP не кликается — маски нет): кровать — одеяло и подушки; к ПК — сам компьютер
# (монитор, системный блок, колонки, клавиатура с мышью), без стола, кресла и рюкзака
BED = ["blanket", "Pillow1", "Pillow2"]
DESK = ["Modern Monitor", "Black Office Computer PC", "Logitech Speaker.001", "Logitech Speaker.002",
        "Wireless dell keyboard and mouse kit"]
# Стеллаж — хранилище комнаты (room_storage): каркас и всё, что на нём. «coll:» — все предметы коллекции
RACK = ["coll:Стеллаж", "coll:Стеллаж · вещи", "box_cardboard_b_body.001", "box_cardboard_b_body.002"]

# кадр → объект игры → корни предметов сцены
GROUPS = {
    "main": {
        "bed": BED,
        "to_desk": DESK,
        "rack": RACK,
    },
    "pc": {
        "monitor": ["Modern Monitor"],
        "system_block": ["Black Office Computer PC"],
    },
    # det_door_kitchen и наличник *_kitchen — имена от старой планировки: сейчас это дверь комнаты соседки.
    # Своя дверь героя видна из коридора ребром, поэтому силуэт — её наличник
    "corridor_room": {
        "door_room": ["l2_casing_room_hero.001"],
        "door_neighbor": ["det_door_kitchen", "l2_casing_kitchen"],
        "door_hall": ["l2_door_front", "l2_casing_front"],
        "door_kitchen": ["open:arch"],
    },
    "living_kitchen": {
        "fridge": ["Simple Top Freezer Fridge (Lesser Poly)"],
        "coffee": ["Coffe machine"],
        # Плита — варочная панель и посуда на ней: сама панель в кадре — узкая полоска
        "stove": ["cooking stove", "Plane.002", "8 Liters Stainless Steel Cooking Pot", "Cast Iron Pot"],
    },
}
# Силуэт без щелей и дыр: у двери щель между полотном и наличником, на боку холодильника висят полотенца
SOLID = {"door_neighbor", "door_hall", "fridge", "coffee"}

# Персонаж в кадре: поза (tools/blockout/poses) → камера, папка, имя файла. Одна маска на позу, от времени суток не
# зависит; вещи в руках (`wear` позы) входят в силуэт. Имя — <локация>_chr_<персонаж>_<поза расписания>.
# Коридора с Джейн в дверях здесь нет: это фон диалога, по нему не кликают
POSES = {
    "jane_bed_book": ("frame_jane", "roommate_room", "loc_roommate_room_chr_roommate_bed"),
    "jane_pc_focus": ("frame_jane", "roommate_room", "loc_roommate_room_chr_roommate_at_pc"),
    "jane_pc_knees": ("frame_jane", "roommate_room", "loc_roommate_room_chr_roommate_at_pc_knees"),
    "jane_kitchen_coffee": ("frame_living_kitchen", "kitchen", "loc_kitchen_chr_roommate_sitting"),
    "jane_sofa_phone": ("frame_living_sofa", "living", "loc_living_chr_roommate_sofa"),
}
# Проёмы без двери: плоскость сразу за стеной — (x0, x1), y, (z0, z1)
OPENINGS = {"arch": ((1.0, 6.5), 2.45, (0.0, 2.7))}


# Что не входит в силуэт, хотя висит на предмете: подкладка «Model» под столом и тени-накладки
# (`decal_*` и `shadow_*`, например под рюкзаком: они лежат на полу и дали бы на маске пятно)
EXCLUDE = {"Model"}


def finish(path, solid):
    """Готовый силуэт: белый цвет, прозрачность — форма. solid — закрыть щели и дыры внутри."""
    img = bpy.data.images.load(path)
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    alpha = px[..., 3]
    if solid:
        m = np.pad(alpha > 0.5, 8)
        for grow in (True, False):                      # замыкание: щели до 14 px
            for _ in range(7):
                n = [np.roll(m, d, a) for a in (0, 1) for d in (-1, 1)]
                m = m | n[0] | n[1] | n[2] | n[3] if grow else m & n[0] & n[1] & n[2] & n[3]
        outside = np.zeros_like(m)
        outside[0, :] = True
        while True:                                     # фон, до которого можно дойти от края кадра
            nxt = outside.copy()
            for a in (0, 1):
                for d in (-1, 1):
                    nxt |= np.roll(nxt, d, a)
            nxt &= ~m
            if (nxt == outside).all():
                break
            outside = nxt
        alpha = np.maximum(alpha, (~outside)[8:-8, 8:-8].astype(np.float32))
    px[..., :3] = 1.0
    px[..., 3] = alpha
    out = bpy.data.images.new("mask_out", w, h, alpha=True)
    out.pixels[:] = px.ravel()
    out.filepath_raw = path
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(img)
    bpy.data.images.remove(out)


def pose_mask(pose):
    """Силуэт персонажа в позе: его родные материалы (у модели есть прозрачные куски), остальное — вырез."""
    import json
    import character as CH
    import scene_cloth
    import sprite_scene as SP
    cam, folder, name = POSES[pose]
    sc = bpy.context.scene
    body = CH.place_pose(pose)
    SP.smooth(list(body) + [o for o in bpy.data.objects if o.get("ch_outline_of") and o not in body])
    scene_cloth.apply(body, pose)
    with open(os.path.join(CH.POSES_DIR, pose + ".json"), encoding="utf-8") as f:
        worn = with_children(list(json.load(f).get("wear", {})))
    own = {o.name for o in body} | {n + ".worn" for n in worn}      # в руках — копии вещей (character.wear)
    for o in bpy.data.objects:
        if o.name.startswith(("jane_floor_shadow", "jane_contact")):
            o.hide_render = True
        elif o.type in ("MESH", "CURVE", "SURFACE", "META", "FONT", "CURVES"):
            o.is_holdout = o.name not in own and o.get("ch_outline_of") not in own
    sc.camera = bpy.data.objects[cam]
    os.makedirs(os.path.join(OUT, folder), exist_ok=True)
    path = os.path.join(OUT, folder, name + ".png")
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    finish(path, False)
    print("[masks] %s" % path)


def opening(name):
    ob = bpy.data.objects.get("rf_open_" + name)
    if ob is None:
        (x0, x1), y, (z0, z1) = OPENINGS[name]
        me = bpy.data.meshes.new("rf_open_" + name)
        me.from_pydata([(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)], [], [(0, 1, 2, 3)])
        ob = bpy.data.objects.new("rf_open_" + name, me)
        bpy.context.scene.collection.objects.link(ob)
        ob.hide_render = True
    return ob


def screen_corners(sc, cam):
    """Углы светящегося экрана монитора в долях кадра, по часовой от левого верхнего (начало — слева вверху)."""
    dg = bpy.context.evaluated_depsgraph_get()
    pts = []
    for ob in with_children(["Modern Monitor"]):
        ev = bpy.data.objects[ob]
        if ev.type != "MESH":
            continue
        slots = [i for i, s in enumerate(ev.material_slots) if s.material and "screen" in s.material.name]
        me = ev.evaluated_get(dg).to_mesh()
        for p in me.polygons:
            if p.material_index in slots:
                pts += [world_to_camera_view(sc, cam, ev.matrix_world @ me.vertices[v].co) for v in p.vertices]
    if not pts:
        return []
    q = [(p.x, 1.0 - p.y) for p in pts]
    pick = [min(q, key=lambda p: p[0] + p[1]), max(q, key=lambda p: p[0] - p[1]),
            max(q, key=lambda p: p[0] + p[1]), min(q, key=lambda p: p[0] - p[1])]
    return [[round(x, 4), round(y, 4)] for x, y in pick]


def with_children(names):
    found = set()
    for name in names:
        if name.startswith("open:"):
            obs = [opening(name[5:])]
        elif name.startswith("coll:"):
            coll = bpy.data.collections.get(name[5:])
            obs = list(coll.all_objects) if coll else []
        else:
            obs = [bpy.data.objects[name]] if name in bpy.data.objects else []
        if not obs:
            print("[masks] нет объекта: %s" % name)
            continue
        stack = list(obs)
        while stack:
            cur = stack.pop()
            if cur.name not in EXCLUDE and not cur.name.startswith(("decal", "shadow")):
                found.add(cur.name)
            stack.extend(cur.children)
    return found


def white_material():
    mat = bpy.data.materials.get("rf_mask") or bpy.data.materials.new("rf_mask")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return mat


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    frames = argv[argv.index("--frames") + 1].split(",") if "--frames" in argv else list(GROUPS)
    pose = argv[argv.index("--pose") + 1] if "--pose" in argv else ""
    screens_only = "--screens" in argv
    sc = bpy.context.scene
    vl = bpy.context.view_layer
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = SIZE
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.filter_size = 0.6
    sc.eevee.taa_render_samples = 4
    sc.view_settings.view_transform = "Standard"
    sc.compositing_node_group = None
    R.clear()
    if pose:
        return pose_mask(pose)
    vl.material_override = white_material()
    # кривые тоже: провода под столом (кривые Безье) иначе попадали белым во все маски
    meshes = [o for o in bpy.data.objects if o.type in ("MESH", "CURVE", "SURFACE", "META", "FONT", "CURVES")]
    for frame in frames:
        sc.camera = R.make_camera(frame)
        folder = os.path.join(OUT, FOLDER[frame])
        os.makedirs(folder, exist_ok=True)
        if frame in ("main", "pc"):
            print("[masks] экран %s: %s" % (LOCATION[frame], screen_corners(sc, sc.camera)))
        if screens_only:
            continue
        for object_id, roots in GROUPS[frame].items():
            inside = with_children(roots)
            for o in meshes:
                o.is_holdout = o.name not in inside
            for name in OPENINGS:
                plane = opening(name)
                plane.hide_render = plane.name not in inside
                plane.is_holdout = False
            path = os.path.join(folder, "%s_%s.png" % (LOCATION[frame], object_id))
            sc.render.filepath = path
            bpy.ops.render.render(write_still=True)
            if object_id in SOLID:
                finish(path, True)
            print("[masks] %s" % path)
    for o in meshes:
        o.is_holdout = False
    vl.material_override = None


if __name__ == "__main__":
    main()
