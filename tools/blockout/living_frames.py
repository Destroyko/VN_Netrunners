"""Кадр кухни-гостиной со светом по фазам суток (03.12.2026).

Работает как `jane_frames.py` и на функциях `room_frames.py` (источник-прямоугольник, постобработка с
AO, зерно): свет создаётся на время рендера, сцену скрипт не сохраняет. Источники:
- два окна на север — мягкие прямоугольники снаружи. Солнца в комнате нет ни в одной фазе: оно всегда
  на южной половине неба (таблица SUN в room_exterior.py), луна тоже; днём только свет неба;
- торшер у восточной стены — тёплая лампа: конусы вверх и вниз из отверстий абажура (пятно на потолке
  в углу выдаёт его и из-за кадра), абажур светится;
- светодиодная лента под верхними шкафами кухни — белая полоса света на столешницу, сама лента видна
  светящейся линией;
- подвесная лампа у обеденного стола (`PENDANT`) и потолочная в гостиной (`CEILING`) — конусом вниз;
- слабая подсветка с потолка, чтобы углы не уходили в чёрное.

    & "...\\blender.exe" -b assets\\_source\\blockout\\apartment_lit.blend ^
        --python tools\\blockout\\living_frames.py -- --phase evening

В открытом Blender: `import living_frames as L; L.gui("night")`, убрать свет — `L.gui("off")`.
Файлы: <папка>/living_<кадр>_<фаза>.png.
"""

import math
import os
import sys

import bmesh
import bpy
import mathutils

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import bl_common as B  # noqa: E402
import cel_shader as C  # noqa: E402
import jane_frames as J  # noqa: E402
import matte_wallpaper as W  # noqa: E402
import room_exterior as X  # noqa: E402
import room_frames as R  # noqa: E402

# Кухня-гостиная: x 0…6,94, y −1,60…2,60, потолок 2,70. Окна в северной стене (y −1,85…−1,60):
# x 1,18…2,56 и 4,40…5,78, низ 0,76, верх 1,96. Гарнитур у западной стены (x 0,15…0,75).
# Кадры игры — два вида от входа из коридора (арка x 2,35…3,75 в южной стене), между ними поворот
# (стрелка turn, locations.md; разработчик 03.12.2026): с порога выбор — на кухню или к дивану.
# kitchen — стол, окно, гарнитур: холодильник, плита, кофеварка, мойка; у левого края край дивана;
# sofa — диван вполоборота, сбоку от тумбы с телевизором (не напротив неё): здесь иногда сидит Джейн
CAMERAS = {
    "kitchen": {"loc": (3.35, 1.95, 1.5), "target": (1.1, -1.1, 0.95), "lens": 15.5, "ext_blur": 2.5},
    "sofa": {"loc": (3.85, 2.0, 1.45), "target": (6.0, -0.35, 0.7), "lens": 18.0, "ext_blur": 2.5},
}
WINDOWS = [
    {"name": "l2_window_0", "centre": (1.87, -2.0, 1.36), "size": (1.38, 1.2)},
    {"name": "l2_window_1", "centre": (5.09, -2.0, 1.36), "size": (1.38, 1.2)},
]
TULLE = ("curtain_l2_window_0_tulle", "curtain_l2_window_1_tulle")

LAMP = "lamp_light"                   # лампа торшера (точечная, из ассета)
LAMP_SHADE = "lamp_cover"
LAMP_BULB = "lamp_light_bulb"
LAMP_BODY = "lamp"                    # стойка и колпак: источник внутри, их тень гасила бы весь свет торшера
LAMP_COLOR = (1.0, 0.62, 0.32)

# Лента под верхними шкафами: вдоль y под передним краем (шкафы x 0,15…0,46, низ z 1,61), на
# столешницу (z 0,85). Белый чуть холоднее нейтрального — светодиод, а не лампа накаливания
LED = {"x": (0.40, 0.43), "y": (-0.17, 1.92), "z": 1.603}
LED_COLOR = (0.92, 0.96, 1.0)
# свет ленты кончается в LED_GAP от торцевой стены (y 1,926): в 6 мм от неё источник засвечивал
# стену у микроволновки круглым пятном. Светящаяся полоска остаётся во всю длину
LED_GAP = 0.10

