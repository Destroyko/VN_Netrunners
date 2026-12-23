"""Собирает библиотеку моделей города и, по просьбе, лист для просмотра.

Запуск:  python tools/city/ads_sheet.py            # атлас рекламы, один раз
         blender -b --factory-startup -P tools/city/build_models.py -- [--sheet папка] [--res 1600] [--only towers]
Результат: assets/_source/blockout/city_models.blend. Управление светом — city_materials.py.
"""
import argparse
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.append(str(HERE))
import city_materials  # noqa: E402
import dress  # noqa: E402
import houses  # noqa: E402
import towers  # noqa: E402

BLOCKOUT = HERE.parents[1] / "assets/_source/blockout"
# Лист: шаг между моделями в ряду, расстояние между рядами, камера.
GAP = {"towers": 22, "mid": 14, "low": 9, "ads": 7}


def build():
    mats = city_materials.make(BLOCKOUT / "city_ads.png")
    out = {}
    for name, makers in (("towers", towers.ALL), ("mid", houses.MID), ("low", houses.LOW), ("ads", houses.ADS)):
        col = bpy.data.collections.new("city_" + name)
        bpy.context.scene.collection.children.link(col)
        kits = [m() for m in makers] + (houses.ad_blades() if name == "ads" else [])
        out[name] = [k.build(mats, col) for k in kits]
    return out, mats


def build_center(mats):
    """Дома делового центра на местах карты; в сцене им нужна только высота земли."""
    for name, honest in (("city_center", True), ("city_center_map", False)):
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
        for _, house, (x, y), rank in dress.center_houses(honest):
            obj = house.build(mats, col)
            obj.location, obj["city_rank"] = (x, y, 0), rank
        col.hide_render = True
        print(f"{name}: домов {len(col.objects)}, граней {sum(len(o.data.polygons) for o in col.objects)}")


def report(groups):
    for name, objs in groups.items():
        for o in objs:
            w, d, h = o["city_size"]
            print(f"{o.name:28s} {w:5.0f} x {d:4.0f} x {h:4.0f} м, граней {len(o.data.polygons)}")


def stage(res, light):
    """Сумерки для листа: небо светлее города, чтобы читались и силуэты, и окна."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 32
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = res, res * 9 // 16
    world = bpy.data.worlds.new("sheet")
    scene.world = world
    world.use_nodes = True
    sky, power, sun_power = {"dusk": ((0.16, 0.20, 0.36), 0.55, 1.5), "day": ((0.6, 0.7, 0.85), 0.9, 3.5)}[light]
    world.node_tree.nodes["Background"].inputs[0].default_value = (*sky, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = power
    sun = bpy.data.objects.new("sheet_sun", bpy.data.lights.new("sheet_sun", "SUN"))
    sun.data.energy, sun.data.color = sun_power, (1.0, 0.72, 0.55)
    sun.rotation_euler = (math.radians(58), 0, math.radians(-50))
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("sheet_cam", bpy.data.cameras.new("sheet_cam"))
    cam.data.type, cam.data.clip_end = "ORTHO", 5000
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene, cam


def shoot(scene, cam, objs, gap, path, rows=1, turn=-28, down=16):
    """Модели в ряд (или несколько), камера сверху сбоку, кадр обнимает всё."""
    per = math.ceil(len(objs) / rows)
    points, a = [], math.radians(turn)
    right = Vector((math.cos(a), math.sin(a), 0))
    depth = Vector((-math.sin(a), math.cos(a), 0))
    back = 0.0
    for r in range(rows):
        row = objs[r * per:(r + 1) * per]
        x = -sum(o["city_size"][0] + gap for o in row) / 2
        for o in row:
            w = o["city_size"][0]
            o.location = right * (x + w / 2) + depth * back
            x += w + gap
        back += max(o["city_size"][2] for o in objs) * 1.15 / math.sin(math.radians(down)) if rows > 1 else 0
    bpy.context.view_layer.update()
    for o in objs:
        points += [o.matrix_world @ Vector(c) for c in o.bound_box]
    cam.rotation_euler = (math.radians(90 - down), 0, a)
    frame = cam.rotation_euler.to_matrix()
    local = [frame.transposed() @ p for p in points]
    lo = [min(p[i] for p in local) for i in range(3)]
    hi = [max(p[i] for p in local) for i in range(3)]
    aspect = scene.render.resolution_x / scene.render.resolution_y
    cam.data.ortho_scale = max(hi[0] - lo[0], (hi[1] - lo[1]) * aspect) * 1.05
    cam.location = frame @ Vector(((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, hi[2] + 200))
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sheet")
    ap.add_argument("--res", type=int, default=1600)
    ap.add_argument("--only", default="towers,mid,low,ads")
    ap.add_argument("--light", default="dusk")
    ap.add_argument("--turn", type=float, default=-28, help="поворот вида на листе, 152 — со спины")
    ap.add_argument("--no-save", action="store_true", help="только лист, библиотеку не перезаписывать")
    ap.add_argument("--set", nargs="*", default=[], help="свойства: city_off=0.5 — всем домам, прочие — сцене")
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    groups, mats = build()
    report(groups)
    if not args.no_save:
        build_center(mats)
        bpy.ops.wm.save_as_mainfile(filepath=str(BLOCKOUT / "city_models.blend"))
    if not args.sheet:
        return
    out = Path(args.sheet).resolve()
    out.mkdir(parents=True, exist_ok=True)
    scene, cam = stage(args.res, args.light)
    for pair in args.set:
        key, value = pair.split("=")
        for target in [o for g in groups.values() for o in g] if key == "city_off" else [scene]:
            target[key] = float(value)
    for name in args.only.split(","):
        for g, objs in groups.items():
            for o in objs:
                o.hide_render = g != name
        shoot(scene, cam, groups[name], GAP[name], out / f"{name}.png", 2 if name in ("mid", "low", "ads") else 1,
              args.turn)


if __name__ == "__main__":
    main()
