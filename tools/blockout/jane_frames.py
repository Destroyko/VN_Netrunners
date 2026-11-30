"""Кадр комнаты Джейн со светом по фазам суток.

Работает как `room_frames.py` и на его функциях (камера, источник-прямоугольник, постобработка
с AO, зерно): свет создаётся на время рендера, сцену скрипт не сохраняет. Источники комнаты:
- окно — мягкий прямоугольник снаружи; шторы на время рендера просвечивают (Translucent),
  поэтому свет проходит сквозь ткань, а рама окна ложится на неё тенью;
- гирлянда — тёплые жёлтые точки у каждой лампочки и светящиеся лампочки;
- настольная лампа — холодный белый, узкий луч на стол; светится её рассеиватель;
- мониторы — приглушённый цвет хакерской ОС на экранах (матовые: свечение без блика)
  и слабый рассеянный свет перед ними.

    & "...\\blender.exe" -b assets\\_source\\blockout\\apartment_lit.blend ^
        --python tools\\blockout\\jane_frames.py -- --phase evening

В открытом Blender: `import jane_frames as J; J.gui("night")`, убрать свет — `J.gui("off")`.
Файлы: <папка>/jane_<кадр>_<фаза>.png.
"""

import json
import math
import os
import sys

import bpy
import mathutils

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import bl_common as B  # noqa: E402
import cel_shader as C  # noqa: E402
import matte_wallpaper as W  # noqa: E402
import room_exterior as X  # noqa: E402
import room_frames as R  # noqa: E402

# Комната Джейн: x 3,46…6,94, y 4,36…7,40; окно в северной стене x 4,57…5,95, низ 0,76, верх 1,96.
# Камера из дверного проёма; подобранный руками ракурс (камера frame_jane в сцене) не сбивается
CAMERAS = {
    "main": {"loc": (4.75, 4.45, 1.55), "target": (5.2, 7.2, 0.8), "lens": 16.0, "ext_blur": 6.0, "ext_depth": 3.4},
}
WINDOW = {"centre": (5.26, 7.95, 1.36), "size": (1.4, 1.2)}
CURTAIN = "Clamps"                    # ткань штор и зажимы — один объект
GARLAND = "BezierCurve.001"           # провод гирлянды; лампочки — экземпляры Sphere.001
BULB = "Sphere.001"
DESK_LAMP = "Area.002"                # свет из ассета лампы: остаётся на месте, меняются цвет и сила
LAMP_HEAD = ("lamp_head_low.003", "pal_paper_cream.001")   # рассеиватель лампы
MONITORS = ("monitor_27", "monitor_27.001")
SCREEN_SLOT = 1                       # грань экрана — слот 1 (pal_plastic_snow.001), смотрит на +x

# Цвета. Экран — фон хакерской ОС с её мягким зелёным, приглушённые к серому (data/themes/hacker)
GARLAND_COLOR = (1.0, 0.72, 0.32)     # тёплый жёлтый
LAMP_COLOR = (0.82, 0.9, 1.0)         # холодный белый
SCREEN_COLOR = (0.30, 0.42, 0.38)
SCREEN_LIGHT = (0.55, 0.75, 0.68)

# Фазы: как в room_frames.PHASES, плюс garland (Вт на лампочку), desk (Вт лампы), monitor (Вт на экран)
PHASES = {
    "day":     {"sky": ((0.62, 0.72, 0.90), 0.1), "window": ((1.00, 0.97, 0.92), 300.0),
                "garland": 0.0, "desk": 0.0, "monitor": 0.6, "screen": 0.6, "fill": 10.0,
                "floor": 0.5, "tint": 0.0, "shadow": 0.2, "night": (0.5, 0.6, 1.0), "grad": 0.55,
                "vignette": 0.2},
    "evening": {"sky": ((0.80, 0.45, 0.35), 0.15), "window": ((1.00, 0.55, 0.30), 380.0),
                "garland": 5.0, "desk": 18.0, "monitor": 0.6, "screen": 0.8, "fill": 8.0,
                "floor": 0.55, "tint": 0.6, "shadow": 0.35, "night": (0.55, 0.5, 0.95), "grad": 0.6,
                "vignette": 0.28},
    "night":   {"sky": ((0.05, 0.08, 0.20), 0.02), "window": ((0.25, 0.40, 1.00), 5.0),
                "garland": 5.0, "desk": 18.0, "monitor": 0.6, "screen": 0.8, "fill": 0.0,
                "floor": 0.07, "tint": 0.85, "shadow": 0.6, "night": (0.22, 0.40, 1.0), "grad": 0.65,
                "vignette": 0.3},
}


