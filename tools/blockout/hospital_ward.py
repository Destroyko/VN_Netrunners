"""Палата для вступления: вид с больничной койки от первого лица (03.12.2026).

Сцена по описанию разработчика — палату целиком не строим: пол, потолок, стены вокруг кадра,
койка с приподнятым одеялом (под ним лежит герой), справа капельница и монитор, слева на стене
яркое окно в солнце. Детализации почти нет: кадр во вступлении размыт (`story/act1.md`, кадры 2
и 3), поэтому рендерятся три варианта — сильно размытый, слабо размытый и резкий для проверки.

Сцена собирается с нуля и сохраняется в свой файл, `apartment_lit.blend` не трогается:

    & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" -b --factory-startup `
        --python tools\\blockout\\hospital_ward.py -- --render all

Файлы: assets/_source/blockout/renders/intro/ward_<вариант>.png, сцена —
assets/_source/blockout/hospital_ward.blend (не в git, как и квартира).
"""

import math
import os
import sys

import bpy
import mathutils

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import bl_common as B  # noqa: E402
import cel_shader as C  # noqa: E402

# Оси: койка вдоль +Y (изголовье y 0, ноги y 2,05), окно на левой стене (x −1,6), солнце входит
# через него. Высота потолка как в старой больнице — 3 м
ROOM = {"x": (-1.6, 1.5), "y": (-0.6, 3.4), "h": 3.0}
WINDOW = {"y": (0.5, 2.1), "z": (0.9, 2.5)}            # проём в левой стене
BED = {"x": (-0.45, 0.45), "y": (-0.15, 2.05), "top": 0.68}

COLORS = {
    "wall":     (0.70, 0.79, 0.75),      # бледно-мятная больничная краска
    "floor":    (0.46, 0.52, 0.55),      # серо-голубой линолеум
    "ceiling":  (0.86, 0.87, 0.85),
    "blanket":  (0.84, 0.88, 0.92),      # белое с голубым — бельё
    "sheet":    (0.90, 0.91, 0.90),
    "metal":    (0.74, 0.76, 0.80),
    "frame":    (0.92, 0.92, 0.90),      # рама окна
    "device":   (0.30, 0.33, 0.36),
    "iv_bag":   (0.85, 0.92, 0.95),
    "screen":   (0.30, 0.95, 0.55),
    "sky":      (1.00, 0.97, 0.88),      # окно залито солнцем: самый светлый участок кадра
}

# Свет — дневной, как у комнаты героя (`room_frames.PHASES["day"]`), но солнце выше и в лоб окну
SKY = ((0.62, 0.72, 0.90), 0.15)
SUN = {"color": (1.0, 0.94, 0.82), "power": 7.0, "dir": (0.9, -0.1, -0.75), "angle": 0.8}
WINDOW_GLOW = 4.0                         # сила свечения неба в проёме
WINDOW_FILL = 250.0                       # мягкий свет от окна в комнату, Вт
RESPONSE = {"floor": 0.55, "tint": 0.0, "shadow": 0.2, "night": (0.5, 0.6, 1.0), "grad": 0.55}

# Взгляд: голова на приподнятой подушке, смотрит вдоль одеяла к ногам и чуть влево — на окно
CAMERA = {"loc": (0.02, 0.0, 1.18), "target": (-0.30, 2.4, 0.62), "lens": 20.0}

# Варианты кадра: размытие в пикселях на ширину 1920 (кадр 2 — «размыт», кадр 3 — «уже не такой»)
VARIANTS = {"blur": 28.0, "soft": 9.0, "sharp": 0.0}

_mats = {}


def mat(key, kind="wall", rgb=None):
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new("ward_" + key)
    m.use_nodes = True
    col = rgb or COLORS[key]
    C.build(m.node_tree, col, kind=kind)
    C.surface(m, kind)
    m.diffuse_color = (*col, 1.0)
    _mats[key] = m
    return m


def box(name, lo, hi, m):
    ob = B.box(name, lo, tuple(h - l for l, h in zip(lo, hi)))
    ob.data.materials.clear()
    ob.data.materials.append(m)
    return ob


