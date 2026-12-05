"""Палата для вступления: вид с больничной койки от первого лица (03.12.2026).

Сцена по описанию разработчика — палату целиком не строим: пол, потолок, стены вокруг кадра,
койка с приподнятым одеялом (под ним лежит герой), справа капельница и монитор, слева на стене
яркое окно в солнце. Детализации почти нет: кадр во вступлении размыт (`story/act1.md`, кадры 2
и 3), поэтому рендерятся три варианта — сильно размытый, слабо размытый и резкий для проверки.

Сцена собирается с нуля и сохраняется в свой файл, `apartment_lit.blend` не трогается:

    & "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" -b --factory-startup `
        --python tools\\blockout\\hospital_ward.py -- --render all

Кадры (`FRAMES`): bed — с койки, три степени размытия; exit — выписка: герой сидит на краю койки и
смотрит на дверь, у выхода медсестра (манекен 175 см на её месте — пока нет персонажа; `--no-nurse` убирает).

Файлы: assets/_source/blockout/renders/intro/ward_<кадр>_<вариант>.png, сцена —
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
DOOR = {"y": (2.25, 3.15), "h": 2.1, "casing": 0.07}  # casing — ширина наличника                  # выход из палаты — в правой стене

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
    "door":     (0.78, 0.74, 0.66),      # светлое дерево
    "bag":      (0.22, 0.27, 0.36),      # сумка героя с вещами — тёмное пятно на светлой койке
    "chair":    (0.55, 0.62, 0.70),
}

# Свет — дневной, как у комнаты героя (`room_frames.PHASES["day"]`), но солнце выше и в лоб окну
SKY = ((0.62, 0.72, 0.90), 0.15)
SUN = {"color": (1.0, 0.94, 0.82), "power": 7.0, "dir": (0.9, -0.1, -0.75), "angle": 0.8}
WINDOW_GLOW = 4.0                         # сила свечения неба в проёме
WINDOW_FILL = 250.0                       # мягкий свет от окна в комнату, Вт
RESPONSE = {"floor": 0.55, "tint": 0.0, "shadow": 0.2, "night": (0.5, 0.6, 1.0), "grad": 0.55}

# Варианты кадра с койки: размытие в пикселях на ширину 1920 (кадр 2 — «размыт», кадр 3 — «уже не такой»)
VARIANTS = {"blur": 28.0, "soft": 9.0, "sharp": 0.0}

# Кадры. state — что стоит в палате: bed — герой лежит (одеяло, капельница, монитор),
# exit — выписка (койка заправлена, одеяло сложено, сумка с вещами, капельницы нет)
FRAMES = {
    # голова на приподнятой подушке, взгляд вдоль одеяла к ногам и чуть влево — на окно
    "bed": {"loc": (0.02, 0.0, 1.18), "target": (-0.30, 2.4, 0.62), "lens": 20.0, "state": "bed",
            "variants": VARIANTS},
    # выписка: герой сидит на правом краю койки и смотрит на дверь; медсестра стоит у выхода
    "exit": {"loc": (0.35, 0.55, 1.40), "target": (1.3, 3.2, 1.15), "lens": 18.0, "state": "exit",
             "variants": {"sharp": 0.0}},
}
NURSE = (0.85, 2.65)                      # где стоит медсестра в кадре выписки (манекен --nurse)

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


def bent(name, pts, r, m, corner=0.06, closed=False):
    """Гнутая трубка по ломаной: углы скруглены дугой радиуса corner, торцы закрыты.
    Рама койки — одна согнутая труба, а не палки, сложенные встык."""
    pts = [mathutils.Vector(p) for p in pts]
    n = len(pts)
    out = []
    for i, p in enumerate(pts):
        if not closed and i in (0, n - 1):
            out.append(p)
            continue
        a, b = pts[i - 1], pts[(i + 1) % n]
        da, db = (a - p).normalized(), (b - p).normalized()
        ra = min(corner, (a - p).length / 2)
        rb = min(corner, (b - p).length / 2)
        p0, p2 = p + da * ra, p + db * rb
        for k in range(7):                      # квадратичная кривая Безье через угол
            t = k / 6
            out.append(p0 * (1 - t) ** 2 + p * 2 * t * (1 - t) + p2 * t * t)
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = 3
    cu.use_fill_caps = True
    sp = cu.splines.new("POLY")
    sp.points.add(len(out) - 1)
    for pt, co in zip(sp.points, out):
        pt.co = (*co, 1.0)
    sp.use_cyclic_u = closed
    ob = bpy.data.objects.new(name, cu)
    ob.data.materials.append(m)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def bevel(ob, width=0.01, segments=3):
    """Скруглить рёбра коробки: острые грани у пластика и керамики читаются как картон."""
    mod = ob.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    for poly in ob.data.polygons:
        poly.use_smooth = True
    return ob


def joint(name, p, r, m):
    """Шарик на стыке трубок: стык не выглядит срезом."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=r, location=p)
    ob = bpy.context.active_object
    ob.name = name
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
    box("ward_wall_back", (x0 - t, y0 - t, 0.0), (x1 + t, y0, h), wall)
    (dy0, dy1), dh = DOOR["y"], DOOR["h"]
    box("ward_wall_right_a", (x1, y0, 0.0), (x1 + t, dy0, h), wall)
    box("ward_wall_right_b", (x1, dy1, 0.0), (x1 + t, y1, h), wall)
    box("ward_wall_right_c", (x1, dy0, dh), (x1 + t, dy1, h), wall)
    # левая стена — четыре куска вокруг проёма окна
    (wy0, wy1), (wz0, wz1) = WINDOW["y"], WINDOW["z"]
    box("ward_wall_left_a", (x0 - t, y0, 0.0), (x0, wy0, h), wall)
    box("ward_wall_left_b", (x0 - t, wy1, 0.0), (x0, y1, h), wall)
    box("ward_wall_left_c", (x0 - t, wy0, 0.0), (x0, wy1, wz0), wall)
    box("ward_wall_left_d", (x0 - t, wy0, wz1), (x0, wy1, h), wall)
    # плинтус темнее стены: без него пол и стена сливаются при размытии
    sk = mat("device")
    box("ward_skirting_far", (x0, y1 - 0.02, 0.0), (x1, y1, 0.10), sk)
    box("ward_skirting_back", (x0, y0, 0.0), (x1, y0 + 0.02, 0.10), sk)
    box("ward_skirting_left", (x0, y0, 0.0), (x0 + 0.02, y1, 0.10), sk)
    # у двери плинтус упирается в наличник встык, а не заходит под него
    c = DOOR["casing"]
    box("ward_skirting_right_a", (x1 - 0.02, y0, 0.0), (x1, dy0 - c, 0.10), sk)
    box("ward_skirting_right_b", (x1 - 0.02, dy1 + c, 0.0), (x1, y1, 0.10), sk)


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
    # отворота простыни у груди нет: брусок лежал прямо под камерой и белой полосой резал низ кадра
    # (разработчик); край одеяла-ткани там и так виден


