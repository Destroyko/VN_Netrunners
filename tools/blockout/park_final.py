"""Кадр парка с обводкой и мягким светом, как у комнат (docs/art/blender-scenes.md), но своим способом.

    blender.exe -b --factory-startup --python tools\\blockout\\park_final.py -- --phase day [--res 1920,1080 --samples 64]

Комнатный гибрид сюда не подходит: Line Art обвёл бы каждый лист, а свет комнаты держится на отражениях от стен.
Здесь к кадру EEVEE (`park_scene.py`) добавляются два прохода:
  свет   — Cycles, сцена из белого матового под ровным небом: где небо закрыто (под скамейкой, в глубине куста,
           под кронами), там мягкая тень;
  линии  — по проходу глубины, нормалей и номеров предметов, всегда 3840×2160: у зелени только общий силуэт,
           у твёрдых предметов ещё и сгибы. Цвет линии — потемневший цвет края, вдали линия тает вместе с дымкой.
"""
import argparse
import os
import sys

import bpy
import numpy as np
import OpenImageIO as oiio

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import park_scene as S  # noqa: E402

LINES = (3840, 2160)
FOLIAGE, HARD, GROUND, GLOW = 1, 2, 3, 4
HARD_NAMES = ("park_bench", "park_bin", "park_lamp", "park_curb", "park_edge", "park_tree_trunk", "park_low_fence")
GROUND_NAMES = ("park_path", "park_side", "park_lawn")


def read(path):
    i = oiio.ImageInput.open(path)
    x = i.read_image(oiio.FLOAT)
    i.close()
    return x


def flat_material(name, build):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(build(nt), out.inputs["Surface"])
    return m


def id_shader(nt):
    """R — глубина, G — вид предмета, B — случайный номер."""
    cam, info = nt.nodes.new("ShaderNodeCameraData"), nt.nodes.new("ShaderNodeObjectInfo")
    xyz, em = nt.nodes.new("ShaderNodeCombineXYZ"), nt.nodes.new("ShaderNodeEmission")
    nt.links.new(cam.outputs["View Z Depth"], xyz.inputs[0])
    nt.links.new(info.outputs["Object Index"], xyz.inputs[1])
    nt.links.new(info.outputs["Random"], xyz.inputs[2])
    nt.links.new(xyz.outputs[0], em.inputs[0])
    return em.outputs[0]


def normal_shader(nt):
    geo, em = nt.nodes.new("ShaderNodeNewGeometry"), nt.nodes.new("ShaderNodeEmission")
    move = nt.nodes.new("ShaderNodeVectorMath")              # излучение не бывает отрицательным
    move.operation, move.inputs[1].default_value = "ADD", (1, 1, 1)
    nt.links.new(geo.outputs["Normal"], move.inputs[0])
    nt.links.new(move.outputs[0], em.inputs[0])
    return em.outputs[0]


def white_shader(nt):
    d = nt.nodes.new("ShaderNodeBsdfDiffuse")
    d.inputs[0].default_value = (0.5, 0.5, 0.5, 1)
    return d.outputs[0]


def passes(sc, out, samples, lit):
    """Кадр и проходы в папку `out`. Сцена после этого испорчена — не сохранять."""
    img, vl = sc.render.image_settings, bpy.context.view_layer
    size = sc.render.resolution_x, sc.render.resolution_y

    def shot(name):
        sc.render.filepath = os.path.join(out, name)
        bpy.ops.render.render(write_still=True)
    shot("frame.png")

    for o in sc.objects:
        if o.name.startswith("park_halo"):
            o.hide_render = True
        o.pass_index = GLOW if o.name.startswith("park_lamp_glass") and lit else GROUND if o.name.startswith(GROUND_NAMES) else HARD if o.name.startswith(HARD_NAMES) else FOLIAGE
    sc.compositing_node_group = None
    img.file_format, img.color_depth, img.color_mode = "OPEN_EXR", "32", "RGBA"
    sc.render.film_transparent = True
    keep = sc.render.filter_size
    sc.render.resolution_x, sc.render.resolution_y = LINES
    sc.eevee.taa_render_samples, sc.render.filter_size = 1, 0.0
    vl.material_override = flat_material("pass_id", id_shader)
    shot("id.exr")
    vl.material_override = flat_material("pass_normal", normal_shader)
    shot("normal.exr")

    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.filter_size = keep
    vl.material_override = flat_material("pass_white", white_shader)
    for o in sc.objects:
        if o.type == "LIGHT":
            o.hide_render = True
    w = bpy.data.worlds.new("pass_sky")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
    sc.world = w
    sc.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "CUDA"):                           # нет видеокарты — считает процессор
        try:
            prefs.compute_device_type = kind
        except TypeError:
            continue
        prefs.get_devices()
        for d in prefs.devices:
            d.use = d.type == kind
        if any(d.use for d in prefs.devices):
            sc.cycles.device = "GPU"
            break
    sc.cycles.samples, sc.cycles.use_denoising, sc.cycles.max_bounces = samples, True, 3
    shot("sky.exr")


