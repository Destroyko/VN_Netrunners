"""Персонаж из VRoid (VRM) в кадре Blender: импорт, место, взгляд, руки из T-позы (04.12.2026).

Модель делает разработчик в VRoid Studio и экспортирует в VRM 1.0 (`art/characters-in-scenes.md`).
Импорт — аддон «VRM Add-on for Blender» (расширение `vrm` из каталога blender.org, MIT). Скелет VRoid
общий у всех моделей (кости `J_Bip_*`), поэтому поза ставится по именам костей.

    import character as CH
    objs = CH.place("путь.vrm", (x, y), look_at=(x, y), name="nurse")     # shading="vrm" — родные MToon
    objs = CH.place(CH.model("jane", "outdoor"), (x, y), name="jane")       # наряд — отдельный экспорт VRoid
"""

import json
import math
import os
import sys

import bpy
import mathutils

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import cel_shader as C  # noqa: E402
import cloth_fit  # noqa: E402
import sleeve_bones  # noqa: E402
import tex_pad  # noqa: E402

VRM_ADDON = "bl_ext.blender_org.vrm"
# Наряды собираются в VRoid (12.12.2026): проект <персонаж>.vroid — сам персонаж, одежда переключается там же,
# на каждый наряд — свой экспорт <персонаж>_<наряд>.vrm. VRoid сам вырезает кожу под одежду и поднимает тело
# на каблук, поэтому наряды в Blender не пересаживаются: выбирается файл
VROID_DIR = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                         "..", "..", "assets", "_source", "blockout", "vroid"))


def model(person, outfit):
    """Путь к экспорту наряда: model("jane", "outdoor") → vroid/jane_outdoor.vrm (регистр имени файла не важен)."""
    want = f"{person}_{outfit}.vrm".lower()
    files = os.listdir(VROID_DIR) if os.path.isdir(VROID_DIR) else []
    for f in files:
        if f.lower() == want:
            return os.path.join(VROID_DIR, f)
    have = sorted(f[len(person) + 1:-4] for f in files if f.lower().startswith(person.lower() + "_") and f.lower().endswith(".vrm"))
    raise FileNotFoundError(f"нет наряда {outfit!r} у {person!r} в {VROID_DIR}; есть: {', '.join(have) or '—'}")
# Плечо опускается из T-позы на этот угол (градусы): руки вдоль тела, чуть от бёдер
ARMS_DOWN = 72.0
ARMS = {"J_Bip_L_UpperArm": 1.0, "J_Bip_R_UpperArm": -1.0}   # левое плечо смотрит в +x, правое в -x


