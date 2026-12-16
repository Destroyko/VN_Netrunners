"""Украшения персонажа: цепочка с кулоном и кольцо (разработчик, 16.12.2026).

В VRoid таких мелочей нет, поэтому вещи строятся скриптом под каждую позу: после постановки костей и подгонки
ткани, до cel-материалов и контура (character.place). Форма берётся с поставленной сетки тела:
- кольцо — по сечению пальца: лучи из оси фаланги наружу дают радиус по кругу, кольцо идёт по нему с зазором
  (палец не круглый, и круглое кольцо висело бы над узкой стороной);
- цепочка — петля вокруг шеи: лучи из оси шеи кладут её на тело (кожа или ткань, под верхней вещью —
  кардиганом), потом она висит под своим весом: звенья не растягиваются, тело не пускает внутрь, кулон тянет
  середину вниз (hang). Длина задаётся начальной петлёй (drop — насколько спереди ниже основания шеи);
- кулон висит в нижней точке петли и лежит на груди по её поверхности;
- цепочка не во всех нарядах (skip): дома её нет.
Вещи привязаны к костям (кольцо — к фаланге, цепочка с кулоном — к груди): малые правки позы руками они
повторяют. Цвет — две краски (свет и тень) в виде маленьких текстур: cel-материал и контур персонажа
(character.cel_material, outline_material) берут их так же, как текстуры VRoid. В имени материала есть CLOTH:
кулон и кольцо отбрасывают тень от края, как одежда (cloth_shadow).

    import accessories
    objs += accessories.add("jane", arm, objs, "outdoor")
"""

import math

import bpy
import mathutils
from mathutils.bvhtree import BVHTree

# Серебро, матовое (линейные цвета): свет и своя тень. Тень холоднее и темнее — металл без блика
METALS = {"silver": ((0.50, 0.51, 0.54), (0.24, 0.25, 0.30))}

ITEMS = {
    "jane": {
        "ring": {"bone": "J_Bip_L_Middle1", "at": 0.45, "width": 0.0022, "thick": 0.0008, "gap": 0.0002,
                 "metal": "silver"},
        "chain": {"drop": 0.06, "sharp": 4.0, "back": 0.012, "radius": 0.00045, "gap": 0.0008,
                  "pendant": "ring", "metal": "silver", "skip": ["home"]},
    },
}

ARM_PARTS = ("UpperArm", "LowerArm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little")
COLL_TAG = "ch_accessory"
# м: слои ткани за первым выходом из тела по лучу цепочки (майка поверх кожи); верхняя вещь из поиска исключена
LAYERS = 0.006


def _metal_source(name):
    """Материал-источник под cel_material: две картинки 1×1 с именами текстур VRoid (свет и тень)."""
    import character as CH
    mname = "ACC_%s_CLOTH" % name
    m = bpy.data.materials.get(mname)
    if m is not None:
        return m
    lit, shade = METALS[name]
    m = bpy.data.materials.new(mname)
    m.use_nodes = True
    try:
        # у аддона VRM у каждого материала есть настройки MToon; цвет тени по умолчанию чёрный
        e = m.vrm_addon_extension.mtoon1.extensions.vrmc_materials_mtoon
        e.shade_color_factor = (1.0, 1.0, 1.0)
    except AttributeError:
        pass
    nt = m.node_tree
    for node_name, rgb in ((CH.LIT_TEXTURE, lit), (CH.SHADE_TEXTURE, shade)):
        img = bpy.data.images.new("%s_%s" % (mname, node_name.split(".")[0]), 1, 1, float_buffer=True)
        try:
            img.colorspace_settings.name = "Linear Rec.709"
        except TypeError:
            pass
        img.pixels = (*rgb, 1.0)
        img.pack()
        t = nt.nodes.new("ShaderNodeTexImage")
        t.name = node_name
        t.image = img
    return m


def _evaluated(body):
    """Поставленная сетка тела (скелет и подгонка ткани) в мировых координатах."""
    dg = bpy.context.evaluated_depsgraph_get()
    ev = body.evaluated_get(dg)
    me = ev.to_mesh()
    co = [ev.matrix_world @ v.co for v in me.vertices]
    polys = [list(p.vertices) for p in me.polygons]
    mats = [p.material_index for p in me.polygons]
    ev.to_mesh_clear()
    return co, polys, mats