def ensure_camera(name="main"):
    """Камера frame_jane: из сцены, а если её нет — ставится по таблице и остаётся в коллекции cameras."""
    ob = bpy.data.objects.get("frame_jane" if name == "main" else "frame_jane_" + name)
    if ob is not None:
        return ob
    spec = CAMERAS[name]
    cd = bpy.data.cameras.new("frame_jane")
    cd.lens = spec["lens"]
    cd.clip_start = 0.05
    ob = bpy.data.objects.new("frame_jane", cd)
    (bpy.data.collections.get("cameras") or bpy.context.scene.collection).objects.link(ob)
    ob.location = spec["loc"]
    ob.rotation_euler = (mathutils.Vector(spec["target"]) - ob.location).to_track_quat("-Z", "Y").to_euler()
    return ob


def glow_material(name, rgb, strength):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    C._build_glow(mat.node_tree, rgb, strength)
    return mat


def swap_slot(ob, idx, mat):
    """Материал слота на время рендера — на уровне объекта, общий материал не трогается."""
    key = "_jf_slot%d" % idx
    sl = ob.material_slots[idx]
    if key not in ob:
        ob[key] = sl.link
    sl.link = "OBJECT"
    sl.material = mat


def restore_slots(ob):
    for key in [k for k in ob.keys() if k.startswith("_jf_slot")]:
        idx = int(key[len("_jf_slot"):])
        sl = ob.material_slots[idx]
        sl.material = None
        sl.link = ob[key]
        del ob[key]


def sheer(mat_name, amount=0.6):
    """Копия материала штор, которая пропускает свет: Translucent подмешан к Diffuse перед Shader to RGB."""
    src = bpy.data.materials.get(mat_name)
    if src is None:
        return None
    name = "rf_sheer_" + mat_name
    old = bpy.data.materials.get(name)
    if old is not None:
        bpy.data.materials.remove(old)
    mat = src.copy()
    mat.name = name
    nt = mat.node_tree
    for node in list(nt.nodes):
        if node.type == "BSDF_DIFFUSE":
            s2rgb = next((lk.to_node for lk in node.outputs[0].links if lk.to_node.type == "SHADER_TO_RGB"), None)
            if s2rgb is None:
                continue
            tr = nt.nodes.new("ShaderNodeBsdfTranslucent")
            tr.inputs["Color"].default_value = (amount, amount, amount, 1.0)
            add = nt.nodes.new("ShaderNodeAddShader")
            nt.links.new(node.outputs[0], add.inputs[0])
            nt.links.new(tr.outputs[0], add.inputs[1])
            nt.links.new(add.outputs[0], s2rgb.inputs[0])
    return mat


def bulb_points():
    dg = bpy.context.evaluated_depsgraph_get()
    pts = []
    for inst in dg.object_instances:
        if inst.is_instance and inst.parent and inst.parent.original.name == GARLAND \
                and inst.object.data and inst.object.data.name == BULB:
            pts.append(inst.matrix_world.translation.copy())
    return pts


def clear():
    R.clear()
    for n in (CURTAIN, LAMP_HEAD[0]) + MONITORS:
        ob = bpy.data.objects.get(n)
        if ob is not None:
            restore_slots(ob)
    bulb = bpy.data.meshes.get(BULB)
    if bulb is not None and "_jf_mats" in bulb:
        for i, n in enumerate(bulb["_jf_mats"]):
            bulb.materials[i] = bpy.data.materials.get(n)
        del bulb["_jf_mats"]
    lamp = bpy.data.objects.get(DESK_LAMP)
    if lamp is not None:
        lamp.hide_render = False                     # build_light гасит все источники, лампа ассета — тоже
        if "_jf_light" in lamp:
            energy, color, size, size_y, shape, spread = json.loads(lamp["_jf_light"])
            L = lamp.data
            L.energy, L.color, L.shape, L.size, L.size_y, L.spread = energy, color, shape, size, size_y, spread
            del lamp["_jf_light"]