def tube(name, a, b, r, m):
    """Цилиндр от точки a до точки b: поручни, стойки, трубка капельницы."""
    a, b = mathutils.Vector(a), mathutils.Vector(b)
    d = b - a
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=r, depth=d.length,
                                        location=(a + b) / 2)
    ob = bpy.context.active_object
    ob.name = name
    ob.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    ob.data.materials.append(m)
    bpy.ops.object.shade_smooth()
    return ob


def room():
    (x0, x1), (y0, y1), h = ROOM["x"], ROOM["y"], ROOM["h"]
    t = 0.12
    wall = mat("wall")
    box("ward_floor", (x0, y0, -t), (x1, y1, 0.0), mat("floor", "plastic"))
    box("ward_ceiling", (x0, y0, h), (x1, y1, h + t), mat("ceiling"))
    box("ward_wall_far", (x0, y1, 0.0), (x1, y1 + t, h), wall)
    box("ward_wall_right", (x1, y0, 0.0), (x1 + t, y1, h), wall)
    # левая стена — четыре куска вокруг проёма окна
    (wy0, wy1), (wz0, wz1) = WINDOW["y"], WINDOW["z"]
    box("ward_wall_left_a", (x0 - t, y0, 0.0), (x0, wy0, h), wall)
    box("ward_wall_left_b", (x0 - t, wy1, 0.0), (x0, y1, h), wall)
    box("ward_wall_left_c", (x0 - t, wy0, 0.0), (x0, wy1, wz0), wall)
    box("ward_wall_left_d", (x0 - t, wy0, wz1), (x0, wy1, h), wall)
    # плинтус темнее стены: без него пол и стена сливаются при размытии
    box("ward_skirting", (x0, y1 - 0.02, 0.0), (x1, y1, 0.10), mat("device"))


def window():
    x0 = ROOM["x"][0]
    (wy0, wy1), (wz0, wz1) = WINDOW["y"], WINDOW["z"]
    fr = mat("frame", "plastic")
    s = 0.05
    box("ward_win_sill", (x0, wy0 - 0.05, wz0 - 0.04), (x0 + 0.22, wy1 + 0.05, wz0), fr)
    box("ward_win_frame_l", (x0 - 0.10, wy0, wz0), (x0 - 0.04, wy0 + s, wz1), fr)
    box("ward_win_frame_r", (x0 - 0.10, wy1 - s, wz0), (x0 - 0.04, wy1, wz1), fr)
    box("ward_win_frame_b", (x0 - 0.10, wy0, wz0), (x0 - 0.04, wy1, wz0 + s), fr)
    box("ward_win_frame_t", (x0 - 0.10, wy0, wz1 - s), (x0 - 0.04, wy1, wz1), fr)
    mid = (wy0 + wy1) / 2
    box("ward_win_frame_m", (x0 - 0.10, mid - s / 2, wz0), (x0 - 0.04, mid + s / 2, wz1), fr)
    box("ward_win_frame_h", (x0 - 0.10, wy0, 1.95), (x0 - 0.04, wy1, 1.95 + s), fr)
    # за окном — светящаяся плоскость: вид не нужен, окно залито солнцем
    sky = bpy.data.materials.new("ward_sky")
    sky.use_nodes = True
    C.build(sky.node_tree, COLORS["sky"], kind="glow")
    sky.node_tree.nodes["Emission"].inputs["Strength"].default_value = WINDOW_GLOW
    ob = box("ward_win_sky", (x0 - 0.6, wy0 - 0.5, wz0 - 0.5), (x0 - 0.55, wy1 + 0.5, wz1 + 0.5), sky)
    ob.visible_shadow = False                       # иначе плоскость неба загораживает солнце


def collider(ob):
    """Препятствие для ткани. Через оператор: modifiers.new не заводит настройки столкновений,
    и ткань проходила сквозь манекен и матрас."""
    with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
        bpy.ops.object.modifier_add(type="COLLISION")
    ob.collision.thickness_outer = 0.01