def _import(path):
    # сцены палаты и др. собираются с чистого листа (read_factory_settings): расширения выгружены
    import addon_utils
    if not addon_utils.check(VRM_ADDON)[1]:
        addon_utils.enable(VRM_ADDON, default_set=True)   # аддону нужны свои настройки в preferences
    before = set(bpy.data.objects)
    bpy.ops.import_scene.vrm(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def arms_down(arm, angle=ARMS_DOWN):
    """Повернуть плечи вниз вокруг оси «вперёд-назад» скелета (y): из T-позы в стойку."""
    for name, side in ARMS.items():
        pb = arm.pose.bones.get(name)
        if pb is None:
            continue
        head = pb.head.copy()
        rot = mathutils.Matrix.Rotation(math.radians(angle) * side, 4, "Y")
        pb.matrix = mathutils.Matrix.Translation(head) @ rot @ mathutils.Matrix.Translation(-head) @ pb.matrix
        bpy.context.view_layer.update()


# Узлы текстур в материале MToon аддона: «Lit Color», тень (Shade Multiply) и свечение (Emissive).
# Свечение у VRoid — это блики на волосах: без него волосы матовые
LIT_TEXTURE = "Mtoon1BaseColorTexture.Image"
SHADE_TEXTURE = "Mtoon1ShadeMultiplyTexture.Image"
EMISSIVE_TEXTURE = "Mtoon1EmissiveTexture.Image"

# Свет персонажа (04.12.2026). Свет считается дважды:
# - «свет кадра» — Diffuse с нормалью к камере: сколько света доходит до этого места тела со стороны
#   зрителя. Он идёт в общий узел VN_Light, как у мебели: ночью персонаж темнеет и синеет, лампа его
#   окрашивает, тень от предмета его затемняет. Складки и изгибы его не меняют — плавных переходов
#   по форме тела, по которым глаз узнаёт 3D-модель, нет;
# - «свет формы» — Diffuse с настоящей нормалью. Его доля от света кадра решает, где своя тень модели
#   (у кожи розовая): ниже SHADE_RATIO — тень. Доля не зависит от силы света, и граница тени одна днём
#   и ночью. SHADE_SOFT — полуширина перехода: тень пятном, а не растяжкой.
SHADE_RATIO = 0.6
SHADE_SOFT = 0.06
# Тень от предмета (нос на щеку, чёлка на лоб, рукав на руку) долю не меняет: оба света в тени.
# Её ловит сам свет кадра: где он ниже CAST_FRAC от «ключа», тоже своя тень модели. Ключ — сколько света
# получает освещённая сторона персонажа в этом кадре (measure_key: пробный рендер до основного). Порог
# от ключа, а не числом: уровни света в палате днём и в комнате ночью различаются в десятки раз
CAST_FRAC = 0.75
KEY_PERCENTILE = 90
KEY_NODE = "ch_key"
VIEW_NODE = "ch_view"
TONE_NODE = "ch_tone"     # смесь света и тени модели: по её входам спрайт берёт цвет тени (cloth_shadow)
# Сдвиг тени MToon (shading shift) у каждого материала свой: у лица VRoid 0,71 — лицо почти всегда
# светлое, у тела −0,05, у волос −0,2. Порог SHADE_RATIO опускается на shift·SHIFT_SCALE
SHIFT_SCALE = 0.6
# Лицо освещается как шар (доля FACE_ROUND): настоящие нормали аниме-лица дают тёмную полосу на
# щеке, которой в рисунке нет. Центр шара — над головной костью
FACE_ROUND = 0.6
FACE_CENTRE_UP = 0.06
HEAD_BONE = "J_Bip_C_Head"
# Край одежды (14.12.2026). У ткани VRoid край выреза — мягкий спад прозрачности в текстуре: на крупном плане
# по вырезу и проймам шла белёсая размытая кайма, а линии края, как в рисунке, не было. Ткань режется по
# порогу (ниже CLOTH_EDGE[0] — нет ткани), а полоса прозрачности до CLOTH_EDGE[1] становится линией края
# цветом контура (c²·OUTLINE_DARK)
CLOTH_EDGE = (0.35, 0.65)


def _mtoon(src):
    """Настройки MToon из аддона: (цвет тени, цвет свечения, сдвиг тени)."""
    try:
        mt = src.vrm_addon_extension.mtoon1
        e = mt.extensions.vrmc_materials_mtoon
        return tuple(e.shade_color_factor), tuple(mt.emissive_factor), float(e.shading_shift_factor)
    except AttributeError:
        return (1.0, 1.0, 1.0), (0.0, 0.0, 0.0), 0.0


def _tex(nt, image):
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = image
    t.interpolation = "Linear"
    return t


def _mul(nt, a, rgb):
    m = nt.nodes.new("ShaderNodeMix")
    m.data_type = "RGBA"
    m.blend_type = "MULTIPLY"
    m.inputs[0].default_value = 1.0
    nt.links.new(a, m.inputs[6])
    m.inputs[7].default_value = (*rgb[:3], 1.0)
    return m.outputs[2]


def cel_material(src, face_centre=None):
    """Материал персонажа на общем cel-узле VN_Light. Цвета — свои текстуры модели: свет (Lit),
    тень (Shade) и блики волос (Emissive). Палитра игры здесь не участвует: у неё нет цветов кожи и
    волос. Узел VN_Light даёт то же, что у мебели комнаты: ночь, цвет лампы, ступени.
    face_centre — пустышка в центре головы: материал освещается как шар (лицо)."""
    nodes = src.node_tree.nodes if src.node_tree else {}
    lit_node = nodes.get(LIT_TEXTURE)
    if lit_node is None or lit_node.image is None:
        return None
    shade_node = nodes.get(SHADE_TEXTURE)
    emis_node = nodes.get(EMISSIVE_TEXTURE)
    shade_rgb, emis_rgb, shift = _mtoon(src)

    mat = bpy.data.materials.new("ch_" + src.name.replace(" (Instance)", ""))
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    L = nt.links.new
    lit = _tex(nt, lit_node.image)
    shade_img = shade_node.image if shade_node is not None and shade_node.image is not None else lit_node.image
    shade = _mul(nt, _tex(nt, shade_img).outputs["Color"], shade_rgb)

    # свет формы: белый Diffuse -> Shader to RGB, как у мебели
    dif = nt.nodes.new("ShaderNodeBsdfDiffuse")
    dif.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    if face_centre is not None:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        tc.object = face_centre
        sph = nt.nodes.new("ShaderNodeVectorMath")
        sph.operation = "NORMALIZE"
        L(tc.outputs["Object"], sph.inputs[0])
        mixn = nt.nodes.new("ShaderNodeMix")
        mixn.data_type = "VECTOR"
        mixn.inputs[0].default_value = FACE_ROUND
        L(geo.outputs["Normal"], mixn.inputs[4])
        L(sph.outputs[0], mixn.inputs[5])
        nn = nt.nodes.new("ShaderNodeVectorMath")
        nn.operation = "NORMALIZE"
        L(mixn.outputs[1], nn.inputs[0])
        L(nn.outputs[0], dif.inputs["Normal"])
    s2rgb = nt.nodes.new("ShaderNodeShaderToRGB")
    L(dif.outputs[0], s2rgb.inputs[0])
    # свет кадра: нормаль к камере (Incoming смотрит из точки на камеру)
    difv = nt.nodes.new("ShaderNodeBsdfDiffuse")
    difv.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    L(geo.outputs["Incoming"], difv.inputs["Normal"])
    view = nt.nodes.new("ShaderNodeShaderToRGB")
    view.name = VIEW_NODE
    L(difv.outputs[0], view.inputs[0])

    # своя тень модели: доля света формы от света кадра
    lum = nt.nodes.new("ShaderNodeRGBToBW")
    L(s2rgb.outputs["Color"], lum.inputs[0])
    vlum = nt.nodes.new("ShaderNodeRGBToBW")
    L(view.outputs["Color"], vlum.inputs[0])
    vmax = nt.nodes.new("ShaderNodeMath")
    vmax.operation = "MAXIMUM"
    vmax.inputs[1].default_value = 0.002
    L(vlum.outputs[0], vmax.inputs[0])
    ratio = nt.nodes.new("ShaderNodeMath")
    ratio.operation = "DIVIDE"
    L(lum.outputs[0], ratio.inputs[0])
    L(vmax.outputs[0], ratio.inputs[1])
    band = nt.nodes.new("ShaderNodeMapRange")
    band.interpolation_type = "SMOOTHSTEP"
    th = SHADE_RATIO - shift * SHIFT_SCALE
    band.inputs["From Min"].default_value = th - SHADE_SOFT
    band.inputs["From Max"].default_value = th + SHADE_SOFT
    L(ratio.outputs[0], band.inputs["Value"])
    key = nt.nodes.new("ShaderNodeValue")
    key.name = key.label = KEY_NODE
    key.outputs[0].default_value = 1.0
    cast = nt.nodes.new("ShaderNodeMapRange")
    cast.interpolation_type = "SMOOTHSTEP"
    for sock, k in (("From Min", 1.0 - SHADE_SOFT * 2), ("From Max", 1.0 + SHADE_SOFT * 2)):
        m = nt.nodes.new("ShaderNodeMath")
        m.operation = "MULTIPLY"
        m.inputs[1].default_value = CAST_FRAC * k
        L(key.outputs[0], m.inputs[0])
        L(m.outputs[0], cast.inputs[sock])
    L(vlum.outputs[0], cast.inputs["Value"])
    lit_part = nt.nodes.new("ShaderNodeMath")
    lit_part.operation = "MINIMUM"
    L(band.outputs[0], lit_part.inputs[0])
    L(cast.outputs[0], lit_part.inputs[1])
    tone = nt.nodes.new("ShaderNodeMix")
    tone.name = TONE_NODE
    tone.data_type = "RGBA"
    L(lit_part.outputs[0], tone.inputs[0])
    L(shade, tone.inputs[6])
    L(lit.outputs["Color"], tone.inputs[7])
    tone_out = tone.outputs[2]
    if emis_node is not None and emis_node.image is not None and max(emis_rgb) > 0.0:
        add = nt.nodes.new("ShaderNodeMix")
        add.data_type = "RGBA"
        add.blend_type = "ADD"
        add.clamp_result = True
        add.inputs[0].default_value = 1.0
        L(tone_out, add.inputs[6])
        L(_mul(nt, _tex(nt, emis_node.image).outputs["Color"], emis_rgb), add.inputs[7])
        tone_out = add.outputs[2]

    group = nt.nodes.new("ShaderNodeGroup")
    group.node_tree = C.light_group()
    L(tone_out, group.inputs["Tone"])
    L(view.outputs["Color"], group.inputs["Light"])
    em = nt.nodes.new("ShaderNodeEmission")
    L(group.outputs["Color"], em.inputs["Color"])
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    L(lit.outputs["Alpha"], mix.inputs[0])
    L(tr.outputs[0], mix.inputs[1])
    L(em.outputs[0], mix.inputs[2])
    if "CLOTH" in src.name:
        _cloth_edge(nt, lit, em, mix)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    L(mix.outputs[0], out.inputs["Surface"])
    mat.surface_render_method = "DITHERED"
    return mat


def _cloth_edge(nt, lit, em, mix):
    """Ткань: прозрачность по порогу и линия края по полосе спада прозрачности (CLOTH_EDGE)."""
    L = nt.links.new
    alpha = lit.outputs["Alpha"]
    cut = nt.nodes.new("ShaderNodeMath")
    cut.operation = "GREATER_THAN"
    cut.inputs[1].default_value = CLOTH_EDGE[0]
    L(alpha, cut.inputs[0])
    L(cut.outputs[0], mix.inputs[0])
    band = nt.nodes.new("ShaderNodeMath")
    band.operation = "LESS_THAN"
    band.inputs[1].default_value = CLOTH_EDGE[1]
    L(alpha, band.inputs[0])
    colour = em.inputs["Color"].links[0].from_socket
    sq = nt.nodes.new("ShaderNodeMix")
    sq.data_type = "RGBA"
    sq.blend_type = "MULTIPLY"
    sq.inputs[0].default_value = 1.0
    L(colour, sq.inputs[6])
    L(colour, sq.inputs[7])
    line = _mul(nt, sq.outputs[2], (OUTLINE_DARK,) * 3)
    pick = nt.nodes.new("ShaderNodeMix")
    pick.data_type = "RGBA"
    L(band.outputs[0], pick.inputs[0])
    L(colour, pick.inputs[6])
    L(line, pick.inputs[7])
    L(pick.outputs[2], em.inputs["Color"])


def face_centre(arm, name):
    """Пустышка в центре головы, оси мира: по ней лицо освещается как шар."""
    pb = arm.pose.bones.get(HEAD_BONE)
    if pb is None:
        return None
    p = arm.matrix_world @ pb.head
    e = bpy.data.objects.new(name + "_face_centre", None)
    e.location = (p.x, p.y, p.z + FACE_CENTRE_UP)
    for c in arm.users_collection:
        c.objects.link(e)
    return e


def is_face(mat):
    # кожа лица VRoid: N00_000_00_Face_00_SKIN
    return "_Face_" in mat.name and "SKIN" in mat.name


def cel(objs, centre=None):
    """Перевести материалы модели на cel-узел комнаты (родные MToon остаются в файле)."""
    done = {}
    for o in objs:
        if o.type != "MESH":
            continue
        for sl in o.material_slots:
            m = sl.material
            if m is None:
                continue
            if m.name not in done:
                done[m.name] = cel_material(m, centre if is_face(m) else None)
            if done[m.name] is not None:
                sl.material = done[m.name]
    return {v.name: bpy.data.materials[k] for k, v in done.items() if v is not None}


def measure_key(objs, path):
    """Ключ света персонажа в текущем кадре: пробный рендер, где персонаж показывает свой «свет кадра»,
    а всё остальное скрыто от камеры (тени и свет остаются). Ключ — KEY_PERCENTILE-й процентиль по
    пикселям персонажа. Камера и свет сцены уже должны стоять. path — куда положить пробный EXR."""
    import numpy as np
    sc = bpy.context.scene
    mats = {sl.material for o in objs if o.type == "MESH" for sl in o.material_slots
            if sl.material is not None and KEY_NODE in sl.material.node_tree.nodes}
    rewired = []
    for m in mats:
        nt = m.node_tree
        em = next(n for n in nt.nodes if n.type == "EMISSION")
        old = em.inputs["Color"].links[0].from_socket
        view = nt.nodes[VIEW_NODE]
        lum = nt.nodes.new("ShaderNodeRGBToBW")
        nt.links.new(view.outputs[0], lum.inputs[0])
        nt.links.new(lum.outputs[0], em.inputs["Color"])
        rewired.append((nt, em, old, lum))
    for o in objs:
        mod = o.modifiers.get(OUTLINE_MOD) if o.type == "MESH" else None
        if mod is not None:
            mod.show_render = False                   # контур в пробе не нужен: тёмный край сбил бы ключ
    mine = set(objs)
    hidden = [o for o in sc.objects if o not in mine and o.visible_camera]
    for o in hidden:
        o.visible_camera = False
    vs, r = sc.view_settings, sc.render
    saved = (vs.view_transform, vs.look, vs.exposure, vs.gamma, r.film_transparent, r.use_compositing,
             r.resolution_percentage, sc.eevee.taa_render_samples, r.filepath,
             r.image_settings.file_format, r.image_settings.color_depth)
    vs.view_transform, vs.look, vs.exposure, vs.gamma = "Standard", "None", 0.0, 1.0
    r.film_transparent, r.use_compositing = True, False
    r.resolution_percentage = 50
    sc.eevee.taa_render_samples = 8
    r.image_settings.file_format, r.image_settings.color_depth = "OPEN_EXR", "32"
    r.filepath = path
    try:
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(path)
        px = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        bpy.data.images.remove(img)
    finally:
        for o in hidden:
            o.visible_camera = True
        for o in objs:
            mod = o.modifiers.get(OUTLINE_MOD) if o.type == "MESH" else None
            if mod is not None:
                mod.show_render = True
        (vs.view_transform, vs.look, vs.exposure, vs.gamma, r.film_transparent, r.use_compositing,
         r.resolution_percentage, sc.eevee.taa_render_samples, r.filepath,
         r.image_settings.file_format, r.image_settings.color_depth) = saved
        for nt, em, old, lum in rewired:
            nt.links.new(old, em.inputs["Color"])
            nt.nodes.remove(lum)
    px = px.reshape(-1, 4)
    vals = px[px[:, 3] > 0.9, 0]
    value = float(np.percentile(vals, KEY_PERCENTILE)) if vals.size else 1.0
    for m in mats:
        m.node_tree.nodes[KEY_NODE].outputs[0].default_value = value
    return value


# Контур (04.12.2026, style-guide: у персонажей тёмный цветной мягкий). Оболочка: копия меша чуть
# наружу с вывернутыми нормалями, видна только её изнанка за краем силуэта и складок. Цвет — своя
# текстура части, затемнённая и насыщенная (c²·OUTLINE_DARK): у кожи коричнево-розовый, у волос
# темнее волос, у чёрной ткани чёрный. Свет кадра — тот же VN_Light: ночью контур темнеет со всем.
# Толщина задаётся в пикселях кадра (OUTLINE_PX при ширине 2560) и пересчитывается в метры по
# расстоянию до камеры: родной контур VRoid 0,75 мм на расстоянии кадра тоньше пикселя
OUTLINE_PX = 2.0
OUTLINE_REF_WIDTH = 2560
OUTLINE_DARK = 0.45
OUTLINE_MOD = "ch_outline"
# без контура: глаза, брови, ресницы, рот — они нарисованы на текстуре и обводки не просят
OUTLINE_SKIP = ("_EYE", "_FACE")
# маска контура лица у VRoid: контур только по краю подбородка и щёк, не по носу и губам
OUTLINE_MASK = "Mtoon1OutlineWidthMultiplyTexture.Image"


def outline_material(src):
    """Материал оболочки контура для материала src (родного MToon). None — часть без контура."""
    if any(k in src.name for k in OUTLINE_SKIP):
        return None
    nodes = src.node_tree.nodes if src.node_tree else {}
    lit_node = nodes.get(LIT_TEXTURE)
    if lit_node is None or lit_node.image is None:
        return None
    name = "ch_outline_" + src.name.replace(" (Instance)", "")
    old = bpy.data.materials.get(name)
    if old is not None:
        return old
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = True
    mat.surface_render_method = "DITHERED"
    nt = mat.node_tree
    nt.nodes.clear()
    L = nt.links.new
    tex = _tex(nt, lit_node.image)
    sq = nt.nodes.new("ShaderNodeMix")
    sq.data_type = "RGBA"
    sq.blend_type = "MULTIPLY"
    sq.inputs[0].default_value = 1.0
    L(tex.outputs["Color"], sq.inputs[6])
    L(tex.outputs["Color"], sq.inputs[7])
    col = _mul(nt, sq.outputs[2], (OUTLINE_DARK,) * 3)
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    difv = nt.nodes.new("ShaderNodeBsdfDiffuse")
    difv.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    L(geo.outputs["Incoming"], difv.inputs["Normal"])
    view = nt.nodes.new("ShaderNodeShaderToRGB")
    L(difv.outputs[0], view.inputs[0])
    group = nt.nodes.new("ShaderNodeGroup")
    group.node_tree = C.light_group()
    L(col, group.inputs["Tone"])
    L(view.outputs["Color"], group.inputs["Light"])
    em = nt.nodes.new("ShaderNodeEmission")
    L(group.outputs["Color"], em.inputs["Color"])
    # видимость: альфа текстуры (вырезы волос) и маска контура лица
    alpha = tex.outputs["Alpha"]
    mask_node = nodes.get(OUTLINE_MASK)
    if mask_node is not None and mask_node.image is not None:
        mtex = _tex(nt, mask_node.image)
        mm = nt.nodes.new("ShaderNodeMath")
        mm.operation = "MULTIPLY"
        L(alpha, mm.inputs[0])
        L(mtex.outputs["Color"], mm.inputs[1])
        alpha = mm.outputs[0]
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    L(alpha, mix.inputs[0])
    L(tr.outputs[0], mix.inputs[1])
    L(em.outputs[0], mix.inputs[2])
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    L(mix.outputs[0], out.inputs["Surface"])
    return mat


def _clear_material():
    m = bpy.data.materials.get("ch_outline_none")
    if m is None:
        m = bpy.data.materials.new("ch_outline_none")
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(nt.nodes.new("ShaderNodeBsdfTransparent").outputs[0], out.inputs["Surface"])
        m.surface_render_method = "DITHERED"
    return m


def add_outline(objs, sources):
    """Оболочка контура для мешей модели — отдельный объект на тех же данных меша. sources —
    {имя материала в слоте: родной MToon}: цвет берётся из родной текстуры, даже если в слоте уже
    cel-материал. Модификатор оболочки стоит только на копии: на самой модели он пересчитывал
    нормали, и сглаженная ткань рассыпалась на грани. Родной контур аддона VRM (модификаторы
    «MToon Outline») выключается: он тоньше пикселя и одного чёрно-бордового цвета.
    Возвращает новые объекты оболочки."""
    hulls = []
    for o in list(objs):
        if o.type != "MESH" or o.get("ch_outline_of"):
            continue
        for m in o.modifiers:
            if m.type == "NODES" and m.name.startswith("MToon Outline"):
                m.show_render = m.show_viewport = False
        slots = [sl.material for sl in o.material_slots]
        n = len(slots)
        hull = o.copy()                                # те же данные меша: выражения лица общие
        hull.name = o.name + "_outline"
        hull["ch_outline_of"] = o.name
        for c in o.users_collection:
            c.objects.link(hull)
        for m in list(hull.modifiers):
            if m.type != "ARMATURE":
                hull.modifiers.remove(m)
        cloth_fit.apply(hull)                          # контур идёт за поправленной тканью
        for _ in slots:
            o.data.materials.append(None)              # места под оболочку; у модели они пустые
        for i, sl in enumerate(hull.material_slots):
            sl.link = "OBJECT"
            if i < n:
                sl.material = _clear_material()        # сама поверхность у копии невидима
            else:
                src = slots[i - n]
                src = sources.get(src.name, src) if src is not None else None
                sl.material = (outline_material(src) if src is not None else None) or _clear_material()
        mod = hull.modifiers.new(OUTLINE_MOD, "SOLIDIFY")
        mod.offset = 1.0
        mod.use_flip_normals = True
        mod.use_rim = False
        mod.material_offset = n
        mod.thickness = 0.002
        hull.visible_shadow = False                    # тень даёт сама модель
        hulls.append(hull)
    return hulls


def outline_width(objs, camera, px=OUTLINE_PX):
    """Толщина контура в метрах под камеру кадра: px пикселей при ширине кадра OUTLINE_REF_WIDTH."""
    sc = bpy.context.scene
    arm = next((o for o in objs if o.type == "ARMATURE"), None)
    pb = arm.pose.bones.get(HEAD_BONE) if arm is not None else None
    target = (arm.matrix_world @ pb.head) if pb is not None else objs[0].matrix_world.translation
    d = (camera.matrix_world.translation - target).length
    cd = camera.data
    if cd.type == "ORTHO":
        # ортокамера (спрайт): ширина кадра не зависит от расстояния; ortho_scale — по большей стороне
        r = sc.render
        view_w = cd.ortho_scale * r.resolution_x / max(r.resolution_x, r.resolution_y)
    else:
        sensor = cd.sensor_width if cd.sensor_fit != "VERTICAL" else cd.sensor_height
        view_w = d * sensor / cd.lens                 # ширина кадра в метрах на расстоянии персонажа
    w = px * view_w / OUTLINE_REF_WIDTH
    for o in objs:
        mod = o.modifiers.get(OUTLINE_MOD) if o.type == "MESH" else None
        if mod is not None:
            mod.thickness = w
    return w


# Тень на полу (04.12.2026). Свет комнат — большие мягкие источники (окно, подсветка потолка), и
# тень персонажа от них расплывается почти до нуля: фигура висит над полом. Мебель садится на пол
# пятнами (room_props.blob, contact_shadows.py) — персонаж так же: общее пятно под фигурой и плотнее
# под каждой ступнёй. Пятно не зависит от света, поэтому плотность берётся как у мебели
FLOOR_SHADOW = {"body": ((0.85, 0.6), 0.6), "foot": ((0.2, 0.34), 0.6)}
FEET = ("J_Bip_L_Foot", "J_Bip_R_Foot")
FLOOR_LIFT = 0.004          # над полом и ковром: иначе пятно мерцает с ними
# Стопа на носке: щиколотка выше пальцев больше, чем у стоящей на всей стопе (5,5 см у VRoid). С подъёмом пятки
# пятно уходит из-под щиколотки под пальцы и сжимается: под поднятой пяткой его нет, иначе нога висит над тенью
TIPTOE_FROM, TIPTOE_SPAN, TIPTOE_SHRINK = 0.06, 0.04, 0.45


def _foot_spot(arm, bone):
    """Точка опоры ступни и во сколько раз уменьшить пятно: (Vector, scale)."""
    W, pb = arm.matrix_world, arm.pose.bones
    ankle = W @ pb[bone].head
    toe_name = bone.replace("_Foot", "_ToeBase")
    if toe_name not in pb:
        return ankle, 1.0
    toe = W @ pb[toe_name].head
    t = max(0.0, min(1.0, (ankle.z - toe.z - TIPTOE_FROM) / TIPTOE_SPAN))
    return ankle.lerp(toe, t), 1.0 - TIPTOE_SHRINK * t


def _floor_z(objs, points, top=0.5):
    """Высота пола под точками: луч вниз с высоты top, модель на время скрыта (иначе луч упрётся в ступню).
    Под ногами бывает коврик толщиной в сантиметр — пятно на нулевой высоте уходит под него."""
    for o in objs:
        o.hide_viewport = True
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    zs = []
    for p in points:
        hit, loc, *_ = bpy.context.scene.ray_cast(dg, mathutils.Vector((p.x, p.y, top)), mathutils.Vector((0, 0, -1)))
        zs.append(loc.z if hit else 0.0)
    for o in objs:
        o.hide_viewport = False
    bpy.context.view_layer.update()
    return zs


def floor_shadow(arm, name, objs=()):
    """Пятна тени под персонажем: на полу или коврике под каждой точкой."""
    import room_props as RP
    rot = arm.matrix_world.to_euler().z
    obs = []
    feet = [_foot_spot(arm, b) for b in FEET if b in arm.pose.bones]
    spots = [("body", ((feet[0][0] + feet[1][0]) / 2.0) if len(feet) == 2 else arm.location, 1.0)]
    spots += [("foot", f, k) for f, k in feet]
    # одна высота на все пятна — самая высокая: общее пятно шире коврика и не должно уходить под его край
    z = max(_floor_z(objs, [p for _, p, _ in spots]))
    for i, (kind, p, k) in enumerate(spots):
        size, alpha = FLOOR_SHADOW[kind]
        ob = RP.blob("%s_floor_shadow_%d" % (name, i), (0.0, 0.0, 0.0), (size[0] * k, size[1] * k), alpha)
        ob.location = (p.x, p.y, z + FLOOR_LIFT * (1 + i))
        ob.rotation_euler = (0.0, 0.0, rot)
        for c in list(ob.users_collection):
            c.objects.unlink(ob)
        for c in arm.users_collection:
            c.objects.link(ob)
        obs.append(ob)
    return obs


CONTACT_LIFT = 0.004        # контактное пятно над опорой


def contact_shadow(arm, name, objs, spots):
    """Контактные тени позы (раздел contact файла позы): пятно на опоре под костью — сиденье дивана, кровать.
    Персонаж сидит, утонув в мягкой подушке; пятно ложится на верх подушки вокруг него и «сажает» его на неё.
    Опора — то, во что упирается луч вниз от кости + 0,3 м при скрытой модели. Подушка выпуклая: плоское пятно
    уходило под её верх, поэтому пятно — сетка, прижатая к опоре (Shrinkwrap) на CONTACT_LIFT над ней."""
    import room_props as RP
    rot = arm.matrix_world.to_euler().z
    out = []
    for i, sp in enumerate(spots):
        p = arm.matrix_world @ arm.pose.bones[sp["bone"]].head
        off = mathutils.Matrix.Rotation(rot, 3, "Z") @ mathutils.Vector(sp.get("offset", (0.0, 0.0, 0.0)))
        c = mathutils.Vector((p.x + off.x, p.y + off.y, p.z))
        for o in objs:
            o.hide_viewport = True
        bpy.context.view_layer.update()
        hit, loc, _, _, seat, _ = bpy.context.scene.ray_cast(bpy.context.evaluated_depsgraph_get(), c + mathutils.Vector((0, 0, 0.3)),
                                                             mathutils.Vector((0, 0, -1)))
        for o in objs:
            o.hide_viewport = False
        ob = RP.blob("%s_contact_%d" % (name, i), (0.0, 0.0, 0.0), sp["size"], sp["alpha"])
        ob.location = (c.x, c.y, (loc.z if hit else 0.0) + FLOOR_LIFT)
        ob.rotation_euler = (0.0, 0.0, rot)
        if hit:
            sub = ob.modifiers.new("contact_grid", "SUBSURF")
            sub.subdivision_type = "SIMPLE"
            sub.levels = sub.render_levels = 5
            sw = ob.modifiers.new("contact_wrap", "SHRINKWRAP")
            sw.target = seat
            sw.wrap_method = "PROJECT"
            sw.use_project_z = True
            sw.use_negative_direction = sw.use_positive_direction = True
            sw.offset = CONTACT_LIFT
        for c in list(ob.users_collection):
            c.objects.unlink(ob)
        for c in arm.users_collection:
            c.objects.link(ob)
        out.append(ob)
    return out


POSES_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "poses")


