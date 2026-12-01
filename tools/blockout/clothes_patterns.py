"""Заготовки одежды для библиотеки clothes.blend (30.11.2026).

Каждая вещь — половина выкройки у оси x = 0 (вторую даёт модификатор «Зеркало»), ровная сетка
квадратов с шагом 2 см, спинка в 2 см позади переда и сшитые края (бока, шаговый шов, рукава,
плечи). Открыты пояс, низ, манжеты, горловина. Сверху стека «Ткань» с настройками материала и
«Окантовка» (VN_cloth_hem — валик по свободным краям, группу собирает этот же скрипт).
Размеры настоящие, в метрах. Это черновики: разработчик доводит форму руками.

Контур задаётся точками (x, z) против часовой стрелки или по ней — не важно; у каждой точки
метка ребра до следующей: "open" — край остаётся свободным, "sew" — перед и спинка сшиваются,
"axis" — ось зеркала (лежит на x = 0).

Запуск в открытом clothes.blend:
    exec(open(r"C:\\PROJECTS\\VN-netrunners\\tools\\blockout\\clothes_patterns.py", encoding="utf-8").read(), {"bpy": bpy})
Повторный запуск пересобирает вещи из списка GARMENTS; футболку и чужие объекты не трогает.
Только одна вещь: {"bpy": bpy, "ONLY": "cloth_jeans"}.
"""

import math

import bmesh
import bpy
from mathutils import Vector, kdtree

H = 0.02          # шаг сетки, м
GAP = 0.02        # спинка позади переда (+Y)
BOTTOM = 0.3      # низ вещи над полом
HEM_NG = "VN_cloth_hem"
HEM_R = 0.0025    # радиус окантовки, м
OPEN_GAP = 0.004  # половина зазора распахнутого переда: больше порога сварки «Зеркала» (1 мм)

# Настройки «Ткани» по образцу пресетов Blender
CLOTH = {
    "cotton": dict(mass=0.3, stiff=15.0, bend=0.5),
    "denim": dict(mass=1.0, stiff=40.0, bend=10.0),
    "wool": dict(mass=0.4, stiff=15.0, bend=25.0),
}