def body():
    """Манекен под одеялом: эллипсоиды и трубки, по ним ложится ткань. В рендер не идёт."""
    top = BED["top"]
    parts = []

    def ellipsoid(name, centre, size):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1.0, location=centre)
        ob = bpy.context.active_object
        ob.name = name
        ob.scale = size
        parts.append(ob)

    skin = mat("device", "plastic")
    ellipsoid("ward_body_chest", (0.0, 0.62, top + 0.07), (0.21, 0.36, 0.12))
    ellipsoid("ward_body_hips", (0.0, 1.02, top + 0.06), (0.19, 0.17, 0.09))
    for x, s in ((-0.10, "l"), (0.10, "r")):
        parts.append(tube("ward_body_thigh_" + s, (x, 1.05, top + 0.06), (x * 0.9, 1.48, top + 0.07), 0.075, skin))
        parts.append(tube("ward_body_shin_" + s, (x * 0.9, 1.48, top + 0.07), (x * 1.1, 1.84, top + 0.05), 0.058, skin))
        ellipsoid("ward_body_foot_" + s, (x * 1.15, 1.88, top + 0.11), (0.045, 0.05, 0.11))
    for x, s in ((-0.27, "l"), (0.27, "r")):
        parts.append(tube("ward_body_arm_" + s, (x, 0.42, top + 0.06), (x * 0.95, 1.05, top + 0.04), 0.045, skin))
    bpy.ops.object.select_all(action="DESELECT")
    for ob in parts:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = "ward_body"
    collider(ob)
    ob.hide_render = True
    return ob


# Ткань: сколько кадров падает и насколько она мягкая. Плотное больничное одеяло — жёстче простыни
CLOTH = {"frames": 60, "mass": 0.4, "tension": 12.0, "bending": 0.6, "drop": 0.30, "cuts": (56, 76)}


def blanket():
    """Одеяло — симуляция ткани: полотно падает на манекен и матрас (разработчик: как настоящее).
    Результат запекается в сетку, модификатор ткани снимается — в файле остаётся готовая форма."""
    (bx0, bx1), (by0, by1), top = BED["x"], BED["y"], BED["top"]
    body()
    # матрас для ткани — частая сетка: о коробку из восьми вершин полотно проваливалось
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=30, y_subdivisions=60, size=1.0,
                                    location=(0.0, (by0 + by1) / 2, top))
    pad = bpy.context.active_object
    pad.name = "ward_mattress_collider"
    pad.scale = (bx1 - bx0, by1 - by0, 1.0)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    collider(pad)
    pad.hide_render = True
    y0, y1 = 0.40, by1 - 0.02
    w = (bx1 - bx0) + 0.40                            # свисает с боков
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=CLOTH["cuts"][0], y_subdivisions=CLOTH["cuts"][1],
                                    size=1.0, location=(0.0, (y0 + y1) / 2, top + CLOTH["drop"]))
    ob = bpy.context.active_object
    ob.name = "ward_blanket"
    ob.scale = (w, y1 - y0, 1.0)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    cl = ob.modifiers.new("cloth", "CLOTH")
    st = cl.settings
    st.quality = 8
    st.mass = CLOTH["mass"]
    st.tension_stiffness = st.compression_stiffness = CLOTH["tension"]
    st.bending_stiffness = CLOTH["bending"]
    cl.collision_settings.distance_min = 0.006
    cl.point_cache.frame_start = 1
    cl.point_cache.frame_end = CLOTH["frames"]
    sc = bpy.context.scene
    for f in range(1, CLOTH["frames"] + 1):
        sc.frame_set(f)
    with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
        bpy.ops.object.modifier_apply(modifier="cloth")
    sc.frame_set(1)
    for p in ob.data.polygons:
        p.use_smooth = True
    ob.data.materials.append(mat("blanket", "fabric"))
    sol = ob.modifiers.new("thick", "SOLIDIFY")
    sol.thickness = 0.02
    sol.offset = 1.0
    # отворот одеяла у груди — светлая простыня
    box("ward_sheet_fold", (bx0 - 0.08, 0.36, top + 0.05), (bx1 + 0.08, 0.44, top + 0.13), mat("sheet", "fabric"))


