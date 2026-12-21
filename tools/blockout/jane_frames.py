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
    "main": {"loc": (4.75, 4.45, 1.55), "target": (5.2, 7.2, 0.8), "lens": 19.0, "ext_blur": 6.0},   # 16 мм растягивал стол (18.12.2026)
}
WINDOW = {"centre": (5.26, 7.95, 1.36), "size": (1.4, 1.2)}
CURTAIN = "Clamps"                    # ткань штор и зажимы — один объект
GARLAND = "garland_rod"               # гирлянда на карнизе (jane_garland.py); лампочки — экземпляры Sphere.001
BULB = "Sphere.001"
DESK_LAMP = "Area.002"                # свет из ассета лампы: остаётся на месте, меняются цвет и сила
LAMP_HEAD = ("lamp_head_low.003", "pal_paper_cream.001")   # рассеиватель лампы
MONITORS = ("monitor_27", "monitor_27.001")
SCREEN_SLOT = 1                       # грань экрана — слот 1 (pal_plastic_snow.001), смотрит на +x

# Цвета. Экран — консоль хакерской ОС на весь экран (data/themes/hacker): тёмный фон, серые строки,
# зелёные приглашения. Свет экрана почти нейтральный: зелёный засвечивал комнату (разработчик, 30.11.2026)
GARLAND_COLOR = (1.0, 0.80, 0.60)     # тёплый белый с персиком: жёлтый с зелёными обоями давал оливковую грязь
LAMP_COLOR = (0.82, 0.9, 1.0)         # холодный белый
LAMP_REACH = 2.4                      # м: обрезка дальности. 1,1 м не доставал до пола, и свет за краем стола обрывался
SCREEN_BG = (0.110, 0.118, 0.137)     # #1C1E23
SCREEN_TEXT = (0.780, 0.796, 0.824)   # #C7CBD2
SCREEN_PROMPT = (0.431, 0.620, 0.416) # #6E9E6A
SCREEN_LIGHT = (0.62, 0.70, 0.72)
# Что на экранах (разработчик, 13.12.2026): за работой — консоль на обоих; на досуге — на одном сайт со статьёй,
# на другом видео. Цвета досуга приглушённые, в тон тёмной теме: экраны не должны тянуть взгляд из кадра.
# Режим ставит setup(screens=...) до сборки света
SCREENS = {"console": ("console", "console"), "leisure": ("page", "video")}
SCREEN_MODE = "console"
PAGE_PANEL = (0.165, 0.172, 0.190)    # шапка и карточки страницы
PAGE_TEXT = (0.560, 0.575, 0.600)     # строки текста — тусклее консольных
PAGE_PICTURE = ((0.300, 0.360, 0.380), (0.420, 0.380, 0.330))   # картинка статьи: приглушённые сине-серый и охра
VIDEO_BG = (0.085, 0.088, 0.095)
VIDEO_SKY = ((0.260, 0.300, 0.380), (0.470, 0.360, 0.300))      # кадр ролика: сумеречное небо сверху вниз
VIDEO_HILL = (0.160, 0.170, 0.190)
VIDEO_PLAYED = (0.520, 0.330, 0.320)  # пройденная часть полосы — приглушённый красный
VIDEO_THUMBS = ((0.330, 0.300, 0.270), (0.250, 0.300, 0.330), (0.300, 0.320, 0.270), (0.340, 0.280, 0.300))
# sheer в PHASES — сколько света пропускают шторы. Просвечивание ловит свет с обеих сторон, и вечером
# гирлянда перед тканью пересвечивала её верх, поэтому сила зависит от того, светло ли за окном
CURTAIN_BACK = 0.12                   # свет со спины штор — доля силы окна
# Светодиодная лента за мониторами: источника не видно, на стене за столом фиолетовое пятно.
# Фиолетовый — дополнительный к жёлто-зелёному (обои, шторы): контраст, а не грязь (разработчик, 30.11.2026)
LED_COLOR = (0.58, 0.30, 1.0)
# Источник у задника мониторов (стена x 3,46, задник ≈ 3,54) и выше самой ленты, угол 105°: лента
# в 4 см от стены давала на ней узкую полосу, а нужно пятно, рассеянное по стене (разработчик)
# Лента смотрит на стену и вверх (aim): свет поднимается по стене к плакатам. Источник низко, сразу над
# столом и узкий: поднятый на 1,1 м, он давал на стене видимую нижнюю границу света (разработчик)
LED = {"centre": (3.535, 6.50, 0.80),   # стол опущен до 0,74 (12.12.2026)
       "size": (1.2, 0.08), "spread": 105.0, "aim": (-1.0, 0.0, 0.5)}
