"""Плакаты: приведение картинок к палитре игры и сборка blend-ассетов для сцен.

    & "...blender.exe" -b --python tools\\art\\posters.py -- [--colors 8] [--long 1500] [--size 0.6] [--blur 8] [--only <часть имени>]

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
и мелкая детализация бросается в глаза на фоне упрощённой мебели; 0 — без размытия, 6–10 — мягко, 14 и больше — сильно.
Фотографии с градиентами нужно больше цветов (`--colors 14`), плоским рисункам хватает 6–8; `--only` обрабатывает один файл,
`--out <папка>` — пробный прогон: только обработанные картинки в папку, ассеты не трогаются.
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

def build_asset(name, png_path, w, h, size, has_alpha, blend_path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    img = bpy.data.images.load(png_path)
    img.name = "poster_" + name
    img.colorspace_settings.name = "sRGB"
    img.pack()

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

    # плоскость: длинная сторона `size` метров, лицом к -Y (как стены комнаты героя), начало в центре
    long_side = float(max(w, h))
    pw, ph = size * w / long_side, size * h / long_side
    bm = bmesh.new()
    verts = [bm.verts.new((x, 0.0, z)) for x, z in ((-pw / 2, -ph / 2), (pw / 2, -ph / 2), (pw / 2, ph / 2), (-pw / 2, ph / 2))]
    face = bm.faces.new(verts)
    uv = bm.loops.layers.uv.new("UVMap")
    for loop, co in zip(face.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
        loop[uv].uv = co
    mesh = bpy.data.meshes.new("poster_" + name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    ob = bpy.data.objects.new("poster_" + name, mesh)
    bpy.context.scene.collection.objects.link(ob)
    ob.visible_shadow = False
    ob["poster_size_m"] = (round(pw, 3), round(ph, 3))
    ob.asset_mark()
    mat.asset_mark()
    bpy.ops.wm.save_as_mainfile(filepath=blend_path, compress=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    colors = int(argv[argv.index("--colors") + 1]) if "--colors" in argv else 8
    long_side = int(argv[argv.index("--long") + 1]) if "--long" in argv else 1500
    size = float(argv[argv.index("--size") + 1]) if "--size" in argv else 0.6
    only = argv[argv.index("--only") + 1] if "--only" in argv else ""
    blur_px = float(argv[argv.index("--blur") + 1]) if "--blur" in argv else 8.0
    out_dir = argv[argv.index("--out") + 1] if "--out" in argv else ""
    os.makedirs(out_dir if out_dir else OUT, exist_ok=True)
    files = sorted(f for f in os.listdir(SRC) if f.lower().endswith((".png", ".jpg", ".jpeg")) and only in f)
    report = []
    for f in files:
        name = os.path.splitext(f)[0].replace("-unsplash", "").replace("-", "_")
        rgba, w, h = load_raw(os.path.join(SRC, f), long_side)
        has_alpha = bool(rgba[:, :, 3].min() < 0.98)
        pixels, used = palettize(rgba, colors)
        pixels = blur(pixels, blur_px)
        png = os.path.join(out_dir if out_dir else OUT, name + ".png")
        save_png(pixels, png)
        if out_dir:        # пробный прогон: только картинка, ассеты не трогаем
            report.append((f, name, w, h, has_alpha, used))
            continue
        blend = os.path.join(SRC, "poster_%s.blend" % name)
        build_asset(name, png, w, h, size, has_alpha, blend)
        report.append((f, name, w, h, has_alpha, used))
        print("[posters] %s -> %s (%dx%d, цветов палитры: %d): %s" % (f, name, w, h, len(used), ", ".join(used)))
    print("[posters] готово: %d" % len(report))


if __name__ == "__main__":
    main()
