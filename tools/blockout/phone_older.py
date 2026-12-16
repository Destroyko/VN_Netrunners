"""Телефон героя старее (решение 05.12.2026): толще рамка, физические кнопки под экраном.

    & "...blender.exe" -b assets\\_source\\blockout\\smartphone_example.blend ^
        --python tools\\blockout\\phone_older.py

Разработчик: модель была похожа на почти безрамочный флагман, а у героя недорогой телефон.
Корпус (`Body phone`) не меняется: экран в нём — отдельный кусок сетки поверх сплошной передней
панели, поэтому экран просто уменьшается и сдвигается, а пластик панели вокруг него становится
рамкой. Пропорции экрана сохраняются (масштаб одинаковый по обеим осям): от них зависит вёрстка
приложений телефона в игре.

Мелкие детали лицевой стороны — отдельные объекты, дети корпуса (имена `phone_part_*`):
под экраном — одна физическая кнопка «домой» с ободком (16.12.2026: значки ◁ и □ по бокам убраны —
в игре кнопка одна), над экраном — динамик, фронтальная камера и датчик. Углы экрана почти прямые. Скрипт повторяемый:
размер экрана считается от корпуса (а не от прежнего экрана), детали пересоздаются заново.
Перед первым сохранением копия прежнего файла кладётся в `old_scenes/`.
"""

import math
import os
import shutil
import sys

import bmesh
import bpy
import mathutils

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import cel_shader as C  # noqa: E402
import palette as P  # noqa: E402
import phone_frames as F  # noqa: E402

BACKUP = os.path.join(F.ROOT, "assets", "_source", "blockout", "old_scenes",
                      "smartphone_example_before_older_20261216.blend")
PART = "phone_part_"

# Рамка, см от края силуэта корпуса до края экрана. Низ получается сам (что осталось по высоте).
SIDE = 0.50
TOP = 0.85

# Скругление углов экрана, см (16.12.2026, разработчик: у старых телефонов дисплей прямоугольный,
# прежнее скругление ~5 мм — от безрамочного флагмана). Совсем без скругления подразделение модели
# всё равно чуть сгладит угол.
SCREEN_CORNER = 0.08

# Детали лицевой стороны. Размеры — см; z — высота верха над передней панелью корпуса (низ
# деталей утоплен в панель на SINK, чтобы не висели над её сглаженной поверхностью).
SINK = 0.02
HOME = {"half": (0.50, 0.14), "z": 0.045, "rim": 0.03, "rim_z": 0.025}
EARPIECE = {"half": (0.45, 0.045), "z": 0.004}
CAMERA = {"x": 1.25, "r": 0.11, "lens": 0.06, "z": 0.006, "lens_z": 0.010}
SENSOR = {"x": -1.0, "r": 0.045, "z": 0.004}
MATERIALS = {"button": "pal_plastic_black", "rim": "pal_metal_silver", "hole": "pal_plastic_black", "lens": "pal_plastic_blue_deep"}


class Frame:
    """Оси лицевой стороны корпуса: x — вправо, y — вверх вдоль экрана, z — наружу (см).

    Начало — середина силуэта корпуса, z = 0 — передняя панель корпуса."""

    def __init__(self, ob):
        centre, normal, up, right, _ = F.screen_frame(ob)
        self.n, self.u, self.r = normal, up, right
        body = self.body_verts(ob)
        pts = [ob.matrix_world @ ob.data.vertices[i].co for i in body]
        xs = [(p - centre).dot(right) for p in pts]
        ys = [(p - centre).dot(up) for p in pts]
        zs = [(p - centre).dot(normal) for p in pts]
        self.origin = centre + right * ((max(xs) + min(xs)) / 2) + up * ((max(ys) + min(ys)) / 2) \
            + normal * max(zs)
        self.half_w = (max(xs) - min(xs)) / 2 * 100
        self.half_h = (max(ys) - min(ys)) / 2 * 100

    @staticmethod
    def body_verts(ob):
        """Вершины корпуса: всё, что не экран."""
        screen = screen_verts(ob)
        return [v.index for v in ob.data.vertices if v.index not in screen]

    def world(self, x, y, z):
        return self.origin + (self.r * x + self.u * y + self.n * z) / 100.0

    def local(self, p):
        d = (p - self.origin) * 100.0
        return d.dot(self.r), d.dot(self.u), d.dot(self.n)


def screen_verts(ob):
    index = [i for i, s in enumerate(ob.material_slots) if s.material and s.material.name == F.SCREEN_MATERIAL][0]
    return {v for p in ob.data.polygons if p.material_index == index for v in p.vertices}