def apply_bones(arm, bones):
    """Поза из файла: повороты (и сдвиг таза) костей относительно покоя; остальные кости — в покое.
    Кости у всех экспортов VRoid одни, поэтому поза переживает смену наряда и правку внешности."""
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        b = bones.get(pb.name)
        pb.rotation_quaternion = b["q"] if b else (1.0, 0.0, 0.0, 0.0)
        pb.location = b.get("loc", (0.0, 0.0, 0.0)) if b else (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()


def place_pose(pose_name, name=None, collection=None, shading="cel", outfit=None):
    """Персонаж в позе из poses/<pose_name>.json: модель, место, вещи сцены под позу (стул), кости,
    вещи на персонаже (wear).
    Вещи двигаются только на время рендера: скрипты кадров сцену не сохраняют."""
    with open(os.path.join(POSES_DIR, pose_name + ".json"), encoding="utf-8") as f:
        p = json.load(f)
    person, default_outfit = p["model"]
    for obj_name, tr in p.get("props", {}).items():
        ob = bpy.data.objects.get(obj_name)
        if ob is None:
            continue
        ob.location = tr["location"]
        ob.rotation_mode = "XYZ"
        ob.rotation_euler = tr["rotation_euler"]
    cloth_fit.SETTINGS = p.get("cloth", {})      # подгонка одежды под эту позу (cloth_fit.py, 1в)
    try:
        objs = place(model(person, outfit or default_outfit), p["place"]["xy"], look_at=p["place"].get("look_at"),
                     name=name or person, collection=collection, shading=shading, bones=p["bones"],
                     shadow=p.get("floor_shadow", True), lean=p["place"].get("lean", 0.0), person=person,
                     outfit=outfit or default_outfit, z=p["place"].get("z", 0.0))
    finally:
        cloth_fit.SETTINGS = {}
    if p.get("contact"):
        arm = next(o for o in objs if o.type == "ARMATURE")
        objs += contact_shadow(arm, name or person, objs, p["contact"])
    if p.get("emotion"):
        # без эмоции лицо стоит в покое модели: рот задран (разработчик, 22.12.2026). Спрайтам эмоцию ставит sprite_scene
        apply_emotion(objs, p["emotion"])
    wear(next(o for o in objs if o.type == "ARMATURE"), p.get("wear", {}))
    return objs


EMOTIONS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "emotions.json")
EYES = ("J_Adj_L_FaceEye", "J_Adj_R_FaceEye")
# Глаз к носу поворачивается слабее, чем к виску: у моделей VRoid предел 8° внутрь и 12° наружу (lookAt модели).
# Одинаковый поворот обоих глаз уводит внутренний за предел — выходит косоглазие
EYE_INNER = 8.0 / 12.0
# Доля угла до цели, на которую поворачивается глаз. Полный угол разводил глаза: глаз к носу упирался в предел
# модели раньше второго. Радужка VRoid почти плоская, и половина угла уже читается как взгляд в камеру (17.12.2026)
GAZE = float(os.environ.get("GAZE", "0.5"))


