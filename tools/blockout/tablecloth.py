"""Скатерть по форме стола: тонкая ткань, огибает край и свисает, на углах — конус складками (03.12.2026).

Прежняя скатерть лежала на 4,5 см выше столешницы и не прилегала к углам — как одеяло (разработчик).
Здесь скатерть строится без симуляции: квадратный лист раскладывается на стол. Точка листа внутри
столешницы ложится на неё; за краем лист огибает кромку по радиусу `BEND` и падает вниз на остаток
расстояния. Стороны висят ровно, на углах лист сходится в конус вокруг угла — так висит квадратная
скатерть, и угол опускается ниже сторон (диагональ длиннее). Складки на углах и лёгкая волна по
низу — синусами, без случайности: повторный запуск даёт ту же скатерть.

Столешница меряется по мешу стола (`TABLE`): верх и прямоугольник у верха. Вещи со стола (`ON_TOP`)
ставятся на скатерть. Прежняя скатерть прячется как `скатерть_старая` (не рендерится).

Запуск в открытом Blender (Консоль Python):
    exec(open(r"C:\\PROJECTS\\VN-netrunners\\tools\\blockout\\tablecloth.py", encoding="utf-8").read(), {"bpy": bpy})
"""

import math

import bmesh
import bpy
from mathutils import Vector

TABLE = "Oslo Dining Table Set.012"
NAME = "скатерть"
OLD = "скатерть_старая"
COLL = "Oslo Dining Table Set"
MATERIAL = "pal_fabric_cream"
ON_TOP = ["Flower in a vase", "Плоскость", "Плоскость.001", "Плоскость.002", "Napkin Holder"]

DROP = 0.25          # свес по сторонам, м
BEND = 0.010         # центр изгиба — на BEND внутрь и вниз от угла столешницы
GAP = 0.002          # зазор между тканью и углом
# радиус изгиба: окружность с центром у угла на (BEND, BEND) проходит над самим углом с зазором GAP.
# Радиус BEND + зазор оставлял острый угол снаружи, и дерево проступало полосой сквозь ткань
RADIUS = BEND * math.sqrt(2.0) + GAP
STEP = 0.015         # шаг сетки листа
BEND_STEPS = 8       # линий сетки на изгибе у кромки
THICK = 0.002        # толщина ткани (Объёмность)
FOLD = 0.035         # глубина складок на углу у низа
WAVE = 0.006         # волна по низу сторон
FLARE = 0.012        # низ чуть отходит от стола


def table_top():
    ob = bpy.data.objects[TABLE]
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    pts = [ob.matrix_world @ v.co for v in me.vertices]
    ev.to_mesh_clear()
    top = max(p.z for p in pts)
    near = [p for p in pts if p.z > top - 0.01]
    return (min(p.x for p in near), max(p.x for p in near),
            min(p.y for p in near), max(p.y for p in near), top)


def drape(u, v, a, b, top):
    """Точка листа (u, v от центра стола) -> точка скатерти (от центра стола)."""
    ai, bi = a - BEND, b - BEND                      # изгиб начинается на BEND внутри кромки
    qx, qy = max(-ai, min(ai, u)), max(-bi, min(bi, v))
    dx, dy = u - qx, v - qy
    d = math.hypot(dx, dy)
    r = RADIUS
    flat = top - BEND + r                            # верх ткани над столешницей
    if d < 1e-9:
        return Vector((u, v, flat))
    nx, ny = dx / d, dy / d
    arc = r * math.pi / 2
    if d < arc:
        h = r * math.sin(d / r)
        dz = r * (1.0 - math.cos(d / r))
    else:
        hang = d - arc
        k = min(1.0, hang / DROP)
        h = r + FLARE * k * k
        dz = r + hang
        corner = abs(u) > ai and abs(v) > bi
        if corner:
            # складки конуса: угол внутри четверти 0…pi/2, три мягкие волны
            phi = math.atan2(abs(dy), abs(dx))
            h += FOLD * k * (0.5 - 0.5 * math.cos(6.0 * phi))
        else:
            t = v if abs(dx) > abs(dy) else u          # вдоль стороны
            h += WAVE * k * math.sin(t * 2.0 * math.pi / 0.22)
    return Vector((qx + nx * h, qy + ny * h, flat - dz))


def axis(half):
    """Координаты линий сетки по оси: ровный шаг, а на изгибе у кромки — часто. При одной клетке на
    изгибе прямой отрезок срезал угол столешницы, и дерево проступало полосой сквозь ткань."""
    full = half + DROP
    n = int(2 * full / STEP) + 1
    pts = {round(-full + 2 * full * i / n, 5) for i in range(n + 1)}
    inner, arc = half - BEND, RADIUS * math.pi / 2
    for k in range(BEND_STEPS + 1):
        d = inner + (arc + 0.004) * k / BEND_STEPS
        pts.update((round(d, 5), round(-d, 5)))
    out = sorted(pts)
    return [x for i, x in enumerate(out) if i == 0 or x - out[i - 1] > 0.0015]


def build():
    x0, x1, y0, y1, top = table_top()
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    a, b = (x1 - x0) / 2, (y1 - y0) / 2
    us, vs = axis(a), axis(b)
    bm = bmesh.new()
    grid = []
    for v in vs:
        row = []
        for u in us:
            p = drape(u, v, a, b, top)
            row.append(bm.verts.new((cx + p.x, cy + p.y, p.z)))
        grid.append(row)
    for j in range(len(vs) - 1):
        for i in range(len(us) - 1):
            bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
    old = bpy.data.objects.get(NAME)
    if old is not None and old.get("vn_tablecloth"):
        me_old = old.data
        bpy.data.objects.remove(old)
        bpy.data.meshes.remove(me_old)
    elif old is not None:                             # первая замена: прежнюю спрятать, не удалять
        old.name = OLD
        old.hide_render = True
        old.hide_set(True)
    me = bpy.data.meshes.new(NAME)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(NAME, me)
    ob["vn_tablecloth"] = True
    (bpy.data.collections.get(COLL) or bpy.context.scene.collection).objects.link(ob)
    me.materials.append(bpy.data.materials.get(MATERIAL))
    sol = ob.modifiers.new("Объёмность", "SOLIDIFY")
    sol.thickness = THICK
    sol.offset = -1.0                                 # толщина вниз, к столу: верх ткани — по окружности изгиба над углом
    surface = top - BEND + RADIUS
    # вещи со стола — на скатерть
    moved = []
    for n in ON_TOP:
        root = bpy.data.objects.get(n)
        if root is None:
            continue
        obs = [root] + list(root.children_recursive)
        zs = [(o.matrix_world @ Vector(c)).z for o in obs if o.type == "MESH" for c in o.bound_box]
        if not zs:
            continue
        dz = surface + 0.0005 - min(zs)
        root.location.z += dz
        moved.append("%s %+.3f" % (n, dz))
    return {"top": round(top, 4), "size": (round(2 * a, 3), round(2 * b, 3)), "faces": len(me.polygons),
            "moved": moved}


RESULT = build()
print("[tablecloth]", RESULT)