def bed():
    (bx0, bx1), (by0, by1), top = BED["x"], BED["y"], BED["top"]
    metal = mat("metal", "metal")
    box("ward_mattress", (bx0, by0, top - 0.14), (bx1, by1, top), mat("sheet", "fabric"))
    base_lo, base_hi = 0.40, top - 0.14
    box("ward_bed_base", (bx0 + 0.03, by0, base_lo), (bx1 - 0.03, by1, base_hi), metal)
    # ножки с колёсиками: рама стоит на полу, а не висит
    dev = mat("device", "plastic")
    for x in (bx0 + 0.08, bx1 - 0.08):
        for y in (by0 + 0.10, by1 - 0.10):
            tube("ward_leg_%d_%d" % (int(x * 100), int(y * 100)), (x, y, 0.09), (x, y, base_lo), 0.025, metal)
            box("ward_caster_%d_%d" % (int(x * 100), int(y * 100)), (x - 0.035, y - 0.03, 0.0), (x + 0.035, y + 0.03, 0.09), dev)
    bevel(bpy.data.objects["ward_mattress"], 0.03)
    plastic = mat("frame", "plastic")
    # изножье и изголовье: одна гнутая труба буквой П, перекладина и пластиковая панель
    for yf, end, hi in ((by1 + 0.03, "foot", 1.0), (by0 - 0.03, "head", 1.1)):
        bent("ward_%s_frame" % end, [(bx0, yf, 0.02), (bx0, yf, hi), (bx1, yf, hi), (bx1, yf, 0.02)], 0.022, metal, 0.09)
        tube("ward_%s_mid" % end, (bx0, yf, hi - 0.20), (bx1, yf, hi - 0.20), 0.014, metal)
        for x in (bx0, bx1):
            joint("ward_%s_joint_%s" % (end, "l" if x < 0 else "r"), (x, yf, hi - 0.20), 0.024, metal)
            box("ward_%s_foot_%s" % (end, "l" if x < 0 else "r"), (x - 0.03, yf - 0.03, 0.0), (x + 0.03, yf + 0.03, 0.03), mat("device", "plastic"))
        bevel(box("ward_%s_panel" % end, (bx0 + 0.05, yf - 0.012, 0.50), (bx1 - 0.05, yf + 0.012, hi - 0.25), plastic), 0.010)
    # боковые поручни: рамка из гнутой трубы с прутьями; держится на двух кронштейнах рамы
    # (разработчик: стойки висели в воздухе)
    mount = (base_lo + base_hi) / 2
    lo, hi = top + 0.10, top + 0.28
    for x, xb, s in ((bx0 - 0.05, bx0 + 0.03, "l"), (bx1 + 0.05, bx1 - 0.03, "r")):
        bent("ward_rail_%s_frame" % s, [(x, 0.30, lo), (x, 0.30, hi), (x, 1.40, hi), (x, 1.40, lo)], 0.016, metal, 0.06, closed=True)
        for y in (0.575, 0.85, 1.125):
            tube("ward_rail_%s_bar_%d" % (s, int(y * 100)), (x, y, lo), (x, y, hi), 0.009, metal)
        for y in (0.45, 1.25):
            k = "ward_rail_%s_arm_%d" % (s, int(y * 100))
            tube(k, (xb, y, mount), (x, y, mount), 0.014, metal)
            tube(k + "_up", (x, y, mount), (x, y, lo), 0.014, metal)
            joint(k + "_joint", (x, y, mount), 0.017, metal)
            box(k + "_plate", (xb - 0.01, y - 0.04, mount - 0.04), (xb + 0.005, y + 0.04, mount + 0.04), metal)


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
    # панель над изголовьем — короб с розетками и лампочкой
    y0 = ROOM["y"][0]
    box("ward_wall_unit", (-0.55, y0, 1.25), (0.55, y0 + 0.10, 1.50), mat("frame", "plastic"))
    box("ward_wall_unit_led", (0.40, y0 + 0.10, 1.42), (0.45, y0 + 0.11, 1.46), mat("screen", "glow"))