def look_at(arm, target, vrm_curve=False):
    """Глаза на точку target (мировые координаты) по правилам взгляда самой модели VRM (look at), как VRoid
    ведёт глаза за камерой: направление на цель раскладывается на рыскание и тангаж в осях головы, углы
    сжимаются кривыми модели (вход до input_max_value° → выход до output_scale°; к виску и к носу, вверх
    и вниз — свои), и глаз поворачивается вокруг своей головки. Угол не сжимается кривой, только
    ограничивается её пределом (см. curve). Предпросмотр взгляда аддона VRM не годится:
    его результат зависит от числа пересчётов. Модель смотрит в −y, её левая сторона — +x."""
    import math
    import mathutils as M
    la = arm.data.vrm_addon_extension.vrm1.look_at
    head = arm.pose.bones[HEAD_BONE]
    turn = (head.matrix @ head.bone.matrix_local.inverted()).to_3x3()
    fwd, left, up = (turn @ M.Vector(v) for v in ((0, -1, 0), (1, 0, 0), (0, 0, 1)))
    inv = arm.matrix_world.inverted()

    def curve(rng, deg):
        # глаз поворачивается на настоящий угол до цели, но не дальше предела модели (output_scale). Кривая
        # VRoid как есть (90° на входе → 12° на выходе) сжимала угол в 7,5 раза: при голове в 10° от зрителя
        # глаз уходил на 1,4°, и спрайт смотрел мимо камеры (разработчик 17.12.2026)
        if vrm_curve:
            # кривая модели как есть: взгляд в сторону (look_away) принят с ней, и полный угол упирался бы в предел
            return min(abs(deg), rng.input_max_value) / rng.input_max_value * rng.output_scale
        return min(abs(deg) * GAZE, rng.output_scale)

    for name in EYES:
        pb = arm.pose.bones.get(name)
        if pb is None:
            continue
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        bpy.context.view_layer.update()
        m0 = pb.matrix.copy()
        d = (inv @ M.Vector(target) - m0.translation).normalized()
        yaw = math.degrees(math.atan2(d.dot(left), d.dot(fwd)))
        pitch = math.degrees(math.asin(max(-1.0, min(1.0, d.dot(up)))))
        outer = (yaw > 0) == ("_L_" in name)                 # левый глаз влево — к виску
        y = math.radians(curve(la.range_map_horizontal_outer if outer else la.range_map_horizontal_inner, yaw))
        y = math.copysign(y, yaw)
        p = math.radians(curve(la.range_map_vertical_up if pitch > 0 else la.range_map_vertical_down, pitch))
        p = math.copysign(p, pitch)
        aim = (math.cos(p) * (math.cos(y) * fwd + math.sin(y) * left) + math.sin(p) * up).normalized()
        r = fwd.rotation_difference(aim).to_matrix().to_4x4()
        t = M.Matrix.Translation(m0.translation)
        pb.matrix = t @ r @ t.inverted() @ m0
        bpy.context.view_layer.update()


