"""Лицо Джейн v2 и её мимика сверх стандартных ключей VRoid (принято разработчиком 21.12.2026).

Перенесено из пробы Codex (assets/_source/codex-bed/checkpoint: jane_approved.py, smile.py, smirk_soft.py,
doubt.py, away.py, soft_lids.py, surprise.py, blush.py; эталонные PNG там же, review.html). Лицо ближе к
референсу: уже челюсть и скулы, компактнее уши, другие пропорции рта, приподнятые внешние уголки глаз, крылья
носа, серо-голубые радужки с бликами, лёгкий румянец под глазами и оттенок губ.

    apply(objs)            — один раз после постановки и cel-материалов (character.place делает это сам)
    expression(face, name) — мимика из emotions.json, поле "act": доп. ключи «Act • …» и румянец 06

Форма — отдельные ключи «Jane • …» поверх Basis (их не сбрасывает apply_emotion: он трогает только Fcl_*),
цвет — узлы перед входом Tone группы света в материалах лица и радужки. Числа подобраны под текущие экспорты
jane_home/jane_outdoor (сетка лица 4041 вершина): после правки модели в VRoid проверить заново.
"""
import bpy
import numpy as np

REFINED = "jane_refine_v1"          # метка на сетке лица: поправка уже наложена
ACT = "Act • "                       # ключи мимики сверх VRoid; сбрасываются при каждой эмоции
BLUSH_BASE = (1, .913, .895, 1)      # румянец под глазами в покое
BLUSH_06 = (1.018, .795, .817, 1)    # румянец удивления (06)


def face_of(objs):
    """Сетка лица (не оболочка контура: у неё та же сетка и те же ключи)."""
    return next((o for o in objs if o.type == "MESH" and not o.get("ch_outline_of")
                 and any("Face_00_SKIN" in s.name for s in o.material_slots)), None)


def _ramp(t, a, b):
    u = np.clip((t - a) / (b - a), 0., 1.)
    return u * u * (3 - 2 * u)


def _smooth01(a):
    t = np.clip(a, 0, 1)
    return t * t * (3 - 2 * t)


def _coords(k):
    return np.array([v.co for v in k.data])


