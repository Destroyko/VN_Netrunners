"""Отчёт по детализации предметов: где модель проще или сложнее соседей.

Модели квартиры скачаны из разных мест: рядом стоят лоу-поли микроволновка и плотная кофемашина.
Под cel-шейдером разницу выдают не сами полигоны, а три вещи — и их скрипт меряет у каждого
ассета (коллекция ассета или отдельный корневой объект):

- `dens` — треугольников на дм² поверхности: насколько мелко нарезана форма;
- `hard` — длина жёстких рёбер (угол между гранями больше HARD_ANGLE) на корень из площади: у
  модели без фасок рёбра острые и свет ломается на них резко, у модели с фасками это число около 0;
- `micro` — мелкие отдельные детали (острова сетки площадью меньше MICRO_AREA): винты, надписи,
  решётки — под ступенчатым светом они дают рябь;
- `px` — сколько предмет занимает в кадре камеры (доля кадра, по габаритам), `tri/kpx` —
  треугольников на тысячу пикселей кадра 2560×1440: видимая плотность.

    & "...blender.exe" -b assets\\_source\\blockout\\apartment_lit.blend ^
        --python tools\\blockout\\detail_report.py -- --groups "Кухня · техника,Кухня · посуда и мелочи" ^
        --camera frame_living_kitchen

Сцену скрипт не меняет. Что делать с выбросами — `detail_style.py`.
"""

import math
import os
import sys

import bmesh
import bpy
from bpy_extras.object_utils import world_to_camera_view

HARD_ANGLE = math.radians(60.0)
MICRO_AREA = 1.0e-4          # м²: 1 см²
FRAME = (2560, 1440)
GROUPS = ["Кухня · мебель", "Кухня · техника", "Кухня · посуда и мелочи", "Кухня · декор"]


def assets(group_names):
    """(группа, имя ассета, объекты-сетки) — ассет = дочерняя коллекция или корневой объект."""
    out = []
    for gname in group_names:
        g = bpy.data.collections.get(gname)
        if g is None:
            print("[detail] нет коллекции: %s" % gname)
            continue
        for ch in g.children:
            out.append((gname, ch.name, [o for o in ch.all_objects if o.type == "MESH"]))
        for o in g.objects:
            if o.parent is None and o.type == "MESH" and not o.name.startswith(("shadow", "decal")):
                obs = [o] + [c for c in o.children_recursive if c.type == "MESH"]
                out.append((gname, o.name, obs))
    return out


def islands(bm):
    """Площади островов сетки (связных по рёбрам кусков)."""
    seen = set()
    areas = []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, total = [f], 0.0
        seen.add(f.index)
        while stack:
            cur = stack.pop()
            total += cur.calc_area()
            for e in cur.edges:
                for nb in e.link_faces:
                    if nb.index not in seen:
                        seen.add(nb.index)
                        stack.append(nb)
        areas.append(total)
    return areas


def measure(obs, depsgraph, camera):
    tris = 0
    area = 0.0
    hard = 0.0
    micro = 0
    smooth = 0
    faces = 0
    lo = [1e9, 1e9]
    hi = [-1e9, -1e9]
    sc = bpy.context.scene
    for o in obs:
        if o.hide_render:
            continue
        ev = o.evaluated_get(depsgraph)
        me = ev.to_mesh()
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.transform(o.matrix_world)
        bm.normal_update()
        for f in bm.faces:
            tris += len(f.verts) - 2
            area += f.calc_area()
            smooth += f.smooth
        faces += len(bm.faces)
        for e in bm.edges:
            if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > HARD_ANGLE:
                hard += e.calc_length()
        micro += sum(1 for a in islands(bm) if a < MICRO_AREA)
        if camera is not None:
            step = max(1, len(bm.verts) // 400)
            for i, v in enumerate(bm.verts):
                if i % step:
                    continue
                p = world_to_camera_view(sc, camera, v.co)
                if p.z > 0:
                    lo = [min(lo[0], p.x), min(lo[1], p.y)]
                    hi = [max(hi[0], p.x), max(hi[1], p.y)]
        bm.free()
        ev.to_mesh_clear()
    px = 0.0
    if camera is not None and hi[0] > lo[0]:
        w = max(0.0, min(hi[0], 1.0) - max(lo[0], 0.0))
        h = max(0.0, min(hi[1], 1.0) - max(lo[1], 0.0))
        px = w * h
    return {
        "tris": tris,
        "area": area,
        "dens": tris / max(area * 100.0, 1e-6),
        "hard": hard / max(math.sqrt(area), 1e-6),
        "micro": micro,
        "smooth": smooth / max(faces, 1),
        "px": px,
        "tri_kpx": tris / max(px * FRAME[0] * FRAME[1] / 1000.0, 1e-6) if px > 0 else 0.0,
    }


def report(group_names, camera_name=""):
    depsgraph = bpy.context.evaluated_depsgraph_get()
    camera = bpy.data.objects.get(camera_name) if camera_name else None
    rows = []
    for gname, name, obs in assets(group_names):
        if obs:
            rows.append((gname, name, measure(obs, depsgraph, camera)))
    rows.sort(key=lambda r: r[2]["dens"])
    print("[detail] %-42s %8s %7s %7s %6s %6s %6s %7s" % ("ассет", "tris", "dens", "hard", "micro", "smooth", "px", "tri/kpx"))
    for gname, name, m in rows:
        print("[detail] %-42s %8d %7.1f %7.2f %6d %6.2f %6.3f %7.1f" % (
            name[:42], m["tris"], m["dens"], m["hard"], m["micro"], m["smooth"], m["px"], m["tri_kpx"]))
    return rows


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    groups = argv[argv.index("--groups") + 1].split(",") if "--groups" in argv else GROUPS
    camera = argv[argv.index("--camera") + 1] if "--camera" in argv else "frame_living_kitchen"
    report([g.strip() for g in groups], camera)


if __name__ == "__main__":
    main()
