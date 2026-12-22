"""Линии Line Art для кадра квартиры (комната Джейн, героя или кухня-гостиная), вдвое крупнее кадра, плюс проход геометрии.
Проба 05.12.2026; каждый кадр доводится своими параметрами.
    blender -b assets/_source/blockout/apartment_lit.blend --python tools/blockout/contour/la_apartment.py -- папка тег lines room=jane|hero|living [cam=sofa|kitchen] [outfit=outdoor] [pose=jane_kitchen_coffee] [ключ=значение]
Дальше — combine_la.py."""
import bpy, sys, os, math
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.append(os.path.dirname(HERE))
import character as CH, jane_frames as J, apartment_light as A, room_frames as R
args = sys.argv[sys.argv.index("--")+1:]
out, tag, mode = args[:3]
P = dict(pose="", room="jane", cam="sofa", outfit="outdoor", bevel=1, sil="INDIVIDUAL", dbg=0, rad=0.0012, crad=0.6, inter=1, nudge="", only="", cthick=0.6, lsamples=16, small=0.5, sminlen=30, thick=1.6, crease=135, minlen=12, far=0.55, phase="day", res="1280,720", samples=32, char=1)
for kv in args[3:]:
    k, v = kv.split("="); P[k] = v if k in ("pose", "room", "cam", "outfit", "phase", "res", "only", "nudge", "sil") else float(v)
sc = bpy.context.scene
sc.render.resolution_x, sc.render.resolution_y = (int(v) for v in P["res"].split(","))
objs = []   # room=hero — комната без персонажа
if P.get("pose"):
    objs = CH.place_pose(P["pose"])   # персонаж в позе кадра (poses/<pose>.json)
elif P["room"] == "jane" and P.get("testchar", 1):
    objs = CH.place(CH.model("jane", P["outfit"]), (4.75, 5.9),
                    look_at=J.CAMERAS["main"]["loc"][:2], name="ch_test")
if os.environ.get("DRESS"):
    import first_day
    first_day.apply(os.environ["DRESS"])   # одноразовый вид первого дня: boxes | empty
for o in objs:
    if o.get("ch_outline_of"): o.hide_render = True   # копия-оболочка совпала бы с моделью и закрыла её линии
# пустая комната: с включённым ПК появлялась светящаяся сетка корпуса, и её линии висели над столом
A.setup(P["phase"], P["room"], int(P["samples"]), os.environ.get("DRESS") != "empty")
if P["room"] == "jane":
    sc.camera = J.ensure_camera(); J.post(P["phase"])
elif P["room"] == "living":
    import living_frames as LF
    sc.camera = LF.ensure_camera(P["cam"]); LF.post(P["phase"], P["cam"])
elif P["room"] == "corridor":
    import corridor_frames as K
    sc.camera = K.ensure_camera(P["cam"]); A.post(P["phase"], sc.camera)
else:
    v_ = P["cam"] if P["cam"] in R.CAMERAS else "main"   # комната героя: main | pc
    sc.camera = R.make_camera(v_); R.post(R.PHASES.get(P["phase"], R.PHASES["day"]).get("vignette", 0.0), v_)   # утра у героя нет в PHASES
# в кадре только то, что рендерится: объекты исключённых и выключенных коллекций (старая планировка) при переносе
# в свои коллекции ожили бы и закрыли комнату
def _rendered(lc):
    """Объекты, которые попадают в рендер: коллекция не исключена из слоя и не выключена для рендера."""
    if lc.exclude or lc.collection.hide_render: return set()
    names = {o.name for o in lc.collection.objects if not o.hide_render}
    for ch in lc.children: names |= _rendered(ch)
    return names
vis = _rendered(bpy.context.view_layer.layer_collection)
for o in sc.objects:
    if o.name not in vis: o.hide_render = True
# что не обводится: улица за окнами, пятна-тени, старая планировка, оболочки контура
skip = bpy.data.collections.new("fs_skip"); sc.collection.children.link(skip)
skip.hide_render = False
# наушники Джейн — одна плотная сетка (дужка поверх чашки): силуэт по частям давал штриховку на чашке и
# контур провода, которого в цветах не видно (разработчик, 18.12.2026)
for c in ("exterior", "exterior_north", "_ref_old_layout", "Headphones"):
    col = bpy.data.collections.get(c)
    if col:
        for o in col.all_objects:
            if o.name in vis: skip.objects.link(o)