def _weights(body, test):
    """Вес вершины по группам, имя которых проходит test (сетка до модификаторов: номера вершин те же)."""
    gi = {g.index for g in body.vertex_groups if test(g.name)}
    return [sum(g.weight for g in v.groups if g.group in gi) for v in body.data.vertices]


def _mesh_object(name, verts, faces, coll, mat):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    ob[COLL_TAG] = True
    return ob


def _bind(ob, arm, bone):
    """Привязать к кости, не сдвигая: родитель-кость считает от хвоста кости."""
    pb = arm.pose.bones[bone]
    mw = ob.matrix_world.copy()
    ob.parent = arm
    ob.parent_type = "BONE"
    ob.parent_bone = bone
    bpy.context.view_layer.update()
    ob.matrix_world = mw
    return pb


def _tube(path, radius, closed, sides=8):
    """Трубка по точкам пути: вершины и грани (круглое сечение, рамка переносится вдоль пути)."""
    n = len(path)
    verts, faces = [], []
    prev_side = None
    for i in range(n):
        a = path[(i - 1) % n] if closed or i > 0 else path[i]
        b = path[(i + 1) % n] if closed or i < n - 1 else path[i]
        t = (b - a).normalized()
        side = prev_side if prev_side is not None else t.orthogonal()
        side = (side - t * side.dot(t)).normalized()
        prev_side = side
        up = t.cross(side)
        for k in range(sides):
            ang = 2.0 * math.pi * k / sides
            verts.append(path[i] + (side * math.cos(ang) + up * math.sin(ang)) * radius)
    segs = n if closed else n - 1
    for i in range(segs):
        j = (i + 1) % n
        for k in range(sides):
            k2 = (k + 1) % sides
            faces.append((i * sides + k, i * sides + k2, j * sides + k2, j * sides + k))
    return verts, faces


def ring(arm, body, spec, coll):
    """Кольцо на фаланге: сечение пальца лучами из оси, кольцо по нему с зазором."""
    pb = arm.pose.bones[spec["bone"]]
    mw = arm.matrix_world
    h, t = mw @ pb.head, mw @ pb.tail
    axis = (t - h).normalized()
    centre = h + (t - h) * spec["at"]
    finger = spec["bone"].rsplit("1", 1)[0]          # J_Bip_L_Middle1 -> все фаланги J_Bip_L_Middle*
    w = _weights(body, lambda nm: nm.startswith(finger))
    co, polys, _ = _evaluated(body)
    tree = BVHTree.FromPolygons(co, [p for p in polys if sum(w[i] for i in p) / len(p) > 0.5])
    x = axis.orthogonal().normalized()
    z = axis.cross(x)
    seg = 32
    radius = []
    for k in range(seg):
        ang = 2.0 * math.pi * k / seg
        d = x * math.cos(ang) + z * math.sin(ang)
        hit = tree.ray_cast(centre, d, 0.03)
        radius.append((hit[0] - centre).length if hit[0] is not None else None)
    known = [r for r in radius if r is not None]
    if not known:
        return None
    radius = [r if r is not None else max(known) for r in radius]
    # сглаживание по кругу: грани пальца дают ступеньки
    for _ in range(3):
        radius = [(radius[k - 1] + 2.0 * radius[k] + radius[(k + 1) % seg]) / 4.0 for k in range(seg)]
    half, th, gap = spec["width"] / 2.0, spec["thick"], spec["gap"]
    # сечение ободка: скруглённый прямоугольник (вдоль пальца width, наружу thick)
    prof = []
    for k in range(8):
        a = 2.0 * math.pi * k / 8
        prof.append((math.cos(a) * half, (1.0 + math.sin(a)) * th / 2.0))
    verts, faces = [], []
    for k in range(seg):
        ang = 2.0 * math.pi * k / seg
        d = x * math.cos(ang) + z * math.sin(ang)
        for along, out in prof:
            verts.append(centre + axis * along + d * (radius[k] + gap + out))
    np_ = len(prof)
    for k in range(seg):
        k2 = (k + 1) % seg
        for j in range(np_):
            j2 = (j + 1) % np_
            faces.append((k * np_ + j, k * np_ + j2, k2 * np_ + j2, k2 * np_ + j))
    ob = _mesh_object("acc_ring", verts, faces, coll, _metal_source(spec["metal"]))
    _bind(ob, arm, spec["bone"])
    return ob