def shrink_screen(ob, fr):
    """Экран — одинаковый масштаб по ширине и высоте, верх на TOP от края корпуса."""
    me = ob.data
    mw, inv = ob.matrix_world, ob.matrix_world.inverted()
    idx = sorted(screen_verts(ob))
    loc = [fr.local(mw @ me.vertices[i].co) for i in idx]
    xs, ys = [p[0] for p in loc], [p[1] for p in loc]
    cx, cy = (max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2
    half_w, half_h = (max(xs) - min(xs)) / 2, (max(ys) - min(ys)) / 2
    s = (fr.half_w - SIDE) / half_w
    new_half_h = half_h * s
    new_cy = fr.half_h - TOP - new_half_h
    for i, (x, y, z) in zip(idx, loc):
        me.vertices[i].co = inv @ fr.world((x - cx) * s, (y - cy) * s + new_cy, z)
    me.update()
    bottom = fr.half_h + (new_cy - new_half_h)
    print("[phone_older] экран %.2f×%.2f см (масштаб %.4f), рамка: бок %.2f, верх %.2f, низ %.2f см"
          % (2 * half_w * s, 2 * new_half_h, s, SIDE, TOP, bottom))
    return new_cy - new_half_h, new_cy + new_half_h


def corner_reach(theta, R, r):
    """Расстояние от центра угловой дуги радиуса R до контура со скруглением r по лучу под углом theta.

    Угловой квадрат [0, R]×[0, R] от центра прежней дуги: стороны квадрата — прямые края экрана,
    угол скруглён радиусом r с центром (R - r, R - r)."""
    dx, dy = math.cos(theta), math.sin(theta)
    t = min(R / dx if dx > 1e-9 else 1e9, R / dy if dy > 1e-9 else 1e9)
    if dx * t <= R - r + 1e-9 or dy * t <= R - r + 1e-9:
        return t                                        # луч упирается в прямой край
    c = R - r                                           # пересечение с дугой: |t·d - (c, c)| = r
    b = dx * c + dy * c
    return b + math.sqrt(max(b * b - (2 * c * c - r * r), 0.0))


def tighten_corners(ob, fr, r):
    """Углы экрана: скругление уменьшается до r. Точки углового квадрата сдвигаются по лучу от
    центра прежней дуги — прямые края экрана остаются на месте, повторный запуск ничего не меняет."""
    me = ob.data
    mw, inv = ob.matrix_world, ob.matrix_world.inverted()
    idx = sorted(screen_verts(ob))
    loc = [fr.local(mw @ me.vertices[i].co) for i in idx]
    xs, ys = [p[0] for p in loc], [p[1] for p in loc]
    cx, cy = (max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2
    hw, hh = (max(xs) - min(xs)) / 2, (max(ys) - min(ys)) / 2
    # прежний радиус: где кончается прямой верхний край
    edge = [abs(x - cx) for x, y, _ in loc if y - cy > hh - 1e-4]
    R = hw - max(edge)
    if R <= r + 1e-4:
        print("[phone_older] углы экрана уже %.3f см" % R)
        return
    for i, (x, y, z) in zip(idx, loc):
        u, v = abs(x - cx) - (hw - R), abs(y - cy) - (hh - R)
        if u <= 0.0 or v <= 0.0:
            continue
        k = corner_reach(math.atan2(v, u), R, r) / R
        nx = cx + math.copysign(hw - R + u * k, x - cx)
        ny = cy + math.copysign(hh - R + v * k, y - cy)
        me.vertices[i].co = inv @ fr.world(nx, ny, z)
    me.update()
    print("[phone_older] углы экрана: радиус %.3f → %.3f см" % (R, r))


# --- Контуры деталей (в плоскости лицевой стороны, см) -----------------------------------

def rounded_rect(cx, cy, hw, hh, r, seg=8):
    r = min(r, hw, hh)
    pts = []
    for qx, qy, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        ox, oy = cx + qx * (hw - r), cy + qy * (hh - r)
        for k in range(seg + 1):
            a = math.radians(a0 + 90.0 * k / seg)
            pts.append((ox + r * math.cos(a), oy + r * math.sin(a)))
    return pts


def circle(cx, cy, r, seg=32):
    return [(cx + r * math.cos(2 * math.pi * k / seg), cy + r * math.sin(2 * math.pi * k / seg)) for k in range(seg)]


# --- Сетка --------------------------------------------------------------------------------

def solid(bm, fr, outline, z0, z1):
    """Плоская плашка по контуру: низ, верх, стенки."""
    lo = [bm.verts.new(fr.world(x, y, z0)) for x, y in outline]
    hi = [bm.verts.new(fr.world(x, y, z1)) for x, y in outline]
    bm.faces.new(list(reversed(lo)))
    bm.faces.new(hi)
    n = len(outline)
    for k in range(n):
        bm.faces.new((lo[k], lo[(k + 1) % n], hi[(k + 1) % n], hi[k]))


def ring(bm, fr, outer, inner, z0, z1):
    """Кольцо между двумя контурами с одинаковым числом точек (обводка значка, ободок)."""
    n = len(outer)
    lo_o = [bm.verts.new(fr.world(x, y, z0)) for x, y in outer]
    hi_o = [bm.verts.new(fr.world(x, y, z1)) for x, y in outer]
    lo_i = [bm.verts.new(fr.world(x, y, z0)) for x, y in inner]
    hi_i = [bm.verts.new(fr.world(x, y, z1)) for x, y in inner]
    for k in range(n):
        j = (k + 1) % n
        bm.faces.new((hi_o[k], hi_o[j], hi_i[j], hi_i[k]))
        bm.faces.new((lo_o[j], lo_o[k], lo_i[k], lo_i[j]))
        bm.faces.new((lo_o[k], lo_o[j], hi_o[j], hi_o[k]))
        bm.faces.new((lo_i[j], lo_i[k], hi_i[k], hi_i[j]))


def material(name):
    mat = bpy.data.materials.get(name)
    if mat is None:
        kind, colour, _ = P.parse_name(name)
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        light = C.build(mat.node_tree, P.srgb(P.COLORS[colour]), None, None, None, None, kind)
        C.surface(mat, kind)
        mat.diffuse_color = (*light, 1.0)
    return mat


def part(body, fr, name, mat_key, build):
    bm = bmesh.new()
    build(bm)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(PART + name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material(MATERIALS[mat_key]))
    ob = bpy.data.objects.new(PART + name, me)
    for coll in body.users_collection:
        coll.objects.link(ob)
    ob.parent = body
    ob.matrix_parent_inverse = body.matrix_world.inverted()
    return ob


def build_parts(body, fr, screen_bottom, screen_top):
    for ob in [o for o in bpy.data.objects if o.name.startswith(PART)]:
        me = ob.data
        bpy.data.objects.remove(ob)
        bpy.data.meshes.remove(me)
    # середины полос рамки; край корпуса скруглён (~1 мм), поэтому середина чуть ближе к экрану
    chin = (screen_bottom + (-fr.half_h + 0.1)) / 2
    brow = (screen_top + (fr.half_h - 0.1)) / 2
    lo = -SINK
    h = HOME
    hw, hh = h["half"]
    part(body, fr, "home", "button",
         lambda bm: solid(bm, fr, rounded_rect(0, chin, hw, hh, hh), lo, h["z"]))
    part(body, fr, "home_rim", "rim",
         lambda bm: ring(bm, fr, rounded_rect(0, chin, hw + h["rim"], hh + h["rim"], hh + h["rim"]),
                         rounded_rect(0, chin, hw, hh, hh), lo, h["rim_z"]))
    e = EARPIECE
    part(body, fr, "earpiece", "hole",
         lambda bm: solid(bm, fr, rounded_rect(0, brow, e["half"][0], e["half"][1], e["half"][1]), lo, e["z"]))
    c = CAMERA
    part(body, fr, "camera", "hole", lambda bm: solid(bm, fr, circle(c["x"], brow, c["r"]), lo, c["z"]))
    part(body, fr, "camera_lens", "lens",
         lambda bm: solid(bm, fr, circle(c["x"], brow, c["lens"]), lo, c["lens_z"]))
    s = SENSOR
    part(body, fr, "sensor", "hole", lambda bm: solid(bm, fr, circle(s["x"], brow, s["r"], 16), lo, s["z"]))
    C.unify_light_groups()


def main():
    path = bpy.data.filepath
    if not os.path.exists(BACKUP):
        os.makedirs(os.path.dirname(BACKUP), exist_ok=True)
        shutil.copy2(path, BACKUP)
        print("[phone_older] копия прежней модели: %s" % BACKUP)
    body = bpy.data.objects[F.BODY]
    fr = Frame(body)
    bottom, top = shrink_screen(body, fr)
    tighten_corners(body, fr, SCREEN_CORNER)
    build_parts(body, fr, bottom, top)
    bpy.ops.wm.save_mainfile()
    print("[phone_older] сохранено: %s" % path)


if __name__ == "__main__":
    main()
