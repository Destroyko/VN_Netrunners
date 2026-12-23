"""Картинки карты города: base, light, id и маска клика (docs/art/city-scene.md, «Карта»).

Запуск:  blender -b <city_scene.blend> -P tools/city/render_map.py -- --out <папка> [--res 960,540] [--check]

--check кладёт рядом hover_<квартал>.png и off_<квартал>.png и печатает, сколько точек в каждом квартале маски.
"""
import argparse
import json
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
import city_look  # noqa: E402
from render_layers import claim_glow, shot, widen_beacons, write  # noqa: E402
from render_scene import camera  # noqa: E402

HOVER, OTHERS = 1.35, 0.45


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--res", default="960,540")
    ap.add_argument("--samples", type=int, default=24)
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    args.out.mkdir(parents=True, exist_ok=True)
    scene, work = bpy.context.scene, Path(bpy.app.tempdir)
    city_look.apply_look(scene, "map")
    camera(scene, "map")
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.use_raytracing = True
    scene.render.use_persistent_data = True
    scene.render.resolution_x, scene.render.resolution_y = map(int, args.res.split(","))
    power = scene["city_light"]
    scene["city_light"] = 0.0
    base = shot(scene, work / "base.png", args.samples)[..., :3]
    scene["city_light"] = power
    lit = shot(scene, work / "lit.png", args.samples)[..., :3]
    scene["city_pass"] = 1.0
    world = scene.world
    scene.world = None
    ident = shot(scene, work / "id.png", 1, raw=True)[..., :3]
    # Маска клика: дома и вся земля внутри контура. Кроны и фонари квартала не знают, поэтому на этот кадр убираем их.
    for name in ("trees", "lamps", "beacons", "bridges"):
        bpy.data.objects[name].hide_render = True
    zone = np.rint(shot(scene, work / "mask.png", 1, raw=True)[..., 0] * 255).astype(int)
    scene.world = world
    light = lit - base
    write(args.out / "base.png", base)
    write(args.out / "light.png", light)
    write(args.out / "id.png", claim_glow(widen_beacons(ident), light.clip(0, 1)))
    write(args.out / "mask.png", np.repeat(zone[..., None] / 255, 3, axis=2))
    if not args.check:
        return
    owner = np.rint(ident[..., 0] * 255).astype(int)
    names = [d["id"] for d in json.loads((Path(__file__).parent / "districts.json").read_text(encoding="utf-8"))["districts"]]
    for number, name in enumerate(names, 1):
        mine = zone == number
        ys, xs = np.nonzero(mine)
        print(f"{name}: точек {mine.sum()} ({mine.mean() * 100:.1f} % кадра), x {xs.min()}…{xs.max()}, y {ys.min()}…{ys.max()}")
        own = ((owner == number) | mine)[..., None]
        write(args.out / f"hover_{name}.png", base + light * np.where(own, HOVER, OTHERS) + own * 0.02)
        write(args.out / f"off_{name}.png", base + light * ~own)


if __name__ == "__main__":
    main()