for o in bpy.data.objects:
    if o.name in vis and o.type == "MESH" and ("shadow" in o.name or "decal" in o.name or o.get("ch_outline_of")
                             or any("тени" in c.name for c in o.users_collection)):
        if o.name not in skip.objects: skip.objects.link(o)
if not P["char"]:
    for o in objs:
        if o.type == "MESH" and o.name not in skip.objects: skip.objects.link(o)
# крупное — силуэт, края и сгибы; мелочь (клавиатура, растения, наушники) — только силуэт и длиннее порог
import mathutils
big = bpy.data.collections.new("fs_big"); small = bpy.data.collections.new("fs_small"); chc = bpy.data.collections.new("fs_char")
for c in (big, small, chc): sc.collection.children.link(c)
for o in sc.objects:
    if o.type != "MESH" or o.name in skip.objects or o.hide_render: continue
    pts = [o.matrix_world @ mathutils.Vector(c) for c in o.bound_box]
    size = max(max(p[i] for p in pts) - min(p[i] for p in pts) for i in range(3))
    (chc if o in objs else small if size < P["small"] else big).objects.link(o)
# полупрозрачное (стекло, тени-подложки, декали) Freestyle считал бы стеной и прятал за ним линии.
# Кадр рендерится отдельно, поэтому в прогоне линий эти грани просто удаляются.
import bmesh
def see_through(m):
    return m and getattr(m, "surface_render_method", "") == "BLENDED" and not m.name.startswith("ch_")
cut = 0
if mode == "lines":
    for o in sc.objects:
        if o.type != "MESH" or o in objs or not any(see_through(m) for m in o.data.materials): continue
        o.data = o.data.copy()
        bm = bmesh.new(); bm.from_mesh(o.data)
        dead = [f for f in bm.faces if f.material_index < len(o.data.materials) and see_through(o.data.materials[f.material_index])]
        cut += len(dead); bmesh.ops.delete(bm, geom=dead, context="FACES"); bm.to_mesh(o.data); bm.free()
print("[fs] see-through faces cut", cut)
# скруглённые углы (Bevel) разбивают сгиб на пологие грани — линия сгиба рвётся; в прогоне линий углы острые
bev = 0
if mode == "lines" and not P["bevel"]:   # Line Art видит скругления — без них обводил бы острые кубы
    for o in sc.objects:
        for m in getattr(o, "modifiers", ()):
            if m.type == "BEVEL" and m.show_render: m.show_render = False; bev += 1
print("[fs] bevel off", bev)
print("[fs] big", len(big.objects), "small", len(small.objects))
if P["nudge"]:   # отладка: сдвинуть объект (имя:dx,dy,dz) — проверка, не пересекается ли он с соседом
    n, d = P["nudge"].split(":"); bpy.data.objects[n].location += mathutils.Vector([float(v) for v in d.split(",")])
if P["only"]:   # отладка: в кадре только перечисленные объекты
    keep = P["only"].split("+")
    for o in sc.objects:
        if o.type == "MESH" and o.name not in keep: o.hide_render = True
# Line Art: линии — штрихи Grease Pencil, расчёт видимости свой (стыки и пересечения — use_intersection)
for o in skip.objects: o.lineart.usage = "EXCLUDE"
for o in small.objects: o.lineart.usage = "NO_INTERSECTION"   # мелочь: без линий пересечений
gp = bpy.data.grease_pencils.new("la_lines")
lay = gp.layers.new("lines"); lay.frames.new(sc.frame_current)
mat = bpy.data.materials.new("la_black"); bpy.data.materials.create_gpencil_data(mat)
mat.grease_pencil.color = (0, 0, 0, 1)
gp.materials.append(mat)
gob = bpy.data.objects.new("la_lines", gp); sc.collection.objects.link(gob)
def lineart(name, src_col, radius, crease, inter):
    m = gob.modifiers.new(name, "LINEART")
    m.source_type = "COLLECTION"; m.source_collection = src_col
    m.target_layer = "lines"; m.target_material = mat
    m.use_contour = True; m.use_crease = crease; m.use_intersection = inter
    m.use_material = False; m.use_loose = False; m.use_edge_mark = False
    m.crease_threshold = math.radians(P["crease"])
    m.radius = radius
    m.use_image_boundary_trimming = True
    m.use_crease_on_smooth = True; m.use_crease_on_sharp = True
    return m
# Line Art видит только объекты своей коллекции — общая коллекция-источник, чтобы видимость считалась по всей комнате
src = bpy.data.collections.new("la_src"); sc.collection.children.link(src)
for c in (big, small, chc):
    for o in c.objects:
        if o.name not in src.objects: src.objects.link(o)
