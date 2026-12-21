"""Сцена спрайтов по пояс: свой файл `assets/_source/blockout/sprites.blend` (разработчик, 13.12.2026).

Спрайт — персонаж на прозрачном фоне при ровном студийном свете (`docs/art/characters-in-scenes.md`,
«Спрайты для диалога»). В квартире свет — по комнатам и фазам суток, поэтому спрайты живут в отдельном
файле: одна камера по пояс, один набор света, прозрачный фон. Персонаж стоит в начале координат лицом к
камере (−y); позы для спрайтов — те же файлы `poses/`, эмоции — выражения VRM.

Сборка с чистого листа (пересоздаёт файл):
    blender -b --factory-startup --python tools/blockout/sprite_scene.py -- --save
Поза спрайта — `--pose jane_sprite_cross` (наряд из позы, `--outfit` меняет его); без позы — стойка модели
вполоборота, для примерки. Скрипт пересобирает сцену целиком: позу, доведённую руками в sprites.blend, сначала
считать в файл позы. Камера и свет — числа FRAME и KEY здесь.
Пробный спрайт: `-- --pose jane_sprite_cross --render <путь.png>`; эмоция — `--emotion smile` (emotions.json).
"""

import argparse
import math
import os
import sys

import bpy
import mathutils

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import bl_common as B  # noqa: E402
import cel_shader as C  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
BLEND = os.path.join(ROOT, "assets", "_source", "blockout", "sprites.blend")

# Кадр по пояс: от середины бедра до макушки с запасом; ортографическая камера — без перспективы,
# пропорции спрайта не зависят от расстояния (как рисованный спрайт новеллы)
FRAME = {"bottom": 0.80, "top": 1.66, "aspect": 0.82}      # высота кадра в метрах, ширина/высота; ширина — с запасом на локоть широкой позы при талии по центру
RES_H = 1400                                               # пилот; итоговый размер — по пробе в игре
CAM_DIST = 4.0
WAIST_BONE = "J_Bip_C_Spine"     # талия: по ней спрайт центруется по ширине кадра
# Студийный свет: ключ сверху-спереди слева (тень ложится вправо-вниз), мягкое небо — чтобы тень не провалилась
KEY = {"dir": (0.55, 0.75, -0.55), "power": 3.0, "color": (1.0, 0.97, 0.92), "angle": 6.0}
SKY = ((0.82, 0.84, 0.88), 0.35)
RESPONSE = {"floor": 0.55, "tint": 0.0, "shadow": 0.2, "night": (0.5, 0.6, 1.0), "grad": 0.55}
COLL = "Спрайт · персонаж"
# Спрайт стоит у правого края экрана (разработчик, 13.12.2026) и развёрнут вполоборота к центру — влево
# в кадре; голова возвращается к зрителю частично: взгляд в сторону собеседника, лицо читается
TURN = 28.0                     # градусы разворота тела от анфаса
HEAD_BACK = (("J_Bip_C_Neck", 0.25), ("J_Bip_C_Head", 0.30))   # доля разворота, которую шея и голова возвращают
# Крупный план (14.12.2026): на грубой сетке шеи VRoid EEVEE считает свет треугольниками, и шея и плечи шли
# гранями и пятнами — не контур, не тени и не отражённый свет (проверено по одному). Два средства:
# - свет кадра (character.VIEW_NODE) в спрайте ровный, равный ключу: свет один студийный, а тень от предмета
#   на спрайте не нужна — её место в кадрах комнаты; ключ спрайта без тени (lights);
# - тело сглаживается при рендере (SMOOTH_LEVELS): граница своей тени на плечах и шее идёт ровно. Сглаживание
#   ведёт родные нормали VRoid (SMOOTH_CUSTOM): с пересчитанными нормалями край тени на руках шёл волной
# Контур спрайта (14.12.2026, по пробам на крупном плане): толщина в пикселях спрайта (2,5 и без контура проиграли:
# толстый давал обрывки у ключиц, без контура подбородок сливался с шеей); темнее, чем в кадрах
# комнаты (c²·OUTLINE_DARK) — светлая кожа давала серо-бежевый ореол вместо линии; на волосах тоньше — оболочка
# проступала тёмными штрихами там, где пряди лежат друг на друге
OUTLINE_PX = 1.25
OUTLINE_DARK = 0.3
OUTLINE_HAIR = 0.5
SMOOTH_MESHES = ("Body",)
SMOOTH_LEVELS = 1
SMOOTH_CUSTOM = True
WELD_DIST = 0.00002             # м: вершины шва VRoid ближе этого склеиваются перед сглаживанием