def emotion(name):
    """Эмоция из emotions.json. like — взять другую эмоцию за основу (голова, взгляд, ключи) и поверх неё свои
    ключи: так беспокойство повторяет взгляд в сторону."""
    with open(EMOTIONS, encoding="utf-8") as f:
        data = json.load(f)
    e = dict(data[name])
    if "like" in e:
        base = dict(data[e["like"]])
        base["keys"] = {**base.get("keys", {}), **e.get("keys", {})}
        e = {**base, **{k: v for k, v in e.items() if k != "keys"}, "keys": base["keys"]}
    return e


def emotion_pose_key(name):
    """Под каким именем искать кости эмоции в файле позы (emotion_bones): у эмоции с like — имя основы."""
    return emotion(name).get("like", name)


def emotion_look(name):
    """Куда смотрит эмоция: угол (°) от направления на зрителя вокруг вертикали, на той же высоте — как вторая
    камера сбоку; плюс — к левому краю кадра. 0 — на зрителя."""
    return float(emotion(name).get("look", 0.0))


def apply_emotion(objs, name, talk=False):
    """Эмоция из emotions.json поверх позы: ключи формы лица и поворот глаз. Ключи Fcl_* сначала сбрасываются —
    эмоция задаёт лицо целиком. Глаза поворачиваются в осях скелета вокруг своей головки; знаки сверены рендером
    спрайта: yaw минус — зрачки к правому краю кадра (прочь от собеседника в центре), pitch плюс — вниз.
    Голова и глаза, выставленные руками, хранятся в bones: поворот и сдвиг кости относительно позы.
    talk — вариант «говорит»: рот приоткрыт ключами talk поверх эмоции (у эмоции без talk — как есть)."""
    e = emotion(name)
    for ob in objs:
        if ob.type == "MESH" and ob.data.shape_keys:
            for kb in ob.data.shape_keys.key_blocks:
                if kb.name.startswith("Fcl_"):
                    kb.value = e["keys"].get(kb.name, 0.0)
    import jane_face
    face = jane_face.face_of(objs)
    if face is not None and face.data.get(jane_face.REFINED):
        # мимика Джейн сверх VRoid (act): прежняя сбрасывается всегда, новая строится по только что выставленным Fcl_*
        jane_face.expression(face, e.get("act", ""))
    elif e.get("act") and e["act"] not in jane_face.FIXES:
        raise ValueError(f"Эмоция {name} есть только у лица Джейн v2 (jane_face.py)")
    if talk and e.get("talk"):
        # после мимики Act: её ключи строятся от сомкнутого рта
        for ob in objs:
            if ob.type == "MESH" and ob.data.shape_keys:
                kb = ob.data.shape_keys.key_blocks
                for k, v in {"Fcl_MTH_Close": 0.0, **e["talk"]}.items():
                    if k in kb:
                        kb[k].value = v
    eyes = e.get("eyes")
    arm = next((o for o in objs if o.type == "ARMATURE"), None)
    # голова и глаза, выставленные руками в sprites.blend: поворот (и сдвиг) кости поверх позы, в осях самой кости
    for bone, t in e.get("bones", {}).items():
        pb = arm.pose.bones.get(bone) if arm else None
        if pb is not None:
            pb.rotation_quaternion = pb.rotation_quaternion @ mathutils.Quaternion(t["q"])
            pb.location = pb.location + mathutils.Vector(t.get("loc", (0.0, 0.0, 0.0)))
    if arm:
        bpy.context.view_layer.update()
    if eyes and arm:
        yaw = eyes.get("yaw", 0.0)
        for bone in EYES:
            pb = arm.pose.bones.get(bone)
            if pb is None:
                continue
            # yaw минус уводит зрачки к левому плечу персонажа: левый глаз идёт к виску, правый — к носу
            outer = (yaw < 0) == (bone == "J_Adj_L_FaceEye")
            r = (mathutils.Matrix.Rotation(math.radians(yaw * (1.0 if outer else EYE_INNER)), 4, "Z")
                 @ mathutils.Matrix.Rotation(math.radians(eyes.get("pitch", 0.0)), 4, "X"))
            h = pb.head.copy()
            pb.matrix = mathutils.Matrix.Translation(h) @ r @ mathutils.Matrix.Translation(-h) @ pb.matrix
            bpy.context.view_layer.update()


