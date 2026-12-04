"""Плакаты: приведение картинок к палитре игры и сборка blend-ассетов для сцен.

    & "...blender.exe" -b --python tools\\art\\posters.py -- [--colors 8] [--long 1500] [--size 0.6] [--blur 0] [--margin 0.04] [--frame 0.012] [--sat 0.75] [--mix 0.12] [--wall graphite] [--paper cream] [--ramp a,b,c] [--only <часть имени>]

Берёт картинки из `assets/_source/posters/` (png, jpg), для каждой:
1. уменьшает до `--long` пикселей по длинной стороне, слегка сглаживает мелкий шум;
2. сводит к `--colors` цветам (k-means в пространстве Oklab) и заменяет каждый ближайшим цветом **палитры игры**
   (`tools/blockout/palette.py`, 59 цветов): плакат получает плоские заливки в стиле комнат;
3. пишет `assets/_source/posters/palettized/<имя>.png` и `assets/_source/posters/poster_<имя>.blend` — ассет:
   плоскость нужных пропорций (длинная сторона `--size` метров, стоит лицом к -Y), материал с картинкой, освещаемый
   тем же cel-шейдером `VN_Light`, что и мебель комнат (ночью темнеет вместе с комнатой). Картинка упакована в
   blend, поэтому его можно подключать (Append) в любую сцену. Объект и материал помечены как ассеты.

Фотографии с градиентами нужно больше цветов (`--colors 14`), плоским рисункам хватает 6–8; `--only` обрабатывает один файл.
`--blur` — замыленность в пикселях (радиус гауссова размытия при длинной стороне 1500): на сцене плакат занимает 200–300 px,
0 — без размытия (по умолчанию с 04.12.2026: размытый плакат рядом с чёткими моделями выглядел растянутой
картинкой низкого разрешения), 6–10 — мягко, 14 и больше — сильно.
Фотографии с градиентами нужно больше цветов (`--colors 14`), плоским рисункам хватает 6–8; `--only` обрабатывает один файл,
`--out <папка>` — пробный прогон: только обработанные картинки в папку, ассеты не трогаются.
`--ramp a,b,c` — перекраска до палитры: уровни яркости картинки раскладываются по шкале цветов палитры от тёмного к
светлому (рисунок тот же, оттенок другой); применяется к одному плакату вместе с `--only`.
Вид на стене (решено 29.11.2026): `--sat` — насыщенность (1 — как есть), `--mix` — доля цвета стены `--wall` (имя цвета палитры),
которой плакат смешивается с комнатой: чёрное становится графитовым, белое кремовым; `--margin` — кремовое поле по краю
(доля короткой стороны, 0 — без поля), `--paper` — цвет поля (имя цвета палитры, по умолчанию кремовый); `--frame` — ширина графитовой рамки в метрах (0 — без рамки и без тени). Рамка с толщиной и
мягкая тень под ней входят в ассет.
Исходники не меняются. Лицензии фото — `docs/art/licenses.md`. Запускается во встроенном Python Blender (там есть numpy).
"""

import os
import sys

import bpy
import bmesh
import numpy as np

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.append(os.path.join(ROOT, "tools", "blockout"))
import cel_shader as C  # noqa: E402
import palette as P  # noqa: E402

SRC = os.path.join(ROOT, "assets", "_source", "posters")
OUT = os.path.join(SRC, "palettized")


# ---------- цвет ---------------------------------------------------------------------

def srgb_to_oklab(rgb):
    """rgb в долях 0..1 (sRGB, форма (..., 3)) → Oklab."""
    c = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    m1 = np.array([[0.4122214708, 0.5363325363, 0.0514459929],
                   [0.2119034982, 0.6806995451, 0.1073969566],
                   [0.0883024619, 0.2817188376, 0.6299787005]])
    lms = np.cbrt(c @ m1.T)
    m2 = np.array([[0.2104542553, 0.7936177850, -0.0040720468],
                   [1.9779984951, -2.4285922050, 0.4505937099],
                   [0.0259040371, 0.7827717662, -0.8086757660]])
    return lms @ m2.T


