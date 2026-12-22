"""Line Art палаты вдвое крупнее кадра. -- папка кадр"""
import bpy, sys, os, math, mathutils
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, "..", "..", "contour")]
import ward_cams as cams, geo_pass
out, n = sys.argv[sys.argv.index("--")+1:][:2]; out += "/"+n; os.makedirs(out, exist_ok=True)
sc = bpy.context.scene; cams.use(n)
sc.render.resolution_x, sc.render.resolution_y = (2*int(v) for v in os.environ.get("RES","960,540").split(","))
vis = [o for o in sc.objects if o.type in ("MESH","CURVE") and not o.hide_render]
skip = [o for o in vis if o.name in ("ward_win_sky","ward_door_block") or o.name.startswith(("ward_iv_bag","ward_iv_line","ward_screen_"))]
def size(o):
    p = [o.matrix_world @ mathutils.Vector(c) for c in o.bound_box]
    return max(max(q[i] for q in p)-min(q[i] for q in p) for i in range(3))
for o in skip: o.lineart.usage = "EXCLUDE"
cloth = [o for o in vis if o.name in ("ward_blanket","ward_body")]
rest = [o for o in vis if o not in skip and o not in cloth]
small = [o for o in rest if size(o) < 0.5]
for o in small+cloth: o.lineart.usage = "NO_INTERSECTION"
def coll(name, objs):
    c = bpy.data.collections.new(name); sc.collection.children.link(c)
    for o in objs: c.objects.link(o)
    return c
gp = bpy.data.grease_pencils.new("la"); gp.layers.new("lines").frames.new(sc.frame_current)
mat = bpy.data.materials.new("la_black"); bpy.data.materials.create_gpencil_data(mat); mat.grease_pencil.color = (0,0,0,1)
gp.materials.append(mat); gob = bpy.data.objects.new("la", gp); sc.collection.objects.link(gob)
for name, objs, crease, inter, sil in (("room",[o for o in rest if o not in small],True,True,"NONE"),("detail",small,True,False,"INDIVIDUAL"),("cloth",cloth,False,False,"INDIVIDUAL")):
    if not objs: continue
    m = gob.modifiers.new(name,"LINEART"); m.source_type = "COLLECTION"; m.source_collection = coll("la_"+name, objs)
    m.target_layer = "lines"; m.target_material = mat; m.use_contour = True; m.use_crease = crease; m.use_intersection = inter
    m.use_material = m.use_loose = m.use_edge_mark = False; m.crease_threshold = math.radians(120); m.radius = 0.0015
    m.use_image_boundary_trimming = True; m.use_crease_on_smooth = m.use_crease_on_sharp = True; m.silhouette_filtering = sil
sc.compositing_node_group = None
geo_pass.render_geo(sc, out, "frame", hide=[gob])
for o in sc.objects:
    if o is not gob and o.type != "LIGHT": o.visible_camera = False
sc.render.film_transparent = True; sc.render.image_settings.file_format = "PNG"; sc.render.image_settings.color_mode = "RGBA"
sc.eevee.taa_render_samples = 16; sc.render.filepath = out+"/la_frame.png"; bpy.ops.render.render(write_still=True)
