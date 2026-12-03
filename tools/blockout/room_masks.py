"""Маски кликабельных объектов комнаты героя: точная форма вместо прямоугольников.

    & "...blender.exe" -b assets\\_source\\blockout\\apartment_lit.blend ^
        --python tools\\blockout\\room_masks.py [-- --frames main,pc]

Для каждого объекта кадра рендерится силуэт той же камерой, что и фон: белое пятно на прозрачном
фоне, в 1280×720. Остальная сцена на это время «вырезана» (holdout), поэтому то, что стоит
перед предметом (стул перед столом), закрывает его силуэт, а предметы с разных мест не
пересекаются. Силуэты не зависят от времени суток и от состояния ПК: на один кадр один набор.

Маски кладутся в `assets/masks/room/<локация>_<объект>.png`; игра берёт их по полю `mask` объекта в
`data/locations/` (`docs/gameplay/locations.md`). Какие предметы входят в объект — таблица GROUPS
ниже: имена корневых объектов сцены, дочерние входят сами.

Сцену скрипт не сохраняет.
"""

import os
import sys

import bpy

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import room_frames as R  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "masks", "room")
SIZE = (1280, 720)

# кадр → локация игры
LOCATION = {"main": "loc_room", "pc": "loc_room_desk"}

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
}


# Что не входит в силуэт, хотя висит на предмете: подкладка «Model» под столом и тени-накладки
# (`decal_*` и `shadow_*`, например под рюкзаком: они лежат на полу и дали бы на маске пятно)
EXCLUDE = {"Model"}


def with_children(names):
    found = set()
    for name in names:
        if name.startswith("coll:"):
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
    vl.material_override = white_material()
    # кривые тоже: провода под столом (кривые Безье) иначе попадали белым во все маски
    meshes = [o for o in bpy.data.objects if o.type in ("MESH", "CURVE", "SURFACE", "META", "FONT", "CURVES")]
    os.makedirs(OUT, exist_ok=True)
    for frame in frames:
        sc.camera = R.make_camera(frame)
        for object_id, roots in GROUPS[frame].items():
            inside = with_children(roots)
            for o in meshes:
                o.is_holdout = o.name not in inside
            path = os.path.join(OUT, "%s_%s.png" % (LOCATION[frame], object_id))
            sc.render.filepath = path
            bpy.ops.render.render(write_still=True)
            print("[masks] %s" % path)
    for o in meshes:
        o.is_holdout = False
    vl.material_override = None


if __name__ == "__main__":
    main()
