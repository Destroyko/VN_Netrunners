"""Дверные ручки: розетка, шейка, рычаг и фиксатор под ручкой — вместо скруглённых брусков (03.12.2026).

Старые ручки (три бруска металла, скруглённые `apartment_layout2.round_handles`) читались плохо:
фаска брала материал полотна, и ручка выходила деревянной с металлическими торцами. Здесь
бруски удаляются, а по их месту строится обычная нажимная ручка межкомнатной двери:

    розетка  — круглая накладка ø 52 мм, 9 мм от полотна;
    шейка    — ø 18 мм, выносит рычаг на 3 см от розетки;
    рычаг    — 12,5 см к середине полотна, круглый в сечении, конец скруглён;
    фиксатор — маленькая розетка ø 38 мм на 8,5 см ниже, с поворотной планкой.

Цвет — `MAT`, светлый сатиновый металл. Свет в коридоре ровный, объёма на ручке почти не видно, и
читает её силуэт и контраст с полотном: чёрная ручка выходила наклейкой, светлая похожа на
обычную хромированную. Где ручка и в какую сторону рычаг — по старым брускам: пластина даёт
центр розетки и сторону полотна, рычаг — направление. Меш общий у копий двери — правится один
раз (метка `handles_v2`). Глазок входной двери не трогается.

Запуск в открытом Blender (Консоль Python):
    exec(open(r"C:\\PROJECTS\\VN-netrunners\\tools\\blockout\\door_handles.py", encoding="utf-8").read(), {"bpy": bpy})
"""

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

DOORS = ["det_door_kitchen", "det_door_room_hero.001", "l2_door_bath", "l2_door_front"]
MAT = "pal_metal_silver"
HANDLE_Z = (0.85, 1.15)        # высота, где ищем старые бруски (локально)

ROSE_R, ROSE_T = 0.026, 0.009
NECK_R, NECK_L = 0.009, 0.030
LEVER_R, LEVER_L = 0.0095, 0.125
TURN_R, TURN_T, TURN_DZ = 0.019, 0.007, -0.085


def islands(bm):
    seen, out = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, isl = [v], []
        while stack:
            x = stack.pop()
            if x.index in seen:
                continue
            seen.add(x.index)
            isl.append(x)
            stack.extend(e.other_vert(x) for e in x.link_edges)
        out.append(isl)
    return out


def _span(isl):
    lo = [min(v.co[i] for v in isl) for i in range(3)]
    hi = [max(v.co[i] for v in isl) for i in range(3)]
    return lo, hi, [h - l for h, l in zip(hi, lo)], [(h + l) / 2 for h, l in zip(hi, lo)]


def cylinder(bm, mi, centre, axis, r, length, segs=24, sx=1.0):
    """Цилиндр вдоль оси axis (вектор), начало в centre; бока гладкие, торцы плоские."""
    res = bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=r, depth=length)
    rot = Vector((0, 0, 1)).rotation_difference(axis).to_matrix().to_4x4()
    m = Matrix.Translation(centre + axis * (length / 2)) @ rot @ Matrix.Diagonal((sx, 1.0, 1.0, 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=res["verts"])
    _finish(bm, res["verts"], mi, axis)


def sphere(bm, mi, centre, r):
    res = bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=8, radius=r)
    bmesh.ops.translate(bm, vec=centre, verts=res["verts"])
    _finish(bm, res["verts"], mi, None)


def _finish(bm, verts, mi, axis):
    faces = {f for v in verts for f in v.link_faces}
    for f in faces:
        f.material_index = mi
        f.normal_update()
        f.smooth = axis is None or abs(f.normal.dot(axis)) < 0.9