def _base(objs):
    ob = face_of(objs)
    if ob.data.get(REFINED):
        return ob
    if len(ob.data.vertices) != 4041 or not ob.data.shape_keys:
        raise ValueError("Сетка лица Джейн не та, под которую подобрана поправка: сверить сетку и UV")
    if not any(o.get("ch_outline_of") == ob.name and o.data == ob.data for o in objs):
        raise ValueError("Ожидалась общая сетка у лица и оболочки контура")
    materials = [s.material for s in ob.material_slots]
    nt = link = create = uv = port = None

    def material(part):
        nonlocal nt, link, create, uv, port
        mat = next(m for m in materials if m and m.name.startswith("ch_N00_") and part in m.name)
        nt = mat.node_tree
        link = nt.links.new
        create = nt.nodes.new
        group = next(n for n in nt.nodes if n.type == "GROUP" and n.inputs.get("Tone"))
        port = group.inputs["Tone"]
        uv = create("ShaderNodeTexCoord").outputs["UV"]
        return port.links[0].from_socket

    def gradient(s, stops):
        r = create("ShaderNodeValToRGB")
        g = r.color_ramp
        g.elements.remove(g.elements[1])
        for i, (t, col) in enumerate(stops):
            el = g.elements.new(t) if i else g.elements[0]
            el.position = t
            el.color = (*[(x / 255) ** 2.2 for x in col], 1)
        link(s, r.inputs[0])
        return r.outputs[0]

    def color(a, b, t, mode="MIX"):
        r = create("ShaderNodeMixRGB")
        r.blend_type = mode
        for idx, v in enumerate((t, a, b)):
            if hasattr(v, "node"):
                link(v, r.inputs[idx])
            else:
                r.inputs[idx].default_value = v
        return r.outputs[0]

    def spot(cx, cy, w, h, soft=.6):
        cut = create("ShaderNodeVectorMath")
        cut.operation = "SUBTRACT"
        link(uv, cut.inputs[0])
        cut.inputs[1].default_value = (cx, cy, 0)
        scale = create("ShaderNodeVectorMath")
        scale.operation = "MULTIPLY"
        link(cut.outputs[0], scale.inputs[0])
        scale.inputs[1].default_value = (1 / w, 1 / h, 0)
        length = create("ShaderNodeVectorMath")
        length.operation = "LENGTH"
        link(scale.outputs[0], length.inputs[0])
        r = create("ShaderNodeMapRange")
        r.interpolation_type = "SMOOTHSTEP"
        link(length.outputs["Value"], r.inputs[0])
        r.inputs[1].default_value = soft
        r.inputs[2].default_value = 1
        r.inputs[3].default_value = 1
        r.inputs[4].default_value = 0
        return r.outputs[0]

    # радужка: серо-голубая растяжка по яркости текстуры и по блику в каждом глазу
    src = material("_EyeIris_")
    iris = gradient(src, [(0, (14, 14, 24)), (.024, (25, 23, 36)), (.044, (48, 46, 66)), (.073, (61, 71, 95)),
                          (.16, (89, 112, 140)), (.285, (121, 156, 181)), (.48, (178, 205, 214)),
                          (.85, (223, 234, 239))])
    iris = color(src, iris, .78)
    for x in (262, 761):
        iris = color(iris, (.85, .91, 1, 1), spot((x - 59) / 1024, 1 - 232 / 512, 14 / 1024, 13 / 512, .41))
    link(iris, port)
    face = material("_Face_00_SKIN")
    # приглушённый персиковый под глазами (blush в expression меняет именно эти два узла); оттенок губ — по
    # линии рта в развёртке
    for x in (.335, .665):
        face = color(face, BLUSH_BASE, spot(x, .391, .115, .065, 0), "MULTIPLY")
    face = color(face, (.99, .78, .78, 1), spot(.5, .239, .076, .009, 0), "MULTIPLY")
    face = color(face, (1, .916, .92, 1), spot(.5, .231, .055, .014, 0), "MULTIPLY")
    # мягкие тени у крыльев носа и небольшой блик нижней губы
    for side in (-1, 1):
        face = color(face, (.89, .82, .80, 1), spot(.5 + .020 * side, .338, .013, .010, 0), "MULTIPLY")
        face = color(face, (.72, .61, .61, 1), spot(.5 + .017 * side, .337, .008, .0034, .03), "MULTIPLY")
        face = color(face, (.68, .56, .58, 1), spot(.5 + .048 * side, .243, .017, .0034, 0), "MULTIPLY")
    face = color(face, (.74, .60, .61, 1), spot(.5, .242, .061, .004, 0), "MULTIPLY")
    face = color(face, (1.15, 1.24, 1.22, 1), spot(.5, .230, .018, .003, 0), "MULTIPLY")
    link(face, port)

    basis = ob.data.shape_keys.key_blocks[0]
    co = np.array([v.co for v in basis.data])
    x, y, z = co.T * 1000

    def key(label, dx, dz):
        k = ob.shape_key_add(name=label, from_mix=False)
        pos = co + np.stack((dx, dx * 0, dz), 1) * .001
        k.data.foreach_set("co", pos.astype("f").ravel())
        k.value = 1

    # глаза и брови (отдельные части сетки) не двигаются, вместе с их позой покоя
    safe = np.ones(len(x))
    for f in ob.data.polygons:
        name = ob.data.materials[f.material_index].name
        if "Eye" in name or "Brow" in name:
            safe[list(f.vertices)] = 0
    weight = _ramp(abs(x), 10, 40) * (1 - _ramp(abs(x), 65, 90)) * (1 - _ramp(y, 24, 59))
    profile = np.exp(-((z - 1421) / 31) ** 2) * (1 - _ramp(z, 1440, 1462))
    key("Jane • Скулы и челюсть", -4.9 * np.sign(x) * weight * profile * safe, x * 0)
    # разрез рта: кожа и полость рта двигаются вместе
    w = safe * (1 - _ramp(abs(x), 10, 25)) * (1 - _ramp(y, -42, -25)) * (1 - _ramp(abs(z - 1410), 6, 18))
    key("Jane • Пропорции рта", .21 * x * w, 3.0 * w)
    ear = _ramp(abs(x), 50, 68) * _ramp(y, 10, 23) * (1 - _ramp(z, 1481, 1499)) * safe
    key("Jane • Уши", -.215 * np.sign(x) * (abs(x) - 61) * ear, -.245 * (z - 1457) * ear)
    # внешние уголки глаз поднимаются вместе с линией ресниц; радужка и зрачок на месте
    lid = np.zeros(len(x))
    for f in ob.data.polygons:
        mat = ob.data.materials[f.material_index].name
        if any(n in mat for n in ("Eyeline", "EyeWhite", "Face_00_SKIN")):
            lid[list(f.vertices)] = 1
    lid *= _ramp(-y, 23, 39) * _ramp(z, 1449, 1457) * (1 - _ramp(z, 1474, 1485))
    key("Jane • Внешние уголки глаз", x * 0,
        lid * (1.65 * _ramp(abs(x), 34, 52) - .45 * (1 - _ramp(abs(x), 15, 28))))
    nose = safe * np.exp(-((z - 1434) / 5.2) ** 2 - (x / 6.3) ** 2) * _ramp(-y, 54, 66)
    key("Jane • Крылья носа", .29 * x * nose, -.65 * nose)
    bpy.context.view_layer.update()
    ob.data[REFINED] = True
    return ob


