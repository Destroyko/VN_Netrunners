"""Нарезает кадр меню на планы для игры: base, light, id и scene.json (docs/art/city-scene.md).

Запуск:  blender -b <city_scene.blend> -P tools/city/render_layers.py -- --out assets/backgrounds/city/dusk
                 [--view low] [--look dusk] [--scale 0.5] [--samples 16]

План — полоса расстояний от камеры, вырезанная ближней и дальней границей обзора. Черновой размер — scale 0.5;
полный — только после «да» разработчика.
"""
import argparse
import json
import sys
from pathlib import Path

import bpy
import numpy as np
import OpenImageIO as oiio
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).parent))
import city_look  # noqa: E402
from render_scene import VIEWS, camera  # noqa: E402

SCREEN = (2560, 1080)
FRAME = 1920                       # ширина кадра 16:9 той же высоты: к ней привязан фокус камеры
# План: откуда и докуда от камеры, метры, и расстояние, по которому считается ход. Начало с запасом под соседний план.
LAYERS = {
    "far": (4300, 200000, 9000), "mid": (2050, 4600, 3000), "towers": (1080, 2350, 1560), "river": (620, 1200, 1000),
    "near": (5, 720, 520),
}

# Для игры: дымка поверх плана и доля живых окон. Вдали группа окон мельче точки, мерцание там дало бы рябь.
AIR = {"far": {"haze": 0.10, "twinkle": 0}, "mid": {"haze": 0.12, "twinkle": 0.15}, "towers": {"haze": 0.06}}


def read(path):
    source = oiio.ImageInput.open(str(path))
    pixels = source.read_image(oiio.FLOAT)
    source.close()
    return pixels


def write(path, pixels):
    data = np.ascontiguousarray((pixels.clip(0, 1) * 255 + 0.5).astype(np.uint8))
    h, w, c = data.shape
    out = oiio.ImageOutput.create(str(path))
    out.open(str(path), oiio.ImageSpec(w, h, c, oiio.UINT8))
    out.write_image(data)
    out.close()


def widen_beacons(ident, reach=2):
    """Красный огонь в номерах шире самого огня: иначе середина мигает, а край свечения горит всегда."""
    out, red = ident.copy(), np.rint(ident[..., 2] * 255) == 2
    for dy in range(-reach, reach + 1):
        for dx in range(-reach, reach + 1):
            spot = np.roll(red, (dy, dx), (0, 1))
            out[spot] = np.roll(ident, (dy, dx), (0, 1))[spot]
    out[red] = ident[red]
    return out


def claim_glow(ident, light, passes=2):
    """Кайма вокруг окна получает номер самого окна, иначе после гашения вокруг него остаётся светлая рамка.

    За проход номер переходит на одну точку: от соседа, который ярче хотя бы вдвое.
    """
    glow = light.max(axis=2)
    for _ in range(passes):
        best, source = glow * 2 + 0.02, ident.copy()
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                near, other = np.roll(glow, (dy, dx), (0, 1)), np.roll(ident, (dy, dx), (0, 1))
                take = (near > best) & (other[..., 2] > 0)
                source[take], best = other[take], np.where(take, near, best)
        # Красные огни уже расширены, их не трогаем.
        keep = np.rint(ident[..., 2] * 255) == 2
        source[keep] = ident[keep]
        ident = source
    return ident


def shot(scene, path, samples, raw=False):
    scene.eevee.taa_render_samples = samples
    scene.render.filter_size = 0.01 if raw else 1.5
    scene.render.dither_intensity = 0 if raw else 1
    scene.view_settings.view_transform = "Raw" if raw else "Standard"
    scene.render.filepath = str(path)
    scene.update_tag()
    bpy.ops.render.render(write_still=True)
    return read(path)


def share_houses(scene):
    """Каждый дом центра и каждая высотка — ровно в одном плане: полосы перекрываются, и на краю пути башня двоилась бы."""
    bpy.context.view_layer.update()
    into, owner = scene.camera.matrix_world.inverted(), {}
    for obj in bpy.data.collections["houses"].objects:
        if obj.name == "houses":
            continue
        depth = [-(into @ (obj.matrix_world @ Vector(c))).z for c in obj.bound_box]
        near, far = min(depth), max(depth)
        # Берём план, где дом помещается целиком, иначе граница полосы его разрежет; из двух — ближний.
        inside = {name: min(far, end) - max(near, start) for name, (start, end, _) in LAYERS.items()}
        best = max(inside.values())
        owner[obj] = [name for name, size in inside.items() if size > best - 0.5][-1]
    return owner