def clear():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)


def settings():
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.resolution_y = RES_H
    sc.render.resolution_x = int(round(RES_H * FRAME["aspect"]))
    sc.render.resolution_percentage = 100
    sc.eevee.taa_render_samples = 64
    sc.eevee.shadow_ray_count = 8
    sc.eevee.shadow_step_count = 24
    sc.eevee.light_threshold = 0.00001
    # без экранного рассеянного света (fast GI): его шум и половинное разрешение рвали границу своей тени на руках
    # лесенкой и зубцами. Небо светит через световой зонд — ровно; отражённого света спрайту в пустоте всё равно нет
    sc.eevee.use_fast_gi = False
    B.flat_color(sc)


def lights():
    sc = bpy.context.scene
    w = sc.world or bpy.data.worlds.new("World")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (*SKY[0], 1.0)
    bg.inputs["Strength"].default_value = SKY[1]
    la = bpy.data.lights.new("sprite_key", "SUN")
    la.color, la.energy = KEY["color"], KEY["power"]
    la.angle = math.radians(KEY["angle"])
    la.specular_factor = 0.0
    # без тени: при ровном свете кадра (flat_view) тень от ключа попадала бы в свет формы лесенкой
    # карты теней — раньше её гасил такой же затенённый свет кадра. Тени от предметов спрайту не нужны
    la.use_shadow = False
    ob = bpy.data.objects.new("sprite_key", la)
    ob.rotation_euler = mathutils.Vector(KEY["dir"]).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(ob)
    C.light_group()
    C.set_light_response(**RESPONSE)


def camera():
    h = FRAME["top"] - FRAME["bottom"]
    cd = bpy.data.cameras.new("sprite_cam")
    cd.type = "ORTHO"
    cd.ortho_scale = h                    # кадр выше, чем шире: масштаб ортокамеры — по большей стороне
    cd.clip_start = 0.1
    ob = bpy.data.objects.new("sprite_cam", cd)
    ob.location = (0.0, -CAM_DIST, (FRAME["top"] + FRAME["bottom"]) / 2)
    ob.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.scene.camera = ob
    return ob


def put_character(person, outfit, pose=""):
    """Персонаж в начале координат. pose — файл poses/<pose>.json (поза спрайта с разворотом и головой);
    без позы — стойка модели с разворотом TURN и головой к зрителю, для примерки кадра."""
    import character as CH
    coll = bpy.data.collections.new(COLL)
    bpy.context.scene.collection.children.link(coll)
    if pose:
        return CH.place_pose(pose, collection=coll, outfit=outfit or None)
    t = math.radians(TURN)
    # камера смотрит в +y: левый край кадра — мировой −x, туда и разворачивается тело
    objs = CH.place(CH.model(person, outfit), (0.0, 0.0), look_at=(-math.sin(t), -math.cos(t)), name=person,
                    collection=coll, shading="cel", shadow=False, person=person,
                    outfit=outfit)
    arm = next(o for o in objs if o.type == "ARMATURE")
    for name, k in HEAD_BACK:
        pb = arm.pose.bones[name]
        h = pb.head.copy()
        # поворот вокруг вертикали скелета: обратно к камере
        q = mathutils.Matrix.Rotation(t * k, 4, "Z")
        pb.matrix = mathutils.Matrix.Translation(h) @ q @ mathutils.Matrix.Translation(-h) @ pb.matrix
        bpy.context.view_layer.update()
    return objs


def build(person="jane", outfit="home", pose=""):
    import character as CH
    CH.OUTLINE_DARK = OUTLINE_DARK                 # до сборки: цвет контура и линии края ткани задаётся в материалах
    clear()
    settings()
    lights()
    camera()
    objs = put_character(person, outfit, pose) if person or pose else []
    center_waist(objs)
    smooth(objs)
    if pose:
        # складки одежды под позу спрайта (sprite_cloth, 21.12.2026): по готовой сглаженной сетке, до эмоции
        import sprite_cloth
        sprite_cloth.apply(objs, pose)
    return objs


