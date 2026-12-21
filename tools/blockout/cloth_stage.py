"""Джейн отдельно от квартиры: складки кадра (scene_cloth) смотреть крупно, без рендера комнаты.

  blender -b --factory-startup --python tools/blockout/cloth_stage.py -- ПОЗА файл.blend [картинка.png]
Слева — без складок, справа — со складками, свет сверху и спереди, как от ламп коридора. Файл открывается во
вьюпорте (режим Rendered). Комнаты и сборки гибрида здесь нет: оценивается форма складок, а не цвет кадра.
"""
import math
import os
import sys

import bpy
import mathutils

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import character as CH  # noqa: E402
import scene_cloth  # noqa: E402
import sprite_scene as SP  # noqa: E402

pose, blend = sys.argv[sys.argv.index("--") + 1:][:2]
png = (sys.argv[sys.argv.index("--") + 1:] + [""])[2]
SP.clear()
SP.settings()
sc = bpy.context.scene
import json  # noqa: E402
with open(os.path.join(CH.POSES_DIR, pose + ".json"), encoding="utf-8") as f:
    place = json.load(f)["place"]
fwd = mathutils.Vector((place["look_at"][0] - place["xy"][0], place["look_at"][1] - place["xy"][1], 0)).normalized()
side = mathutils.Vector((-fwd.y, fwd.x, 0))                   # левый бок Джейн, в кадре справа
root = mathutils.Vector((*place["xy"], place.get("z", 0.0)))


def light(name, pos, energy, size):
    d = bpy.data.lights.new(name, "AREA")
    d.energy, d.size = energy, size
    o = bpy.data.objects.new(name, d)
    o.location = pos
    o.rotation_euler = (root + mathutils.Vector((0, 0, 1.15)) - o.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(o)


light("stage_key", root + fwd * 1.6 - side * 1.0 + mathutils.Vector((0, 0, 2.6)), 60, .4)
light("stage_fill", root + fwd * 2.5 + mathutils.Vector((0, 0, 1.2)), 25, 2.0)
cd = bpy.data.cameras.new("stage_cam")
cd.type, cd.ortho_scale = "ORTHO", 1.0
cam = bpy.data.objects.new("stage_cam", cd)
cam.location = root + fwd * 4 + side * .28 + mathutils.Vector((0, 0, 1.15))
cam.rotation_euler = (-fwd).to_track_quat("-Z", "Y").to_euler()
sc.collection.objects.link(cam)
sc.camera = cam

everyone = []
for name, folds, shift in (("jane_smooth", False, 0.0), ("jane_folds", True, .56)):
    objs = CH.place_pose(pose, name=name)
    SP.smooth(objs)
    if folds and not scene_cloth.apply(objs, pose):
        raise SystemExit("нет складок для позы " + pose)
    arm = next(o for o in objs if o.type == "ARMATURE")
    for o in objs:
        if o.name.startswith(name + "_floor_shadow"):
            o.hide_render = o.hide_viewport = True
    arm.matrix_world = mathutils.Matrix.Translation(side * shift) @ arm.matrix_world
    bpy.context.view_layer.update()
    everyone += objs
r = sc.render
r.resolution_x, r.resolution_y, r.resolution_percentage = 1200, 780, 100
sc.eevee.taa_render_samples = 32
CH.outline_width(everyone, cam, 2.0)
print("ключ", CH.measure_key(everyone, os.path.join(bpy.app.tempdir, "key.exr")))
if png:
    r.filepath = png
    bpy.ops.render.render(write_still=True)
for a in bpy.data.screens:                                    # открывается сразу камерой и с материалами
    for ar in a.areas:
        if ar.type == "VIEW_3D":
            ar.spaces[0].shading.type = "RENDERED"
            ar.spaces[0].region_3d.view_perspective = "CAMERA"
bpy.ops.wm.save_as_mainfile(filepath=blend)