def bed():
    (bx0, bx1), (by0, by1), top = BED["x"], BED["y"], BED["top"]
    metal = mat("metal", "metal")
    box("ward_mattress", (bx0, by0, top - 0.14), (bx1, by1, top), mat("sheet", "fabric"))
    box("ward_bed_base", (bx0 + 0.03, by0, 0.38), (bx1 - 0.03, by1, top - 0.14), metal)
    # изножье: рама из трубок
    yf = by1 + 0.03
    for x in (bx0, bx1):
        tube("ward_foot_post_%s" % ("l" if x < 0 else "r"), (x, yf, 0.0), (x, yf, 1.0), 0.022, metal)
    tube("ward_foot_top", (bx0, yf, 1.0), (bx1, yf, 1.0), 0.022, metal)
    tube("ward_foot_mid", (bx0, yf, 0.80), (bx1, yf, 0.80), 0.014, metal)
    box("ward_foot_panel", (bx0 + 0.04, yf - 0.01, 0.48), (bx1 - 0.04, yf + 0.01, 0.78), mat("frame", "plastic"))
    # боковые поручни
    for x, s in ((bx0 - 0.04, "l"), (bx1 + 0.04, "r")):
        tube("ward_rail_%s_top" % s, (x, 0.30, top + 0.28), (x, 1.40, top + 0.28), 0.016, metal)
        tube("ward_rail_%s_low" % s, (x, 0.30, top + 0.12), (x, 1.40, top + 0.12), 0.012, metal)
        for y in (0.32, 0.86, 1.38):
            tube("ward_rail_%s_%d" % (s, int(y * 100)), (x, y, top + 0.05), (x, y, top + 0.28), 0.010, metal)


def devices():
    metal = mat("metal", "metal")
    # капельница справа от койки, чуть впереди взгляда
    px, py = 0.70, 1.45
    tube("ward_iv_pole", (px, py, 0.05), (px, py, 1.75), 0.014, metal)
    for k in range(5):
        a = k * 2 * math.pi / 5
        tube("ward_iv_leg_%d" % k, (px, py, 0.06), (px + 0.28 * math.cos(a), py + 0.28 * math.sin(a), 0.03), 0.012, metal)
    tube("ward_iv_hook", (px - 0.16, py, 1.72), (px + 0.16, py, 1.72), 0.009, metal)
    bag = box("ward_iv_bag", (px - 0.20, py - 0.03, 1.36), (px - 0.08, py + 0.03, 1.68), mat("iv_bag", "glass"))
    bag.name = "ward_iv_bag"
    tube("ward_iv_line_a", (px - 0.14, py, 1.36), (px - 0.30, py - 0.35, 0.98), 0.004, mat("iv_bag", "glass"))
    tube("ward_iv_line_b", (px - 0.30, py - 0.35, 0.98), (0.30, 0.45, BED["top"] + 0.12), 0.004, mat("iv_bag", "glass"))
    # монитор на тележке справа, дальше капельницы
    mx, my = 1.05, 2.25
    dev = mat("device", "plastic")
    tube("ward_cart_pole", (mx, my, 0.05), (mx, my, 0.92), 0.02, metal)
    box("ward_cart_base", (mx - 0.22, my - 0.22, 0.02), (mx + 0.22, my + 0.22, 0.08), dev)
    box("ward_monitor", (mx - 0.20, my - 0.06, 0.92), (mx + 0.20, my + 0.06, 1.22), dev)
    box("ward_monitor_screen", (mx - 0.16, my - 0.07, 0.96), (mx + 0.16, my - 0.06, 1.18), mat("screen", "glow"))
    # второй аппарат на стене справа — короб с лампочками
    box("ward_wall_unit", (ROOM["x"][1] - 0.14, 2.3, 1.2), (ROOM["x"][1], 2.9, 1.55), mat("frame", "plastic"))
    box("ward_wall_unit_led", (ROOM["x"][1] - 0.15, 2.4, 1.45), (ROOM["x"][1] - 0.14, 2.45, 1.48), mat("screen", "glow"))


def lights():
    sc = bpy.context.scene
    w = sc.world or bpy.data.worlds.new("World")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (*SKY[0], 1.0)
    bg.inputs["Strength"].default_value = SKY[1]
    la = bpy.data.lights.new("ward_sun", "SUN")
    la.color, la.energy = SUN["color"], SUN["power"]
    la.angle = math.radians(SUN["angle"])
    la.specular_factor = 0.0
    ob = bpy.data.objects.new("ward_sun", la)
    ob.rotation_euler = mathutils.Vector(SUN["dir"]).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(ob)
    # мягкий свет окна: большое пятно в проёме светит в комнату
    (wy0, wy1), (wz0, wz1) = WINDOW["y"], WINDOW["z"]
    fl = bpy.data.lights.new("ward_window", "AREA")
    fl.shape = "RECTANGLE"
    fl.size, fl.size_y = wy1 - wy0, wz1 - wz0
    fl.energy, fl.color = WINDOW_FILL, COLORS["sky"]
    fl.specular_factor = 0.0
    ob = bpy.data.objects.new("ward_window", fl)
    ob.location = (ROOM["x"][0] + 0.02, (wy0 + wy1) / 2, (wz0 + wz1) / 2)
    ob.rotation_euler = mathutils.Vector((1.0, 0.0, 0.0)).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(ob)
    C.set_light_response(**RESPONSE)


