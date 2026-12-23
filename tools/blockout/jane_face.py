"""Лицо Джейн v2 и её мимика сверх стандартных ключей VRoid (принято разработчиком 21.12.2026).

Перенесено из пробы Codex (19–20.12.2026, папка пробы удалена, последняя версия с эталонами — в истории git: jane_approved.py, smile.py, smirk_soft.py,
doubt.py, away.py, soft_lids.py, surprise.py, blush.py; эталонные PNG, review.html). Лицо ближе к
референсу: уже челюсть и скулы, компактнее уши, другие пропорции рта, приподнятые внешние уголки глаз, крылья
носа, серо-голубые радужки с бликами, лёгкий румянец под глазами и оттенок губ.

    apply(objs)            — один раз после постановки и cel-материалов (character.place делает это сам)
    expression(face, name) — мимика из emotions.json, поле "act": доп. ключи «Act • …» и румянец 06
    Речь (рот приоткрыт, пока печатается реплика) — поле "talk" в emotions.json, ставит character.apply_emotion.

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


# Контур челюсти при повороте головы (look_away, worried): смещения вершин в метрах, снятые Codex с принятой сетки
# один раз (проба Jane-Sprites, 20.12.2026). Без них в три четверти у подбородка видна ступенька силуэта.
_TURN_DELTA = (
    (1697, 4.507601261e-07, 2.905726433e-07, 0),
    (1830, 1.414492726e-05, 9.087845683e-06, 1.192092896e-07),
    (1831, 1.000985503e-05, 6.429851055e-06, 1.192092896e-07),
    (1832, 6.515532732e-06, 4.18536365e-06, 1.192092896e-07),
    (1834, 3.170222044e-06, 2.037733793e-06, 0),
    (1835, 2.660788596e-06, 1.709908247e-06, 0),
    (1837, 3.257766366e-05, 2.09286809e-05, 3.576278687e-07),
    (1838, 0.0001179445535, 7.576495409e-05, 1.192092896e-06),
    (1839, 0.0001391861588, 8.941441774e-05, 1.430511475e-06),
    (1840, 0.000107254833, 6.889924407e-05, 1.072883606e-06),
    (1841, 0.0001416066661, 9.09678638e-05, 1.430511475e-06),
    (1842, 9.927060455e-05, 6.376951933e-05, 1.072883606e-06),
    (1843, 1.932960004e-05, 1.241639256e-05, 2.384185791e-07),
    (1844, 1.019332558e-06, 6.556510925e-07, 0),
    (1845, 2.444535494e-05, 1.570209861e-05, 2.384185791e-07),
    (1846, 0.0001825243235, 0.0001172535121, 1.907348633e-06),
    (1847, 0.0002939198166, 0.0001888126135, 2.980232239e-06),
    (1848, 0.0003370940685, 0.0002165473998, 3.457069397e-06),
    (1852, 0.0002043442801, 0.0001312717795, 2.145767212e-06),
    (1859, 0.0003519523889, 0.0002260915935, 3.576278687e-06),
    (1864, 0.0002161068842, 0.0001388266683, 2.264976501e-06),
    (2074, 2.000003587e-05, 1.284852624e-05, 2.384185791e-07),
    (2075, 9.650830179e-06, 6.198883057e-06, 1.192092896e-07),
    (2080, 2.351938019e-05, 1.510977745e-05, 2.384185791e-07),
    (2081, 7.675134839e-05, 4.93042171e-05, 8.344650269e-07),
    (2088, 6.718514487e-05, 4.31612134e-05, 7.152557373e-07),
    (2094, 1.917802729e-05, 1.231953502e-05, 2.384185791e-07),
    (2097, 2.203592885e-05, 1.415610313e-05, 2.384185791e-07),
    (2099, 8.525906742e-05, 5.476921797e-05, 8.344650269e-07),
    (2100, 3.637932241e-05, 2.336874604e-05, 3.576278687e-07),
    (2101, 3.323936835e-05, 2.135336399e-05, 3.576278687e-07),
    (2102, 1.669919584e-06, 1.072883606e-06, 0),
    (2103, 0.0001202500425, 7.724761963e-05, 1.192092896e-06),
    (2105, 0.0002245465294, 0.0001442469656, 2.264976501e-06),
    (2106, 0.0001607970335, 0.0001032948494, 1.668930054e-06),
    (2107, 5.531054921e-05, 3.553181887e-05, 5.960464478e-07),
    (2109, 0.0002874564379, 0.0001846589148, 2.980232239e-06),
    (2110, 0.0002378374338, 0.000152785331, 2.384185791e-06),
    (2111, 0.0003881417215, 0.0002493411303, 3.933906555e-06),
    (2114, 0.0003899298608, 0.0002504885197, 4.053115845e-06),
    (2115, 0.0003785593435, 0.0002431832254, 3.933906555e-06),
    (2116, 0.000214623753, 0.0001378729939, 2.145767212e-06),
    (2117, 0.0004275832325, 0.0002746768296, 4.410743713e-06),
    (2119, 7.076887414e-05, 4.54634428e-05, 7.152557373e-07),
    (2120, 0.0003842785954, 0.0002468600869, 3.933906555e-06),
    (2121, 0.0004647132009, 0.0002985298634, 4.768371582e-06),
    (2122, 0.0004208572209, 0.0002703554928, 4.291534424e-06),
    (2123, 0.0004376946017, 0.0002811737359, 4.529953003e-06),
    (2124, 0.0005243141204, 0.000336818397, 5.36441803e-06),
    (2125, 0.0001898352057, 0.0001219473779, 1.907348633e-06),
    (2126, 0.0005436465144, 0.0003492385149, 5.602836609e-06),
    (2127, 0.000532980077, 0.0003423839808, 5.483627319e-06),
    (2128, 0.0005010813475, 0.0003218911588, 5.125999451e-06),
    (2129, 0.0001880321652, 0.0001207925379, 1.907348633e-06),
    (2130, 4.786998034e-05, 3.074854612e-05, 4.768371582e-07),
    (2131, 0.0005255453289, 0.0003376081586, 5.36441803e-06),
    (2132, 0.0002842023969, 0.0001825690269, 2.861022949e-06),
    (2133, 0.0002841744572, 0.0001825541258, 2.861022949e-06),
    (2134, 0.0003830250353, 0.0002460554242, 3.933906555e-06),
    (2135, 5.077105016e-06, 3.263354301e-06, 0),
    (2136, 2.119317651e-05, 1.361593604e-05, 2.384185791e-07),
    (2137, 8.279830217e-05, 5.318969488e-05, 8.344650269e-07),
    (2138, 0.0002467799932, 0.0001585297287, 2.503395081e-06),
    (2139, 0.0001407433301, 9.041279554e-05, 1.430511475e-06),
    (2141, 3.938004375e-05, 2.529472113e-05, 3.576278687e-07),
    (2142, 1.646578312e-05, 1.057609916e-05, 1.192092896e-07),
    (2143, 0.0001344997436, 8.640438318e-05, 1.430511475e-06),
    (2144, 0.0001563057303, 0.0001004114747, 1.549720764e-06),
    (2149, 1.577287912e-05, 1.013278961e-05, 1.192092896e-07),
    (2151, 7.86781311e-06, 5.055218935e-06, 1.192092896e-07),
    (2153, 5.138479173e-05, 3.300979733e-05, 4.768371582e-07),
    (2156, 4.541315138e-05, 2.917274833e-05, 4.768371582e-07),
    (2313, 2.9893592e-05, 1.920387149e-05, 3.576278687e-07),
    (2316, 2.847984433e-06, 1.829117537e-06, 0),
    (2317, 9.787641466e-05, 6.287544966e-05, 9.536743164e-07),
    (2320, 3.096647561e-05, 1.989305019e-05, 3.576278687e-07),
    (2321, 1.113582402e-05, 7.152557373e-06, 1.192092896e-07),
    (2322, 1.033768058e-07, 6.705522537e-08, 0),
    (2324, 1.096632332e-05, 7.044523954e-06, 1.192092896e-07),
    (2325, 3.14116478e-05, 2.017989755e-05, 3.576278687e-07),
    (2326, 4.190951586e-08, 2.607703209e-08, 0),
    (2330, 4.779547453e-06, 3.069639206e-06, 0),
    (2331, 5.424022675e-05, 3.484264016e-05, 5.960464478e-07),
    (2335, 1.491606236e-05, 9.581446648e-06, 1.192092896e-07),
    (2336, 3.981031477e-05, 2.55741179e-05, 3.576278687e-07),
    (2341, 1.972913742e-05, 1.26734376e-05, 2.384185791e-07),
    (2342, 6.23613596e-06, 4.004687071e-06, 1.192092896e-07),
)
TURN_KEY = "Pose • Контур челюсти при повороте"


def _turn_jaw(face):
    """Ключ контура при повороте с драйвером: полностью включён, пока голова в мире повёрнута как в принятом
    взгляде в сторону (до 1°), к 13° гаснет. В остальных эмоциях и кадрах комнат драйвер даёт 0."""
    arm = face.find_armature()
    if not arm or "J_Bip_C_Head" not in arm.pose.bones:
        raise ValueError("Ожидался скелет Джейн с костью головы")
    keys = face.data.shape_keys.key_blocks
    k = keys.get(TURN_KEY)
    if k is None:
        k = face.shape_key_add(name=TURN_KEY, from_mix=False)
        for i, x, y, z in _TURN_DELTA:
            k.data[i].co = tuple(v + d for v, d in zip(keys[0].data[i].co, (x, y, z)))
    # знак кватерниона произволен, поэтому abs скалярного произведения; выражение простое — Blender считает его
    # без Python (автозапуск скриптов не нужен)
    driver = k.driver_add("value").driver
    driver.type = "SCRIPTED"
    for var in list(driver.variables):
        driver.variables.remove(var)
    for axis in "wxyz":
        var = driver.variables.new()
        var.name = "q" + axis
        var.type = "TRANSFORMS"
        t = var.targets[0]
        t.id = arm
        t.bone_target = "J_Bip_C_Head"
        t.transform_space = "WORLD_SPACE"
        t.rotation_mode = "QUATERNION"
        t.transform_type = "ROT_" + axis.upper()
    driver.expression = ("min(1,max(0,(abs(.6335135102*qw+.7206404209*qx-.1848744005*qy-.2125076801*qz)"
                         "-.993571856)/.006390067))")
    face.data.shape_keys.update_tag()


TEETH = (.78, .75, .75, 1)   # приглушение светлого во рту: в приоткрытом рте зубы читались белым пятном


def _teeth(face):
    """Светлые участки материала рта (зелёный канал 0,52…0,88 — зубы, не розовая полость) темнее."""
    mat = next(m for m in face.data.materials if m and "_FaceMouth_" in m.name)
    nt = mat.node_tree
    if nt.nodes.get("Jane teeth"):
        return
    socket = next(n for n in nt.nodes if n.type == "EMISSION").inputs[0]
    src = socket.links[0].from_socket
    split = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(src, split.inputs[0])
    mask = nt.nodes.new("ShaderNodeMapRange")
    nt.links.new(split.outputs[1], mask.inputs[0])
    mask.inputs[1].default_value = .52
    mask.inputs[2].default_value = .88
    mix = nt.nodes.new("ShaderNodeMixRGB")
    mix.name = "Jane teeth"
    mix.blend_type = "MULTIPLY"
    nt.links.new(mask.outputs[0], mix.inputs[0])
    nt.links.new(src, mix.inputs[1])
    mix.inputs[2].default_value = TEETH
    nt.links.new(mix.outputs[0], socket)


def apply(objs):
    """Лицо v2 на поставленную Джейн с cel-материалами и контуром. Повторный вызов ничего не меняет."""
    face = _base(objs)
    _jaw(face)
    _turn_jaw(face)
    _teeth(face)
    bpy.context.view_layer.update()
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


def _smile_fix(face):
    """Игровая улыбка (Fcl_ALL_Fun 0,5) на лице v2: рот опущен на место, иначе он стоит выше, чем в других
    эмоциях. Строится по текущей смеси Fcl_* — вызывать после ключей улыбки."""
    keys = face.data.shape_keys.key_blocks
    label = ACT + "Высота игровой улыбки"
    if label not in keys:
        p = _coords(keys[0])
        q = p + sum((_coords(k) - p) * k.value for k in list(keys)[1:] if k.name.startswith(("Jane", "Fcl_")))
        x, y, z = q.T * 1000
        w = (_smooth01((36 - abs(x)) / 17) * _smooth01((-42 - y) / 13) * _smooth01((z - 1393) / 14)
             * _smooth01((1429 - z) / 8))
        p[:, 2] -= .0039 * w
        k = face.shape_key_add(name=label, from_mix=False)
        k.data.foreach_set("co", p.astype("f").ravel())
    keys[label].value = 1.0


FIXES = {"smile_fix"}   # поправки под лицо v2: у других персонажей эмоция работает и без них

ACTS = {"soft": _smile_soft, "smirk": _smirk, "doubt": _doubt, "worried": _worried, "smile_fix": _smile_fix,
        "blush": lambda face: set_blush(face, True)}


def expression(face, act=""):
    """Сбросить прежнюю мимику Act и румянец, затем включить act (имя из ACTS или пусто)."""
    for k in face.data.shape_keys.key_blocks:
        if k.name.startswith(ACT):
            k.value = 0.0
    set_blush(face, False)
    if act:
        ACTS[act](face)