def outer_tops(body):
    """Слоты верхней вещи (кардиган поверх маечки): цепочка идёт под ней. Верхняя вещь — верх с рукавами, когда
    есть и верх без рукавов; одна майка или футболка верхней вещью не считается. Порядок слоёв по сетке
    (cloth_fit.layers) здесь не годится: маечка в покое дальше от кардигана, чем LAYER_NEAR, и пару не находит."""
    import cloth_fit
    names = [m.name if m else "" for m in body.data.materials]
    cloth = {i for i, nm in enumerate(names) if "CLOTH" in nm}
    up = _weights(body, lambda nm: nm in cloth_fit.UPPER_BONES)
    sleeve = _weights(body, lambda nm: "UpperArm" in nm or "LowerArm" in nm)
    stat = {}
    for p in body.data.polygons:
        if p.material_index not in cloth:
            continue
        a = stat.setdefault(p.material_index, [0.0, 0.0, 0])
        a[0] += sum(up[i] for i in p.vertices) / len(p.vertices)
        a[1] += sum(sleeve[i] > 0.5 for i in p.vertices) / len(p.vertices)
        a[2] += 1
    tops = {mi: s_ / k > 0.05 for mi, (u, s_, k) in stat.items() if u / k > 0.5}
    if all(tops.values()) or not any(tops.values()):
        return set()
    return {mi for mi, sleeved in tops.items() if sleeved}


def chain(arm, body, spec, coll):
    """Цепочка вокруг шеи и кулон в нижней точке петли."""
    mw = arm.matrix_world
    neck = arm.pose.bones["J_Bip_C_Neck"]
    chest = arm.pose.bones["J_Bip_C_UpperChest"]
    base = mw @ neck.head
    up = ((mw @ chest.tail) - (mw @ chest.head)).normalized()      # по груди: наклон головы петлю не кривит
    fwd = mw.to_3x3() @ mathutils.Vector((0.0, -1.0, 0.0))
    fwd = (fwd - up * fwd.dot(up)).normalized()
    side = fwd.cross(up)
    arms = _weights(body, lambda nm: any(p in nm for p in ARM_PARTS))
    co, polys, mats = _evaluated(body)
    over = outer_tops(body)
    tree = BVHTree.FromPolygons(co, [p for p, mi in zip(polys, mats)
                                     if mi not in over and sum(arms[i] for i in p) / len(p) < 0.5])

    def onto(height, d):
        """Поверхность тела на высоте height от основания шеи в направлении d: луч из оси шеи наружу, первый
        выход из тела и слои ткани сразу за ним (LAYERS). Луч снаружи внутрь у основания шеи упирался в плечо,
        и петля ложилась на плечи."""
        o = base + up * height
        hit = tree.ray_cast(o, d, 0.25)
        if hit[0] is None:
            return None
        while True:
            nxt = tree.ray_cast(hit[0] + d * 1e-5, d, LAYERS)
            if nxt[0] is None:
                break
            hit = nxt
        nrm = hit[1] if hit[1].dot(d) > 0.0 else -hit[1]
        return hit[0], nrm.normalized()

    n = 64
    dirs, pts = [], []
    for k in range(n):
        th = 2.0 * math.pi * k / n                  # 0 — спереди
        d = fwd * math.cos(th) + side * math.sin(th)
        front = ((1.0 + math.cos(th)) / 2.0) ** spec["sharp"]
        height = spec["back"] - (spec["back"] + spec["drop"]) * front
        hit = onto(height, d)
        if hit is None:
            continue
        dirs.append((d, height))
        pts.append(hit[0] + hit[1] * (spec["radius"] + spec["gap"]))
    if len(pts) < n // 2:
        return None
    pts = hang(pts, tree, base, up, spec)
    mat = _metal_source(spec["metal"])
    verts, faces = _tube(pts, spec["radius"], closed=True)
    ob = _mesh_object("acc_chain", verts, faces, coll, mat)
    _bind(ob, arm, chest.name)
    out = [ob]
    low = min(range(len(pts)), key=lambda k: (pts[k] - base).dot(up))
    pend = pendant(pts[low], (pts[low] - base).dot(up), onto, fwd, up, spec, mat, coll)
    if pend is not None:
        _bind(pend, arm, chest.name)
        out.append(pend)
    return out