O, S, A = "open", "sew", "axis"
GARMENTS = [
    # имя, коллекция, x размещения, ткань, материал, контур, необязательно — параметры:
    #   open_front — перед распахнут (вешают расстёгнутым; застёгивают только на персонаже),
    #   open_below — распахнут ниже этой высоты (капюшон над прорезью остаётся цельным),
    #   hole — контур прорези в переде (лицо в капюшоне), спинка под ней целая,
    #   single — один слой без спинки (фартук, шарф)
    ("cloth_jeans", "Одежда · низ", 2.0, "denim", "pal_fabric_blue_mid", [
        ((0.0, 1.02), O), ((-0.21, 1.02), S), ((-0.25, 0.84), S), ((-0.22, 0.45), S),
        ((-0.21, 0.0), O), ((-0.03, 0.0), S), ((-0.05, 0.45), S), ((-0.05, 0.68), S),
        ((-0.02, 0.74), S), ((0.0, 0.76), A)]),
    ("cloth_shorts", "Одежда · низ", 3.0, "denim", "pal_fabric_sand_mid", [
        ((0.0, 0.45), O), ((-0.21, 0.45), S), ((-0.26, 0.28), S),
        ((-0.27, 0.0), O), ((-0.04, 0.0), S), ((-0.05, 0.10), S), ((-0.02, 0.17), S),
        ((0.0, 0.20), A)]),
    ("cloth_skirt", "Одежда · низ", 4.0, "cotton", "pal_fabric_graphite", [
        ((0.0, 0.55), O), ((-0.19, 0.55), S), ((-0.23, 0.42), S),
        ((-0.32, 0.0), O), ((0.0, 0.0), A)]),
    ("cloth_turtleneck", "Одежда · верх", 5.5, "cotton", "pal_fabric_olive_dark", [
        ((0.0, 0.0), O), ((-0.25, 0.0), S), ((-0.25, 0.46), S), ((-0.80, 0.54), O),
        ((-0.80, 0.63), S), ((-0.22, 0.66), S), ((-0.08, 0.69), S), ((-0.08, 0.81), O),
        ((0.0, 0.81), A)]),
    ("cloth_jacket", "Одежда · верх", 7.5, "denim", "pal_fabric_steel_dark", [
        ((0.0, 0.0), O), ((-0.29, 0.0), S), ((-0.29, 0.42), S), ((-0.84, 0.50), O),
        ((-0.84, 0.62), S), ((-0.25, 0.68), S), ((-0.09, 0.72), S), ((-0.10, 0.78), O),
        ((0.0, 0.78), A)], {"open_front": True}),
    ("cloth_coat", "Одежда · верх", 9.5, "wool", "pal_fabric_brown_dark", [
        ((0.0, 0.0), O), ((-0.36, 0.0), S), ((-0.30, 0.78), S), ((-0.85, 0.86), O),
        ((-0.85, 0.99), S), ((-0.26, 1.05), S), ((-0.09, 1.09), S), ((-0.11, 1.16), O),
        ((0.0, 1.16), A)], {"open_front": True}),
    # худи: капюшон — продолжение спинки, в переде прорезь для лица до горловины
    ("cloth_hoodie", "Одежда · верх", 11.5, "cotton", "pal_fabric_grey", [
        ((0.0, 0.0), O), ((-0.27, 0.0), S), ((-0.27, 0.46), S), ((-0.80, 0.54), O),
        ((-0.80, 0.63), S), ((-0.22, 0.66), S), ((-0.09, 0.69), S), ((-0.17, 0.80), S),
        ((-0.18, 0.92), S), ((-0.13, 1.01), S), ((-0.05, 1.05), S), ((0.0, 1.05), A)],
     {"hole": [(0.0, 0.60), (-0.07, 0.66), (-0.12, 0.78), (-0.13, 0.90), (-0.09, 0.98),
               (-0.03, 1.01), (0.0, 1.01)]}),
    ("cloth_hooded_jacket", "Одежда · верх", 13.5, "denim", "pal_fabric_green_dark", [
        ((0.0, 0.0), O), ((-0.29, 0.0), S), ((-0.29, 0.44), S), ((-0.84, 0.52), O),
        ((-0.84, 0.64), S), ((-0.24, 0.68), S), ((-0.10, 0.71), S), ((-0.18, 0.82), S),
        ((-0.19, 0.94), S), ((-0.14, 1.03), S), ((-0.05, 1.07), S), ((0.0, 1.07), A)],
     {"hole": [(0.0, 0.62), (-0.08, 0.68), (-0.13, 0.80), (-0.14, 0.92), (-0.10, 1.00),
               (-0.03, 1.03), (0.0, 1.03)], "open_front": True, "open_below": 1.03}),
    # халат бариста: до бедра, короткий рукав, распахнут
    ("cloth_cafe_smock", "Одежда · верх", 15.2, "cotton", "pal_fabric_cream", [
        ((0.0, 0.0), O), ((-0.30, 0.0), S), ((-0.30, 0.50), S), ((-0.50, 0.58), O),
        ((-0.48, 0.70), S), ((-0.22, 0.74), S), ((-0.09, 0.77), S), ((-0.10, 0.82), O),
        ((0.0, 0.82), A)], {"open_front": True}),
    # фартук: один слой — нагрудник, лямка через шею, завязки на поясе
    ("cloth_apron", "Одежда · аксессуары", 16.8, "cotton", "pal_fabric_brown_mid", [
        ((0.0, 0.0), O), ((-0.30, 0.0), O), ((-0.30, 0.55), O), ((-0.62, 0.55), O),
        ((-0.62, 0.59), O), ((-0.30, 0.59), O), ((-0.30, 0.62), O), ((-0.13, 0.72), O),
        ((-0.13, 0.90), O), ((-0.04, 1.30), O), ((0.0, 1.30), A), ((0.0, 1.26), O),
        ((-0.09, 0.92), O), ((0.0, 0.92), A)], {"single": True}),
    # шарф: один слой 1,6 × 0,2 м
    ("cloth_scarf", "Одежда · аксессуары", 18.4, "wool", "pal_fabric_red_dark", [
        ((0.0, 0.0), O), ((-0.80, 0.0), O), ((-0.80, 0.20), O), ((0.0, 0.20), A)],
     {"single": True}),
]


