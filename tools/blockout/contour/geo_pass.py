"""Проход геометрии для фильтра лишних стыков: глубина, нормали, номера материалов (Cryptomatte)."""
import bpy, os

def render_geo(sc, out, tag, hide=()):
    vl = sc.view_layers[0]
    vl.use_pass_z = True; vl.use_pass_normal = True
    vl.use_pass_cryptomatte_material = True; vl.pass_cryptomatte_depth = 2
    old_ng, old_samples, old_path = sc.compositing_node_group, sc.eevee.taa_render_samples, sc.render.filepath
    for o in hide: o.hide_render = True
    ng = bpy.data.node_groups.new("geo_pass", "CompositorNodeTree")
    ng.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    rl = ng.nodes.new("CompositorNodeRLayers"); rl.scene = sc
    go = ng.nodes.new("NodeGroupOutput"); ng.links.new(rl.outputs["Image"], go.inputs[0])
    sc.compositing_node_group = ng
    bpy.context.view_layer.update()
    fo = ng.nodes.new("CompositorNodeOutputFile")
    fo.format.media_type = "MULTI_LAYER_IMAGE"; fo.format.file_format = "OPEN_EXR_MULTILAYER"; fo.format.color_depth = "32"
    fo.directory = out; fo.file_name = "geo_" + tag
    for name, kind in (("Depth", "FLOAT"), ("Normal", "VECTOR"), ("CryptoMaterial00", "RGBA")):
        fo.file_output_items.new(kind, name); ng.links.new(rl.outputs[name], fo.inputs[name])
    sc.eevee.taa_render_samples = 1   # чёткие номера и нормали, без смешивания на краях
    sc.render.filepath = os.path.join(out, "_geo_%s.png" % tag)
    bpy.ops.render.render(write_still=True)
    sc.compositing_node_group, sc.eevee.taa_render_samples, sc.render.filepath = old_ng, old_samples, old_path
    for o in hide: o.hide_render = False
    print("[geo] done", tag)
