"""Проходы гибрида для палаты: цвета, маска окна, свет Cycles. -- папка кадры"""
import bpy, sys, os, math, numpy as np, mathutils
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, "..", "..")]
import ward_cams as cams, cel_shader as C
out, names = sys.argv[sys.argv.index("--")+1:][:2]; names = names.split(","); E = os.environ.get
sc = bpy.context.scene; sc.compositing_node_group = None
sc.render.resolution_x, sc.render.resolution_y = (int(v) for v in E("RES","960,540").split(","))
sc.eevee.taa_render_samples = 32
f = sc.render.image_settings; f.file_format = "OPEN_EXR"; f.color_depth = "32"; f.color_mode = "RGBA"
for o in bpy.data.objects:
    if o.type == "LIGHT": o.data.specular_factor = 0.0
def shot(n, name):
    cams.use(n); os.makedirs(out+"/"+n, exist_ok=True)
    sc.render.filepath = "%s/%s/%s.exr" % (out, n, name); bpy.ops.render.render(write_still=True)
cams.fix()
C.set_light_response(floor=1.0, tint=0.0, shadow=0.0, grad=0.0)
# ступень цвета в cel выбирается светом: без этого в «цвета» попадали старые тени (стена у окна, пятно у ручки двери)
for m in bpy.data.materials:
    if m.name.startswith("ward_") and m.use_nodes:
        for nd in m.node_tree.nodes:
            if nd.type == "VALTORGB" and nd.inputs[0].is_linked and nd.color_ramp.interpolation == "LINEAR":
                m.node_tree.links.remove(nd.inputs[0].links[0]); nd.inputs[0].default_value = 1.0
sky = bpy.data.materials["ward_sky"]; em = sky.node_tree.nodes["Emission"]
em.inputs["Color"].default_value = (0.80,0.90,1.0,1); em.inputs["Strength"].default_value = float(E("SKYVIEW","7.0"))
for n in names: shot(n, "albedo")
if E("ONLYALB"): sys.exit(0)
# материалы для прохода света собираются до маски: маска подменяет их
def mk(name):
    m = bpy.data.materials.new(name); m.use_nodes = True; m.node_tree.nodes.clear()
    return m, m.node_tree, m.node_tree.nodes.new("ShaderNodeOutputMaterial")
slots = [(o, i, o.material_slots[i].material) for o in bpy.data.objects if o.type in ("MESH","CURVE") for i in range(len(o.material_slots))]
def emis(name, c):
    m, t, mo = mk(name); e = t.nodes.new("ShaderNodeEmission"); e.inputs["Color"].default_value = (*c,1)
    t.links.new(e.outputs[0], mo.inputs["Surface"]); return m
R_, G_, B_, K_ = emis("m_r",(1,0,0)), emis("m_g",(0,1,0)), emis("m_b",(0,0,1)), emis("m_k",(0,0,0))
clear, t, mo = mk("x_clear"); clear.surface_render_method = "BLENDED"
t.links.new(t.nodes.new("ShaderNodeBsdfTransparent").outputs[0], mo.inputs["Surface"])
for o, i, m in slots:
    nm = m.name if m else ""
    o.material_slots[i].material = (R_ if nm == "ward_sky" else G_ if nm.startswith("ward_screen") else clear if nm == "ward_iv_bag"
                                    else B_ if o.name.startswith("ward_win_") else K_)