def ink(out):
    """Сила линии 0…1 в размере LINES."""
    ident, norm = read(os.path.join(out, "id.exr")), read(os.path.join(out, "normal.exr"))[..., :3] - 1.0
    solid = ident[..., 3] > 0.5
    depth = np.where(solid, ident[..., 0], 1e4)
    kind = np.where(solid, np.rint(ident[..., 1]), 0)
    num = ident[..., 2]
    edge = np.zeros(depth.shape, np.float32)
    for dy, dx in ((0, 1), (1, 0), (1, 1), (1, -1)):
        def at(x):
            return np.roll(x, (-dy, -dx), (0, 1))
        d2, k2 = at(depth), at(kind)
        near = np.minimum(depth, d2)
        jump = np.abs(depth - d2) / near
        front = np.where(depth <= d2, kind, k2)
        other = (num != at(num)) | (kind != k2)
        green = (front == FOLIAGE) & other & (jump > 0.12)
        hard = ((front == HARD) | (front == GLOW)) & (jump > 0.03)
        bend = (kind == HARD) & (k2 == HARD) & ((norm * at(norm)).sum(axis=2) < 0.6) & (near < 14)
        # предмет стоит на земле: скачка глубины нет, но граница видна
        foot = other & ((kind == HARD) != (k2 == HARD)) & (near < 25)
        # 1 вблизи, тает к дальнему лесу
        fade = np.clip(1.15 - near / 38.0, 0.0, 1.0)
        fade = np.where(green, fade * 0.75, np.where(bend & ~hard, fade * 0.55, fade))
        e = np.where(green | hard | bend | foot, fade, 0.0)
        edge = np.maximum(edge, np.maximum(e, np.roll(e, (dy, dx), (0, 1))))
    edge[:2], edge[-2:], edge[:, :2], edge[:, -2:] = 0, 0, 0, 0
    wide = edge.copy()                                       # ещё пиксель толщины: в 1080p линия около полутора
    for dy, dx in ((0, 1), (1, 0)):
        wide = np.maximum(wide, np.roll(edge, (dy, dx), (0, 1)))
    return wide


def compose(out, result, soft, dark, alpha):
    img = read(os.path.join(out, "frame.png"))[..., :3]
    h, w = img.shape[:2]
    lin = np.where(img <= 0.04045, img / 12.92, ((img + 0.055) / 1.055) ** 2.4)
    sky = read(os.path.join(out, "sky.exr"))
    seen = np.clip(sky[..., :3].mean(axis=2) / 0.5, 0, 1)[..., None]
    solid = sky[..., 3:4]
    shade = np.array([0.30, 0.34, 0.50], np.float32)         # тень холодная, как у комнат
    f = LINES[1] // h
    ident = read(os.path.join(out, "id.exr"))
    far = ident[f // 2::f, f // 2::f, :1]
    glow = (np.rint(ident[..., 1:2]) == GLOW).reshape(h, f, w, f, 1).mean(axis=(1, 3))     # горящий плафон тени не знает
    air = np.exp(-np.maximum(far - S.HAZE_FROM, 0) / 22.0)   # дымка лежит поверх тени: вдали тень тает
    k = soft * solid * (1 - seen) * air * (1 - glow)
    lin = lin * (1 - k * (1 - shade))
    img = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.maximum(lin, 1e-8) ** (1 / 2.4) - 0.055)

    line = ink(out)
    m = line.reshape(h, f, w, f).mean(axis=(1, 3))[..., None] * alpha
    src, low = img.copy(), img.mean(axis=2)                  # цвет линии — от тёмной стороны края
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            s = np.roll(img, (dy, dx), (0, 1))
            l = s.mean(axis=2)
            src[l < low], low = s[l < low], np.minimum(low, l)
    color = src * dark
    img = np.clip(img * (1 - m) + color * m, 0, 1)
    o = oiio.ImageOutput.create(result)
    o.open(result, oiio.ImageSpec(w, h, 3, oiio.UINT8))
    o.write_image(img.astype(np.float32))
    o.close()


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--phase", choices=list(S.PHASES), default="day")
    p.add_argument("--res", default="960,540")
    p.add_argument("--samples", type=int, default=32)
    p.add_argument("--sky-samples", type=int, default=256)
    p.add_argument("--dir", default="", help="папка проходов")
    p.add_argument("--out", default="")
    p.add_argument("--comp", action="store_true", help="только сборка по готовым проходам")
    p.add_argument("--soft", type=float, default=0.62)
    p.add_argument("--dark", type=float, default=0.38)
    p.add_argument("--alpha", type=float, default=0.8)
    a = p.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    out = os.path.abspath(a.dir or "tools/out/park/final_%s" % a.phase)
    os.makedirs(out, exist_ok=True)
    if not a.comp:
        S.B.reset()
        sc = bpy.context.scene
        S.build(a.phase)
        sc.render.resolution_x, sc.render.resolution_y = map(int, a.res.split(","))
        sc.eevee.taa_render_samples = a.samples
        sc.eevee.shadow_pool_size = "1024"
        S.grade(sc, S.PHASES[a.phase].get("saturation", 1.0))
        passes(sc, out, a.sky_samples, S.PHASES[a.phase]["lamps"] > 0)
    compose(out, os.path.abspath(a.out or "tools/out/park/ink_%s.png" % a.phase), a.soft, a.dark, a.alpha)


if __name__ == "__main__":
    main()
