"""Сверка модели VRoid с листом пропорций персонажа: наложение силуэта и числа в головах.

Разработчик переделывает пропорции модели в VRoid по листу (15.12.2026), ползунки подбираются прогонами:
подвигал — экспортировал — сверил. Скрипт делает сверку одним запуском и модель только читает:
- руки опускаются как на листе (ARMS_DOWN), модель рендерится анфас и в профиль силуэтом и накладывается на лист
  по макушке и полу (по высоте листа);
- пропорции считаются в головах (голова — от макушки с волосами до подбородка, как на листе) и сравниваются с
  числами, снятыми с листа (REF).

Запуск:
    blender -b --factory-startup --python tools/blockout/ref_check.py -- <модель.vrm> [--out папка]
Результат: <папка>/<модель>_overlay.png, <модель>_side_by_side.png и <модель>_report.txt;
с --blend ещё <модель>_compare.blend — модель и лист фоном (вид спереди Numpad 1, справа Numpad 3). (по умолчанию — рядом с моделью, в ref_check/).
"""

import argparse
import math
import os
import sys

import bpy
import mathutils
import numpy as np

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import character as CH  # noqa: E402

REF_DIR = os.path.join(CH.VROID_DIR, "Jane reference")
REF_SHEET = "Аркуш пропорцій персонажа Джейн.png"
# Точки листа пропорций (пиксели листа 1536×1024, анфас). Стрелка роста 163 см — от y 147 до 940 (с подошвой
# кроссовок, ~0,1 головы). Голова — макушка с волосами (146) до подбородка (251): 105 px.
REF_PX = {"top": 146, "chin": 251, "floor": 940}
REF_HEAD = REF_PX["chin"] - REF_PX["top"]
# Числа в головах; «ниже подбородка» — расстояние вниз от подбородка. Сняты по силуэту листа (15.12.2026)
REF = {
    "рост, голов (с обувью)": (REF_PX["floor"] - REF_PX["top"]) / REF_HEAD,
    "шея, ширина": 47 / REF_HEAD,                 # y 266–270
    "плечи по дельтам, ширина": 154 / REF_HEAD,   # y 300–316, руки опущены
    "таз, ширина": 152 / REF_HEAD,                # y 516–524, без кистей
    "промежность ниже подбородка": (530 - REF_PX["chin"]) / REF_HEAD,
    "колено ниже подбородка": (685 - REF_PX["chin"]) / REF_HEAD,
    "кончики пальцев ниже подбородка": (566 - REF_PX["chin"]) / REF_HEAD,
    "пол ниже подбородка (с обувью)": (REF_PX["floor"] - REF_PX["chin"]) / REF_HEAD,
}
REF_HEIGHT_CM = 163.0
ARMS_DOWN = 77.5          # градусы из T-позы: на листе руки отходят от вертикали на ~12,5°
ARM_BONES = ("UpperArm", "LowerArm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little")
FRONT_X, SIDE_X = (110, 430), (470, 720)      # полосы листа с фигурой анфас и в профиль
SIDE_ROW = 0.62                               # доля высоты от макушки: строка бедра для выравнивания профиля
RES = 1600                                    # высота рендера силуэта


def clear():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)


def load(path):
    objs = CH._import(path)
    arm = next(o for o in objs if o.type == "ARMATURE")
    CH.arms_down(arm, ARMS_DOWN)
    bpy.context.view_layer.update()
    return arm, [o for o in objs if o.type == "MESH"]


def world_verts(ob):
    """Вершины меша в мире после позы: (координаты, имя самой весомой кости, номер материала у вершины)."""
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    co = np.array([ob.matrix_world @ v.co for v in me.vertices])
    mat = np.full(len(me.vertices), -1)
    for p in me.polygons:
        mat[list(p.vertices)] = p.material_index
    names = {g.index: g.name for g in ob.vertex_groups}
    bone = []
    for v in ob.data.vertices:          # веса — по исходной сетке (порядок вершин тот же: только арматура)
        g = max(v.groups, key=lambda x: x.weight, default=None)
        bone.append(names.get(g.group, "") if g else "")
    ev.to_mesh_clear()
    return co, np.array(bone), mat