def furniture():
    """Остальная палата — для кадра выписки: дверь, раковина, тумбочка, стул, лампы."""
    (x0, x1), (y0, y1), h = ROOM["x"], ROOM["y"], ROOM["h"]
    (dy0, dy1), dh = DOOR["y"], DOOR["h"]
    fr, metal = mat("frame", "plastic"), mat("metal", "metal")
    door = mat("door", "wood")
    # дверь закрыта; наличник со стороны палаты
    box("ward_door", (x1 + 0.03, dy0, 0.0), (x1 + 0.07, dy1, dh), door)
    box("ward_door_glass", (x1 + 0.025, dy0 + 0.30, 1.25), (x1 + 0.03, dy1 - 0.30, 1.75), mat("ceiling"))
    tube("ward_door_handle", (x1 - 0.02, dy0 + 0.10, 1.0), (x1 - 0.02, dy0 + 0.24, 1.0), 0.012, metal)
    tube("ward_door_handle_neck", (x1 + 0.03, dy0 + 0.10, 1.0), (x1 - 0.02, dy0 + 0.10, 1.0), 0.010, metal)
    c = DOOR["casing"]
    box("ward_door_casing_a", (x1 - 0.02, dy0 - c, 0.0), (x1, dy0, dh + c), fr)
    box("ward_door_casing_b", (x1 - 0.02, dy1, 0.0), (x1, dy1 + c, dh + c), fr)
    box("ward_door_casing_t", (x1 - 0.02, dy0, dh), (x1, dy1, dh + c), fr)
    # раковина с зеркалом на дальней стене, у двери
    sx = 0.55
    ceramic = mat("ceiling", "plastic")
    sink = bevel(box("ward_sink", (sx - 0.25, y1 - 0.42, 0.74), (sx + 0.25, y1, 0.90), ceramic), 0.025)
    # чаша — вырез эллипсоидом в верхней грани
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=1.0, location=(sx, y1 - 0.20, 0.90))
    bowl = bpy.context.active_object
    bowl.name = "ward_sink_bowl_cut"
    bowl.scale = (0.19, 0.14, 0.12)
    bowl.hide_render = bowl.hide_viewport = True
    cut = sink.modifiers.new("bowl", "BOOLEAN")
    cut.operation = "DIFFERENCE"
    cut.object = bowl
    sink.modifiers.move(len(sink.modifiers) - 1, 0)          # сначала вырез, потом фаска
    # смеситель: основание, гнутый излив над чашей, рычаг
    tube("ward_tap_base", (sx, y1 - 0.06, 0.90), (sx, y1 - 0.06, 0.93), 0.024, metal)
    bent("ward_tap_spout", [(sx, y1 - 0.06, 0.92), (sx, y1 - 0.06, 1.08), (sx, y1 - 0.20, 1.08), (sx, y1 - 0.20, 1.04)], 0.011, metal, 0.05)
    tube("ward_tap_lever", (sx, y1 - 0.06, 1.0), (sx + 0.09, y1 - 0.10, 1.03), 0.007, metal)
    # сифон и кронштейны под раковиной
    tube("ward_sink_drain", (sx, y1 - 0.20, 0.74), (sx, y1 - 0.20, 0.56), 0.018, metal)
    bent("ward_sink_trap", [(sx, y1 - 0.20, 0.57), (sx, y1 - 0.20, 0.50), (sx, y1, 0.50)], 0.018, metal, 0.05)
    for dx in (-0.18, 0.18):
        bent("ward_sink_bracket_%d" % int(dx * 100), [(sx + dx, y1, 0.55), (sx + dx, y1 - 0.30, 0.74)], 0.010, metal)
    # зеркало в пластиковой рамке и полочка под ним
    bevel(box("ward_mirror_frame", (sx - 0.25, y1 - 0.025, 1.12), (sx + 0.25, y1, 1.73), ceramic), 0.008)
    box("ward_mirror", (sx - 0.22, y1 - 0.03, 1.15), (sx + 0.22, y1 - 0.025, 1.70), mat("metal", "metal"))
    bevel(box("ward_mirror_shelf", (sx - 0.22, y1 - 0.12, 1.06), (sx + 0.22, y1, 1.08), ceramic), 0.006)
    box("ward_towel", (sx + 0.32, y1 - 0.03, 0.95), (sx + 0.50, y1, 1.30), mat("blanket", "fabric"))
    # тумбочка у изголовья справа
    box("ward_nightstand", (0.58, y0 + 0.05, 0.0), (1.00, y0 + 0.45, 0.72), fr)
    box("ward_nightstand_drawer", (0.62, y0 + 0.45, 0.50), (0.96, y0 + 0.46, 0.66), mat("chair", "plastic"))
    # стул у окна
    ch = mat("chair", "plastic")
    cx, cy = x0 + 0.45, y1 - 0.75
    # больничный стул: две боковины из гнутой трубы, царги, пластиковые сиденье и спинка с фасками
    w, d, seat = 0.21, 0.20, 0.44
    for sx_, side in ((cx - w, "l"), (cx + w, "r")):
        # передняя ножка → под сиденьем → задняя ножка, задняя стойка уходит вверх под спинку
        bent("ward_chair_side_%s" % side, [(sx_, cy - d, 0.0), (sx_, cy - d, seat), (sx_, cy + d, seat), (sx_, cy + d, 0.0)], 0.012, metal, 0.04)
        bent("ward_chair_post_%s" % side, [(sx_, cy + d, seat), (sx_, cy + d + 0.04, 0.92)], 0.012, metal)
        joint("ward_chair_joint_%s" % side, (sx_, cy + d, seat), 0.014, metal)
        for y in (cy - d, cy + d):
            box("ward_chair_cap_%s_%d" % (side, int(y * 100)), (sx_ - 0.016, y - 0.016, 0.0), (sx_ + 0.016, y + 0.016, 0.012), mat("device", "plastic"))
    # верхняя перекладина спинки и царги под сиденьем
    bent("ward_chair_backbar", [(cx - w, cy + d + 0.04, 0.92), (cx + w, cy + d + 0.04, 0.92)], 0.012, metal)
    for y in (cy - d + 0.04, cy + d - 0.04):
        tube("ward_chair_rung_%d" % int(y * 100), (cx - w, y, seat - 0.03), (cx + w, y, seat - 0.03), 0.009, metal)
    tube("ward_chair_low", (cx - w, cy, 0.16), (cx + w, cy, 0.16), 0.008, metal)
    for side, sx_ in (("l", cx - w), ("r", cx + w)):
        tube("ward_chair_lowside_%s" % side, (sx_, cy - d, 0.16), (sx_, cy + d, 0.16), 0.008, metal)
    bevel(box("ward_chair_seat", (cx - w + 0.01, cy - d - 0.02, seat + 0.012), (cx + w - 0.01, cy + d, seat + 0.045), ch), 0.012)
    back = bevel(box("ward_chair_back", (cx - w + 0.02, cy + d + 0.015, 0.62), (cx + w - 0.02, cy + d + 0.045, 0.88), ch), 0.012)
    # спинка чуть откинута назад: поворот вокруг её нижнего края (у B.box начало координат в нуле мира)
    pivot = mathutils.Vector((cx, cy + d + 0.03, 0.62))
    for v in back.data.vertices:
        v.co -= pivot
    back.location = pivot
    back.rotation_euler = (math.radians(-6), 0.0, 0.0)
    # потолочные светильники (днём выключены)
    for ly in (0.6, 2.4):
        box("ward_ceiling_lamp_%d" % int(ly * 10), (-0.30, ly - 0.30, h - 0.03), (0.30, ly + 0.30, h), mat("ceiling", "plastic"))
    # для выписки: одеяло сложено в ногах, на койке сумка с вещами
    (bx0, bx1), (by0, by1), top = BED["x"], BED["y"], BED["top"]
    fold = box("ward_folded_blanket", (bx0 + 0.10, by1 - 0.45, top), (bx1 - 0.10, by1 - 0.10, top + 0.10), mat("blanket", "fabric"))
    pillow = box("ward_pillow", (bx0 + 0.12, by0 + 0.05, top), (bx1 - 0.12, by0 + 0.45, top + 0.12), mat("sheet", "fabric"))
    bag = box("ward_hero_bag", (bx0 + 0.08, 0.95, top), (bx0 + 0.55, 1.30, top + 0.30), mat("bag", "fabric"))
    for ob in (fold, pillow, bag):
        ob["state"] = "exit"


