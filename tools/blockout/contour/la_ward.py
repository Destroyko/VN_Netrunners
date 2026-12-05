"""Линии Line Art для кадра выписки в палате (сцена палаты с медсестрой, собранная hospital_ward.py).
Проба 05.12.2026.
    blender -b палата.blend --python tools/blockout/contour/la_ward.py -- папка тег [ключ=значение]"""
import bpy, sys, os, math, mathutils, bmesh, time
args = sys.argv[sys.argv.index("--")+1:]
out, tag = args[:2]
P = dict(bevel=1, bodysil="INDIVIDUAL", rad=0.002, crad=0.6, crease=120, small=0.5, lsamples=16, res="2560,1440")
for kv in args[2:]:
    k, v = kv.split("="); P[k] = v if k in ("res", "bodysil") else float(v)
sc = bpy.context.scene
sc.render.resolution_x, sc.render.resolution_y = (int(v) for v in P["res"].split(","))
sc.camera = bpy.data.objects["frame_ward_exit"]
nurse = bpy.data.collections["ward_nurse"]
char = [o for o in nurse.all_objects if o.type == "MESH"]
vis = [o for o in sc.objects if o.type in ("MESH", "CURVE") and not o.hide_render]   # трубки-кривые тоже
print("[la] curves", [o.name for o in vis if o.type == "CURVE"])
# не обводится: пятна-тени, декали, копии-оболочки
skip = [o for o in vis if "shadow" in o.name or "decal" in o.name or o.get("ch_outline_of")]
for o in skip: o.lineart.usage = "EXCLUDE"
def see_through(m):
    return m and getattr(m, "surface_render_method", "") == "BLENDED" and not m.name.startswith("ch_")
for o in vis:   # стекло и полупрозрачное не заслоняют линии
    if o in char or o.type != "MESH" or not any(see_through(m) for m in o.data.materials): continue
    o.data = o.data.copy(); bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index < len(o.data.materials)
                               and see_through(o.data.materials[f.material_index])], context="FACES")
    bm.to_mesh(o.data); bm.free()
if not P["bevel"]:   # Freestyle: скругления рвут сгибы; Line Art их видит, а без них обводит острый куб
    for o in vis:
        for m in o.modifiers:
            if m.type == "BEVEL": m.show_render = False
def coll(name, objs):
    c = bpy.data.collections.new(name); sc.collection.children.link(c)
    for o in objs: c.objects.link(o)
    return c
def size(o):
    pts = [o.matrix_world @ mathutils.Vector(c) for c in o.bound_box]
    return max(max(p[i] for p in pts) - min(p[i] for p in pts) for i in range(3))
rest = [o for o in vis if o not in skip and o not in char]
small = [o for o in rest if size(o) < P["small"]]
room = coll("la_room", [o for o in rest if o not in small])
detail = coll("la_detail", small)
for o in small: o.lineart.usage = "NO_INTERSECTION"
head = [o for o in char if not o.get("ch_outline_of") and "floor_shadow" not in o.name and any(k in o.name.lower() for k in ("hair", "face"))]
body = [o for o in char if not o.get("ch_outline_of") and "floor_shadow" not in o.name and o not in head]
for o in char: o.lineart.usage = "NO_INTERSECTION" if (o in head or o in body) else "EXCLUDE"
hair_c = coll("la_hair", head); body_c = coll("la_body", body)
print("[la] room", len(room.objects), "detail", len(detail.objects), "head", [o.name for o in head], "body", [o.name for o in body])
gp = bpy.data.grease_pencils.new("la_lines"); gp.layers.new("lines").frames.new(sc.frame_current)
mat = bpy.data.materials.new("la_black"); bpy.data.materials.create_gpencil_data(mat); mat.grease_pencil.color = (0, 0, 0, 1)
gp.materials.append(mat)
gob = bpy.data.objects.new("la_lines", gp); sc.collection.objects.link(gob)
def lineart(name, src, radius, crease, inter, sil="NONE"):
    m = gob.modifiers.new(name, "LINEART")
    m.source_type = "COLLECTION"; m.source_collection = src
    m.target_layer = "lines"; m.target_material = mat
    m.use_contour = True; m.use_crease = crease; m.use_intersection = inter
    m.use_material = m.use_loose = m.use_edge_mark = False
    m.crease_threshold = math.radians(P["crease"]); m.radius = radius
    m.use_image_boundary_trimming = True; m.use_crease_on_smooth = m.use_crease_on_sharp = True
    m.silhouette_filtering = sil
    return m
lineart("la_room", room, P["rad"], True, True)
lineart("la_detail", detail, P["rad"], True, False, "INDIVIDUAL")
lineart("la_hair", hair_c, P["rad"] * P["crad"], False, False, "INDIVIDUAL")   # волосы и лицо — внешний контур
lineart("la_body", body_c, P["rad"] * P["crad"], False, False, P["bodysil"])
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import geo_pass; geo_pass.render_geo(sc, out, tag, hide=[gob])   # для фильтра лишних стыков
for o in sc.objects:
    if o is not gob and o.type != "LIGHT": o.visible_camera = False
sc.render.film_transparent = True; sc.render.image_settings.color_mode = "RGBA"
sc.eevee.taa_render_samples = int(P["lsamples"])
ng = sc.compositing_node_group
if ng:   # пост-обработка кадра (зерно, размытие) линиям не нужна
    sc.compositing_node_group = None
t = time.time()
sc.render.filepath = os.path.join(out, "la_%s.png" % tag)
bpy.ops.render.render(write_still=True)
print("[la] done", tag, P, "%.1fs" % (time.time() - t))