# Подвесная лампа у стола и потолочная в гостиной (обе из apartment_layout2.py): плафон — слот 1.
# Обе закрыты сверху и светят конусом вниз: точечный источник освещал потолок, хотя плафон
# смотрит вниз (разработчик). Точка света — чуть ниже рассеивателя
PENDANT = {"object": "l2_pendant_lamp", "slot": 1, "light": (1.69, 0.30, 2.33), "cone": 130.0}
CEILING = {"object": "l2_liv_ceiling_lamp", "slot": 1, "light": (4.99, 0.99, 2.46), "cone": 150.0}
PENDANT_COLOR = (1.0, 0.70, 0.42)

# Свет окна наклонён вниз и сужен: небо светит в комнату сверху, на пол и стол. Прямоугольник, светивший
# вбок на все 180°, давал на потолке пятна неизвестно откуда (разработчик)
WINDOW_AIM = (0.0, 1.0, -0.6)
WINDOW_SPREAD = 80.0
# Потолок свет окон не получает (связь света, Light Linking): даже слабый край конуса cel-шейдер поднимал
# на ступень, и на потолке выходили светлые пятна. Потолок освещают подсветка и лампы
CEILINGS = ("l2_living_ceil",)
LINK_COLL = "rf_living_no_window"
# Отражённый от пола свет на потолок: без окон потолок днём уходил в тёмно-синий. Широкий источник у пола
# светит вверх и освещает только потолок (связь света, INCLUDE). Ключ bounce в PHASES
BOUNCE_COLL = "rf_living_bounce"
BOUNCE_COLOR = (1.0, 0.92, 0.82)
# Растение у окна не отбрасывает тень от света окон (связь теней, Shadow Linking): окно — большой мягкий
# источник, настоящая тень листьев на стене почти не видна, а cel-шейдер делал из неё тёмные пятна, как
# грязь на обоях (кадр дивана). Тень на полу — своя плашка shadow_*, от ламп тень остаётся
NO_WINDOW_SHADOW = ("Monstera plant",)
BLOCK_COLL = "rf_living_window_block"
# Конус торшера вверх: шторы тени не дают (клали на потолок косой клин), всё остальное — даёт. Без теней свет
# проходил сквозь стеллаж у торшера и светил внутри верхней полки (разработчик 17.12.2026)
LAMP_BLOCK_COLL = "rf_living_lamp_block"
CURTAIN_COLL = "Кухня · шторы"         # карнизы над окнами: их тень от торшера ложилась на потолок косой полосой
LAMP_CONE = 1.4                       # конусы торшера вверх и вниз: доля от lamp, остальное — сквозь абажур
# Абажур — плотная зелёная ткань: сквозь неё проходит малая доля света лампы, окрашенная тканью; тёплый свет
# лампочки уходит вверх и вниз, в открытые торцы (разработчик 17.12.2026: торшер светил белым шаром)
LAMP_THROUGH = 0.04
# Насколько ткань окрашивает свет: 1 — цветом ткани целиком (вышел кислотно-зелёный), 0 — без окраски
LAMP_TINT = 0.5
# Свет торшера в Cycles гаснет как 1/r, не 1/r²: у точечного света стена в 30 см выгорала в белое, а до дивана
# в 2 м почти ничего не доходило. Узел Light Falloff; EEVEE его не читает
LAMP_FALLOFF = "Linear"

# Фазы: как в room_frames.PHASES. window — свет неба в каждом окне; lamp — Вт торшера; led — Вт ленты;
# pendant и ceiling — Вт подвесной и потолочной ламп. День тёплый нейтральный: холодный северный свет
# делал комнату неуютной (разработчик); вечером небо розово-сиреневое
PHASES = {
    "day":     {"sky": ((0.74, 0.74, 0.76), 0.06), "window": ((1.00, 0.94, 0.86), 450.0),
                "lamp": 0.0, "led": 0.0, "pendant": 0.0, "ceiling": 0.0, "fill": 3.0, "bounce": 80.0,
                "floor": 0.35, "tint": 0.0, "shadow": 0.2, "night": (0.85, 0.80, 0.86), "grad": 0.55,
                "vignette": 0.2},
    "evening": {"sky": ((0.55, 0.45, 0.60), 0.12), "window": ((0.85, 0.62, 0.72), 200.0),
                "lamp": 30.0, "led": 12.0, "pendant": 60.0, "ceiling": 60.0, "fill": 4.0, "bounce": 30.0,
                "floor": 0.55, "tint": 0.6, "shadow": 0.35, "night": (0.55, 0.5, 0.95), "grad": 0.6,
                "vignette": 0.28},
    "night":   {"sky": ((0.05, 0.08, 0.20), 0.02), "window": ((0.25, 0.40, 1.00), 4.0),
                "lamp": 30.0, "led": 16.0, "pendant": 60.0, "ceiling": 60.0, "fill": 0.0, "bounce": 0.0,
                "floor": 0.07, "tint": 0.85, "shadow": 0.6, "night": (0.22, 0.40, 1.0), "grad": 0.65,
                "vignette": 0.3},
}