def set_state(name):
    """Показать в рендере то, что стоит в палате в этом кадре."""
    for ob in bpy.data.objects:
        st = ob.get("state")
        if st is not None:
            ob.hide_render = st != name


def tag_bed_state():
    for ob in bpy.data.objects:
        # правый поручень при выписке опущен: герой сидит на этом краю койки
        if ob.name.startswith(("ward_iv", "ward_cart", "ward_monitor", "ward_blanket", "ward_rail_r")):
            ob["state"] = "bed"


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


def cameras():
    cams = {}
    for name, spec in FRAMES.items():
        cd = bpy.data.cameras.new("frame_ward_" + name)
        cd.lens = spec["lens"]
        cd.clip_start = 0.05
        ob = bpy.data.objects.new("frame_ward_" + name, cd)
        ob.location = spec["loc"]
        d = mathutils.Vector(spec["target"]) - ob.location
        ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        bpy.context.scene.collection.objects.link(ob)
        cams[name] = ob
    bpy.context.scene.camera = cams["bed"]
    return cams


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
    p.add_argument("--no-nurse", action="store_true",
                   help="без манекена медсестры (по умолчанию он стоит в кадре выписки — место персонажа)")
    p.add_argument("--nurse-vrm", default="",
                   help="модель медсестры из VRoid (.vrm) вместо манекена; пилот персонажа")
    p.add_argument("--nurse-outline-px", type=float, default=-1.0,
                   help="толщина контура модели, пиксели при 2560 (по умолчанию — character.OUTLINE_PX); 0 — без контура")
    p.add_argument("--nurse-shading", choices=["cel", "vrm"], default="cel",
                   help="материалы модели: cel — наш узел VN_Light с её текстурами, vrm — родные MToon")