def lanes(scene, travels, blend):
    """Видимые куски магистралей по планам, в точках плана. За домом линия рвётся."""
    cam = scene.camera
    bpy.context.view_layer.update()
    into, graph = cam.matrix_world.inverted(), bpy.context.evaluated_depsgraph_get()
    focus = cam.data.lens / 36 * FRAME
    found, line, last, key = {name: [] for name in LAYERS}, [], None, None

    def close():
        if len(line) > 2 and max(abs(line[-1][0] - line[0][0]), abs(line[-1][1] - line[0][1])) > 24:
            found[key[0]].append({"points": line[::3] + [line[-1]], "width": round(max(1, 9 * focus / depth), 1),
                                  "away": key[1], "district": 0})

    depth = 1
    for x, y, z, dx, dy in json.loads((blend.with_suffix("") / "roads.json").read_text(encoding="utf-8")):
        at = Vector((x, y, z))
        local = into @ at
        now, spot = None, None
        if local.z < -30:
            name = next(n for n, limit in reversed(LAYERS.items()) if -local.z < limit[1])
            px = focus * local.x / -local.z + (SCREEN[0] + travels[name]) / 2
            py = SCREEN[1] / 2 - focus * local.y / -local.z
            ray = at - cam.location
            hit, place, *_ = scene.ray_cast(graph, cam.location, ray.normalized(), distance=ray.length - 6)
            if not hit and 0 <= px <= SCREEN[0] + travels[name] and 0 <= py <= SCREEN[1]:
                now = (name, dx * (x - cam.location.x) + dy * (y - cam.location.y) > 0)
                spot = [round(px), round(py)]
        if now != key or last is None or (at - last).length > 40:
            if key:
                close()
            line, key = [], now
        if spot:
            line.append(spot)
            depth = -local.z
        last = at
    if key:
        close()
    return found


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--view", default="low", choices=VIEWS)
    ap.add_argument("--look", default="dusk", choices=city_look.LOOKS)
    ap.add_argument("--scale", type=float, default=0.5)
    ap.add_argument("--samples", type=int, default=16)
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    args.out.mkdir(parents=True, exist_ok=True)
    work = Path(bpy.app.tempdir)
    scene = bpy.context.scene
    city_look.apply_look(scene, args.look)
    camera(scene, args.view)(0)
    cam = scene.camera.data
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.use_raytracing = True
    scene.render.image_settings.file_format, scene.render.image_settings.color_mode = "PNG", "RGBA"
    scene.render.use_persistent_data = True
    cam.sensor_fit = "HORIZONTAL"
    focus = cam.lens / 36 * FRAME
    layers = []

    def frame(travel):
        width = round((SCREEN[0] + travel) * args.scale / 2) * 2
        scene.render.resolution_x, scene.render.resolution_y = width, round(SCREEN[1] * args.scale)
        cam.sensor_width = 36 * (width / args.scale) / FRAME

    # Небо: город убираем, остаётся один фон.
    hidden = [c for c in scene.collection.children if c.name != "cameras" and not c.hide_render]
    for c in hidden:
        c.hide_render = True
    frame(40)
    write(args.out / "sky_base.png", shot(scene, work / "sky.png", args.samples)[..., :3])
    layers.append({"id": "sky", "y": 0, "travel": 40, "haze": 0})
    for c in hidden:
        c.hide_render = False

    scene.render.film_transparent = True
    owner = share_houses(scene)
    for name, (start, end, middle) in LAYERS.items():
        travel = round(focus * VIEWS[args.view]["path"] / middle / 4) * 4
        frame(travel)
        cam.clip_start, cam.clip_end = start, end
        for obj, home in owner.items():
            obj.hide_render = home != name
        scene["city_light"] = 0.0
        base = shot(scene, work / "base.png", args.samples)
        scene["city_light"] = 1.0
        lit = shot(scene, work / "lit.png", args.samples)
        scene["city_pass"] = 1.0
        ident = shot(scene, work / "id.png", 1, raw=True)
        scene["city_pass"] = 0.0
        write(args.out / f"{name}_base.png", base)
        light = (lit[..., :3] * lit[..., 3:] - base[..., :3] * base[..., 3:]).clip(0, 1)
        write(args.out / f"{name}_light.png", light)
        write(args.out / f"{name}_id.png", claim_glow(widen_beacons(ident[..., :3] * (ident[..., 3:] > 0.5)), light))
        layers.append({"id": name, "y": 0, "travel": travel, "haze": 0, **AIR.get(name, {})})
        print("план", name, "ход", travel, flush=True)
    cam.clip_start, cam.clip_end = 5, 200000
    for obj in owner:
        obj.hide_render = False
    roads = lanes(scene, {row["id"]: row["travel"] for row in layers}, Path(bpy.data.filepath))
    for row in layers:
        if roads.get(row["id"]):
            row["lanes"] = roads[row["id"]]
            print("дороги", row["id"], len(row["lanes"]), flush=True)
    districts = json.loads((Path(__file__).parent / "districts.json").read_text(encoding="utf-8"))["districts"]
    about = {"size": list(SCREEN), "scale": args.scale, "draft": args.scale < 1, "districts": [d["id"] for d in districts],
             "layers": layers}
    (args.out / "scene.json").write_text(json.dumps(about, ensure_ascii=False), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