def inside(poly, x, z):
    ins = False
    n = len(poly)
    for i in range(n):
        x1, z1 = poly[i]
        x2, z2 = poly[(i + 1) % n]
        if (z1 > z) != (z2 > z):
            if x < x1 + (z - z1) * (x2 - x1) / (z2 - z1):
                ins = not ins
    return ins


def nearest_on_outline(edges, p):
    """Ближайшая точка контура и метка её ребра."""
    best = None
    for (a, b, lab) in edges:
        ab = b - a
        t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
        q = a + ab * t
        d = (q - p).length
        if best is None or d < best[0]:
            best = (d, q, lab)
    return best[1], best[2]


def build_mesh(outline, opts):
    pts = [Vector(p) for p, _ in outline]
    poly = [tuple(p) for p in pts]
    edges = [(pts[i], pts[(i + 1) % len(pts)], outline[i][1]) for i in range(len(pts))]
    free = [e for e in edges if e[2] != A]
    xmin = min(p.x for p in pts)
    zmin = min(p.y for p in pts)
    zmax = max(p.y for p in pts)

    cells = set()
    for i in range(int(math.ceil(-xmin / H)) + 1):
        for k in range(int(math.ceil((zmax - zmin) / H)) + 1):
            x0, z0 = -(i + 1) * H, zmin + k * H
            n = sum(inside(poly, x0 + (a + 0.5) * H / 4, z0 + (b + 0.5) * H / 4)
                    for a in range(4) for b in range(4))
            if n >= 8:
                cells.add((i, k))
    changed = True
    while changed:              # клетки, висящие на одном углу, — прочь
        changed = False
        for c in list(cells):
            i, k = c
            if sum((i + di, k + dk) in cells for di, dk in ((1, 0), (-1, 0), (0, 1), (0, -1))) <= 1:
                cells.discard(c)
                changed = True

    bm = bmesh.new()
    V = {}

    def vert(i, k):
        if (i, k) not in V:
            V[(i, k)] = bm.verts.new((-i * H, 0.0, zmin + k * H))
        return V[(i, k)]
    for (i, k) in cells:
        bm.faces.new((vert(i, k), vert(i + 1, k), vert(i + 1, k + 1), vert(i, k + 1)))

    # граница: ось зеркала или контур
    bnd = {v for e in bm.edges if e.is_boundary for v in e.verts}
    seam, outer = set(), set()
    for v in bnd:
        p = Vector((v.co.x, v.co.z))
        q, lab = nearest_on_outline(edges, p)
        if lab == A and abs(v.co.x) < 1e-6:
            seam.add(v)
        else:
            outer.add(v)

    def snap(v):
        q, _ = nearest_on_outline(free, Vector((v.co.x, v.co.z)))
        v.co.x, v.co.z = q.x, q.y
    for v in outer:
        snap(v)
    # углы контура — ближайшая вершина ровно в угол
    # (и углы на оси — низ кофты, верх пояса: иначе вершина уезжает по оси и даёт зазубрину)
    pinned = set()
    for p in pts:
        cand = [v for v in outer | seam if v not in pinned]
        v = min(cand, key=lambda v: (Vector((v.co.x, v.co.z)) - p).length)
        v.co.x, v.co.z = p.x, p.y
        pinned.add(v)
        if abs(p.x) < 1e-6:
            outer.discard(v)
            seam.add(v)
    for _ in range(30):
        for v in outer - pinned:
            nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
            if len(nb) == 2:
                v.co = v.co * 0.5 + (nb[0].co + nb[1].co) * 0.25
                snap(v)
        for v in bm.verts:
            if v in bnd:
                continue
            nb = [e.other_vert(v).co for e in v.link_edges]
            v.co = v.co * 0.5 + sum(nb, Vector()) / len(nb) * 0.5
    # вершины контура, легшие на ось (промежность), — тоже шов: «Зеркало» их сварит
    for v in list(outer):
        if abs(v.co.x) < 0.002:
            outer.discard(v)
            seam.add(v)
    for v in seam:
        v.co.x = 0.0

    # какие края шить: метка ребра контура у середины края
    sew_edges = []
    for e in bm.edges:
        if not e.is_boundary:
            continue
        a, b = e.verts
        if a in seam and b in seam:
            continue
        mid = (a.co + b.co) * 0.5
        _, lab = nearest_on_outline(free, Vector((mid.x, mid.z)))
        if lab == S:
            sew_edges.append((a, b))

    if opts.get("single"):                  # один слой: фартук, шарф
        for v in bm.verts:
            v.co.z += BOTTOM - zmin
        for f in bm.faces:
            f.smooth = True
        return bm, 0

    front_faces = list(bm.faces)
    front_verts = list(bm.verts)          # vert_map у duplicate ведёт в обе стороны — перед берём отсюда
    ret = bmesh.ops.duplicate(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces))
    vmap = ret["vert_map"]
    for g in ret["geom"]:
        if isinstance(g, bmesh.types.BMVert):
            g.co.y += GAP
    bmesh.ops.reverse_faces(bm, faces=[g for g in ret["geom"] if isinstance(g, bmesh.types.BMFace)])

    # прорезь в переде (лицо в капюшоне): спинка целая, перед без граней внутри контура прорези
    hole = opts.get("hole")
    if hole:
        hpts = [Vector(p) for p in hole]
        hpoly = [tuple(p) for p in hpts]
        hedges = [(hpts[i], hpts[(i + 1) % len(hpts)], O) for i in range(len(hpts))
                  if not (abs(hpts[i].x) < 1e-6 and abs(hpts[(i + 1) % len(hpts)].x) < 1e-6)]
        dead = [f for f in front_faces
                if inside(hpoly, f.calc_center_median().x, f.calc_center_median().z)]
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        alive = {v for f in bm.faces for v in f.verts}
        front_v = {v for v in front_verts if v in alive}
        hb = {v for v in front_v if any(e.is_boundary for e in v.link_edges)} - outer - seam

        def hsnap(v):
            q, _ = nearest_on_outline(hedges, Vector((v.co.x, v.co.z)))
            v.co.x, v.co.z = q.x, q.y
        for v in hb:
            hsnap(v)
        hpin = set()
        for p in hpts:
            if abs(p.x) < 1e-6 or not hb:
                continue
            v = min(hb - hpin or hb, key=lambda v: (Vector((v.co.x, v.co.z)) - p).length)
            v.co.x, v.co.z = p.x, p.y
            hpin.add(v)
        for _ in range(20):
            for v in hb - hpin:
                nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
                if len(nb) == 2:
                    v.co = v.co * 0.5 + (nb[0].co + nb[1].co) * 0.25
                    hsnap(v)
        sew_edges = [(a, b) for a, b in sew_edges if a in alive and b in alive and bm.edges.get((a, b))]
        seam = {v for v in seam if v in alive}

    # распахнутый перед: вершины переда на оси отходят от неё, «Зеркало» их не сваривает
    if opts.get("open_front"):
        below = opts.get("open_below")
        for v in seam:
            if v.is_valid and (below is None or v.co.z < below - 1e-6):
                v.co.x = -OPEN_GAP

    for a, b in sew_edges:
        bm.faces.new((a, b, vmap[b], vmap[a]))
    for v in bm.verts:
        v.co.z += BOTTOM - zmin
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = True
    return bm, len(sew_edges)


