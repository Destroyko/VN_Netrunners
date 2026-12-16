"""Тень от края вещи на спрайте: кромка ткани отбрасывает узкую тень на кожу и на вещь под ней.

У одежды VRoid нет толщины, и край вещи лежал на теле без тени — вещь читалась наклейкой. Свет спрайта
ровный (sprite_scene.flat_view), поэтому тень считается не светом сцены, а по кадру (разработчик, 15.12.2026):
- после рендера спрайта идёт служебный рендер с проходами: маска ткани и номер вещи (AOV), глубина (Z), тон
  модели и её цвет тени (AOV по входам узла character.TONE_NODE);
- силуэт каждой вещи сдвигается по свету ключа (вниз-вправо, SHIFT) и затеняет то, что лежит чуть позади
  этой вещи (глубже на EPS, но не дальше REACH) и не является ею самой;
- тень того же цвета, что своя тень модели (тон × тень/свет, в линейном цвете), и с таким же чётким краем;
  там, где модель уже в тени, ничего не меняется — полоса переходит в боковую тень без шва.
Мягкая тень своим оттенком читалась синяком (проба 15.12.2026).

В кадре сцены (apply_scene, разработчик 17.12.2026: у шорт VRoid край в 0 пикселей, вещь читалась трубой) —
то же по кадру сцены: сдвиг задан в метрах на теле (SHIFT_M — тот же, что у спрайта) и переводится в пиксели
по камере у груди персонажа; служебный рендер — с малым числом сэмплов (маски и глубине хватает).
"""

import os

import bpy
import numpy as np
import OpenImageIO as oiio

SHIFT = (2, 6)          # пиксели спрайта: вправо и вниз, по ключу сверху-слева (sprite_scene.KEY)
EPS = 0.0003            # м: насколько глубже вещи должна лежать поверхность, чтобы на неё легла тень
REACH = 0.03            # м: дальше этого тень не падает — край кардигана не тенит фон за рукой
SPRITE_PX_PER_M = 1400 / 0.86   # sprite_scene: RES_H на высоту кадра FRAME
SHIFT_M = (SHIFT[0] / SPRITE_PX_PER_M, SHIFT[1] / SPRITE_PX_PER_M)
MIN_SHIFT = (1, 2)      # пиксели: мельче полоса в кадре не видна
PASS_SAMPLES = 8        # сэмплы служебного рендера кадра сцены
AOVS = (("cloth", "VALUE"), ("cid", "VALUE"), ("tone", "COLOR"), ("shade", "COLOR"), ("lit", "COLOR"))
NODE = "sprite_cloth_shadow"


def _is_cloth(mat):
    return "CLOTH" in mat.name and "outline" not in mat.name


def _setup(objs):
    """Выходы AOV в материалах персонажа; повторный вызов ничего не дублирует."""
    import character as CH
    vl = bpy.context.view_layer
    vl.use_pass_z = True
    have = {a.name for a in vl.aovs}
    for name, kind in AOVS:
        if name not in have:
            a = vl.aovs.add()
            a.name, a.type = name, kind
    mats = sorted({sl.material for o in objs if o.type == "MESH" for sl in o.material_slots if sl.material},
                  key=lambda m: m.name)
    for cid, mat in enumerate(mats, 1):
        nt = mat.node_tree
        tone = nt.nodes.get(CH.TONE_NODE) if nt else None
        if tone is None or nt.nodes.get(NODE + "_tone") is not None:
            continue
        L = nt.links.new
        outs = [("tone", tone.outputs[2]), ("shade", tone.inputs[6].links[0].from_socket),
                ("lit", tone.inputs[7].links[0].from_socket)]
        if _is_cloth(mat):
            out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL" and n.is_active_output)
            cut = out.inputs["Surface"].links[0].from_node.inputs[0].links[0].from_socket   # видимая часть ткани
            num = nt.nodes.new("ShaderNodeMath")
            num.operation = "MULTIPLY"
            num.inputs[1].default_value = float(cid)
            L(cut, num.inputs[0])
            outs += [("cloth", cut), ("cid", num.outputs[0])]
        for name, sock in outs:
            ao = nt.nodes.new("ShaderNodeOutputAOV")
            ao.name = NODE + "_" + name
            ao.aov_name = name
            L(sock, ao.inputs["Color" if name in ("tone", "shade") else "Value"])


def _passes(path):
    """Служебный рендер в многослойный EXR и его проходы: {"Depth.Z": массив, ...}, строки сверху вниз."""
    sc = bpy.context.scene
    r, f = sc.render, sc.render.image_settings
    saved = (f.media_type, f.file_format, f.color_depth, r.use_compositing, r.filepath)
    f.media_type = "MULTI_LAYER_IMAGE"
    f.file_format = "OPEN_EXR_MULTILAYER"
    r.use_compositing = False
    r.filepath = path
    try:
        bpy.ops.render.render(write_still=True)
    finally:
        f.media_type, f.file_format, f.color_depth, r.use_compositing, r.filepath = saved
    ch = {}
    inp = oiio.ImageInput.open(path)
    i = 0
    while inp.seek_subimage(i, 0):
        names = list(inp.spec().channelnames)
        px = np.asarray(inp.read_image(i, 0, 0, len(names), oiio.FLOAT))
        for k, n in enumerate(names):
            ch[n.split(".", 1)[1]] = px[..., k]
        i += 1
    inp.close()
    os.remove(path)
    return ch


