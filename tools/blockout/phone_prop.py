"""Смартфон Джейн — вещь сцены `prop_phone_jane` (поза `jane_sofa_phone`, на кисть ставит `wear`).

Был брусок; разработчик 13.12.2026: «хотя бы похожим на телефон». В кадре дивана телефон — несколько
пикселей, поэтому формы хватает простой: скруглённый корпус с фаской по ребру, утопленный экран в рамке
и блок камер на спинке. Размер — как подобрал разработчик под её руку (берётся с текущей сетки объекта).

Оси сетки: x — ширина, y — длина (верх телефона +y), z — к экрану. В этих осях записана матрица `wear`
в позе, поэтому центр и оси сохраняются при пересборке. Объект скрыт: в кадре видна только копия на кисти.

В открытом Blender: `import phone_prop as PH; PH.build()`.
"""

import math

import bmesh
import bpy
from mathutils import Vector

NAME = "prop_phone_jane"
COLL = "Джейн · техника"
SIZE = (0.062, 0.128, 0.007)            # ширина, длина, толщина — если объекта ещё нет
MAT = {"body": "pal_metal_graphite", "screen": "pal_glow_screen", "camera": "pal_metal_black"}
CORNER = 0.18                           # радиус угла корпуса — доля ширины
BEZEL = 0.0022                          # рамка вокруг экрана
RIM = 0.0012                            # фаска по ребру корпуса


def _rounded(bm, w, l, r, z, seg=6):
    """Скруглённый прямоугольник w×l с углами r на высоте z — вершины по кругу."""
    vs = []
    for cx, cy, a0 in ((w / 2 - r, l / 2 - r, 0), (-w / 2 + r, l / 2 - r, 90),
                       (-w / 2 + r, -l / 2 + r, 180), (w / 2 - r, -l / 2 + r, 270)):
        for i in range(seg + 1):
            a = math.radians(a0 + 90 * i / seg)
            vs.append(bm.verts.new((cx + r * math.cos(a), cy + r * math.sin(a), z)))
    return bm.faces.new(vs)


def _slab(bm, w, l, r, z0, z1, center=(0.0, 0.0)):
    """Скруглённая плита от z0 до z1; возвращает (верхняя грань, нижняя грань)."""
    base = _rounded(bm, w, l, r, z0)
    ext = bmesh.ops.extrude_face_region(bm, geom=[base])
    top_verts = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]
    for v in top_verts:
        v.co.z = z1
    for v in list(base.verts) + top_verts:
        v.co.x += center[0]
        v.co.y += center[1]
    top = next(g for g in ext["geom"] if isinstance(g, bmesh.types.BMFace))
    if z1 < z0:
        top.normal_flip()
    else:
        base.normal_flip()
    return top, base


def _mesh(w, l, t):
    bm = bmesh.new()
    _slab(bm, w, l, w * CORNER, -t / 2, t / 2)
    bm.normal_update()
    rim = [e for e in bm.edges if all(abs(abs(v.co.z) - t / 2) < 1e-6 for v in e.verts)
           and len(e.link_faces) == 2 and any(abs(f.normal.z) > 0.9 for f in e.link_faces)]
    bmesh.ops.bevel(bm, geom=rim, offset=RIM, segments=2, affect="EDGES", profile=0.5)
    bm.normal_update()
    front = max((f for f in bm.faces if f.normal.z > 0.99), key=lambda f: f.calc_area())
    for f in bm.faces:
        f.material_index = 0
    bmesh.ops.inset_region(bm, faces=[front], thickness=BEZEL, depth=-0.0003)
    front.material_index = 1                                    # экран
    # блок камер на спинке у верхнего угла: все его грани — свой материал
    s = w * 0.36
    known = set(bm.faces)
    _slab(bm, s, s, s * 0.28, -t / 2, -t / 2 - 0.0012, center=(-w / 2 + 0.005 + s / 2, l / 2 - 0.005 - s / 2))
    for f in bm.faces:
        if f not in known:
            f.material_index = 2
    me = bpy.data.meshes.new(NAME)
    bm.to_mesh(me)
    bm.free()
    for key in ("body", "screen", "camera"):
        me.materials.append(bpy.data.materials.get(MAT[key]))
    return me


def build():
    ob = bpy.data.objects.get(NAME)
    if ob is not None:
        lo = Vector([min(v.co[i] for v in ob.data.vertices) for i in range(3)])
        hi = Vector([max(v.co[i] for v in ob.data.vertices) for i in range(3)])
        # блок камер выступает со спинки: толщина корпуса — по передней половине
        w, l = hi.x - lo.x, hi.y - lo.y
        t = 2 * hi.z
        old = ob.data
        ob.data = _mesh(w, l, t)
        if old.users == 0:
            bpy.data.meshes.remove(old)
    else:
        ob = bpy.data.objects.new(NAME, _mesh(*SIZE))
        bpy.data.collections[COLL].objects.link(ob)
        ob.hide_viewport = ob.hide_render = True
    ob.data.name = NAME
    return ob