def build_light(phase, pc=True):
    sc = bpy.context.scene
    clear()
    ph = PHASES[phase]
    w = sc.world or bpy.data.worlds.new("World")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    color, strength = ph["sky"]
    bg.inputs["Color"].default_value = (*color, 1.0)
    bg.inputs["Strength"].default_value = strength
    for o in bpy.data.objects:                       # свет других комнат и ассетов гасим, собираем свой
        if o.type == "LIGHT":
            o.hide_render = True
    X.apply_phase(phase)
    C.unify_light_groups()
    C.set_light_response(ph["floor"], ph["tint"], ph["shadow"], ph["night"], ph["grad"])
    W.apply()

    # окно и шторы
    wcol, wpow = ph["window"]
    R.area("rf_window", WINDOW["centre"], WINDOW["size"], wcol, wpow, (0.0, -1.0, 0.0), specular=0.0)
    cur = bpy.data.objects.get(CURTAIN)
    if cur is not None:
        for i, sl in enumerate(cur.material_slots):
            if sl.material and sl.material.name.startswith("pal_fabric"):
                m = sheer(sl.material.name)
                if m is not None:
                    swap_slot(cur, i, m)
    R.area("rf_fill", (5.2, 5.9, 2.55), (2.4, 2.4), (1.0, 0.95, 0.9), ph["fill"], (0.0, 0.0, -1.0))

    # гирлянда
    if ph["garland"] > 0.0:
        bulb = bpy.data.meshes.get(BULB)
        if bulb is not None and "_jf_mats" not in bulb:
            bulb["_jf_mats"] = [m.name if m else "" for m in bulb.materials]
            glow = glow_material("rf_garland_glow", GARLAND_COLOR, 3.0)
            for i in range(len(bulb.materials)):
                bulb.materials[i] = glow
        for k, p in enumerate(bulb_points()):
            la = bpy.data.lights.new("rf_bulb_%02d" % k, "POINT")
            la.energy = ph["garland"]
            la.color = GARLAND_COLOR
            la.shadow_soft_size = 0.03
            la.specular_factor = 0.0
            la.use_shadow = False                    # 31 тень — дорого, а под потолком тени не видно
            la.use_custom_distance = True
            la.cutoff_distance = 1.6
            ob = bpy.data.objects.new("rf_bulb_%02d" % k, la)
            ob.location = p - mathutils.Vector((0.0, 0.0, 0.06))   # из-под колбы, а не из её центра
            sc.collection.objects.link(ob)

    # настольная лампа: светодиодная полоса вдоль головки, луч вниз на стол
    lamp = bpy.data.objects.get(DESK_LAMP)
    if lamp is not None and ph["desk"] > 0.0:
        L = lamp.data
        lamp["_jf_light"] = json.dumps([L.energy, list(L.color), L.size, L.size_y, L.shape, L.spread])
        L.shape = "RECTANGLE"
        L.size, L.size_y = 0.45, 0.04
        L.energy = ph["desk"]
        L.color = LAMP_COLOR
        L.spread = math.radians(45.0)
        L.specular_factor = 0.0
        lamp.hide_render = False
        head = bpy.data.objects.get(LAMP_HEAD[0])
        if head is not None:
            for i, sl in enumerate(head.material_slots):
                if sl.material and sl.material.name == LAMP_HEAD[1]:
                    swap_slot(head, i, glow_material("rf_desk_glow", LAMP_COLOR, 2.0))

    # мониторы: свечение экрана без блика и рассеянный свет перед ним
    if pc and ph["monitor"] > 0.0:
        screen = glow_material("rf_jane_screen", SCREEN_COLOR, ph["screen"])
        for n in MONITORS:
            ob = bpy.data.objects.get(n)
            if ob is None:
                continue
            swap_slot(ob, SCREEN_SLOT, screen)
            face = next(p for p in ob.data.polygons if p.material_index == SCREEN_SLOT)
            c = ob.matrix_world @ face.center
            nrm = (ob.matrix_world.to_3x3() @ face.normal).normalized()
            mon = R.area("rf_screen_" + n, c + nrm * 0.03, (0.55, 0.3), SCREEN_LIGHT, ph["monitor"],
                         nrm, spread=90.0, specular=0.0)
            mon.rotation_euler = nrm.to_track_quat("-Z", "Z").to_euler()   # длинная сторона — горизонтально
            mon.data.use_custom_distance = True
            mon.data.cutoff_distance = 1.2


def setup(phase, samples=64, pc=True):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.eevee.taa_render_samples = samples
    sc.eevee.taa_samples = 128
    B.flat_color(sc)
    sc.eevee.shadow_ray_count = 8
    sc.eevee.shadow_step_count = 24
    sc.eevee.shadow_resolution_scale = 2.0
    sc.eevee.light_threshold = 0.00001
    build_light("day" if phase == "morning" else phase, pc)


def post(phase, name="main"):
    """Постобработка room_frames (размытие улицы, виньетка, AO) с параметрами кадра Джейн."""
    R.CAMERAS["jane_" + name] = CAMERAS[name]
    R.post(PHASES["day" if phase == "morning" else phase].get("vignette", 0.0), "jane_" + name)


def gui(phase="night"):
    """Свет в окне Blender через камеру Джейн; phase="off" убирает всё, что добавлено."""
    if phase == "off":
        clear()
        return
    setup(phase, samples=32)
    bpy.context.scene.camera = ensure_camera()
    post(phase)


def main():
    a = B.args(R.extra)
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = (int(v) for v in a.res.split(","))
    root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    out = a.out if os.path.isabs(a.out) else os.path.join(root, a.out) if a.out else \
        os.path.join(root, "assets", "_source", "blockout", "renders", "jane_frames")
    os.makedirs(out, exist_ok=True)
    setup(a.phase, a.samples)
    sc.camera = ensure_camera()
    post(a.phase)
    path = os.path.join(out, "jane_main_%s.png" % a.phase)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    if a.grain > 0.0:
        R.add_grain(path, a.grain)
    print("[jane] %s" % path)
    clear()


if __name__ == "__main__":
    main()