def center_waist(objs):
    """Талия — по центру кадра по ширине (разработчик, 14.12.2026): в игре спрайт ставится по центру картинки,
    и персонаж стоит на одном месте во всех позах; иначе при смене позы его сдвигало бы влево-вправо."""
    arm = next((o for o in objs if o.type == "ARMATURE"), None)
    pb = arm.pose.bones.get(WAIST_BONE) if arm else None
    if pb is None:
        return
    bpy.context.view_layer.update()
    bpy.context.scene.camera.location.x = (arm.matrix_world @ pb.head).x


def smooth(objs):
    """Сглаживание тела на рендер — модификатор в конце стека, после позы и поправки ткани. Оболочка контура
    сглаживается так же, перед своей толщиной: иначе сглаженная ткань усаживается внутрь оболочки, и контур
    по краю силуэта толстел (14.12.2026).
    Перед сглаживанием швы сетки склеиваются (sprite_weld): VRoid режет сетку по швам выкройки, и при
    сглаживании куски у шва расходились — край вещи у шва давал зубец. Развёртка сглаживается вместе с сеткой:
    нарисованный край вещи (пройма, вырез, строчка у края) идёт плавной дугой, без изломов на стыках граней
    (15.12.2026; раньше грани края держала складка, и пройма шла волной)."""
    import character as CH
    for o in objs:
        if o.type != "MESH" or o.modifiers.get("sprite_smooth"):
            continue
        src = o.get("ch_outline_of")
        if (src or o.name).split(".")[0] not in SMOOTH_MESHES:
            continue
        w = o.modifiers.new("sprite_weld", "NODES")
        w.node_group = weld_group()
        m = o.modifiers.new("sprite_smooth", "SUBSURF")
        m.levels = m.render_levels = SMOOTH_LEVELS
        m.use_custom_normals = SMOOTH_CUSTOM
        m.uv_smooth = "PRESERVE_CORNERS"
        i = o.modifiers.find(CH.OUTLINE_MOD) if src else -1
        if i >= 0:
            with bpy.context.temp_override(object=o):
                bpy.ops.object.modifier_move_to_index(modifier=w.name, index=i)
                bpy.ops.object.modifier_move_to_index(modifier=m.name, index=i + 1)


def weld_group():
    """Узлы склейки швов: вершины в одной точке сливаются, развёртка (у углов граней) остаётся своя."""
    ng = bpy.data.node_groups.get("sprite_weld")
    if ng is not None:
        return ng
    ng = bpy.data.node_groups.new("sprite_weld", "GeometryNodeTree")
    ng.interface.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    ng.interface.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    gi = ng.nodes.new("NodeGroupInput")
    go = ng.nodes.new("NodeGroupOutput")
    mg = ng.nodes.new("GeometryNodeMergeByDistance")
    mg.inputs["Distance"].default_value = WELD_DIST
    ng.links.new(gi.outputs[0], mg.inputs["Geometry"])
    ng.links.new(mg.outputs[0], go.inputs[0])
    return ng


def flat_view(objs, key):
    """Свет кадра — ровный, равный ключу: Shader to RGB от излучения вместо Diffuse с нормалью к камере."""
    import character as CH
    for m in {sl.material for o in objs if o.type == "MESH" for sl in o.material_slots if sl.material}:
        nt = m.node_tree
        view = nt.nodes.get(CH.VIEW_NODE) if nt else None
        if view is None:
            continue
        em = nt.nodes.get("sprite_flat_view") or nt.nodes.new("ShaderNodeEmission")
        em.name = "sprite_flat_view"
        em.inputs["Strength"].default_value = key
        nt.links.new(em.outputs[0], view.inputs[0])


def pose_data(name):
    import json
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "poses", name + ".json"), encoding="utf-8") as f:
        return json.load(f)


def look_camera(objs, side=0.0):
    """Взгляд на зрителя: глаза по правилам взгляда модели на точку далеко по оси камеры (камера спрайта
    ортогональная — лучи параллельны). Без этого глаза стоят как в позе и при повороте головы косят.
    side — взгляд в сторону: направление на зрителя поворачивается вокруг вертикали на side° (плюс — к левому
    краю кадра), как будто сбоку на той же высоте стоит вторая камера."""
    import character as CH
    arm = next((o for o in objs if o.type == "ARMATURE"), None)
    cam = bpy.context.scene.camera
    if arm is None or cam is None:
        return
    fwd = cam.matrix_world.to_3x3() @ mathutils.Vector((0.0, 0.0, -1.0))
    to_viewer = mathutils.Matrix.Rotation(math.radians(-side), 3, "Z") @ -fwd
    head = arm.matrix_world @ arm.pose.bones[CH.HEAD_BONE].head
    CH.look_at(arm, head + to_viewer * 20.0, vrm_curve=bool(side))


