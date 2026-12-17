"""Свет кадра из запечённого атласа (проба, 17.12.2026; запекание — bake_light.py).

Открывает bake_work.blend из папки запекания, ставит нужную камеру и рендерит освещённость: каждая запечённая
поверхность светит своим значением из атласа (вторая развёртка LightUV). Света и отражений в этом рендере нет,
поэтому шума нет и хватает нескольких выборок — только на сглаживание краёв. Результат — light.exr в том же виде,
что у прохода света гибрида, и дальше кадр собирается как обычно (recomp.py).

    blender -b ПАПКА_ЗАПЕКАНИЯ/bake_work.blend --python baked_frame.py -- КАМЕРА ПАПКА_КАДРА
env: RES (1920,1080), AA (выборки, 16).
Не запечённое (за пределами комнаты, стекло, тюль) выходит чёрным: в пробе это видно как дыры.
"""
import bpy, os, sys, time

E = os.environ.get
cam, out = sys.argv[sys.argv.index("--") + 1:][:2]
os.makedirs(out, exist_ok=True)
t0 = time.time()
sc = bpy.context.scene
sc.camera = bpy.data.objects[cam]
w, h = (int(v) for v in E("RES", "1920,1080").split(","))
sc.render.resolution_x, sc.render.resolution_y = w, h
sc.render.resolution_percentage = 100
img = bpy.data.images["light_atlas"]
img.reload()

lit = bpy.data.materials.new("bk_lit"); lit.use_nodes = True
nt = lit.node_tree; nt.nodes.clear()
uv = nt.nodes.new("ShaderNodeUVMap"); uv.uv_map = "LightUV"
tx = nt.nodes.new("ShaderNodeTexImage"); tx.image = img; tx.interpolation = "Linear"
em = nt.nodes.new("ShaderNodeEmission"); mo = nt.nodes.new("ShaderNodeOutputMaterial")
nt.links.new(uv.outputs[0], tx.inputs["Vector"]); nt.links.new(tx.outputs["Color"], em.inputs["Color"])
nt.links.new(em.outputs[0], mo.inputs["Surface"])
black = bpy.data.materials.new("bk_black"); black.use_nodes = True
bt = black.node_tree; bt.nodes.clear()
be = bt.nodes.new("ShaderNodeEmission"); be.inputs["Strength"].default_value = 0.0
bt.links.new(be.outputs[0], bt.nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])

for o in sc.objects:
    if o.type == "LIGHT":
        o.hide_render = True
    if o.type != "MESH" or o.hide_render:
        continue
    mat = lit if o.get("bake_target") else black
    if not o.material_slots:
        o.data.materials.append(mat)
    for sl in o.material_slots:
        if sl.material is not None and sl.material.name in ("exp_clear", "exp_tulle"):
            continue                     # стекло и тюль — как в проходе света гибрида
        sl.link = "OBJECT"; sl.material = mat
bg = next(n for n in sc.world.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs["Strength"].default_value = 0.0

sc.render.engine = "CYCLES"
sc.cycles.samples = int(E("AA", "16"))
sc.cycles.use_denoising = False
sc.cycles.max_bounces = 0
sc.render.film_transparent = True
f = sc.render.image_settings
f.media_type = "IMAGE"; f.file_format = "OPEN_EXR"; f.color_depth = "32"; f.color_mode = "RGBA"
sc.view_settings.view_transform = "Standard"
sc.render.filepath = out + "/light.exr"
bpy.ops.render.render(write_still=True)
print("[baked_frame] %s: %.0f с" % (cam, time.time() - t0))