def ensure_camera(name="kitchen"):
    """Камера frame_living_<кадр>: из сцены (подобранный руками ракурс не сбивается), а если её нет —
    ставится по таблице и остаётся в коллекции cameras."""
    cam_name = "frame_living_" + name
    ob = bpy.data.objects.get(cam_name)
    if ob is not None:
        return ob
    spec = CAMERAS[name]
    cd = bpy.data.cameras.new(cam_name)
    cd.lens = spec["lens"]
    cd.clip_start = 0.05
    cd.clip_end = X.CLIP_END
    ob = bpy.data.objects.new(cam_name, cd)
    (bpy.data.collections.get("cameras") or bpy.context.scene.collection).objects.link(ob)
    ob.location = spec["loc"]
    ob.rotation_euler = (mathutils.Vector(spec["target"]) - ob.location).to_track_quat("-Z", "Y").to_euler()
    return ob


def _hide_shadow(names):
    """На время рендера предмет не отбрасывает тень; прежнее значение помнит сам объект."""
    for n in names:
        ob = bpy.data.objects.get(n)
        if ob is not None and "_lf_shadow" not in ob:
            ob["_lf_shadow"] = ob.visible_shadow
            ob.visible_shadow = False


def led_strip(power):
    """Свет ленты вниз на столешницу и сама лента — светящаяся полоска под шкафами."""
    x0, x1 = LED["x"]
    y0, y1 = LED["y"]
    z = LED["z"]
    ly1 = y1 - LED_GAP
    la = R.area("rf_led", ((x0 + x1) / 2, (y0 + ly1) / 2, z - 0.005), (x1 - x0, ly1 - y0), LED_COLOR, power,
                (0.0, 0.0, -1.0), spread=150.0, specular=0.0)
    la.data.use_custom_distance = True
    la.data.cutoff_distance = 2.0
    bm = bmesh.new()
    vs = [bm.verts.new(c) for c in ((x0, y0, z), (x0, y1, z), (x1, y1, z), (x1, y0, z))]
    bm.faces.new(vs)
    me = bpy.data.meshes.new("rf_led_strip")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("rf_led_strip", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.visible_shadow = False
    me.materials.append(J.glow_material("rf_led_glow", LED_COLOR, 3.0))


def _spot(name, pos, power, color, cone, tilt):
    """Прожектор: tilt 0 — вниз, pi — вверх. Широкий мягкий конус, без блика."""
    la = bpy.data.lights.new(name, "SPOT")
    la.energy, la.color = power, color
    la.spot_size = math.radians(cone)
    la.spot_blend = 0.6
    la.shadow_soft_size = 0.1
    la.specular_factor = 0.0
    la.use_custom_distance = True
    la.cutoff_distance = 8.0      # радиус больше комнаты: иначе на стене резкий круг (room_frames)
    ob = bpy.data.objects.new(name, la)
    ob.location = pos
    ob.rotation_euler = (tilt, 0.0, 0.0)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def clear():
    R.clear()
    for n in (LINK_COLL, BOUNCE_COLL, BLOCK_COLL, LAMP_BLOCK_COLL):
        c = bpy.data.collections.get(n)
        if c is not None:
            bpy.data.collections.remove(c)
    for ob in bpy.data.objects:
        if "_lf_shadow" in ob:
            ob.visible_shadow = ob["_lf_shadow"]
            del ob["_lf_shadow"]
    for n in (LAMP_SHADE, LAMP_BULB) + tuple(sp["object"] for sp in (PENDANT, CEILING) if sp):
        ob = bpy.data.objects.get(n)
        if ob is not None:
            J.restore_slots(ob)
    lamp = bpy.data.objects.get(LAMP)
    if lamp is not None and "_lf_energy" in lamp:
        lamp.data.energy = lamp["_lf_energy"]
        lamp.data.color = lamp["_lf_color"]
        del lamp["_lf_energy"], lamp["_lf_color"]
    if lamp is not None:
        _soft_falloff(lamp.data, off=True)


def _soft_falloff(ld, off=False):
    """Спад света по LAMP_FALLOFF через узел Light Falloff (Cycles); off — вернуть обычный."""
    ld.use_nodes = True
    nt = ld.node_tree
    em = next((n for n in nt.nodes if n.type == "EMISSION"), None)
    lf = nt.nodes.get("lf_falloff")
    if off:
        if lf is not None:
            nt.nodes.remove(lf)
        return
    if em is None:
        return
    if lf is None:
        lf = nt.nodes.new("ShaderNodeLightFalloff")
        lf.name = "lf_falloff"
        lf.inputs["Strength"].default_value = em.inputs["Strength"].default_value
    nt.links.new(lf.outputs[LAMP_FALLOFF], em.inputs["Strength"])


def build_light(phase):
    """Свет всей квартиры с настройкой кадра кухни-гостиной (apartment_light.py)."""
    import apartment_light as A
    A.build(phase, "living")


def room_lights(phase, pc=True):
    """Свои источники кухни-гостиной: окна, подсветка, отражённый свет на потолок, торшер, лента, подвес и
    потолочная лампа. Небо, отклик материалов и вид из окна ставит apartment_light.build."""
    ph = PHASES[phase]
    # окна: стекло и тюль тень не отбрасывают (стекло глушило свет, тюль прозрачный), тень даёт рама
    names = [w["name"] for w in WINDOWS]
    _hide_shadow(names + list(TULLE))
    X.frame_shadows(tuple(names))
    wcol, wpow = ph["window"]
    excl = bpy.data.collections.new(LINK_COLL)
    for n in CEILINGS:
        ob = bpy.data.objects.get(n)
        if ob is not None:
            excl.objects.link(ob)
    for item in excl.collection_objects:
        item.light_linking.link_state = "EXCLUDE"
    block = bpy.data.collections.new(BLOCK_COLL)
    for n in NO_WINDOW_SHADOW:
        root = bpy.data.objects.get(n)
        if root is not None:
            for ob in [root] + list(root.children_recursive):
                block.objects.link(ob)
    for item in block.collection_objects:
        item.light_linking.link_state = "EXCLUDE"
    for win in WINDOWS:
        la = R.area("rf_window_" + win["name"][-1], win["centre"], win["size"], wcol, wpow, WINDOW_AIM,
                    spread=WINDOW_SPREAD, specular=0.0)
        la.light_linking.receiver_collection = excl
        la.light_linking.blocker_collection = block
    R.area("rf_fill", (3.5, 0.5, 2.62), (4.0, 3.0), (1.0, 0.93, 0.85), ph["fill"], (0.0, 0.0, -1.0))
    if ph.get("bounce", 0.0) > 0.0:
        inc = bpy.data.collections.new(BOUNCE_COLL)
        for n in CEILINGS:
            ob = bpy.data.objects.get(n)
            if ob is not None:
                inc.objects.link(ob)
        for item in inc.collection_objects:
            item.light_linking.link_state = "INCLUDE"
        b = R.area("rf_bounce", (3.5, 0.5, 0.3), (6.0, 4.0), BOUNCE_COLOR, ph["bounce"], (0.0, 0.0, 1.0),
                   specular=0.0)
        b.light_linking.receiver_collection = inc
        b.data.use_shadow = False
    rods = bpy.data.collections.get(CURTAIN_COLL)
    if rods is not None:
        bpy.context.view_layer.update()
        _hide_shadow([o.name for o in rods.all_objects
                      if o.type == "MESH" and min((o.matrix_world @ mathutils.Vector(c)).z for c in o.bound_box) > 2.3])

    # торшер
    lamp = bpy.data.objects.get(LAMP)
    if lamp is not None:
        lamp["_lf_energy"] = lamp.data.energy
        lamp["_lf_color"] = list(lamp.data.color)
        shade = bpy.data.objects.get(LAMP_SHADE)
        fab = shade.data.materials[0].diffuse_color[:3] if shade is not None and shade.data.materials else (1, 1, 1)
        tint = [1 - LAMP_TINT + LAMP_TINT * c / max(max(fab), 1e-6) for c in fab]
        through = tuple(c * t for c, t in zip(LAMP_COLOR, tint))       # свет лампы сквозь ткань абажура
        lamp.data.energy = ph["lamp"] * LAMP_THROUGH
        lamp.data.color = through
        _soft_falloff(lamp.data)
        lamp.data.specular_factor = 0.0
        lamp.data.use_custom_distance = True
        lamp.data.cutoff_distance = 8.0      # радиус больше комнаты: иначе на стене резкий круг (room_frames)
        lamp.hide_render = ph["lamp"] <= 0.0
        if ph["lamp"] > 0.0:
            _hide_shadow((LAMP_SHADE, LAMP_BULB, LAMP_BODY))
            pos = lamp.matrix_world.translation
            for name, tilt in (("rf_lamp_up", math.pi), ("rf_lamp_down", 0.0)):
                sp = _spot(name, pos, ph["lamp"] * LAMP_CONE, LAMP_COLOR, 100.0, tilt)
                _soft_falloff(sp.data)
                if tilt != 0.0:
                    # вверх — тень от всего, кроме штор (связь теней): штора у торшера клала на потолок клин
                    lb = bpy.data.collections.get(LAMP_BLOCK_COLL) or bpy.data.collections.new(LAMP_BLOCK_COLL)
                    curt = bpy.data.collections.get(CURTAIN_COLL)
                    for o in (curt.all_objects if curt else ()):
                        if o.type == "MESH" and o.name not in lb.objects:
                            lb.objects.link(o)
                    for item in lb.collection_objects:
                        item.light_linking.link_state = "EXCLUDE"
                    sp.light_linking.blocker_collection = lb
            # абажур светится сам слабо: настоящий абажур виден ровным пятном, но стену почти не освещает
            for n, col, k in ((LAMP_SHADE, through, 0.2), (LAMP_BULB, LAMP_COLOR, 3.0)):
                ob = bpy.data.objects.get(n)
                if ob is not None:
                    for i in range(len(ob.material_slots)):
                        J.swap_slot(ob, i, J.glow_material("rf_living_%s" % n, col, k))

    if ph["led"] > 0.0:
        led_strip(ph["led"])

    for key, spec in (("pendant", PENDANT), ("ceiling", CEILING)):
        if spec and ph.get(key, 0.0) > 0.0:
            _spot("rf_" + key, spec["light"], ph[key], PENDANT_COLOR, spec["cone"], 0.0)
            shade = bpy.data.objects.get(spec["object"])
            if shade is not None:
                _hide_shadow((spec["object"],))      # абажур не гасит собственный свет
                J.swap_slot(shade, spec["slot"], J.glow_material("rf_%s_glow" % key, PENDANT_COLOR, 0.8))


def setup(phase, samples=64):
    import apartment_light as A
    A.setup(phase, "living", samples)


def post(phase, name="kitchen"):
    R.CAMERAS["living_" + name] = CAMERAS[name]
    R.post(PHASES["day" if phase == "morning" else phase].get("vignette", 0.0), "living_" + name)


def gui(phase="night", name="kitchen"):
    """Свет в окне Blender через камеру кухни-гостиной; phase="off" убирает всё, что добавлено."""
    if phase == "off":
        import apartment_light as A
        A.clear()                                     # свет всей квартиры
        return
    setup(phase, samples=32)
    bpy.context.scene.camera = ensure_camera(name)
    post(phase, name)


def main():
    a = B.args(R.extra)
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = (int(v) for v in a.res.split(","))
    root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    out = a.out if os.path.isabs(a.out) else os.path.join(root, a.out) if a.out else \
        os.path.join(root, "assets", "_source", "blockout", "renders", "living")
    os.makedirs(out, exist_ok=True)
    setup(a.phase, a.samples)
    # по умолчанию — кадры игры; main — рабочий обзор для подбора света
    for name in [x.strip() for x in (a.render or "kitchen,sofa").split(",") if x.strip()]:
        sc.camera = ensure_camera(name)
        post(a.phase, name)
        path = os.path.join(out, "living_%s_%s.png" % (name, a.phase))
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
        if a.grain > 0.0:
            R.add_grain(path, a.grain)
        print("[living] %s" % path)
    import apartment_light as A
    A.clear()                                     # свет всей квартиры


if __name__ == "__main__":
    main()