def set_emotion(objs, pose, emotion, talk=False):
    """Эмоция на поставленного персонажа: кости позы под эмоцию, лицо, взгляд. Кости — поверх текущих: для
    следующей эмоции в той же сцене сначала вернуть позу (portraits.py)."""
    import character as CH
    # кости позы под эмоцию (emotion_bones): взгляд в сторону принят с прежней головой, до доворота к камере
    arm_ = next((o for o in objs if o.type == "ARMATURE"), None)
    for bone, t in (pose_data(pose).get("emotion_bones", {}).get(CH.emotion_pose_key(emotion), {})
                    if pose and arm_ else {}).items():
        arm_.pose.bones[bone].rotation_quaternion = t["q"]
    bpy.context.view_layer.update()
    CH.apply_emotion(objs, emotion, talk=talk)
    side = CH.emotion_look(emotion)
    # глаза, выставленные руками в позе (pose_capture.write(..., eyes=True)), не трогаются — кроме взгляда в сторону
    if side or not (pose and pose_data(pose).get("eyes_by_hand")):
        look_camera(objs, side)


def render(objs, path):
    """Рендер спрайта: ключ света и толщина контура — под камеру спрайта, как у кадров с персонажем."""
    import character as CH
    sc = bpy.context.scene
    if objs:
        CH.outline_width(objs, sc.camera, OUTLINE_PX * CH.OUTLINE_REF_WIDTH / sc.render.resolution_x)
        for o in objs:
            mod = o.modifiers.get(CH.OUTLINE_MOD) if o.type == "MESH" and o.name.startswith("Hair") else None
            if mod is not None:
                mod.thickness *= OUTLINE_HAIR
        flat_view(objs, CH.measure_key(objs, os.path.splitext(path)[0] + "_key.exr"))
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    if objs:
        import cloth_shadow
        cloth_shadow.apply(objs, path)        # тень от края вещи — по кадру (cloth_shadow.py)


def light_viewport(objs=None):
    """Лёгкий вьюпорт для доводки позы руками: подгонка ткани, склейка швов и сглаживание пересчитываются
    при каждом движении кости (у тела и у оболочки контура), и Blender подвисал на каждом перетаскивании
    (15.12.2026). Выключаются только во вьюпорте; рендер их не теряет. Для рендера из этого же процесса
    не вызывать: часть шагов рендера читает сетку по вьюпорту."""
    objs = objs if objs is not None else list(bpy.data.objects)
    for o in objs:
        if o.type != "MESH":
            continue
        for m in o.modifiers:
            if m.name in ("cloth_fit", "sprite_weld", "sprite_smooth"):
                m.show_viewport = False
        if o.get("ch_outline_of") or o.name.endswith("_outline"):
            o.hide_set(True)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--person", default="jane", help="персонаж для примерки; пусто — без персонажа")
    p.add_argument("--outfit", default="", help="наряд; пусто — из позы, без позы — home")
    p.add_argument("--pose", default="", help="поза спрайта из poses/ (например jane_sprite_cross)")
    p.add_argument("--save", nargs="?", const=BLEND, default=None, help="сохранить сцену (по умолчанию sprites.blend)")
    p.add_argument("--render", default="", help="пробный рендер в этот PNG")
    p.add_argument("--emotion", default="", help="эмоция из emotions.json (neutral, smile, serious, look_away; у Джейн ещё soft, smirk, doubt, worried, surprise)")
    p.add_argument("--talk", action="store_true", help="вариант «говорит»: рот приоткрыт (поле talk эмоции)")
    a = p.parse_args(argv)
    objs = build(a.person, a.outfit or ("" if a.pose else "home"), a.pose)
    if a.emotion:
        set_emotion(objs, a.pose, a.emotion, a.talk)
    if a.render:
        render(objs, B.resolve(a.render))
    if a.save:
        light_viewport(objs)
        bpy.ops.wm.save_as_mainfile(filepath=B.resolve(a.save))
