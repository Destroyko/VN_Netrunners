"""Складки одежды Джейн в кадре комнаты — поправка под позу кадра (как sprite_cloth у спрайтов).

Способ взят у sprite_cloth (Codex): готовая поза фиксируется одной сеткой у тела и у оболочки контура, ткань
отходит от впадин тела, по ней идут направленные складки. Для кадра комнаты добавлено две вещи:
  - складки крупнее и их меньше: торс в кадре 960 px — около 50 px, мелкие складки спрайта там не читаются;
  - тень складок записана в цвет вершин (атрибут Folds) и умножает оба тона ch_tone. Сборка гибрида берёт
    форму света на персонаже из двух тонов cel и сильно размытого света Cycles, и складку в 2–3 px они теряют.
    Тень считается по наклону самой складки, а не по шуму, поэтому лежит там же, где форма.
Сама ткань сдвигается на миллиметры, а тень берётся со складок в SHADE раз глубже: силуэт не раздувается.

Числа складок — в осях скелета, под одну позу и текущий экспорт VRoid; новая поза — новый список.
Тело после этого не следует за костями: вызывать после позы и sprite_scene.smooth. SCENE_CLOTH=0 — без складок.
"""
import os

import bpy
import numpy as np

# складка: начало, изгиб, конец — пары (u, z); u — от середины переда к боку в метрах (плюс — левый бок Джейн),
# z — высота; дальше ширина и высота складки в мм. Складка сходит на нет к концу
POSES = {
    # руки за спиной тянут ткань назад: складки веером от боков к животу, грудь гладкая (разработчик, 22.12.2026)
    "jane_door_greet": [
        # веер от левого бока (в кадре справа)
        (.165, 1.112, .118, 1.112, .055, 1.130, 7, 3.6),
        (.165, 1.090, .095, 1.072, -.020, 1.094, 7.5, 4.6),
        (.165, 1.064, .105, 1.048, .010, 1.060, 7, 3.7),
        (.160, 1.040, .120, 1.033, .065, 1.037, 5, 2.2),
        # веер от правого бока
        (-.165, 1.118, -.115, 1.104, -.045, 1.122, 7.5, 4.0),
        (-.165, 1.092, -.105, 1.070, .005, 1.076, 7.5, 4.6),
        (-.165, 1.060, -.105, 1.042, -.035, 1.048, 6, 2.8),
    ],
}
LEVELS = 2                  # сгущение сетки: на шаге 7 мм складка ложится зубцами
CLOTH = "Onepiece"          # материал верха в экспорте VRoid
MOVE = 0.55                 # доля высоты складки, на которую ткань сдвигается на самом деле
SHADE = 2.2                 # во сколько раз глубже складка, по которой считается тень
DARK, LIGHT = 0.55, 0.3     # сила тени и света складки
TONE = (.55, .88, 1.)       # тень теплее и темнее, как теневой тон самой майки
SOFT = 10                   # сглаживание тени, проходов по сетке
EASE = 0.004                # свобода у талии, м
HANG = 0.012                # насколько ткань может перекинуться через впадину (под грудью), м
LIGHT_DIR = (-0.5, -0.4, 0.77)   # свет на складки в осях скелета: сверху, спереди и чуть от двери


