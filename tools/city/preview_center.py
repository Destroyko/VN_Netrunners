"""Проба: дома центра из dress.py в кадре меню и карты, поверх готовой сцены без её пересборки. Сцену не сохраняет.

Запуск:  blender -b assets/_source/blockout/city_scene.blend -P tools/city/preview_center.py -- --out <папка>
                 [--views low,map] [--look dusk] [--stretch 1.4,1.2] [--lens 0] [--before]
Карту снимать отдельным запуском: у неё низкие дома увеличены. --lens — длиннофокусный кадр того же вида, --before — дома, как они сейчас в сцене.
"""
import argparse
import sys
import time
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_scene  # noqa: E402
import city_look  # noqa: E402
import city_materials  # noqa: E402
import dress  # noqa: E402
import render_scene  # noqa: E402


def swap_center(stretch, honest):
    """Дома центра в открытой сцене получают свежую форму из dress.py, места и всё остальное прежние."""
    mats = city_materials.make(build_scene.BLEND.parent / "city_ads.png")
    faces, spare = 0, bpy.data.collections.new("spare")
    for _, house, _, _ in dress.center_houses(honest, stretch):
        old, new = bpy.data.objects[house.name], house.build(mats, spare)
        old.data = new.data
        faces += len(new.data.polygons)
        bpy.data.objects.remove(new)
    for n in ("houses", "houses_map"):
        bpy.data.collections[n].hide_render = n != ("houses" if honest else "houses_map")
    print("граней в центре:", faces)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--views", default="low")
    ap.add_argument("--look", default="dusk")
    ap.add_argument("--stretch", default="")
    ap.add_argument("--lens", type=float, default=0)
    ap.add_argument("--samples", type=int, default=32)
    ap.add_argument("--before", action="store_true")
    ap.add_argument("--save", type=Path, help="сохранить копию для осмотра")
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    started, scene = time.time(), bpy.context.scene
    if not args.before:
        swap_center([float(v) for v in args.stretch.split(",") if v], args.views != "map")
    print(f"собрано за {time.time() - started:.1f} с")
    city_look.apply_look(scene, args.look)
    if args.save:
        bpy.ops.wm.save_as_mainfile(filepath=str(args.save.resolve()), copy=True)
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples, scene.eevee.use_raytracing = args.samples, True
    scene.render.resolution_x, scene.render.resolution_y = 960, 540
    args.out.mkdir(parents=True, exist_ok=True)
    for view in args.views.split(","):
        render_scene.camera(scene, view)(0)
        cam = scene.camera.data
        cam.shift_x = cam.shift_y = 0
        if args.lens:
            cam.lens = args.lens
        if view == "map" and args.lens:                 # центр принятой карты: точка (945, 595) кадра 1920×1080
            zoom = args.lens / 28
            cam.shift_x, cam.shift_y = -15 / 1920 * zoom, -55 / 1920 * zoom
        tag = "before" if args.before else "after"
        scene.render.filepath = str(args.out / f"{view}_{args.look}_{int(args.lens)}_{tag}.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