def palette_arrays():
    names = list(P.COLORS.keys())
    rgb = np.array([[int(P.COLORS[n][i:i + 2], 16) / 255.0 for i in (1, 3, 5)] for n in names])
    return names, rgb, srgb_to_oklab(rgb)


def nearest(points, centres):
    """Индекс ближайшего центра для каждой точки (порциями, чтобы не раздувать память)."""
    out = np.empty(len(points), dtype=np.int32)
    step = 400000
    for i in range(0, len(points), step):
        chunk = points[i:i + step]
        d = ((chunk[:, None, :] - centres[None, :, :]) ** 2).sum(axis=2)
        out[i:i + step] = d.argmin(axis=1)
    return out


def kmeans(points, k, iterations=12, seed=7):
    """k-means с выбором начальных центров «самой дальней точкой»: редкие яркие цвета не теряются."""
    rng = np.random.default_rng(seed)
    sample = points[rng.choice(len(points), size=min(30000, len(points)), replace=False)]
    centres = [sample[rng.integers(len(sample))]]
    for _ in range(k - 1):
        d = np.min(((sample[:, None, :] - np.array(centres)[None, :, :]) ** 2).sum(axis=2), axis=1)
        centres.append(sample[d.argmax()])
    centres = np.array(centres)
    for _ in range(iterations):
        labels = nearest(sample, centres)
        for j in range(k):
            members = sample[labels == j]
            if len(members):
                centres[j] = members.mean(axis=0)
    return centres


# ---------- картинка -----------------------------------------------------------------

def load_raw(path, long_side):
    """Картинка как есть, значения 0..1 без пересчёта цветового пространства, уменьшенная."""
    img = bpy.data.images.load(path)
    img.colorspace_settings.name = "Non-Color"
    w, h = img.size
    if max(w, h) > long_side:
        k = long_side / float(max(w, h))
        img.scale(max(1, int(w * k)), max(1, int(h * k)))
        w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    bpy.data.images.remove(img)
    return px.reshape(h, w, 4), w, h


def smooth(rgb):
    """Лёгкое сглаживание 3×3: убирает зерно, из-за которого заливки были бы в крапинку."""
    p = np.pad(rgb, ((1, 1), (1, 1), (0, 0)), mode="edge")
    out = np.zeros_like(rgb)
    for dy in range(3):
        for dx in range(3):
            out += p[dy:dy + rgb.shape[0], dx:dx + rgb.shape[1]]
    return out / 9.0


def blur(pixels, radius):
    """Гауссово размытие цвета (альфа не трогается), радиус в пикселях; границы заливок смягчаются."""
    if radius <= 0:
        return pixels
    sigma = float(radius) / 2.0
    half = int(np.ceil(sigma * 3))
    k = np.exp(-(np.arange(-half, half + 1) ** 2) / (2 * sigma * sigma))
    k /= k.sum()
    rgb = pixels[:, :, :3]
    for axis in (0, 1):
        pad = [(0, 0)] * 3
        pad[axis] = (half, half)
        p = np.pad(rgb, pad, mode="edge")
        out = np.zeros_like(rgb)
        for i, w in enumerate(k):
            sl = [slice(None)] * 3
            sl[axis] = slice(i, i + rgb.shape[axis])
            out += w * p[tuple(sl)]
        rgb = out
    return np.concatenate([rgb, pixels[:, :, 3:4]], axis=2).astype(np.float32)


def palettize(rgba, colors):
    h, w, _ = rgba.shape
    rgb = smooth(rgba[:, :, :3])
    lab = srgb_to_oklab(rgb.reshape(-1, 3))
    names, pal_rgb, pal_lab = palette_arrays()
    centres = kmeans(lab, colors)
    chosen = sorted(set(int(i) for i in nearest(centres, pal_lab)))
    chosen_lab = pal_lab[chosen]
    index = nearest(lab, chosen_lab)
    out = pal_rgb[np.array(chosen)[index]].reshape(h, w, 3)
    result = np.concatenate([out, rgba[:, :, 3:4]], axis=2).astype(np.float32)
    return result, [names[i] for i in chosen]


