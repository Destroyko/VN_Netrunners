"""Проба запечённого света для гибрида (17.12.2026; идея — ideas/inbox.md, «Запечённый свет»).

Свет гибрида — освещённость серой поверхности, в отражённых лучах настоящие цвета (hybrid.py, REAL). Ровно это даёт
запекание Cycles «Diffuse» с прямым и отражённым светом без цвета материала. Запекается один раз на фазу, а кадр с
любой камеры собирается из запечённых текстур за минуты (baked_frame.py).

Запуск — через hybrid.py с теми же переменными, что и проход света, плюс BAKE=1 (hybrid.py исполняет этот файл
вместо рендера камеры):
    env BAKE=1 BAKESIZE=8192 CS=1024 REAL=1 ... blender -b apartment_lit.blend --python hybrid.py -- КАМЕРА ФАЗА ПАПКА
Результат в ПАПКЕ: light_atlas.exr (освещённость) и bake_work.blend — подготовленная квартира: у предметов модификаторы
применены, сетки свои, вторая развёртка `LightUV` общая на всех (одна текстура-атлас). Рабочий файл сцены не меняется.
"""
import bpy, os, time
import mathutils

E = os.environ.get
out = globals().get("out") or os.environ["BAKEOUT"]
sc = bpy.context.scene
t0 = time.time()


def log(msg):
    print("[bake] %s (%.0f с)" % (msg, time.time() - t0), flush=True)


APT = (-0.3, -1.95, -0.2, 7.3, 2.7, 2.9)        # кухня-гостиная: x, y, z от и до (проба на одной комнате)


def in_apartment(o):
    c = [o.matrix_world @ mathutils.Vector(v) for v in o.bound_box]
    lo = [min(v[i] for v in c) for i in range(3)]
    hi = [max(v[i] for v in c) for i in range(3)]
    return all(hi[i] > APT[i] and lo[i] < APT[i + 3] for i in range(3))


VL = set(bpy.context.view_layer.objects)


def is_target(o):
    # видимость — как у рендера: скрытое только во вьюпорте тоже запекается
    if o.type != "MESH" or o.hide_render or o not in VL or not o.visible_camera:
        return False
    if any(c.hide_render for c in o.users_collection) or not in_apartment(o):
        return False
    mats = [s.material for s in o.material_slots if s.material]
    # стекло и тюль пропускают свет, их освещённость в кадре не нужна
    return not mats or any(m.name not in ("exp_clear", "exp_tulle") for m in mats)


targets = [o for o in sc.objects if is_target(o)]
log("целей: %d" % len(targets))

# 1. свои сетки с применёнными модификаторами: у копий-ссылок и у массивов развёртка иначе общая на несколько мест.
# Сцена считается ~50 с за проход (наружный вид, узлы геометрии), поэтому всё — за одну оценку и без операторов:
# оператор на каждом предмете пересчитывал бы всю сцену заново
for o in sc.objects:
    if o.hide_render:
        o.hide_viewport = True          # скрытое в рендере не считается вовсе
white = bpy.data.materials.get("exp_white")
dg = bpy.context.evaluated_depsgraph_get()
for o in targets:
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    o.modifiers.clear()
    o.data = me
    if not me.materials:
        me.materials.append(white)
    for i, m in enumerate(me.materials):
        if m is None:
            me.materials[i] = white
    for sl in o.material_slots:
        if sl.link == "OBJECT" and sl.material is None:
            sl.material = white
targets = [o for o in targets if len(o.data.polygons)]
faces = sum(len(o.data.polygons) for o in targets)
log("сетки готовы: %d предметов, %d граней" % (len(targets), faces))

# 2. вторая развёртка: одна на все предметы, острова по площади — плотность текселей одинакова везде
def _show(lc):
    lc.hide_viewport = False           # скрытая во вьюпорте коллекция не даёт выделить предмет
    for c in lc.children:
        _show(c)


_show(bpy.context.view_layer.layer_collection)
bpy.ops.object.select_all(action="DESELECT")
for o in targets:
    o.hide_set(False); o.hide_viewport = False; o.hide_select = False
    o.select_set(True)
bpy.context.view_layer.objects.active = targets[0]
for o in targets:
    uv = o.data.uv_layers.get("LightUV") or o.data.uv_layers.new(name="LightUV")
    o.data.uv_layers.active = uv
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=float(E("BAKEMARGIN", "0.0015")),
                         area_weight=1.0, correct_aspect=True, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
log("развёртка")
# запекание идёт по предмету, и на каждом Cycles заново загружает всю сцену (~45 с): комната — один объект
bpy.ops.object.join()
room = bpy.context.view_layer.objects.active
room.name = "bake_room"
targets = [room]
log("объединено: %d граней" % len(room.data.polygons))

# 3. атлас и узел картинки в каждом материале целей (запекание пишет в активный узел картинки)
size = int(E("BAKESIZE", "8192"))
img = bpy.data.images.new("light_atlas", size, size, float_buffer=True, alpha=False)
img.colorspace_settings.name = "Non-Color"
mats = {s.material for o in targets for s in o.material_slots if s.material}
for m in mats:
    if not m.use_nodes:
        m.use_nodes = True
    nt = m.node_tree
    n = nt.nodes.get("bake_atlas") or nt.nodes.new("ShaderNodeTexImage")
    n.name = "bake_atlas"; n.image = img
    nt.nodes.active = n

sc.render.engine = "CYCLES"
sc.cycles.samples = int(E("CS", "1024"))
sc.render.bake.use_pass_direct = True
sc.render.bake.use_pass_indirect = True
sc.render.bake.use_pass_color = False
sc.render.bake.margin = int(E("BAKEPAD", "8"))
sc.render.bake.target = "IMAGE_TEXTURES"
bpy.ops.object.select_all(action="DESELECT")
for o in targets:
    o.select_set(True)
bpy.context.view_layer.objects.active = targets[0]
bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"}, uv_layer="LightUV")
log("запечено")

img.filepath_raw = out + "/light_atlas.exr"
img.file_format = "OPEN_EXR"
img.save()
for o in targets:
    o["bake_target"] = True
img.filepath = out + "/light_atlas.exr"
img.source = "FILE"
bpy.ops.wm.save_as_mainfile(filepath=out + "/bake_work.blend", copy=True)
log("готово")