def measure(meshes):
    allco = np.concatenate([world_verts(o)[0] for o in meshes])
    top, floor = allco[:, 2].max(), allco[:, 2].min()
    face = next(o for o in meshes if o.name.split(".")[0] == "Face")
    fco, _, fmat = world_verts(face)
    skin = [i for i, m in enumerate(face.data.materials) if m and "SKIN" in m.name]
    fs = fco[np.isin(fmat, skin)]
    centre = fs[np.abs(fs[:, 0]) < 0.01]
    chin = (centre if len(centre) else fs)[:, 2].min()
    head = top - chin
    body = next(o for o in meshes if o.name.split(".")[0] == "Body")
    bco, bbone, _ = world_verts(body)
    is_arm = np.array([any(k in b for k in ARM_BONES) for b in bbone])
    torso = bco[~is_arm]

    def width(pts, lo, hi):
        """Ширина по x в полосе «ниже подбородка» от lo до hi голов."""
        z0, z1 = chin - hi * head, chin - lo * head
        s = pts[(pts[:, 2] >= z0) & (pts[:, 2] <= z1)]
        return (s[:, 0].max() - s[:, 0].min()) / head if len(s) else float("nan")

    hips_band = [width(torso, lo, lo + 0.04) for lo in np.arange(2.2, 2.7, 0.02)]
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    knee = (arm.matrix_world @ arm.pose.bones["J_Bip_L_LowerLeg"].head).z
    # промежность — нижняя точка средней линии выше колена; с одеждой: кожу под шортами VRoid вырезает
    mid = allco[(np.abs(allco[:, 0]) < 0.004) & (allco[:, 2] > knee) & (allco[:, 2] < chin - head)]
    crotch = mid[:, 2].min() if len(mid) else float("nan")
    fingers = bco[is_arm][:, 2].min()
    got = {
        "рост, голов (с обувью)": (top - floor) / head,
        "шея, ширина": width(torso, 0.14, 0.18),
        "плечи по дельтам, ширина": width(bco, 0.47, 0.62),
        "таз, ширина": max(hips_band),
        "промежность ниже подбородка": (chin - crotch) / head,
        "колено ниже подбородка": (chin - knee) / head,
        "кончики пальцев ниже подбородка": (chin - fingers) / head,
        "пол ниже подбородка (с обувью)": (chin - floor) / head,
    }
    return got, {"top": top, "floor": floor, "chin": chin, "head": head}