def build():
    B.reset()
    _mats.clear()
    room()
    window()
    bed()
    blanket()
    devices()
    tag_bed_state()
    furniture()
    lights()
    return cameras()


def main():
    a = B.args(extra)
    cams = build()
    sc = bpy.context.scene
    if a.nurse_vrm:
        import character as CH
        # лицом к герою: он сидит на краю койки, камера кадра выписки — его глаза
        CH.place(B.resolve(a.nurse_vrm), NURSE, look_at=FRAMES["exit"]["loc"][:2], name="ward_nurse",
                 shading=a.nurse_shading)
        for ob in bpy.data.objects:
            if ob.name.startswith("ward_nurse") or (ob.users_collection and ob.users_collection[0].name == "ward_nurse"):
                ob["state"] = "exit"
    elif not a.no_nurse:
        B.mannequin(NURSE, "lit", "ward_nurse")
        for ob in bpy.data.objects:
            if ob.name.startswith("ward_nurse"):
                ob["state"] = "exit"
    sc.render.resolution_x, sc.render.resolution_y = (int(v) for v in a.res.split(","))
    sc.eevee.taa_render_samples = a.samples
    sc.eevee.shadow_ray_count = 8
    sc.eevee.shadow_step_count = 24
    sc.eevee.light_threshold = 0.00001
    root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    out = B.resolve(a.out) if a.out else os.path.join(root, "assets", "_source", "blockout", "renders", "intro")
    os.makedirs(out, exist_ok=True)
    # --render: кадр или кадр_вариант через запятую (bed, exit, bed_blur), all — всё
    jobs = [(f, v) for f, spec in FRAMES.items() for v in spec["variants"]]
    if a.render not in ("", "all"):
        want = [s.strip() for s in a.render.split(",")]
        jobs = [(f, v) for f, v in jobs if f in want or "%s_%s" % (f, v) in want]
    import room_frames as R
    for frame, variant in jobs:
        set_state(FRAMES[frame]["state"])
        sc.camera = cams[frame]
        blur_post(FRAMES[frame]["variants"][variant])
        nurse = bpy.data.collections.get("ward_nurse")
        if a.nurse_vrm and a.nurse_shading == "cel" and nurse is not None and frame == "exit":
            px = CH.OUTLINE_PX if a.nurse_outline_px < 0 else a.nurse_outline_px
            CH.outline_width(list(nurse.objects), sc.camera, px)
            for ob in nurse.objects:
                if CH.OUTLINE_MOD in getattr(ob, "modifiers", ()):
                    ob.modifiers[CH.OUTLINE_MOD].show_render = px > 0
            CH.measure_key(list(nurse.objects), os.path.join(out, "_key.exr"))   # свет кадра на модели
        path = os.path.join(out, "ward_%s_%s.png" % (frame, variant))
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
