"""Ткань, наброшенная на предметы: плед на спинке кровати, покрывало и т. п. (03.12.2026).

Симуляция ткани в большой сцене квартиры идёт минутами: каждый кадр пересчитывает всю сцену. Поэтому
препятствия (копии спинки, подушек, матраса — уже в мировых координатах) записываются из сцены
в отдельный .blend, ткань падает на них здесь, в пустой сцене, за секунды, а готовая сетка
сохраняется и добавляется в квартиру через Append.

    & "...\\blender.exe" -b --factory-startup --python tools\\blockout\\drape.py -- `
        --colliders <препятствия.blend> --out <результат.blend> --name cloth_плед_ГГ `
        --size 0.80,1.25 --at 0.52,6.99,1.02 [--frames 70] [--cuts 40,64]

Препятствиям столкновение добавляется оператором: через `modifiers.new` у них не заводятся
настройки, и ткань проходит насквозь.
"""

import argparse
import sys

import bpy


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--colliders", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--name", default="cloth_drape")
    p.add_argument("--size", default="0.8,1.2", help="ширина по X, длина по Y, м")
    p.add_argument("--at", default="0,0,1", help="центр полотна до падения")
    p.add_argument("--frames", type=int, default=70)
    p.add_argument("--cuts", default="40,64")
    p.add_argument("--mass", type=float, default=0.3)
    p.add_argument("--stiff", type=float, default=10.0, help="растяжение и сжатие")
    p.add_argument("--bend", type=float, default=0.4, help="жёсткость на изгиб: плед мягче покрывала")
    return p.parse_args(argv)


def main():
    a = args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    with bpy.data.libraries.load(a.colliders) as (src, dst):
        dst.objects = list(src.objects)
    for ob in dst.objects:
        sc.collection.objects.link(ob)
        with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
            bpy.ops.object.modifier_add(type="COLLISION")
        ob.collision.thickness_outer = 0.008
    w, d = (float(v) for v in a.size.split(","))
    nx, ny = (int(v) for v in a.cuts.split(","))
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=nx, y_subdivisions=ny, size=1.0,
                                    location=tuple(float(v) for v in a.at.split(",")))
    cloth = bpy.context.active_object
    cloth.name = cloth.data.name = a.name
    cloth.scale = (w, d, 1.0)
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=True)
    mod = cloth.modifiers.new("cloth", "CLOTH")
    st = mod.settings
    st.quality = 8
    st.mass = a.mass
    st.tension_stiffness = st.compression_stiffness = a.stiff
    st.bending_stiffness = a.bend
    mod.collision_settings.distance_min = 0.006
    mod.point_cache.frame_start = 1
    mod.point_cache.frame_end = a.frames
    for f in range(1, a.frames + 1):
        sc.frame_set(f)
    with bpy.context.temp_override(object=cloth, active_object=cloth, selected_objects=[cloth]):
        bpy.ops.object.modifier_apply(modifier="cloth")
    for p in cloth.data.polygons:
        p.use_smooth = True
    bpy.data.libraries.write(a.out, {cloth}, fake_user=True)
    zs = [v.co.z for v in cloth.data.vertices]
    print("[drape] %s: z %.3f…%.3f -> %s" % (a.name, min(zs), max(zs), a.out))


if __name__ == "__main__":
    main()