for n in names: shot(n, "winmask")
# свет: камера видит серое, отражённые лучи — настоящий цвет (бледнее), как в hybrid.py
real = {}
for o, i, m in slots:
    nm = m.name if m else "none"
    if nm not in real:
        if nm == "ward_iv_bag": real[nm] = clear
        elif nm.startswith("ward_screen"): real[nm] = emis("x_scr", tuple(c*float(E("SCR","0.05")) for c in (0.3,0.95,0.55)))
        else:
            col = tuple(m.diffuse_color)[:3] if m else (0.45,)*3
            k = float(E("FABRIC","0.6")) if nm in ("ward_blanket","ward_sheet","ward_bag") else 1.0
            y = 0.2126*col[0]+0.7152*col[1]+0.0722*col[2]; col = [(y+(c-y)*0.5)*k for c in col]
            rm, rt, ro = mk("x_"+nm); d = rt.nodes.new("ShaderNodeBsdfDiffuse"); d.inputs["Color"].default_value = (*col,1)
            g = rt.nodes.new("ShaderNodeBsdfDiffuse"); g.inputs["Color"].default_value = (0.45,0.45,0.45,1)
            lp = rt.nodes.new("ShaderNodeLightPath"); mx = rt.nodes.new("ShaderNodeMixShader")
            rt.links.new(lp.outputs["Is Camera Ray"], mx.inputs[0]); rt.links.new(d.outputs[0], mx.inputs[1]); rt.links.new(g.outputs[0], mx.inputs[2])
            rt.links.new(mx.outputs[0], ro.inputs["Surface"]); real[nm] = rm
    o.material_slots[i].material = real[nm]
bpy.data.objects["ward_win_sky"].hide_render = True          # небо светит миром, плоскость только для вида
for o in list(bpy.data.objects):
    if o.type == "LIGHT": bpy.data.objects.remove(o)
s = bpy.data.lights.new("sun","SUN"); so = bpy.data.objects.new("sun",s); sc.collection.objects.link(so)
s.energy = float(E("SUNW","14")); s.color = (1.0,0.88,0.70); s.angle = math.radians(float(E("SUNANG","3")))
so.rotation_euler = mathutils.Vector([float(v) for v in E("SUN","0.9,0.25,-0.75").split(",")]).to_track_quat("-Z","Y").to_euler()
bg = next(n for n in sc.world.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs["Color"].default_value = (0.6,0.74,1.0,1); bg.inputs["Strength"].default_value = float(E("SKYW","3.5"))
sc.render.engine = "CYCLES"; cp = bpy.context.preferences.addons["cycles"].preferences
cp.compute_device_type = "OPTIX"; cp.get_devices()
for d in cp.devices: d.use = d.type == "OPTIX"
sc.cycles.device = "GPU"; sc.cycles.samples = int(E("CS","512")); sc.cycles.use_denoising = True
sc.cycles.use_adaptive_sampling = False; sc.cycles.max_bounces = 6; sc.render.film_transparent = True
vl = sc.view_layers[0]; vl.use_pass_diffuse_color = True; vl.use_pass_emit = True
f.media_type = "MULTI_LAYER_IMAGE"; f.file_format = "OPEN_EXR_MULTILAYER"
import OpenImageIO as oiio
for n in names:
    shot(n, "light_ml"); p = "%s/%s/" % (out, n)
    inp = oiio.ImageInput.open(p+"light_ml.exr"); ch = {}; k = 0
    while inp.seek_subimage(k,0):
        sp = inp.spec(); px = inp.read_image(oiio.FLOAT).reshape(sp.height,sp.width,-1)
        for i, c in enumerate(sp.channelnames): ch[c.split(".",1)[-1]] = px[...,i]
        k += 1
    inp.close(); get = lambda q: np.stack([ch[q+"."+c] for c in "RGB"],axis=2)
    comb, dc, e = get("Combined"), get("Diffuse Color"), get("Emission")
    lit = np.where(dc > 0.02, (comb-e)/np.maximum(dc,0.02), comb)
    o = oiio.ImageOutput.create(p+"light.exr"); o.open(p+"light.exr", oiio.ImageSpec(lit.shape[1],lit.shape[0],4,oiio.FLOAT))
    o.write_image(np.concatenate([lit, ch["Combined.A"][...,None]],axis=2).astype(np.float32)); o.close()
    lum = lit.mean(axis=2); print("[lum]", n, "p25 %.4f p50 %.4f p90 %.4f" % tuple(np.percentile(lum,(25,50,90))), flush=True)