for o in chc.objects: o.lineart.usage = "NO_INTERSECTION"
# Детали лица (глаза, ресницы, брови, рот) — метки граней; набор линий персонажа их пропускает
FACE_DETAIL = ("EYE", "BROW", "LASH", "MOUTH", "TOOTH", "TEETH")
marked = 0
for o in chc.objects:
    if o.type != "MESH": continue
    me = o.data
    bad = {i for i, m in enumerate(me.materials) if m and any(k in m.name.upper() for k in FACE_DETAIL)}
    if not bad: continue
    fa = me.attributes.get("freestyle_face") or me.attributes.new("freestyle_face", "BOOLEAN", "FACE")
    for pl in me.polygons:
        if pl.material_index in bad: fa.data[pl.index].value = True; marked += 1
print("[la] face-detail faces", marked)
# мелочь и растения: только силуэт, без сгибов
PLANTS = ("plant", "cactus", "flower", "одежда", "plushie")   # мятая ткань и ворс тоже — одним силуэтом
for o in src.objects:
    if any(k in c.name.lower() for c in o.users_collection for k in PLANTS):
        o.lineart.use_crease_override = True; o.lineart.crease_threshold = 0.0
# у каждого набора свой источник линий; видимость Line Art считает по всей сцене.
# Комната — силуэт, сгибы и пересечения; мелочь, растения и персонаж — только силуэт каждого объекта
# (без прядей, листьев и деталей лица)
room = bpy.data.collections.new("la_room"); detail = bpy.data.collections.new("la_detail"); plants = bpy.data.collections.new("la_plants")
for c in (room, detail, plants): sc.collection.children.link(c)
for o in list(big.objects) + list(small.objects):
    plant = any(k in c.name.lower() for c in o.users_collection for k in PLANTS)
    (plants if plant else detail if o.name in small.objects else room).objects.link(o)
lp = lineart("la_plants", plants, P["rad"], False, False); lp.silhouette_filtering = "GROUP"   # растение — один общий силуэт
la = lineart("la_room", room, P["rad"], True, bool(P["inter"]))
# мелочь: силуэт каждого предмета + сгибы (ноутбук — граница экрана и клавиатуры)
ld = lineart("la_detail", detail, P["rad"], True, False); ld.silhouette_filtering = P["sil"]
# персонаж: волосы — только внешний силуэт (пряди внутри дают штриховку), тело и лицо — все контуры,
# кроме деталей лица по меткам граней; пятна-тени на полу не обводятся
hair = bpy.data.collections.new("la_hair"); body = bpy.data.collections.new("la_body")
for c in (hair, body): sc.collection.children.link(c)
for o in chc.objects:
    if o.type != "MESH" or o.hide_render or "floor_shadow" in o.name: o.lineart.usage = "EXCLUDE"; continue
    # лицо — как волосы, только внешний контур: линии на лице спорили бы со светом и тенями
    (hair if any(k in o.name.lower() for k in ("hair", "face")) else body).objects.link(o)
lh = lineart("la_hair", hair, P["rad"] * P["crad"], False, False); lh.silhouette_filtering = "INDIVIDUAL"
lc = lineart("la_body", body, P["rad"] * P["crad"], False, False)
lc.use_face_mark = True; lc.use_face_mark_invert = True
print("[la] hair", [o.name for o in hair.objects], "body", [o.name for o in body.objects])
print("[la] room", len(room.objects), "detail", len(detail.objects))
bpy.context.view_layer.update()
for m in gob.modifiers: print("[la] mod", m.name, "%.2fs" % m.execution_time)
print("[la] strokes", sum(len(d.strokes) for l in gob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.layers for f in l.frames for d in [f.drawing]))
# остальное в кадре не рендерится — на прозрачном фоне только линии
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import geo_pass; geo_pass.render_geo(sc, out, tag, hide=[gob])   # для фильтра лишних стыков
for o in sc.objects:
    if o is not gob and o.type != "LIGHT": o.visible_camera = False
sc.render.film_transparent = True
sc.render.image_settings.color_mode = "RGBA"
sc.eevee.taa_render_samples = int(P["lsamples"])
import time; t = time.time()
bpy.context.view_layer.update()
print("[la] eval %.1fs" % (time.time() - t))
sc.render.filepath = os.path.join(out, "la_%s.png" % tag)
bpy.ops.render.render(write_still=True)
print("[la] done", tag, P, "%.1fs" % (time.time() - t))