def wear(arm, items):
    """Вещи сцены на персонаже (наушники на голове). В позе записана матрица из локальных координат вещи
    в координаты кости — с растяжкой по осям самой вещи: голова аниме-модели шире настоящей. Такую растяжку
    объект Blender не хранит (перекос теряется), поэтому сетки вещи запекаются копией «<вещь>.worn» на кости,
    а сама вещь прячется — персонаж взял её со стола. Сцену скрипт не сохраняет."""
    dg = bpy.context.evaluated_depsgraph_get()
    coll = arm.users_collection[0]
    for obj_name, w in items.items():
        ob = bpy.data.objects.get(obj_name)
        pb = arm.pose.bones.get(w["bone"])
        if ob is None or pb is None:
            continue
        rel = mathutils.Matrix([w["matrix"][i * 4:i * 4 + 4] for i in range(4)])
        ob_inv = ob.matrix_world.inverted()
        for part in [ob] + list(ob.children_recursive):
            if part.type == "MESH":
                me = bpy.data.meshes.new_from_object(part.evaluated_get(dg))
                me.transform(rel @ ob_inv @ part.matrix_world)
                copy = bpy.data.objects.new(part.name + ".worn", me)
                copy["wear_matrix"] = list(w["matrix"])     # с какой матрицей собрана: от неё считает pose_capture
                coll.objects.link(copy)
                copy.parent = arm
                copy.parent_type = "BONE"
                copy.parent_bone = pb.name
                # родитель-кость считает от хвоста кости: обратная матрица ставит сетку ровно в координаты кости
                copy.matrix_world = arm.matrix_world @ pb.matrix
            part.hide_viewport = part.hide_render = True
    bpy.context.view_layer.update()