def render_silhouette(meshes, side, path, box, textured=False):
    """Силуэт ортокамерой: анфас (камера спереди, −y) или профиль (лицом вправо, камера с −x).
    textured — с текстурами и студийным светом, для просмотра рядом с листом."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO" if textured else "FLAT"
    sc.display.shading.color_type = "TEXTURE" if textured else "SINGLE"
    sc.display.shading.single_color = (1.0, 1.0, 1.0)
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    h = box["top"] - box["floor"]
    sc.render.resolution_y = RES
    sc.render.resolution_x = RES
    cam = bpy.data.objects.get("ref_cam") or bpy.data.objects.new("ref_cam", bpy.data.cameras.new("ref_cam"))
    if cam.name not in sc.collection.objects:
        sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = h * 1.1
    zc = (box["top"] + box["floor"]) / 2
    if side:
        cam.location = (-10.0, 0.0, zc)
        cam.rotation_euler = (math.pi / 2, 0.0, -math.pi / 2)
    else:
        cam.location = (0.0, -10.0, zc)
        cam.rotation_euler = (math.pi / 2, 0.0, 0.0)
    sc.camera = cam
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return h * 1.1 / RES        # метров на пиксель рендера


def _read(path):
    import OpenImageIO as oiio
    buf = oiio.ImageBuf(path)
    return buf, np.asarray(buf.get_pixels(oiio.FLOAT))


def overlay(front_png, side_png, out_png):
    """Силуэт модели поверх листа: красная заливка и контур, выровнено по макушке и полу листа."""
    import OpenImageIO as oiio
    _, ref = _read(os.path.join(REF_DIR, REF_SHEET))
    ref = ref[..., :3].copy()
    r8 = ref * 255
    bg = (np.abs(r8[..., 0] - r8[..., 2]) < 14) & (r8[..., 0] > 170) & (r8[..., 0] < 220)
    hgt = REF_PX["floor"] - REF_PX["top"]
    for png, (x0, x1) in ((front_png, FRONT_X), (side_png, SIDE_X)):
        buf, px = _read(png)
        al = px[..., 3]
        ys, xs = np.where(al > 0.5)
        roi = oiio.ROI(int(xs.min()), int(xs.max()) + 1, int(ys.min()), int(ys.max()) + 1)
        crop = oiio.ImageBufAlgo.cut(buf, roi)
        w = max(1, round((roi.xend - roi.xbegin) * hgt / (roi.yend - roi.ybegin)))
        small = oiio.ImageBufAlgo.resize(crop, roi=oiio.ROI(0, w, 0, hgt, 0, 1, 0, 4))
        sil = np.asarray(small.get_pixels(oiio.FLOAT))[..., 3]
        if png == side_png:
            # профиль — по середине бедра: рамку раздувают волосы сзади и стопа
            row = int(hgt * SIDE_ROW)
            cols = np.where(~bg[REF_PX["top"] + row, x0:x1])[0]
            mc = np.where(sil[row] > 0.5)[0]
            left = int(round(x0 + (cols.min() + cols.max()) / 2 - (mc.min() + mc.max()) / 2))
        else:
            cols = np.where((~bg[REF_PX["top"]:REF_PX["floor"], x0:x1]).any(0))[0]
            left = int(round(x0 + (cols.min() + cols.max()) / 2 - w / 2))
        # контур: силуэт минус его сужение на пиксель
        inner = sil.copy()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            inner = np.minimum(inner, np.roll(np.roll(sil, dy, 0), dx, 1))
        edge = np.clip((sil - inner) * 3, 0, 1)
        k = np.maximum(sil * 0.35, edge)[..., None]
        red = np.array([0.85, 0.08, 0.08])
        y0 = REF_PX["top"]
        xa, xb = max(left, 0), min(left + w, ref.shape[1])
        sl = (slice(y0, y0 + hgt), slice(xa, xb))
        kk = k[:, xa - left:xb - left]
        ref[sl] = ref[sl] * (1 - kk) + red * kk
    out = ref[120:960, 60:780]
    ob = oiio.ImageBuf(oiio.ImageSpec(out.shape[1], out.shape[0], 3, oiio.UINT8))
    ob.set_pixels(oiio.ROI(), np.ascontiguousarray(out, dtype=np.float32))
    ob.write(out_png)


def side_by_side(front_png, side_png, out_png):
    """Лист и модель рядом, в одной высоте: анфас, модель анфас, профиль, модель в профиль."""
    import OpenImageIO as oiio
    _, ref = _read(os.path.join(REF_DIR, REF_SHEET))
    hgt = REF_PX["floor"] - REF_PX["top"]
    y0, y1 = REF_PX["top"] - 20, REF_PX["floor"] + 20
    bgc = np.array([190, 190, 198]) / 255.0
    cols = []
    for png, (x0, x1) in ((front_png, FRONT_X), (side_png, SIDE_X)):
        cols.append(ref[y0:y1, x0:x1, :3])
        buf, px = _read(png)
        ys, xs = np.where(px[..., 3] > 0.5)
        crop = oiio.ImageBufAlgo.cut(buf, oiio.ROI(int(xs.min()), int(xs.max()) + 1, int(ys.min()), int(ys.max()) + 1))
        w = max(1, round((xs.max() + 1 - xs.min()) * hgt / (ys.max() + 1 - ys.min())))
        m = np.asarray(oiio.ImageBufAlgo.resize(crop, roi=oiio.ROI(0, w, 0, hgt, 0, 1, 0, 4)).get_pixels(oiio.FLOAT))
        tile = np.ones((y1 - y0, w + 20, 3)) * bgc
        a = m[..., 3:4]
        tile[20:20 + hgt, 10:10 + w] = m[..., :3] * a + bgc * (1 - a)
        cols.append(tile)
    gap = np.ones((y1 - y0, 10, 3))
    out = np.concatenate(sum(([c, gap] for c in cols), [])[:-1], axis=1)
    ob = oiio.ImageBuf(oiio.ImageSpec(out.shape[1], out.shape[0], 3, oiio.UINT8))
    ob.set_pixels(oiio.ROI(), np.ascontiguousarray(out, dtype=np.float32))
    ob.write(out_png)


def reference_scene(meshes, box, path):
    """Файл для просмотра руками: модель и лист фоном за ней. Вид спереди (Numpad 1) — лист анфас,
    вид справа (Numpad 3) — профиль листа, отражённый под взгляд модели. Масштаб — по макушке и полу."""
    img = bpy.data.images.load(os.path.join(REF_DIR, REF_SHEET), check_existing=True)
    W, H = img.size
    mpp = (box["top"] - box["floor"]) / (REF_PX["floor"] - REF_PX["top"])     # метров на пиксель листа
    size = W * mpp
    ref = np.asarray(img.pixels[:]).reshape(H, W, 4)[::-1] * 255                # строки сверху вниз
    bg = (np.abs(ref[..., 0] - ref[..., 2]) < 14) & (ref[..., 0] > 170) & (ref[..., 0] < 220)
    allco = np.concatenate([world_verts(o)[0] for o in meshes])
    hip_z = box["top"] - SIDE_ROW * (box["top"] - box["floor"])
    band = allco[np.abs(allco[:, 2] - hip_z) < 0.01]
    model_y = (band[:, 1].min() + band[:, 1].max()) / 2 if len(band) else 0.0

    def ref_cx(x0, x1, row=None):
        if row is None:
            cols = np.where((~bg[REF_PX["top"]:REF_PX["floor"], x0:x1]).any(0))[0]
        else:
            cols = np.where(~bg[REF_PX["top"] + int(row * (REF_PX["floor"] - REF_PX["top"])), x0:x1])[0]
        return x0 + (cols.min() + cols.max()) / 2

    def empty(name, rot, mirror, u, target, depth_axis, depth):
        e = bpy.data.objects.new(name, None)
        bpy.context.scene.collection.objects.link(e)
        e.empty_display_type = "IMAGE"
        e.data = img
        e.empty_display_size = size
        e.rotation_euler = rot
        e.scale = (-1.0 if mirror else 1.0, 1.0, 1.0)
        e.use_empty_image_alpha = True
        e.color[3] = 0.6
        e.empty_image_side = "FRONT"
        bpy.context.view_layer.update()
        # точка листа (u, пол) ложится в target: в локальных координатах картинки центр — середина листа
        local = mathutils.Vector(((u / W - 0.5) * size, (0.5 - REF_PX["floor"] / H) * size * H / W, 0.0))
        e.location = mathutils.Vector(target) - (e.matrix_world @ local - e.location)
        loc = list(e.location)
        loc[depth_axis] = depth
        e.location = loc
        e.hide_select = True
        return e

    empty("ref_front", (math.pi / 2, 0.0, 0.0), False, ref_cx(*FRONT_X), (0.0, 0.0, box["floor"]), 1, 0.4)
    empty("ref_side", (math.pi / 2, 0.0, math.pi / 2), True, ref_cx(*SIDE_X, SIDE_ROW),
          (0.0, model_y, box["floor"]), 0, -0.4)
    bpy.ops.wm.save_as_mainfile(filepath=path)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("vrm")
    p.add_argument("--out", default="")
    p.add_argument("--blend", action="store_true", help="ещё и файл Blender: модель и лист фоном")
    a = p.parse_args(argv)
    out = a.out or os.path.join(os.path.dirname(os.path.abspath(a.vrm)), "ref_check")
    os.makedirs(out, exist_ok=True)
    stem = os.path.splitext(os.path.basename(a.vrm))[0]
    clear()
    _, meshes = load(a.vrm)
    got, box = measure(meshes)
    front, side = os.path.join(out, stem + "_front.png"), os.path.join(out, stem + "_side.png")
    render_silhouette(meshes, False, front, box)
    render_silhouette(meshes, True, side, box)
    overlay(front, side, os.path.join(out, stem + "_overlay.png"))
    render_silhouette(meshes, False, front, box, textured=True)
    render_silhouette(meshes, True, side, box, textured=True)
    side_by_side(front, side, os.path.join(out, stem + "_side_by_side.png"))
    for f in (front, side):
        os.remove(f)
    if a.blend:
        reference_scene(meshes, box, os.path.join(out, stem + "_compare.blend"))
    lines = [f"Модель: {os.path.basename(a.vrm)}",
             f"Рост (макушка с волосами — пол): {(box['top'] - box['floor']) * 100:.1f} см, на листе {REF_HEIGHT_CM:.0f} см с обувью",
             f"Голова (макушка — подбородок): {box['head'] * 100:.1f} см",
             "", f"{'мера, в головах':36} {'модель':>7} {'лист':>7} {'разница':>8}"]
    for k, want in REF.items():
        have = got[k]
        lines.append(f"{k:36} {have:7.2f} {want:7.2f} {(have - want) / want * 100:+7.0f}%")
    lines += ["", "Лист: обувь добавляет ~0,1 головы к росту и полу; кончики пальцев зависят от угла рук (ARMS_DOWN).",
              "Числа листа сняты по рисунку нейросети — ориентир, а не мерка: смотреть и на наложение."]
    text = "\n".join(lines)
    with open(os.path.join(out, stem + "_report.txt"), "w", encoding="utf-8") as f:
        f.write(text + "\n")
    print(text)


if __name__ == "__main__":
    main()