def _ramp(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def _bell(x, w):
    return np.exp(-(x / w) ** 2)


def _height(folds, u, z):
    """Высота складок в точках ткани, м: гребень и ложбина под ним."""
    h = np.zeros(len(u))
    t = np.linspace(0, 1, 90)[:, None]
    rows = np.arange(len(u))
    for u0, z0, u1, z1, u2, z2, width, height in folds:
        c = (1 - t) ** 2 * np.array([[u0, z0]]) + 2 * t * (1 - t) * np.array([[u1, z1]]) + t * t * np.array([[u2, z2]])
        d = np.stack([u, z], 1)[:, None] - c[None]
        dist = np.linalg.norm(d, axis=2)
        k = dist.argmin(1)
        g = np.gradient(c, axis=0)[k]
        s = d[rows, k]
        side = g[:, 0] * s[:, 1] - g[:, 1] * s[:, 0]
        side = np.where(g[:, 0] < 0, -side, side)             # плюс — выше складки, с какого бока она ни идёт
        dist = np.where(side < 0, -1, 1) * dist[rows, k]
        tt = t[k, 0]
        taper = _ramp(tt, -.1, .18) * (1 - .55 * tt) * (1 - _ramp(tt, .6, 1.))
        w = width * 1e-3 * (.55 + .45 * (1 - tt))
        h += height * 1e-3 * taper * (_bell(dist - .3 * w, w) - .6 * _bell(dist + 1.3 * w, .8 * w))
    return h


def _freeze(body, hull):
    """Поза одной сеткой у тела и оболочки контура, сетка гуще (LEVELS)."""
    dg = bpy.context.evaluated_depsgraph_get()
    tmp = bpy.data.objects.new("scene_cloth", bpy.data.meshes.new_from_object(
        body.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg))
    bpy.context.scene.collection.objects.link(tmp)
    sub = tmp.modifiers.new("sub", "SUBSURF")
    sub.levels = LEVELS
    sub.use_custom_normals = True
    sub.uv_smooth = "PRESERVE_CORNERS"
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    bpy.data.objects.remove(tmp, do_unlink=True)
    slots = [s.material for s in hull.material_slots]
    for o in (body, hull):
        for md in list(o.modifiers):
            if md.type != "SOLIDIFY":                          # толщина контура остаётся
                o.modifiers.remove(md)
        o.data = me
    for slot, mat in zip(hull.material_slots, slots):
        slot.link = "OBJECT"
        slot.material = mat
    return me


def _array(coll, attr, n, kind="f"):
    a = np.empty(len(coll) * n, kind)
    coll.foreach_get(attr, a)
    return a.reshape(-1, n) if n > 1 else a


def _colour(mat, attr):
    """Цвет вершин attr умножает светлый и теневой тон ткани."""
    mat = mat.copy()                                           # свой материал: у другой Джейн в сцене его цвет не нужен
    nt = mat.node_tree
    tone = nt.nodes["ch_tone"]
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = attr
    for i in (6, 7):
        old = tone.inputs[i].links[0].from_socket
        mul = nt.nodes.new("ShaderNodeMix")
        mul.data_type = "RGBA"
        mul.blend_type = "MULTIPLY"
        mul.inputs[0].default_value = 1.0
        nt.links.new(old, mul.inputs[6])
        nt.links.new(vc.outputs[0], mul.inputs[7])
        nt.links.new(mul.outputs[2], tone.inputs[i])
    return mat


def apply(objs, pose):
    """Складки под позу кадра, если для неё есть список. True — поставлены."""
    folds = POSES.get(pose)
    if not folds or os.environ.get("SCENE_CLOTH", "1") == "0":
        return False
    arm = next(o for o in objs if o.type == "ARMATURE")
    body = next(o for o in objs if o.name.startswith("Body") and not o.get("ch_outline_of"))
    hull = next(o for o in objs if o.get("ch_outline_of") and o.data == body.data)
    me = _freeze(body, hull)
    idx = next(i for i, m in enumerate(me.materials) if m and CLOTH in m.name)

    mat = np.array(arm.matrix_world.inverted() @ body.matrix_world)
    rot, inv = mat[:3, :3], np.linalg.inv(mat[:3, :3]).T
    p = _array(me.vertices, "co", 3) @ rot.T + mat[:3, 3]      # в осях скелета
    me.calc_loop_triangles()
    tri = _array(me.loop_triangles, "vertices", 3, "i")[_array(me.loop_triangles, "material_index", 1, "i") == idx]
    ids = np.unique(tri)
    n = len(ids)
    lut = np.full(len(p), -1)
    lut[ids] = np.arange(n)
    tri = lut[tri]
    i, j = lut[_array(me.edges, "vertices", 2, "i")].T
    keep = (i >= 0) & (j >= 0)
    i, j = np.r_[i[keep], j[keep]], np.r_[j[keep], i[keep]]
    degree = np.bincount(i, minlength=n).clip(1)

    def smooth(a, times):
        a = a.copy()
        for _ in range(times):
            for c in range(a.shape[1]):
                a[:, c] += .5 * (np.bincount(i, a[j, c], minlength=n) / degree - a[:, c])
        return a

    def normals(v):
        f = np.cross(v[tri[:, 1]] - v[tri[:, 0]], v[tri[:, 2]] - v[tri[:, 0]])
        a = np.stack([sum(np.bincount(tri[:, k], f[:, c], minlength=n) for k in range(3)) for c in range(3)], 1)
        return a / np.maximum(np.linalg.norm(a, axis=1)[:, None], 1e-12)

    q = p[ids]
    x, y, z = q.T
    u = np.arctan2((x - .004) / .095, -(y + .04) / .075) * .095
    front = 1 - _ramp(abs(u), .15, .21)
    out = smooth(normals(q), 24)
    out /= np.linalg.norm(out, axis=1)[:, None]
    # посадка: сглаженная форма берётся только там, где она снаружи тела, — ткань перекидывается через впадину
    hang = np.clip(((smooth(q, 280) - q) * out).sum(1), 0, HANG) * _ramp(z, 1.05, 1.09) * (1 - _ramp(z, 1.235, 1.265))
    ease = EASE * (1 - _ramp(z, 1.12, 1.19)) * (.5 + .5 * _ramp(z, 1.02, 1.07))
    base = q + smooth(out * ((hang + ease) * front)[:, None], 32)
    h = _height(folds, u, z) * front
    edge = 1 - .6 * _ramp(-u, .05, .10)                        # дальний бок — силуэт: складка мельче, без ступенек
    final = base + out * np.maximum(h * MOVE * edge, -.003)[:, None]     # ниже нельзя: проступит кожа

    # тень и свет складки — насколько она отвернула ткань от света
    light = np.array(LIGHT_DIR) / np.linalg.norm(LIGHT_DIR)
    turn = smooth(((normals(base + out * (h * SHADE)[:, None]) - normals(base)) @ light)[:, None], SOFT)
    rgba = np.ones((len(p), 4), "f")
    rgba[ids, :3] = (1 - DARK * _ramp(-turn, .04, .42) * np.array(TONE)) * (1 + LIGHT * _ramp(turn, .04, .6))
    me.color_attributes.new("Folds", "FLOAT_COLOR", "POINT").data.foreach_set("color", rgba.ravel())
    me.materials[idx] = _colour(me.materials[idx], "Folds")

    # у кожи нормали VRoid остаются, у ткани — от новой формы
    loop_v = _array(me.loops, "vertex_index", 1, "i")
    loop_mat = np.repeat(_array(me.polygons, "material_index", 1, "i"), _array(me.polygons, "loop_total", 1, "i"))
    nor = _array(me.corner_normals, "vector", 3)
    vn = np.zeros((len(p), 3))
    vn[ids] = normals(base + out * h[:, None]) @ inv
    vn /= np.maximum(np.linalg.norm(vn, axis=1)[:, None], 1e-9)
    nor[loop_mat == idx] = vn[loop_v[loop_mat == idx]]
    p[ids] = final
    me.vertices.foreach_set("co", ((p - mat[:3, 3]) @ inv).astype("f").ravel())
    me.update()
    me.normals_split_custom_set(nor.tolist())
    me.update()
    bpy.context.view_layer.update()
    print("[jane] складки:", pose, "сдвиг ткани до", round(float(np.linalg.norm(final - q, axis=1).max()) * 1000, 1), "мм", flush=True)
    return True