def place(path, xy, look_at=None, name="character", collection=None, shading="cel", bones=None, shadow=True,
          lean=0.0, person=None, outfit=None, z=0.0):
    """Импортировать модель, поставить ступнями в точку xy, лицом к look_at (x, y). person — чьи украшения
    надеть (accessories.ITEMS), outfit — в каком наряде; без person — модель как есть. z — высота скелета
над полом."""
    objs = _import(path)
    # VRoid красит всё вне островов развёртки кожей: на швах одежды, нарисованной на теле, светлая линия
    tex_pad.apply(objs)
    arm = next(o for o in objs if o.type == "ARMATURE")
    arm.name = name
    coll = collection or bpy.data.collections.get(name) or bpy.data.collections.new(name)
    if coll.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(coll)
    for o in objs:
        for c in list(o.users_collection):
            c.objects.unlink(o)
        coll.objects.link(o)
    arms_down(arm)
    arm.location = (xy[0], xy[1], z)        # z — сидящего опускают целиком (поза за ПК)
    if look_at is not None:
        # модель VRM смотрит в -y: поворачиваем так, чтобы -y скелета смотрел на точку
        d = mathutils.Vector((look_at[0] - xy[0], look_at[1] - xy[1]))
        arm.rotation_mode = "XYZ"   # аддон VRM ставит скелету кватернион: без этого rotation_euler не действует
        arm.rotation_euler = (0.0, 0.0, math.atan2(d.x, -d.y))
    if lean:
        # наклон всем телом от ступней вправо (+) или влево (−): так стоит тот, кто опирается плечом
        # о косяк; ступни остаются на месте, ноги наклоняются вместе с телом
        bpy.context.view_layer.update()     # matrix_world ещё старая: место и поворот выставлены только что
        m = arm.matrix_world.copy()
        fwd = (m.to_3x3() @ mathutils.Vector((0.0, -1.0, 0.0))).normalized()
        arm.matrix_world = (mathutils.Matrix.Translation(m.translation)
                            @ mathutils.Matrix.Rotation(math.radians(lean), 4, fwd)
                            @ mathutils.Matrix.Translation(-m.translation) @ m)
    bpy.context.view_layer.update()
    # кости раструбов — до позы: в файле позы могут быть их повороты (sleeve_bones.py)
    sleeve_bones.add(arm, [o for o in objs if o.type == "MESH"])
    if bones is not None:
        # поза до тени и света: тень на полу и центр лица берутся по позе
        apply_bones(arm, bones)
    for ob in objs:
        # одежда VRoid без физики: ткань из тела наружу, рукав провисает (cloth_fit.py)
        if ob.type == "MESH":
            cloth_fit.apply(ob)
    if person:
        # украшения — по поставленной и подогнанной сетке, до материалов: cel и контур берут их как модель
        import accessories
        objs += accessories.add(person, arm, objs, outfit)
    if shadow:
        # сидя тень «на полу» ловит луч в сиденье и повисает на его высоте; под стулом тень даёт сам стул
        objs += floor_shadow(arm, name, objs)
    if shading == "cel":
        # после постановки: центр головы для света лица берётся в мировых координатах
        sources = cel(objs, face_centre(arm, name))
        objs += add_outline(objs, sources)
        if person == "jane":
            # лицо Джейн v2 (jane_face.py, 21.12.2026): ключи формы и цвет поверх cel-материалов, общие с контуром
            import jane_face
            jane_face.apply(objs)
    return objs