HEM_VERSION = 2   # 2: валик берёт первый материал вещи (в версии 1 он оставался без материала — белый)


def hem_group():
    """Валик по свободным краям. Пересобирается, если группа в файле старой версии."""
    ng = bpy.data.node_groups.get(HEM_NG)
    if ng is not None and ng.get("vn_version") == HEM_VERSION:
        return ng
    if ng is None:
        ng = bpy.data.node_groups.new(HEM_NG, "GeometryNodeTree")
    ng.nodes.clear()
    ng.interface.clear()
    ng["vn_version"] = HEM_VERSION
    ng.interface.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    r = ng.interface.new_socket("Радиус окантовки", in_out="INPUT", socket_type="NodeSocketFloat")
    r.default_value, r.min_value, r.subtype = HEM_R, 0.0, "DISTANCE"
    ng.interface.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    N, L = ng.nodes, ng.links
    gi, go = N.new("NodeGroupInput"), N.new("NodeGroupOutput")
    nb = N.new("GeometryNodeInputMeshEdgeNeighbors")
    cmp = N.new("FunctionNodeCompare")
    cmp.data_type, cmp.operation = "INT", "EQUAL"
    cmp.inputs["B"].default_value = 1
    m2c = N.new("GeometryNodeMeshToCurve")
    circ = N.new("GeometryNodeCurvePrimitiveCircle")
    circ.inputs["Resolution"].default_value = 6
    c2m = N.new("GeometryNodeCurveToMesh")
    smooth = N.new("GeometryNodeSetShadeSmooth")
    # Валик помечается атрибутом: после соединения ему ставится материал № 0 — первый материал вещи.
    # Без этого у валика пустой слот материала, и он рисуется белым.
    mark = N.new("GeometryNodeStoreNamedAttribute")
    mark.data_type, mark.domain = "BOOLEAN", "FACE"
    mark.inputs["Name"].default_value = "vn_hem"
    mark.inputs["Value"].default_value = True
    join = N.new("GeometryNodeJoinGeometry")
    flag = N.new("GeometryNodeInputNamedAttribute")
    flag.data_type = "BOOLEAN"
    flag.inputs["Name"].default_value = "vn_hem"
    setmat = N.new("GeometryNodeSetMaterialIndex")
    setmat.inputs["Material Index"].default_value = 0
    drop = N.new("GeometryNodeRemoveAttribute")
    drop.inputs["Name"].default_value = "vn_hem"
    L.new(nb.outputs["Face Count"], cmp.inputs["A"])
    L.new(gi.outputs[0], m2c.inputs["Mesh"])
    L.new(cmp.outputs[0], m2c.inputs["Selection"])
    L.new(gi.outputs[1], circ.inputs["Radius"])
    L.new(m2c.outputs[0], c2m.inputs["Curve"])
    L.new(circ.outputs[0], c2m.inputs["Profile Curve"])
    L.new(c2m.outputs[0], smooth.inputs["Geometry"])
    L.new(smooth.outputs[0], mark.inputs["Geometry"])
    L.new(mark.outputs[0], join.inputs[0])
    L.new(gi.outputs[0], join.inputs[0])
    L.new(join.outputs[0], setmat.inputs["Geometry"])
    L.new(flag.outputs["Attribute"], setmat.inputs["Selection"])
    L.new(setmat.outputs[0], drop.inputs["Geometry"])
    L.new(drop.outputs[0], go.inputs[0])
    for i, n in enumerate((gi, nb, cmp, m2c, circ, c2m, smooth, mark, join, flag, setmat, drop, go)):
        n.location = (i * 200, 0)
    return ng