def build_handle(bm, mi, plate_c, out_dir, lever_dir, up, door_face):
    """Ручка на одной стороне: plate_c — центр старой пластины, out_dir — от полотна наружу."""
    base = plate_c.copy()
    base += out_dir * (door_face - plate_c.dot(out_dir))       # на поверхность полотна
    cylinder(bm, mi, base, out_dir, ROSE_R, ROSE_T, 32)
    neck0 = base + out_dir * ROSE_T
    cylinder(bm, mi, neck0, out_dir, NECK_R, NECK_L)
    lever_c = neck0 + out_dir * (NECK_L - LEVER_R)
    sphere(bm, mi, lever_c, NECK_R * 1.02)                     # стык шейки и рычага
    cylinder(bm, mi, lever_c, lever_dir, LEVER_R, LEVER_L)
    sphere(bm, mi, lever_c + lever_dir * LEVER_L, LEVER_R)     # скруглённый конец
    turn = base + up * TURN_DZ
    cylinder(bm, mi, turn, out_dir, TURN_R, TURN_T, 24)
    # поворотная планка фиксатора: вытянутый по вертикали брусок
    res = bmesh.ops.create_cube(bm, size=1.0)
    m = Matrix((lever_dir * 0.006, up * 0.024, out_dir * 0.008)).transposed().to_4x4()
    m.translation = turn + out_dir * (TURN_T + 0.004)
    bmesh.ops.transform(bm, matrix=m, verts=res["verts"])
    for f in {f for v in res["verts"] for f in v.link_faces}:
        f.material_index = mi


def rebuild(ob):
    me = ob.data
    if me.get("handles_v2"):
        return "%s: уже (меш %s)" % (ob.name, me.name)
    mat = bpy.data.materials.get(MAT)
    if mat.name not in [m.name for m in me.materials if m]:
        me.materials.append(mat)
    mi = [m.name if m else None for m in me.materials].index(mat.name)
    metal = {i for i, m in enumerate(me.materials) if m and m.name.startswith("pal_metal")}

    bm = bmesh.new()
    bm.from_mesh(me)
    span = [max(v.co[i] for v in bm.verts) - min(v.co[i] for v in bm.verts) for i in range(3)]
    n_ax = 0 if span[0] < span[1] else 1            # нормаль полотна — ось наименьшего размаха
    t_ax = 1 - n_ax
    plates, levers, kill = [], [], []
    for isl in islands(bm):
        lo, hi, d, c = _span(isl)
        faces = {f for v in isl for f in v.link_faces}
        if max(d) > 0.3 or not any(f.material_index in metal for f in faces):
            continue
        if not (HANDLE_Z[0] < c[2] < HANDLE_Z[1]):
            for f in faces:                         # глазок и прочее: только вернуть металл
                f.material_index = mi
            continue
        kill.extend(isl)
        if d[2] > 0.1:
            plates.append((Vector(c), lo, hi))
        elif d[t_ax] > 0.08:
            levers.append(Vector(c))
    bmesh.ops.delete(bm, geom=kill, context="VERTS")

    up = Vector((0, 0, 1))
    made = 0
    for c, lo, hi in plates:
        sign = 1.0 if c[n_ax] > 0 else -1.0
        out_dir = Vector((0, 0, 0))
        out_dir[n_ax] = sign
        # поверхность полотна — внутренняя грань пластины
        door_face = (lo[n_ax] if sign > 0 else -hi[n_ax])
        lev = min(levers, key=lambda p: (p - c).length) if levers else c
        lever_dir = Vector((0, 0, 0))
        lever_dir[t_ax] = 1.0 if lev[t_ax] >= c[t_ax] else -1.0
        build_handle(bm, mi, c, out_dir, lever_dir, up, door_face)
        made += 1
    bm.to_mesh(me)
    bm.free()
    me["handles_v2"] = True
    return "%s: ручек %d (меш %s)" % (ob.name, made, me.name)


def main():
    out = []
    for name in DOORS:
        ob = bpy.data.objects.get(name)
        if ob is not None:
            out.append(rebuild(ob))
    for line in out:
        print("[handles]", line)
    return out


RESULT = main()