def ramp(rgba, stops):
    """Перекраска по яркости: каждый уровень яркости получает ближайший цвет шкалы (без смеси соседних).

    Рисунок и тона остаются, меняется только оттенок (коричневый плакат становится сине-серым). Яркость
    растягивается на всю шкалу: самый тёмный видимый пиксель — первый цвет, самый светлый — последний.
    Цвет шкалы берётся целиком: смесь двух соседних цветов палитра сводила к чужому цвету (сине-серое
    превращалось в зеленоватое). Плоскому рисунку на N уровней яркости нужна шкала из N цветов."""
    rgb = rgba[:, :, :3]
    lum = (rgb * np.array([0.2126, 0.7152, 0.0722])).sum(axis=2)
    seen = lum[rgba[:, :, 3] > 0.5]                 # прозрачные пиксели по краю — чёрные, их не считаем
    lo, hi = (float(seen.min()), float(seen.max())) if seen.size else (0.0, 1.0)
    t = np.clip((lum - lo) / max(hi - lo, 1e-6), 0.0, 1.0) * (len(stops) - 1)
    out = np.array(stops)[np.rint(t).astype(int)]
    return np.concatenate([out, rgba[:, :, 3:4]], axis=2).astype(np.float32)


def tone(pixels, sat, mix, wall_rgb):
    """Приглушает плакат под комнату: насыщенность ниже и подмешивание цвета стены."""
    rgb = pixels[:, :, :3]
    lum = (rgb * np.array([0.2126, 0.7152, 0.0722])).sum(axis=2, keepdims=True)
    rgb = lum + (rgb - lum) * sat
    rgb = rgb * (1.0 - mix) + np.array(wall_rgb) * mix
    return np.concatenate([np.clip(rgb, 0.0, 1.0), pixels[:, :, 3:4]], axis=2).astype(np.float32)


def add_margin(pixels, frac, paper_rgb):
    """Кремовое поле по краю, как у печатного плаката; картинка с прозрачностью ложится на бумагу."""
    h, w, _ = pixels.shape
    m = int(round(min(w, h) * frac))
    if m <= 0:
        return pixels
    out = np.empty((h + 2 * m, w + 2 * m, 4), dtype=np.float32)
    out[:, :, :3] = np.array(paper_rgb)
    out[:, :, 3] = 1.0
    a = pixels[:, :, 3:4]
    out[m:m + h, m:m + w, :3] = pixels[:, :, :3] * a + np.array(paper_rgb) * (1.0 - a)
    return out


def shadow_pixels(pw, ph, sh):
    """Мягкая тень: чёрный цвет, альфа — размытый прямоугольник плаката в плоскости (pw+2sh)×(ph+2sh) м."""
    long_side = 192.0
    k = long_side / max(pw + 2 * sh, ph + 2 * sh)
    w, h = int(round((pw + 2 * sh) * k)), int(round((ph + 2 * sh) * k))
    alpha = np.zeros((h, w, 3), dtype=np.float32)
    m = int(round(sh * k))
    alpha[m:h - m, m:w - m] = 1.0
    alpha = blur(np.concatenate([alpha, np.ones((h, w, 1), dtype=np.float32)], axis=2), sh * k * 0.7)[:, :, :1]
    out = np.zeros((h, w, 4), dtype=np.float32)
    out[:, :, 3:4] = alpha
    return out


def save_png(pixels, path):
    h, w, _ = pixels.shape
    img = bpy.data.images.new("pz_out", w, h, alpha=True)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(pixels.reshape(-1))
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


# ---------- ассет --------------------------------------------------------------------