def hang(pts, tree, base, up, spec, steps=240, fall=0.0004, pend=4.0):
    """Цепочка висит на теле: петля той же длины опускается под своим весом (кулон тяжелее — pend), звенья не
    растягиваются, тело не пускает внутрь (ближайшая поверхность). Без веса сглаженная петля сжималась и
    ползла вверх по шее, а точки после сглаживания оставались под кожей."""
    lift = spec["radius"] + spec["gap"]
    m = len(pts)
    rest = sum((pts[(k + 1) % m] - pts[k]).length for k in range(m)) / m
    front = min(range(m), key=lambda k: (pts[k] - base).dot(up))
    weight = [pend if k == front else 1.0 for k in range(m)]

    def collide():
        for k in range(m):
            loc, nrm, _i, _d = tree.find_nearest(pts[k])
            if loc is None:
                continue
            axis = base + up * (pts[k] - base).dot(up)
            out_ = nrm if nrm.dot(pts[k] - axis) > 0.0 else -nrm
            depth = (pts[k] - loc).dot(out_)
            if depth < lift:
                pts[k] = pts[k] + out_ * (lift - depth)

    for _ in range(steps):
        for k in range(m):
            pts[k] = pts[k] - up * (fall * weight[k])
        collide()
        for _ in range(8):
            for k in range(m):
                j = (k + 1) % m
                d = pts[j] - pts[k]
                ln = d.length
                if ln > rest:
                    corr = d * ((ln - rest) / ln / 2.0)
                    pts[k] = pts[k] + corr
                    pts[j] = pts[j] - corr
        collide()
    # сглаживание ступенек сетки тела, с выталкиванием наружу
    for _ in range(3):
        pts = [(pts[k - 1] + pts[k] * 2.0 + pts[(k + 1) % m]) / 4.0 for k in range(m)]
        collide()
    return pts


def pendant(top, height, onto, fwd, up, spec, mat, coll):
    """Кулон под нижней точкой цепочки, плашмя на груди: колечко (ring) или пластинка (bar)."""
    size = 0.012 if spec["pendant"] == "ring" else 0.015
    hit = onto(height - size * 0.6, fwd)
    if hit is None:
        return None
    nrm = hit[1].normalized()
    down = -(up - nrm * up.dot(nrm)).normalized()
    across = down.cross(nrm)
    lift = 0.0009

    def outside(c):
        # кулон висит с цепочки; внутрь тела не уходит
        return c + nrm * max(0.0, (hit[0] - c).dot(nrm) + lift)
    if spec["pendant"] == "ring":
        r = size / 2.0
        c = outside(top + down * (r + spec["radius"]))
        path = [c + (across * math.cos(2 * math.pi * k / 24) + down * math.sin(2 * math.pi * k / 24)) * r
                for k in range(24)]
        verts, faces = _tube(path, 0.0008, closed=True)
    else:
        c0 = outside(top + down * spec["radius"])
        path = [c0 + down * (size * k / 6) for k in range(7)]
        verts, faces = _tube(path, 0.0012, closed=False)
        for end in (0, len(path) - 1):               # торцы пластинки
            ring_ = list(range(end * 8, end * 8 + 8))
            faces.append(tuple(ring_ if end else reversed(ring_)))
    return _mesh_object("acc_pendant", verts, faces, coll, mat)


def add(person, arm, objs, outfit=None):
    """Украшения персонажа person (ITEMS) на поставленную модель в наряде outfit. Возвращает новые объекты."""
    spec = ITEMS.get(person)
    body = next((o for o in objs if o.type == "MESH" and o.name.split(".")[0] == "Body"), None)
    if not spec or body is None:
        return []
    coll = arm.users_collection[0]
    out = []
    if "ring" in spec:
        r = ring(arm, body, spec["ring"], coll)
        if r is not None:
            out.append(r)
    # цепочка не во всех нарядах: дома Джейн её снимает (разработчик, 17.12.2026 — к домашней майке не шла)
    if "chain" in spec and outfit not in spec["chain"].get("skip", ()):
        out += chain(arm, body, spec["chain"], coll) or []
    bpy.context.view_layer.update()
    return out
