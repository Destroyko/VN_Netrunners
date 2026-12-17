"""Шумодав для атласа запечённого света (проба, 17.12.2026).

Запекание Cycles не чистит шум, как рендер камеры: в тёмных углах, освещённых только отражённым светом, атлас
выходит пятнами. Здесь атлас проходит через тот же шумодав (OIDN, узел Denoise композитора).
    blender -b --factory-startup --python denoise_atlas.py -- ВХОД.exr ВЫХОД.exr
"""
import bpy, sys

src, dst = sys.argv[sys.argv.index("--") + 1:][:2]
img = bpy.data.images.load(src)
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"            # сцена пустая: рендер нужен только ради композитора
sc.render.resolution_x, sc.render.resolution_y = img.size
sc.render.resolution_percentage = 100
for o in list(sc.objects):
    bpy.data.objects.remove(o)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
tree = bpy.data.node_groups.new("denoise", "CompositorNodeTree")
tree.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
n_in = tree.nodes.new("CompositorNodeImage"); n_in.image = img
dn = tree.nodes.new("CompositorNodeDenoise")
out = tree.nodes.new("NodeGroupOutput")
tree.links.new(n_in.outputs["Image"], dn.inputs["Image"])
tree.links.new(dn.outputs["Image"], out.inputs[0])
sc.compositing_node_group = tree
sc.render.use_compositing = True
sc.view_settings.view_transform = "Standard"
f = sc.render.image_settings
f.file_format = "OPEN_EXR"; f.color_depth = "32"; f.color_mode = "RGB"
sc.render.filepath = dst
bpy.ops.render.render(write_still=True)
print("[denoise] готово", flush=True)