def _jaw_adjust(q, t):
    """Сдвиг по высоте для нижнего контура челюсти: нижняя кромка кожи подводится к гладкой целевой кривой
    (по модулю x), с затуханием к ушам и к шее."""
    x, y, z = q.T
    x = abs(x)
    e = np.vstack([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    e = e[(y[e].max(1) < 18) & (z[e].min(1) < 1450)]
    i, j = e.T
    grid = np.arange(0, 61, .25)

    def lower(u):
        a = (u - x[i]) / (x[j] - x[i] + 1e-10)
        return np.min(np.where((a >= 0) & (a <= 1), z[i] + a * (z[j] - z[i]), 1e5))
    old = np.array([lower(u) for u in grid])
    target = 1386.37 + .39 * (np.sqrt(grid ** 2 + 5) - np.sqrt(5)) + .0064 * grid ** 2 + .00000054 * grid ** 4
    old[0] = z[np.unique(t)].min()
    target += .00000000011 * grid ** 6

    def fade(v):
        u = np.clip(v, 0, 1)
        return 1 - u * u * (3 - 2 * u)
    w = fade((z - np.interp(x, grid, old) - 1) / 10) * fade((x - 53) / 7) * fade((y - 8) / 12)
    mask = np.zeros(len(x))
    mask[np.unique(t)] = 1
    return np.interp(x, grid, np.clip(target - old, -1.25, 1.25)) * w * mask


def _jaw(f):
    keys = f.data.shape_keys.key_blocks
    name = "Jane jaw contour v2"
    if name in keys:
        keys[name].value = 1
        return
    p = np.array([v.co for v in keys[0].data], dtype=float) * 1000
    q = p + sum((np.array([v.co for v in k.data]) * 1000 - p) * k.value
                for k in list(keys)[1:] if k.name.startswith("Jane • "))
    t = np.array([list(tr.vertices) for tr in f.data.loop_triangles
                  if "Face_00_SKIN" in f.data.materials[tr.material_index].name])
    p[:, 2] += _jaw_adjust(q, t)
    k = f.shape_key_add(name=name, from_mix=False)
    k.data.foreach_set("co", (p * .001).astype("f").ravel())
    k.value = 1


def apply(objs):
    """Лицо v2 на поставленную Джейн с cel-материалами и контуром. Повторный вызов ничего не меняет."""
    face = _base(objs)
    _jaw(face)
    return face


# --- Мимика сверх VRoid. Каждая функция создаёт свой ключ «Act • …» один раз (по текущей нейтрали) и включает
# его; Fcl_* к этому моменту уже выставлены по emotions.json (apply_emotion).

def _need_neutral(keys):
    # ключ строится от проектной нейтрали: на другой смеси рот съедет
    if abs(keys["Fcl_MTH_Down"].value - .25) > .001 or keys["Fcl_MTH_Close"].value < .999:
        raise ValueError("Мимика Джейн строится поверх neutral из emotions.json")


def _smile_soft(face):
    """02 · Тихая улыбка: уголки рта вверх и чуть в стороны."""
    keys = face.data.shape_keys.key_blocks
    label = ACT + "Тихая улыбка"
    if label not in keys:
        _need_neutral(keys)
        basis = _coords(keys[0])
        neutral = basis + sum(k.value * (_coords(k) - basis) for k in list(keys)[1:] if k.value)
        x, y, z = neutral.T * 1000
        w = (1 - _ramp(abs(x), 11, 24)) * (1 - _ramp(y, -47, -37)) * (1 - _ramp(abs(z - 1414), 3, 12))
        d = basis.copy()
        d[:, 2] += .0018 * w * (1 - np.exp(-((x / 9.8) ** 2))) / .715
        d[:, 0] += .00105 * w * np.tanh(x / 8)
        k = face.shape_key_add(name=label, from_mix=False)
        k.data.foreach_set("co", d.astype("f").ravel())
    keys[label].value = 1.0


def _smirk(face):
    """03 · Усмешка (смягчённая): один уголок рта выше, бровь с той же стороны чуть приподнята."""
    keys = face.data.shape_keys.key_blocks
    label = ACT + "Усмешка 03b"
    if label not in keys:
        _need_neutral(keys)
        base = _coords(keys[0])
        q = base + sum((_coords(k) - base) * k.value for k in list(keys)[1:] if k.name.startswith("Jane"))
        x, y, z = q.T * 1000
        w = _smooth01((24 - abs(x)) / 13) * _smooth01((-37 - y) / 10) * _smooth01((12 - abs(z - 1414)) / 9)
        d = base.copy()
        d[:, 2] += .001 * w * (.42 + 1.48 * _smooth01((x + 10) / 21)) * (1 - np.exp(-((x / 10.8) ** 2))) / .68
        d[:, 0] += .001 * w * (.87 + .77 * np.tanh(x / 8)) * np.tanh(x / 8)
        d += (_coords(keys["Fcl_BRW_Surprised"]) - base) * (.39 * _smooth01((x + 5) / 12))[:, None]
        k = face.shape_key_add(name=label, from_mix=False)
        k.data.foreach_set("co", d.astype("f").ravel())
    keys[label].value = 1.0


def _doubt(face):
    """04 · Недоверие: брови несимметрично (одна хмурится, другая приподнята), глаза открыты оба."""
    keys = face.data.shape_keys.key_blocks
    label = ACT + "Недоверие 04b"
    if label not in keys:
        _need_neutral(keys)
        base = _coords(keys[0])

        def delta(tag):
            return _coords(keys["Fcl_" + tag]) - base
        side = .5 + .5 * np.tanh(base[:, 0:1] / .005)
        d = base + delta("BRW_Angry") * (.33 - .25 * side) + delta("BRW_Surprised") * (.80 * side)
        d += delta("MTH_Down") * .09
        k = face.shape_key_add(name=label, from_mix=False)
        k.data.foreach_set("co", d.astype("f").ravel())
    keys[label].value = 1.0


def _worried(face):
    """05 · Скрытое беспокойство: поверх взгляда в сторону — брови домиком и мягкий наклон век."""
    keys = face.data.shape_keys.key_blocks
    label = ACT + "Скрытое беспокойство"
    if label not in keys:
        p = _coords(keys[0])
        brow = list({i for poly in face.data.polygons
                     if "FaceBrow" in face.data.materials[poly.material_index].name for i in poly.vertices})
        x = p[brow, 0]
        w = np.exp(-((abs(x) - .013) / .018) ** 2)
        p[brow, 2] += .0027 * w
        p[brow, 0] -= .0018 * np.sign(x) * w
        p[brow, 1] -= .00065
        k = face.shape_key_add(name=label, from_mix=False)
        k.data.foreach_set("co", p.astype("f").ravel())
    keys[label].value = 1.0
    label = ACT + "Мягкий наклон век"
    if label not in keys:
        p = _coords(keys[0])
        x, y, z = p.T * 1000
        lid = np.zeros(len(x))
        for poly in face.data.polygons:
            mat = face.data.materials[poly.material_index].name
            if any(n in mat for n in ("Eyeline", "EyeWhite", "Face_00_SKIN")):
                lid[list(poly.vertices)] = 1
        lid *= (_smooth01((-y - 23) / 16) * _smooth01((z - 1452) / 10) * _smooth01((1485 - z) / 10)
                * _smooth01((abs(x) - 4) / 8) * _smooth01((65 - abs(x)) / 12))
        p[:, 2] += .001 * lid * (1.08 - 2.55 * _smooth01((abs(x) - 14) / 37))
        k = face.shape_key_add(name=label, from_mix=False)
        k.data.foreach_set("co", p.astype("f").ravel())
    keys[label].value = 1.0


def set_blush(face, enabled):
    """Румянец 06: два узла под глазами из _base меняют оттенок."""
    m = next(m for m in face.data.materials if m and m.name.startswith("ch_N00_") and "_Face_00_SKIN" in m.name)
    nodes = [n for n in m.node_tree.nodes if n.type == "MIX_RGB" and n.blend_type == "MULTIPLY"
             and any(max(abs(a - b) for a, b in zip(n.inputs[2].default_value, c)) < .0001
                     for c in (BLUSH_BASE, BLUSH_06))]
    assert len(nodes) == 2, len(nodes)
    for n in nodes:
        n.inputs[2].default_value = BLUSH_06 if enabled else BLUSH_BASE


ACTS = {"smile_soft": _smile_soft, "smirk": _smirk, "doubt": _doubt, "worried": _worried,
        "blush": lambda face: set_blush(face, True)}


def expression(face, act=""):
    """Сбросить прежнюю мимику Act и румянец, затем включить act (имя из ACTS или пусто)."""
    for k in face.data.shape_keys.key_blocks:
        if k.name.startswith(ACT):
            k.value = 0.0
    set_blush(face, False)
    if act:
        ACTS[act](face)
