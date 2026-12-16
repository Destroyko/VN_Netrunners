"""Поля вокруг островов развёртки у текстур VRoid: цвет острова продолжается за его край (16.12.2026).

VRoid красит всё вне островов цветом кожи. Носки нарисованы на текстуре тела, и полоска кожи в 3–5 px
от края острова при фильтрации текстуры (а издали — мип-уровнями) подмешивается в шов: на щиколотке
и вдоль голени носок перечёркнут светлой линией. Так же на любой одежде, нарисованной на коже.

Поле — PAD пикселей вокруг островов: каждый пиксель вне островов берёт средний цвет соседей, уже
заполненных, слой за слоем. Внутри островов текстура не меняется, прозрачность не трогается.
Правится копия в памяти, импортированная вместе с моделью; файл VRM остаётся как есть.

    import tex_pad
    tex_pad.apply(meshes)    # после импорта, до перевода материалов на cel
"""

import bpy
import numpy as np

PAD = 16      # пикселей поля: хватает до четвёртого мип-уровня (16 → 1 px)


def _images(mat):
    if mat is None or not mat.use_nodes:
        return []
    return [n.image for n in mat.node_tree.nodes if n.type == "TEX_IMAGE" and n.image is not None]


def _triangles(meshes):
    """Треугольники UV по картинкам: {картинка: [массив (n, 3, 2)]}."""
    out = {}
    for ob in meshes:
        me = ob.data
        if not me.uv_layers:
            continue
        me.calc_loop_triangles()
        uv = np.empty(len(me.loops) * 2, dtype=np.float32)
        me.uv_layers.active.data.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2)
        loops = np.empty(len(me.loop_triangles) * 3, dtype=np.int32)
        me.loop_triangles.foreach_get("loops", loops)
        mats = np.empty(len(me.loop_triangles), dtype=np.int32)
        me.loop_triangles.foreach_get("material_index", mats)
        tris = uv[loops].reshape(-1, 3, 2)
        for i, sl in enumerate(ob.material_slots):
            for img in _images(sl.material):
                out.setdefault(img, []).append(tris[mats == i])
    return out


def _mask(tris, w, h):
    """Пиксели, которых касаются острова (центр внутри треугольника, плюс кайма в 1 px)."""
    m = np.zeros((h, w), dtype=bool)
    p = tris * np.array([w, h], dtype=np.float32) - 0.5      # в координаты центров пикселей
    for a, b, c in p:
        x0, x1 = int(max(np.floor(min(a[0], b[0], c[0])), 0)), int(min(np.ceil(max(a[0], b[0], c[0])), w - 1))
        y0, y1 = int(max(np.floor(min(a[1], b[1], c[1])), 0)), int(min(np.ceil(max(a[1], b[1], c[1])), h - 1))
        if x1 < x0 or y1 < y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-12:
            continue
        l1 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / d
        l2 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / d
        e = 1e-4
        m[y0:y1 + 1, x0:x1 + 1] |= (l1 >= -e) & (l2 >= -e) & (1.0 - l1 - l2 >= -e)
    # кайма: пиксели на самом краю тоже читаются фильтром — их цвет оставляем свой
    g = m.copy()
    g[1:, :] |= m[:-1, :]
    g[:-1, :] |= m[1:, :]
    g[:, 1:] |= m[:, :-1]
    g[:, :-1] |= m[:, 1:]
    return g


def _dilate(rgb, known, steps):
    """Слой за слоем: незаполненный пиксель с заполненными соседями берёт их средний цвет. Считается только
    фронт — пиксели у края заполненного; маски сдвигаются целиком, это дёшево."""
    h, w = known.shape
    flat = rgb.reshape(-1, rgb.shape[-1])
    for _ in range(steps):
        near = np.zeros_like(known)
        near[1:, :] |= known[:-1, :]
        near[:-1, :] |= known[1:, :]
        near[:, 1:] |= known[:, :-1]
        near[:, :-1] |= known[:, 1:]
        front = near & ~known
        ys, xs = np.nonzero(front)
        if not len(ys):
            break
        acc = np.zeros((len(ys), flat.shape[1]), dtype=np.float32)
        cnt = np.zeros(len(ys), dtype=np.float32)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            ny, nx = ys + dy, xs + dx
            ok = (ny >= 0) & (ny < h) & (nx >= 0) & (nx < w)
            ok[ok] &= known[ny[ok], nx[ok]]
            acc[ok] += flat[ny[ok] * w + nx[ok]]
            cnt[ok] += 1.0
        flat[ys * w + xs] = acc / cnt[:, None]
        known = known | front
    return rgb


def apply(meshes, pad=PAD):
    """Поля вокруг островов у всех картинок материалов этих сеток. Возвращает имена правленых картинок."""
    done = []
    for img, parts in _triangles([o for o in meshes if o.type == "MESH"]).items():
        w, h = img.size
        # цветные текстуры; нормали и служебные заглушки VRM (8×8) не трогаем
        if w < 64 or h < 64 or img.colorspace_settings.name != "sRGB":
            continue
        tris = np.concatenate(parts)
        if not len(tris):
            continue
        px = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        px = px.reshape(h, w, 4)
        known = _mask(tris, w, h)
        px[..., :3] = _dilate(px[..., :3].copy(), known, pad)
        img.pixels.foreach_set(px.ravel())
        img.update()
        done.append(img.name)
    return done
