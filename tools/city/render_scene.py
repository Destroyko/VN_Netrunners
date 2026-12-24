"""Кадры и короткие пробы движения из сцены города (docs/art/city-scene.md).

Запуск:  blender -b <city_scene.blend> -P tools/city/render_scene.py -- --out <папка> --view low [--look dusk]
                 [--at 0] [--frames 120 --part 0/2] [--res 960,540] [--samples 16]

--at — место камеры на пути, −1…1. --frames — проба движения из конца в конец; --part делит кадры между запусками.
Ролик из кадров собирает ffmpeg. Полный размер — только после «да» разработчика.
"""
import argparse
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).parent))
import city_look  # noqa: E402

# Камеры меню: середина пути, высота над рекой, куда смотрит, фокус, длина пути в метрах. map — принятый вид карты.
VIEWS = {
    "low": dict(at=(1150, -1250), z=150, look=(60, -120), look_z=125, lens=36, path=300),
    "high": dict(at=(1200, -1320), z=270, look=(60, -120), look_z=110, lens=36, path=300),
    # Ближе к центру, над самой рекой. Высокая пара башен справа: левую половину кадра закрывает панель меню.
    "close": dict(at=(760, -960), z=110, look=(-510, -180), look_z=125, lens=50, path=200),
}


def camera(scene, view):
    cam = bpy.data.objects.get("camera") or bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    if cam.name not in scene.collection.objects:
        scene.collection.objects.link(cam)
    scene.camera, cam.data.clip_start, cam.data.clip_end = cam, 5, 200000
    # На карте низкие дома увеличены (принятый вид), в меню и финале все размеры настоящие.
    # Проработанный ближний берег и собранные в дороги дальние огни — тоже только для меню и финала.
    for name, on_map in (("houses_map", True), ("lamps_map", True), ("trees_map", True), ("houses", False),
                         ("lamps", False), ("front", False)):
        bpy.data.collections[name].hide_render = on_map != (view == "map")
    scene["city_near"] = 0.0 if view == "map" else 1.0
    if view == "map":
        # Принятый вид `low` из render_city.py, отражённый вместе с городом.
        az, el, target = math.radians(-226), math.radians(17.5), Vector((-390, 380, 0))
        offset = Vector((math.sin(az) * math.cos(el), math.cos(az) * math.cos(el), math.sin(el))) * 5150
        cam.location, cam.data.lens = target + offset, 28
        cam.rotation_euler = (-offset).to_track_quat("-Z", "Y").to_euler()
        return lambda t: None
    v = VIEWS[view]
    middle = Vector((*v["at"], v["z"]))
    toward = Vector((*v["look"], v["look_z"])) - middle
    cam.data.lens, cam.rotation_euler = v["lens"], toward.to_track_quat("-Z", "Y").to_euler()
    side = Vector((toward.y, -toward.x, 0)).normalized()

    def move(t):
        cam.location = middle + side * v["path"] / 2 * t
    return move


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--view", default="low")
    ap.add_argument("--look", default="dusk", choices=city_look.LOOKS, help="dusk — меню, night — финал, map — карта")
    ap.add_argument("--at", type=float, default=0)
    ap.add_argument("--frames", type=int, default=0)
    ap.add_argument("--part", default="0/1")
    ap.add_argument("--res", default="960,540")
    ap.add_argument("--samples", type=int, default=16)
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    scene = bpy.context.scene
    city_look.apply_look(scene, args.look)
    move = camera(scene, args.view)
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = args.samples
    scene.eevee.use_raytracing = True
    scene.render.resolution_x, scene.render.resolution_y = map(int, args.res.split(","))
    scene.render.use_persistent_data = True
    args.out.mkdir(parents=True, exist_ok=True)
    if not args.frames:
        move(args.at)
        scene.render.filepath = str(args.out / f"{args.view}_{args.look}.png")
        bpy.ops.render.render(write_still=True)
        return
    part, parts = map(int, args.part.split("/"))
    for k in range(part, args.frames, parts):
        t = k / (args.frames - 1)
        move(2 * t - 1)
        scene["city_clock"] = t
        scene.update_tag()
        scene.render.filepath = str(args.out / f"{args.view}_{k:04d}.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