def camera():
    cd = bpy.data.cameras.new("frame_ward_bed")
    cd.lens = CAMERA["lens"]
    cd.clip_start = 0.05
    ob = bpy.data.objects.new("frame_ward_bed", cd)
    ob.location = CAMERA["loc"]
    d = mathutils.Vector(CAMERA["target"]) - ob.location
    ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.scene.camera = ob
    return ob


def blur_post(px):
    """Размытие всего кадра в компоновщике и лёгкая виньетка: герой только приходит в себя."""
    sc = bpy.context.scene
    sc.compositing_node_group = None
    old = bpy.data.node_groups.get("ward_post")
    if old is not None:
        bpy.data.node_groups.remove(old)
    ng = bpy.data.node_groups.new("ward_post", "CompositorNodeTree")
    ng.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    n = ng.nodes
    rl = n.new("CompositorNodeRLayers")
    rl.scene = sc
    out = n.new("NodeGroupOutput")
    colour = rl.outputs["Image"]
    k = sc.render.resolution_x / 1920.0
    if px > 0.0:
        bl = n.new("CompositorNodeBlur")
        bl.inputs["Size"].default_value = (px * k, px * k)
        ng.links.new(colour, bl.inputs["Image"])
        colour = bl.outputs[0]
    ell = n.new("CompositorNodeEllipseMask")
    ell.inputs["Position"].default_value = (0.5, 0.5)
    ell.inputs["Size"].default_value = (1.2, 1.2)
    sh = n.new("CompositorNodeBlur")
    sh.inputs["Size"].default_value = (300.0 * k, 300.0 * k)
    ng.links.new(ell.outputs[0], sh.inputs["Image"])
    ma = n.new("ShaderNodeMath")
    ma.operation = "MULTIPLY_ADD"
    ma.inputs[1].default_value = 0.25
    ma.inputs[2].default_value = 0.75
    ng.links.new(sh.outputs[0], ma.inputs[0])
    mx = n.new("ShaderNodeMix")
    mx.data_type = "RGBA"
    mx.blend_type = "MULTIPLY"
    mx.inputs[0].default_value = 1.0
    ng.links.new(colour, mx.inputs[6])
    ng.links.new(ma.outputs[0], mx.inputs[7])
    ng.links.new(mx.outputs[2], out.inputs[0])
    sc.compositing_node_group = ng


def extra(p):
    p.add_argument("--res", default="2560,1440", help="размер кадра: ширина,высота")
    p.add_argument("--samples", type=int, default=128)
    p.add_argument("--grain", type=float, default=0.004)


def build():
    B.reset()
    _mats.clear()
    room()
    window()
    bed()
    blanket()
    devices()
    lights()
    return camera()


def main():
    a = B.args(extra)
    build()
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = (int(v) for v in a.res.split(","))
    sc.eevee.taa_render_samples = a.samples
    sc.eevee.shadow_ray_count = 8
    sc.eevee.shadow_step_count = 24
    sc.eevee.light_threshold = 0.00001
    root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    out = B.resolve(a.out) if a.out else os.path.join(root, "assets", "_source", "blockout", "renders", "intro")
    os.makedirs(out, exist_ok=True)
    wanted = list(VARIANTS) if a.render in ("", "all") else [s.strip() for s in a.render.split(",")]
    import room_frames as R
    for name in wanted:
        blur_post(VARIANTS[name])
        path = os.path.join(out, "ward_%s.png" % name)
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
        if a.grain > 0.0:
            R.add_grain(path, a.grain)
        print("[ward] %s" % path)
    blend = B.resolve(a.save) if a.save else os.path.join(root, "assets", "_source", "blockout", "hospital_ward.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    print("[ward] .blend: %s" % blend)


if __name__ == "__main__":
    main()
