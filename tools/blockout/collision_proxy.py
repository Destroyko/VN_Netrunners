"""Опора-заменитель для тонкой вешалки или крючка (01.12.2026).

Ткань в Blender не пускает свои вершины сквозь опору, а вот тонкая опора (плечики вешалки 6 мм)
проходит сквозь грани ткани между вершинами: клетка ткани 1,5–2 см, перекладина тоньше. Поэтому
ткань сталкивается не с самой вешалкой, а с плоской пластиной её силуэта толщиной ~1,4 см:
выпуклая оболочка вешалки в её плоскости, без крючка. Пластина ложится в коллекцию
«_опоры (столкновения)», видна каркасом и в рендер не идёт; у настоящей вешалки столкновение
снимается — она остаётся только для вида.

Запуск в открытом Blender: выделить вешалку и
    exec(open(r"C:\\PROJECTS\\VN-netrunners\\tools\\blockout\\collision_proxy.py", encoding="utf-8").read(), {"bpy": bpy})
Параметры — переменными в том же словаре: THICK (толщина в метрах), HOOK (доля высоты сверху,
которую отрезать — крючок; 0 — ничего не резать).
Повторный запуск пересоздаёт пластину этой вешалки.
"""

import bmesh
import bpy
from mathutils import geometry

THICK = globals().get("THICK", 0.014)    # меньше зазора между передом и спинкой вещи (2 см)
HOOK = globals().get("HOOK", 0.35)       # верхняя часть силуэта — крючок, он в горловине
COLL = "_опоры (столкновения)"


def main():
    src = bpy.context.active_object
    if src is None or src.type != "MESH":
        raise SystemExit("выделите вешалку (меш)")
    vs = [v.co for v in src.data.vertices]
    dims = [max(v[i] for v in vs) - min(v[i] for v in vs) for i in range(3)]
    thin = dims.index(min(dims))                       # ось толщины вешалки
    up = 2 if thin != 2 else 1                         # высота силуэта
    side = ({0, 1, 2} - {thin, up}).pop()
    top = max(v[up] for v in vs)
    low = min(v[up] for v in vs)
    cut = top - (top - low) * HOOK
    pts = [(v[side], v[up]) for v in vs if v[up] <= cut]
    ring = [pts[i] for i in geometry.convex_hull_2d(pts)]
    t = THICK / src.matrix_world.to_scale()[thin] / 2
    mid = (max(v[thin] for v in vs) + min(v[thin] for v in vs)) / 2

    def co(a, b, d):
        c = [0.0, 0.0, 0.0]
        c[side], c[up], c[thin] = a, b, mid + d
        return c

    name = "proxy_" + src.name
    old = bpy.data.objects.get(name)
    if old is not None:
        me_old = old.data
        bpy.data.objects.remove(old)
        bpy.data.meshes.remove(me_old)
    bm = bmesh.new()
    f = [bm.verts.new(co(a, b, -t)) for a, b in ring]
    k = [bm.verts.new(co(a, b, t)) for a, b in ring]
    bm.faces.new(f)
    bm.faces.new(list(reversed(k)))
    n = len(ring)
    for i in range(n):
        bm.faces.new((f[i], f[(i + 1) % n], k[(i + 1) % n], k[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    ob.matrix_world = src.matrix_world.copy()
    (bpy.data.collections.get(COLL) or bpy.context.scene.collection).objects.link(ob)
    ob.display_type = "WIRE"
    ob.hide_render = True
    ob.modifiers.new("Столкновение", "COLLISION")
    ob.collision.thickness_outer = 0.003
    ob.collision.thickness_inner = 0.005
    ob.collision.cloth_friction = 5.0
    for m in list(src.modifiers):
        if m.type == "COLLISION":
            src.modifiers.remove(m)
    print("[collision_proxy] %s: %d точек контура, толщина %.3f м" % (name, n, THICK))


main()