def _shift(a, dx, dy, fill=0.0):
    """Сдвиг кадра: dx > 0 — вправо, dy > 0 — вниз."""
    out = np.full_like(a, fill)
    h, w = a.shape
    out[max(dy, 0):h + min(dy, 0), max(dx, 0):w + min(dx, 0)] = \
        a[max(-dy, 0):h - max(dy, 0), max(-dx, 0):w - max(dx, 0)]
    return out


def mask(cloth, cid, z, alpha, shift=SHIFT):
    """Доля тени в каждом пикселе (0..1). Чистая функция — проверяется без рендера."""
    zc = np.where(cloth > 0.5, z, np.inf)
    sh = np.zeros_like(cloth)
    dx, dy = shift
    steps = max(abs(dx), abs(dy))
    for s in range(1, steps + 1):            # все промежуточные сдвиги: полоса сплошная, а не копия края
        sx, sy = round(dx * s / steps), round(dy * s / steps)
        src, srz, sid = _shift(cloth, sx, sy), _shift(zc, sx, sy, np.inf), _shift(cid, sx, sy)
        behind = (z > srz + EPS) & (z < srz + REACH) & (sid != cid)
        sh = np.maximum(sh, src * behind)
    # край как у своей тени: порог и сглаживание в один пиксель
    sh = np.clip((sh - 0.5) * 2.0 + 0.5, 0.0, 1.0) * (alpha > 0.5)
    sh = (sh + _shift(sh, 1, 0) + _shift(sh, -1, 0) + _shift(sh, 0, 1) + _shift(sh, 0, -1)) / 5.0
    return np.clip((sh - 0.5) * 1.5 + 0.5, 0.0, 1.0)


def apply(objs, png, shift=SHIFT):
    """Наложить тень от края вещей на готовый спрайт png (камера и свет — как при его рендере)."""
    if not any(_is_cloth(sl.material) for o in objs if o.type == "MESH" for sl in o.material_slots if sl.material):
        return
    _setup(objs)
    ch = _passes(os.path.splitext(png)[0] + "_passes.exr")
    _compose(ch, png, shift)


def scene_shift(arm, cam=None):
    """Сдвиг тени в пикселях кадра сцены: SHIFT_M у груди персонажа через камеру сцены."""
    from bpy_extras.object_utils import world_to_camera_view
    import mathutils
    sc = bpy.context.scene
    cam = cam or sc.camera
    pb = arm.pose.bones.get("J_Bip_C_UpperChest") or arm.pose.bones[0]
    p = arm.matrix_world @ pb.head
    up = cam.matrix_world.to_3x3() @ mathutils.Vector((0.0, 1.0, 0.0))
    a = world_to_camera_view(sc, cam, p)
    b = world_to_camera_view(sc, cam, p + up * 0.1)
    px_m = abs(b.y - a.y) * sc.render.resolution_y * sc.render.resolution_percentage / 100 / 0.1
    return (max(MIN_SHIFT[0], round(SHIFT_M[0] * px_m)), max(MIN_SHIFT[1], round(SHIFT_M[1] * px_m)))


def apply_scene(objs, png):
    """Тень от края вещей на готовом кадре сцены png: служебный рендер той же камерой с PASS_SAMPLES."""
    if not any(_is_cloth(sl.material) for o in objs if o.type == "MESH" for sl in o.material_slots if sl.material):
        return
    arm = next(o for o in objs if o.type == "ARMATURE")
    shift = scene_shift(arm)
    _setup(objs)
    ee = bpy.context.scene.eevee
    saved = ee.taa_render_samples
    ee.taa_render_samples = PASS_SAMPLES
    try:
        ch = _passes(os.path.splitext(png)[0] + "_passes.exr")
    finally:
        ee.taa_render_samples = saved
    _compose(ch, png, shift, "lit")
    return shift


def _compose(ch, png, shift, ref="tone"):
    """ref — с чем сравнивается цвет тени: у спрайта с тоном пикселя (в своей тени модели отношение 1), в кадре
    сцены — со светом материала: там тон модели всегда равен её тени, свет даёт сцена."""
    cloth = np.clip(ch["cloth.X"], 0.0, 1.0)
    cid = np.where(cloth > 0.5, np.round(ch["cid.X"] / np.maximum(cloth, 1e-4)), 0.0)
    k = mask(cloth, cid, ch["Depth.Z"], ch["Combined.A"], shift)[..., None]
    tone = np.stack([ch[ref + "." + c] for c in "RGB"], -1)
    shade = np.stack([ch["shade." + c] for c in "RGB"], -1)
    # тень/тон: в своей тени модели тон уже равен тени — отношение 1, пиксель не меняется
    ratio = np.where((tone.max(-1) > 1e-3)[..., None], np.clip(shade / np.maximum(tone, 1e-3), 0.0, 1.0), 1.0)
    img = oiio.ImageBuf(png)
    px = img.get_pixels(oiio.FLOAT)
    c = px[..., :3]
    lin = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)     # PNG в sRGB, отношение — линейное
    lin = lin * (1.0 - k) + lin * ratio * k
    px[..., :3] = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.maximum(lin, 0.0) ** (1 / 2.4) - 0.055)
    out = oiio.ImageBuf(oiio.ImageSpec(px.shape[1], px.shape[0], px.shape[2], oiio.UINT8))
    out.set_pixels(oiio.ROI(), px)
    out.write(png)