# 18.12.2026 (разработчик): пятно на стене было непонятно откуда — лента теперь видна. Она на заднем крае
# столешницы под ней (стол y 5,56…7,18, щель до стены 9 см), по всей длине стола, смотрит на стену: свет
# расходится по стене вверх через щель и вниз под стол; сама полоска светится и видна в щели
# Свет смотрит вверх вдоль стены (скользящий): у основания не выгорает пятном и поднимается до плакатов;
# сама полоска светится слабее (разработчик, 18.12.2026)
LED = {"centre": (3.520, 6.37, 0.73), "size": (1.56, 0.03), "spread": 150.0, "aim": (-0.35, 0.0, 1.0)}
LED_STRIP = {"x": (3.536, 3.546), "y": (5.59, 7.15), "z": (0.703, 0.719)}

# Фазы: как в room_frames.PHASES, плюс garland (Вт на лампочку) и bulb (свечение колбы), desk (Вт лампы),
# monitor (Вт света перед экраном), screen (яркость картинки экрана). Солнце у Джейн фронтальнее, чем у героя:
# с тенью рамы косой луч гасила глубина рамы, и солнца в комнате не оставалось. Днём свет — окно и солнце, а не
# подсветка: при fill 10 и floor 0,5 комната светилась равномерно, «небо в комнате» (разработчик)
PHASES = {
    "day":     {"sky": ((0.62, 0.72, 0.90), 0.06), "window": ((1.00, 0.97, 0.92), 650.0),
                "sheer": 1.6, "garland": 0.0, "bulb": 0.0, "desk": 0.0, "monitor": 0.15, "screen": 1.2, "led": 0.0, "fill": 2.0,
                "floor": 0.35, "tint": 0.0, "shadow": 0.2, "night": (0.5, 0.6, 1.0), "grad": 0.55,
                "vignette": 0.2, "sun": ((1.0, 0.94, 0.82), 9.0, (-0.15, -0.85, -0.5), 0.6)},
    # вечером гирлянда горит: Джейн читает на кровати, свет у изголовья (разработчик, 18.12.2026)
    "evening": {"sky": ((0.80, 0.45, 0.35), 0.15), "window": ((1.00, 0.55, 0.30), 380.0),
                "sheer": 0.6, "garland": 2.2, "bulb": 1.4, "desk": 15.0, "monitor": 0.2, "screen": 1.0, "led": 14.0, "fill": 6.0,
                "floor": 0.55, "tint": 0.6, "shadow": 0.35, "night": (0.55, 0.5, 0.95), "grad": 0.6,
                "vignette": 0.28},
    "night":   {"sky": ((0.05, 0.08, 0.20), 0.02), "window": ((0.25, 0.40, 1.00), 5.0),
                # ночью гирлянда выключена, лампа приглушена (3 Вт), мониторы светят сильнее: главное пятно — Джейн
                # у экранов (разработчик, 21.12.2026)
                "sheer": 0.2, "garland": 0.0, "bulb": 0.0, "desk": 3.0, "monitor": 3.0, "screen": 1.1, "led": 45.0, "fill": 0.0,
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


def console_image(w=640, h=400, seed=7):
    """Консоль на весь экран: строки текста полосками-«словами», без букв — на экране в кадре
    они всё равно в пару пикселей. Сид постоянный: картинка одна и та же при каждом рендере."""
    import random
    import numpy as np
    img = bpy.data.images.get("rf_console")
    if img is not None and tuple(img.size) == (w, h):
        return img
    if img is not None:
        bpy.data.images.remove(img)
    rnd = random.Random(seed)
    px = np.empty((h, w, 4), dtype=np.float32)
    px[:, :] = (*SCREEN_BG, 1.0)
    line, bar, margin = 12, 4, 14
    y = h - margin - bar                           # строки сверху вниз (у Blender начало внизу)
    while y > margin:
        prompt = rnd.random() < 0.22
        x = margin
        if prompt:                                 # приглашение: зелёный блок, потом команда
            px[y:y + bar, x:x + 30] = (*SCREEN_PROMPT, 1.0)
            x += 38
        end = margin + int((w - 2 * margin) * rnd.uniform(0.15, 0.95 if not prompt else 0.5))
        dim = 1.0 if prompt else rnd.choice((0.55, 0.7, 0.85))
        col = tuple(c * dim + b * (1 - dim) for c, b in zip(SCREEN_TEXT, SCREEN_BG))
        while x < end:
            word = rnd.randint(8, 46)
            px[y:y + bar, x:min(x + word, end)] = (*col, 1.0)
            x += word + 6
        y -= line * (2 if rnd.random() < 0.08 else 1)
    px[y + line:y + line + bar + 4, margin:margin + 8] = (*SCREEN_PROMPT, 1.0)   # курсор
    img = bpy.data.images.new("rf_console", w, h)
    img.pixels.foreach_set(px.reshape(-1))
    img.pack()
    return img


def _canvas(name, w, h, bg):
    import numpy as np
    img = bpy.data.images.get(name)
    if img is not None:
        bpy.data.images.remove(img)
    px = np.empty((h, w, 4), dtype=np.float32)
    px[:, :] = (*bg, 1.0)
    return px


def _finish(name, px):
    h, w = px.shape[:2]
    img = bpy.data.images.new(name, w, h)
    img.pixels.foreach_set(px.reshape(-1))
    img.pack()
    return img


def _text(px, rnd, x0, x1, y_top, lines, col, bar=4, line=11):
    """Абзац строками-полосками сверху вниз (у Blender начало картинки внизу); последняя строка короче."""
    y = y_top
    for i in range(lines):
        end = x1 if i < lines - 1 else x0 + int((x1 - x0) * rnd.uniform(0.3, 0.7))
        x = x0
        while x < end:
            word = rnd.randint(10, 40)
            px[y - bar:y, x:min(x + word, end)] = (*col, 1.0)
            x += word + 6
        y -= line
    return y


def page_image(w=640, h=400, seed=11):
    """Сайт со статьёй: шапка, заголовок, картинка и абзацы, справа колонка карточек. Без букв, как консоль."""
    import random
    rnd = random.Random(seed)
    px = _canvas("rf_page", w, h, SCREEN_BG)
    px[h - 34:h, :] = (*PAGE_PANEL, 1.0)                                  # шапка сайта
    px[h - 22:h - 12, 16:70] = (*PAGE_TEXT, 1.0)
    for x in (430, 480, 530, 580):
        px[h - 20:h - 15, x:x + 34] = (*[c * 0.7 for c in PAGE_TEXT], 1.0)
    col_r = int(w * 0.68)
    px[h - 64:h - 52, 24:col_r - 60] = (*[c * 1.15 for c in PAGE_TEXT], 1.0)   # заголовок статьи
    top, bot = h - 80, h - 200                                             # картинка статьи: градиент
    for y in range(bot, top):
        t = (y - bot) / (top - bot)
        px[y, 24:col_r - 20] = (*[a * t + b * (1 - t) for a, b in zip(*PAGE_PICTURE)], 1.0)
    y = bot - 14
    while y > 30:
        y = _text(px, rnd, 24, col_r - 20, y, rnd.randint(3, 5), PAGE_TEXT) - 10
    for i in range(4):                                                     # колонка карточек
        yt = h - 56 - i * 82
        px[yt - 70:yt, col_r + 10:w - 18] = (*PAGE_PANEL, 1.0)
        _text(px, rnd, col_r + 20, w - 28, yt - 12, 3, [c * 0.8 for c in PAGE_TEXT], line=10)
    return _finish("rf_page", px)


def video_image(w=640, h=400, seed=13):
    """Видеоплеер: кадр ролика (сумеречное небо и холмы), полоса прогресса, название, справа список роликов."""
    import math as m
    import random
    rnd = random.Random(seed)
    px = _canvas("rf_video", w, h, VIDEO_BG)
    pw = int(w * 0.68)
    x0, x1, top = 14, pw - 8, h - 16
    bot = top - int((x1 - x0) * 9 / 16)
    for y in range(bot, top):
        t = (y - bot) / (top - bot)
        px[y, x0:x1] = (*[a * t + b * (1 - t) for a, b in zip(*VIDEO_SKY)], 1.0)
    for x in range(x0, x1):                                                # холмы силуэтом
        u = (x - x0) / (x1 - x0)
        hill = bot + int((top - bot) * (0.22 + 0.08 * m.sin(u * 7.0) + 0.05 * m.sin(u * 17.0 + 1.0)))
        px[bot:hill, x] = (*VIDEO_HILL, 1.0)
    pb = bot - 8                                                           # полоса прогресса
    px[pb - 3:pb, x0:x1] = (*[c * 2.2 for c in VIDEO_BG], 1.0)
    px[pb - 3:pb, x0:x0 + int((x1 - x0) * 0.37)] = (*VIDEO_PLAYED, 1.0)
    y = _text(px, rnd, x0, x1 - 60, pb - 14, 1, [c * 1.1 for c in PAGE_TEXT], bar=6)
    _text(px, rnd, x0 + 30, x0 + 160, y - 6, 1, [c * 0.7 for c in PAGE_TEXT])
    px[y - 12:y + 2, x0:x0 + 22] = (*PAGE_PANEL, 1.0)                     # значок канала
    for i in range(5):                                                     # список роликов справа
        yt = h - 16 - i * 74
        tw = int((w - pw - 22) * 0.48)
        px[yt - int(tw * 9 / 16):yt, pw + 6:pw + 6 + tw] = (*VIDEO_THUMBS[i % len(VIDEO_THUMBS)], 1.0)
        _text(px, rnd, pw + 12 + tw, w - 10, yt - 4, 2, [c * 0.8 for c in PAGE_TEXT], line=10)
    return _finish("rf_video", px)


IMAGES = {"console": console_image, "page": page_image, "video": video_image}


def screen_material(strength, kind="console"):
    """Экран: картинка (консоль, сайт или видео) свечением, без блика — матовый дисплей."""
    name = "rf_jane_screen" if kind == "console" else "rf_jane_screen_" + kind
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = IMAGES[kind]()
    tex.interpolation = "Linear"
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = strength
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(tex.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return mat


def screen_uv(ob):
    """Развёртка грани экрана на всю картинку: u слева направо, если смотреть на экран, v снизу вверх."""
    me = ob.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv = me.uv_layers.active.data
    mw = ob.matrix_world
    for p in me.polygons:
        if p.material_index != SCREEN_SLOT:
            continue
        nrm = (mw.to_3x3() @ p.normal).normalized()
        right = mathutils.Vector((0.0, 0.0, 1.0)).cross(nrm).normalized()   # «вправо» для смотрящего на экран
        pts = [(mw @ me.vertices[me.loops[li].vertex_index].co) for li in p.loop_indices]
        us = [q.dot(right) for q in pts]
        vs = [q.z for q in pts]
        for li, u, v in zip(p.loop_indices, us, vs):
            uv[li].uv = ((u - min(us)) / (max(us) - min(us)), (v - min(vs)) / (max(vs) - min(vs)))


def sheer(mat_name, amount):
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
            s2rgb = next((lk.to_node for lk in node.outputs[0].links if lk.to_node.type == "SHADERTORGB"), None)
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
            energy, color, size, size_y, shape, spread, custom, cutoff = json.loads(lamp["_jf_light"])
            L = lamp.data
            L.energy, L.color, L.shape, L.size, L.size_y, L.spread = energy, color, shape, size, size_y, spread
            L.use_custom_distance, L.cutoff_distance = custom, cutoff
            del lamp["_jf_light"]


def build_light(phase, pc=True):
    """Свет всей квартиры с настройкой кадра комнаты Джейн (apartment_light.py)."""
    import apartment_light as A
    A.build(phase, "jane", pc)


def room_lights(phase, pc=True):
    """Свои источники комнаты Джейн: окно и шторы, гирлянда, настольная лампа, лента, мониторы. Небо,
    отклик материалов, солнце, улицу и луну ставит apartment_light.build — общие для всей квартиры."""
    sc = bpy.context.scene
    ph = PHASES[phase]
    X.frame_shadows(("окно.001",))                   # тень рамы окна (стекло тень не отбрасывает)

    # окно и шторы
    wcol, wpow = ph["window"]
    R.area("rf_window", WINDOW["centre"], WINDOW["size"], wcol, wpow, (0.0, -1.0, 0.0), specular=0.0)
    cur = bpy.data.objects.get(CURTAIN)
    # ночью за окном темно: просвечивание ловило бы только неон и гирлянду, и шторы светились бы в
    # тёмной комнате отдельным контуром (разработчик) — sheer 0 выключает и просвечивание, и свет со спины
    if cur is not None and ph["sheer"] > 0.0:
        # шторы висят по бокам окна, за ними стена: светлому снаружи до ткани не дойти. Свет со
        # спины штор — тонкая полоса между тканью и стеной шириной с карниз, светит в комнату
        bpy.context.view_layer.update()
        cs = [cur.matrix_world @ mathutils.Vector(c) for c in cur.bound_box]
        x0, x1 = min(c.x for c in cs), max(c.x for c in cs)
        z0, z1 = min(c.z for c in cs), max(c.z for c in cs)
        R.area("rf_curtain_back", ((x0 + x1) / 2, max(c.y for c in cs) + 0.015, (z0 + z1) / 2),
                      (x1 - x0, z1 - z0), wcol, wpow * CURTAIN_BACK, (0.0, -1.0, 0.0), specular=0.0)
        # обе половины штор — один материал в двух слотах: копия делается один раз на материал. Иначе вторая
        # копия удаляла первую, и одна штора оставалась без материала — плотной (разработчик, 21.12.2026)
        made_ = {}
        for i, sl in enumerate(cur.material_slots):
            if sl.material and sl.material.name.startswith("pal_fabric"):
                nm_ = sl.material.name
                if nm_ not in made_:
                    made_[nm_] = sheer(nm_, ph["sheer"])
                if made_[nm_] is not None:
                    swap_slot(cur, i, made_[nm_])
    R.area("rf_fill", (5.2, 5.9, 2.55), (2.4, 2.4), (1.0, 0.95, 0.9), ph["fill"], (0.0, 0.0, -1.0))
    # гирлянда
    if ph["garland"] > 0.0:
        bulb = bpy.data.meshes.get(BULB)
        if bulb is not None and "_jf_mats" not in bulb:
            bulb["_jf_mats"] = [m.name if m else "" for m in bulb.materials]
            glow = glow_material("rf_garland_glow", GARLAND_COLOR, ph["bulb"])
            for i in range(len(bulb.materials)):
                bulb.materials[i] = glow
        for k, p in enumerate(bulb_points()):
            la = bpy.data.lights.new("rf_bulb_%02d" % k, "POINT")
            la.energy = ph["garland"]
            la.color = GARLAND_COLOR
            la.shadow_soft_size = 0.03
            la.specular_factor = 0.0
            la.use_shadow = True                     # 12 лампочек: тень от карниза и штор дешёвая и нужна
            la.use_custom_distance = True
            la.cutoff_distance = 1.6
            ob = bpy.data.objects.new("rf_bulb_%02d" % k, la)
            ob.location = p - mathutils.Vector((0.0, 0.0, 0.06))   # из-под колбы, а не из её центра
            sc.collection.objects.link(ob)

    # настольная лампа: светодиодная полоса вдоль головки, луч вниз на стол
    lamp = bpy.data.objects.get(DESK_LAMP)
    # лампа горит, только когда Джейн за столом: на кровати с книгой ей светит гирлянда (разработчик, 18.12.2026)
    if lamp is not None and ph["desk"] > 0.0 and pc:
        L = lamp.data
        lamp["_jf_light"] = json.dumps([L.energy, list(L.color), L.size, L.size_y, L.shape, L.spread,
                                        L.use_custom_distance, L.cutoff_distance])
        L.shape = "RECTANGLE"
        # длинная сторона источника — вдоль головки (её ось — локальная y лампы); 0,45×0,04 светил поперёк,
        # пятно уходило вдоль стола к камере (разработчик, 18.12.2026)
        L.size, L.size_y = 0.04, 0.45
        L.energy = ph["desk"]
        L.color = LAMP_COLOR
        # широкий рассеянный луч, как у настольной лампы: при 30° свет падал полосой, «как через щель»
        # (разработчик, 18.12.2026)
        L.spread = math.radians(110.0)
        L.use_custom_distance = True
        L.cutoff_distance = LAMP_REACH
        L.specular_factor = 0.0
        lamp.hide_render = False
        head = bpy.data.objects.get(LAMP_HEAD[0])
        if head is not None:
            for i, sl in enumerate(head.material_slots):
                if sl.material and sl.material.name == LAMP_HEAD[1]:
                    swap_slot(head, i, glow_material("rf_desk_glow", LAMP_COLOR, 2.0))

    # лента за мониторами светит на стену
    if ph.get("led", 0.0) > 0.0:
        R.area("rf_led", LED["centre"], LED["size"], LED_COLOR, ph["led"], LED["aim"],
                     spread=LED["spread"], specular=0.0)
        # сама лента — светящаяся полоска (rf_ убирает clear вместе с источниками)
        (x0, x1), (y0, y1), (z0, z1) = LED_STRIP["x"], LED_STRIP["y"], LED_STRIP["z"]
        me = bpy.data.meshes.new("rf_led_strip")
        vs = [(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
        fs = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 2, 6, 4), (1, 5, 7, 3), (0, 4, 5, 1), (2, 3, 7, 6)]
        me.from_pydata(vs, [], fs)
        me.materials.append(glow_material("rf_led_glow", LED_COLOR, 1.5))
        st = bpy.data.objects.new("rf_led_strip", me)
        sc.collection.objects.link(st)
        st.visible_shadow = False

    # выключенные мониторы — тёмный экран: в слоте экрана у ассета белый пластик, и выключенный экран
    # выглядел светлой панелью (кадр на кровати, 18.12.2026)
    if not pc:
        black = bpy.data.materials.get("pal_plastic_black")
        for n in MONITORS:
            ob = bpy.data.objects.get(n)
            if ob is not None and black is not None:
                swap_slot(ob, SCREEN_SLOT, black)
    # мониторы: свечение экрана без блика и рассеянный свет перед ним
    if pc and ph["monitor"] > 0.0:
        for n, kind in zip(MONITORS, SCREENS[SCREEN_MODE]):
            ob = bpy.data.objects.get(n)
            if ob is None:
                continue
            screen_uv(ob)
            swap_slot(ob, SCREEN_SLOT, screen_material(ph["screen"], kind))
            face = next(p for p in ob.data.polygons if p.material_index == SCREEN_SLOT)
            c = ob.matrix_world @ face.center
            nrm = (ob.matrix_world.to_3x3() @ face.normal).normalized()
            mon = R.area("rf_screen_" + n, c + nrm * 0.03, (0.55, 0.3), SCREEN_LIGHT, ph["monitor"],
                         nrm, spread=90.0, specular=0.0)
            mon.data.use_custom_distance = True
            mon.data.cutoff_distance = 1.2


def setup(phase, samples=64, pc=True, screens="console"):
    """screens — что на мониторах: console (за работой) или leisure (сайт и видео)."""
    global SCREEN_MODE
    SCREEN_MODE = screens
    import apartment_light as A
    A.setup(phase, "jane", samples, pc)


def post(phase, name="main"):
    """Постобработка room_frames (размытие улицы, виньетка, AO) с параметрами кадра Джейн."""
    R.CAMERAS["jane_" + name] = CAMERAS[name]
    R.post(PHASES["day" if phase == "morning" else phase].get("vignette", 0.0), "jane_" + name)


def gui(phase="night"):
    """Свет в окне Blender через камеру Джейн; phase="off" убирает всё, что добавлено."""
    if phase == "off":
        import apartment_light as A
        A.clear()                                     # свет всей квартиры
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
        os.path.join(root, "assets", "_source", "blockout", "renders", "jane_room")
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
    import apartment_light as A
    A.clear()                                     # свет всей квартиры


if __name__ == "__main__":
    main()