def poster_material(name, img, has_alpha):
    mat = bpy.data.materials.new("poster_" + name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Linear"
    tex.location = (-600, 100)
    dif = nt.nodes.new("ShaderNodeBsdfDiffuse")
    dif.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    dif.location = (-600, -150)
    s2rgb = nt.nodes.new("ShaderNodeShaderToRGB")
    s2rgb.location = (-380, -150)
    nt.links.new(dif.outputs[0], s2rgb.inputs[0])
    group = nt.nodes.new("ShaderNodeGroup")
    group.node_tree = C.light_group()
    group.location = (-120, 0)
    nt.links.new(tex.outputs["Color"], group.inputs["Tone"])
    nt.links.new(s2rgb.outputs[0], group.inputs["Light"])
    em = nt.nodes.new("ShaderNodeEmission")
    em.location = (120, 0)
    nt.links.new(group.outputs["Color"], em.inputs["Color"])
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (560, 0)
    if has_alpha:
        tr = nt.nodes.new("ShaderNodeBsdfTransparent")
        mix = nt.nodes.new("ShaderNodeMixShader")
        mix.location = (340, 0)
        nt.links.new(tex.outputs["Alpha"], mix.inputs[0])
        nt.links.new(tr.outputs[0], mix.inputs[1])
        nt.links.new(em.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs["Surface"])
    else:
        nt.links.new(em.outputs[0], out.inputs["Surface"])
    return mat


def shadow_material(name, png_path):
    img = bpy.data.images.load(png_path)
    img.name = "poster_shadow_" + name
    img.colorspace_settings.name = "Non-Color"
    img.pack()
    mat = bpy.data.materials.new("poster_shadow_" + name)
    mat.use_nodes = True
    mat.surface_render_method = "BLENDED"
    nt = mat.node_tree
    nt.nodes.clear()
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    strength = nt.nodes.new("ShaderNodeMath")
    strength.operation = "MULTIPLY"
    strength.inputs[1].default_value = 0.5
    nt.links.new(tex.outputs["Alpha"], strength.inputs[0])
    dark = nt.nodes.new("ShaderNodeEmission")
    dark.inputs["Color"].default_value = (0.0, 0.0, 0.0, 1.0)
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(strength.outputs[0], mix.inputs[0])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(dark.outputs[0], mix.inputs[2])
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    return mat


def frame_material():
    mat = bpy.data.materials.new("poster_frame")
    mat.use_nodes = True
    light = C.build(mat.node_tree, P.srgb(P.COLORS["graphite"]), kind="plastic")
    C.surface(mat, "plastic")
    mat.diffuse_color = (*light, 1.0)
    return mat


def quad(bm, x0, x1, z0, z1, y, flip, uv_layer, material_index):
    """Плоский прямоугольник в плоскости XZ на глубине y, UV на всю площадь."""
    vs = [bm.verts.new((x0, y, z0)), bm.verts.new((x1, y, z0)), bm.verts.new((x1, y, z1)), bm.verts.new((x0, y, z1))]
    face = bm.faces.new(vs)
    for loop, co in zip(face.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
        loop[uv_layer].uv = co
    face.material_index = material_index
    return face


def box(bm, x0, x1, y0, y1, z0, z1, material_index):
    """Параллелепипед рамки: y0 — задняя грань (к стене), y1 — передняя (к зрителю, -Y)."""
    cube = bmesh.ops.create_cube(bm, size=1.0)
    for v in cube["verts"]:
        v.co.x = x0 + (v.co.x + 0.5) * (x1 - x0)
        v.co.y = y0 + (v.co.y + 0.5) * (y1 - y0)
        v.co.z = z0 + (v.co.z + 0.5) * (z1 - z0)
    for f in set(f for v in cube["verts"] for f in v.link_faces):
        f.material_index = material_index


def build_asset(name, png_path, w, h, size, has_alpha, blend_path, frame_w, shadow_path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    img = bpy.data.images.load(png_path)
    img.name = "poster_" + name
    img.colorspace_settings.name = "sRGB"
    img.pack()
    mats = [poster_material(name, img, has_alpha)]
    if frame_w > 0:
        mats.append(frame_material())
        mats.append(shadow_material(name, shadow_path))

    # бумага: длинная сторона `size` метров, лицом к -Y (как стены комнаты героя), начало в центре
    long_side = float(max(w, h))
    pw, ph = size * w / long_side, size * h / long_side
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    quad(bm, -pw / 2, pw / 2, -ph / 2, ph / 2, -0.0015, False, uv, 0)
    if frame_w > 0:
        fw, depth = frame_w, 0.014
        ox, oz = pw / 2 + fw, ph / 2 + fw
        # рамка снаружи бумаги: четыре планки, передняя грань перед бумагой на 1 см
        box(bm, -ox, ox, 0.001, -depth, oz - fw, oz, 1)
        box(bm, -ox, ox, 0.001, -depth, -oz, -oz + fw, 1)
        box(bm, -ox, -ox + fw, 0.001, -depth, -oz + fw, oz - fw, 1)
        box(bm, ox - fw, ox, 0.001, -depth, -oz + fw, oz - fw, 1)
        # тень позади рамки, чуть ниже: плоскость больше рамки на 3 см
        sh = 0.03
        quad(bm, -ox - sh, ox + sh, -oz - sh - 0.008, oz + sh - 0.008, 0.0025, False, uv, 2)
    mesh = bpy.data.meshes.new("poster_" + name)
    bm.to_mesh(mesh)
    bm.free()
    for m in mats:
        mesh.materials.append(m)
    ob = bpy.data.objects.new("poster_" + name, mesh)
    bpy.context.scene.collection.objects.link(ob)
    ob.visible_shadow = False
    ob["poster_size_m"] = (round(pw + 2 * frame_w, 3), round(ph + 2 * frame_w, 3))
    ob.asset_mark()
    mats[0].asset_mark()
    bpy.ops.wm.save_as_mainfile(filepath=blend_path, compress=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

    def opt(flag, default, cast=float):
        return cast(argv[argv.index(flag) + 1]) if flag in argv else default

    colors = int(opt("--colors", 8, int))
    long_side = int(opt("--long", 1500, int))
    size = opt("--size", 0.6)
    only = opt("--only", "", str)
    blur_px = opt("--blur", 0.0)
    margin = opt("--margin", 0.04)
    frame_w = opt("--frame", 0.012)
    sat = opt("--sat", 0.75)
    mix = opt("--mix", 0.12)
    wall = opt("--wall", "graphite", str)
    out_dir = opt("--out", "", str)
    ramp_names = [n for n in opt("--ramp", "", str).split(",") if n]
    hexrgb = lambda hx: [int(hx[i:i + 2], 16) / 255.0 for i in (1, 3, 5)]
    paper = opt("--paper", "cream", str)
    wall_rgb, paper_rgb = hexrgb(P.COLORS[wall]), hexrgb(P.COLORS[paper])
    os.makedirs(out_dir if out_dir else OUT, exist_ok=True)
    files = sorted(f for f in os.listdir(SRC) if f.lower().endswith((".png", ".jpg", ".jpeg")) and only in f)
    report = []
    for f in files:
        name = os.path.splitext(f)[0].replace("-unsplash", "").replace("-", "_")
        rgba, w, h = load_raw(os.path.join(SRC, f), long_side)
        has_alpha = bool(rgba[:, :, 3].min() < 0.98)
        if ramp_names:
            rgba = ramp(rgba, [hexrgb(P.COLORS[n]) for n in ramp_names])
        pixels, used = palettize(rgba, colors)
        pixels = tone(pixels, sat, mix, wall_rgb)
        pixels = blur(pixels, blur_px)
        if margin > 0:
            pixels = add_margin(pixels, margin, paper_rgb)
            has_alpha = False
        h, w = pixels.shape[:2]
        png = os.path.join(out_dir if out_dir else OUT, name + ".png")
        save_png(pixels, png)
        shadow_png = os.path.join(out_dir if out_dir else OUT, name + "_shadow.png")
        long_px = float(max(w, h))
        if frame_w > 0:
            save_png(shadow_pixels(size * w / long_px + 2 * frame_w, size * h / long_px + 2 * frame_w, 0.03), shadow_png)
        report.append((f, name, w, h, has_alpha, used))
        if out_dir:        # пробный прогон: только картинки, ассеты не трогаем
            continue
        blend = os.path.join(SRC, "poster_%s.blend" % name)
        build_asset(name, png, w, h, size, has_alpha, blend, frame_w, shadow_png)
        print("[posters] %s -> %s (%dx%d, цветов палитры: %d): %s" % (f, name, w, h, len(used), ", ".join(used)))
    print("[posters] готово: %d" % len(report))


if __name__ == "__main__":
    main()