def make(name, coll_name, x, fabric, mat, outline, opts=None):
    old = bpy.data.objects.get(name)
    if old is not None:
        me_old = old.data
        bpy.data.objects.remove(old)
        if me_old.users == 0:
            bpy.data.meshes.remove(me_old)
    bm, sewn = build_mesh(outline, opts or {})
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    ob.location.x = x
    coll = bpy.data.collections.get(coll_name) or bpy.context.scene.collection
    coll.objects.link(ob)
    if mat in bpy.data.materials:
        me.materials.append(bpy.data.materials[mat])
    mi = ob.modifiers.new("Зеркало", "MIRROR")
    mi.use_clip = True
    mi.use_mirror_merge = True
    cl = ob.modifiers.new("Ткань", "CLOTH")
    cl.show_viewport = cl.show_render = False   # включается у той вещи, которую сейчас симулируют
    c = CLOTH[fabric]
    s = cl.settings
    s.quality = 10
    s.mass = c["mass"]
    s.tension_stiffness = s.compression_stiffness = s.shear_stiffness = c["stiff"]
    s.bending_stiffness = c["bend"]
    cs = cl.collision_settings
    cs.distance_min = 0.004
    cs.use_self_collision = True
    cs.self_distance_min = 0.003
    gn = ob.modifiers.new("Окантовка", "NODES")
    gn.node_group = hem_group()
    return len(me.polygons), sewn


def main():
    only = globals().get("ONLY")
    out = {}
    for g in GARMENTS:
        if only and g[0] != only:
            continue
        out[g[0]] = make(*g)
    print("[clothes_patterns]", out)
    return out


RESULT = main()
