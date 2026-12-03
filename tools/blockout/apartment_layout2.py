# Планировка квартиры, вариант 2 (30.11.2026): санузел, кухня-гостиная, коридор шире.
#
# Комнаты героя и Джейн остаются как есть (окна на север, двери в стене y=4.3). Меняется
# всё, что южнее: прямой коридор во всю ширину квартиры и раздельные кухня, гостиная,
# ванная, туалет, прихожая уходят в `_ref_old_layout`. Вместо них:
#   санузел (совмещённый)  x 0..2.04,   y 1.94..4.3  — дверь из коридора;
#   коридор                x 2.04..6.94, y 2.6..4.3   — 1,7 м, входная дверь в торце (восток);
#   кухня-гостиная         x 0..6.94,   y -1.6..2.6  — арка из коридора, окна на юг.
#
# Запуск в открытом Blender (MCP или Text Editor):
#   exec(open(r"C:\PROJECTS\VN-netrunners\tools\blockout\apartment_layout2.py", encoding="utf-8").read())
# Повторный запуск пересобирает коллекцию `layout2` с нуля и ставит существующие
# предметы коридора в те же места: скрипт можно гонять после правки чисел.
#
# Здесь же — выравнивание текстур стен: у каждой стены была своя развёртка, и узор на
# соседних стенах выходил разного размера. Теперь развёртка считается от мировых координат,
# одна плотность на материал (TILE).

import math
import bmesh
import bpy
from mathutils import Vector

H = 2.7
COLL = "layout2"
REF = "_ref_old_layout"

# Границы помещений (внутренние, м)
BATH_X1 = 2.04         # восточная граница санузла (стена 2.04..2.16)
CORR_Y0 = 2.6          # южная граница коридора (стена 2.54..2.66)
BATH_Y0 = 2.0          # южная граница санузла (стена 1.94..2.06)
SOUTH = -1.6           # внутренняя грань южной наружной стены
EAST = 6.94            # внутренняя грань восточной стены
T_IN = 0.12            # перегородка
T_OUT = 0.25           # наружная стена (как у северной стены комнат)

ARCH = (2.3, 3.8, 2.3)            # арка коридор -> кухня-гостиная: x0, x1, верх (проход между кухней и гостиной)
BATH_DOOR = (3.0, 3.9, 2.1)       # дверь санузла по y: по центру стены коридора (2.66..4.24), ширина как у комнат
FRONT_DOOR = (3.0, 4.0, 2.1)      # входная дверь по y
WIN_Z = (0.76, 1.96)              # окно: как в комнате героя (модель «окно»)
WIN_W = 1.38
SOUTH_WINDOWS = (0.62, 4.4)       # левый край окон на южной стене: над мойкой кухни, за диваном

# Обстановка из прежней планировки (коллекция _ref_old_layout, отодвинута разработчиком).
# В новые помещения ставятся копии: оригиналы остаются как справка.
# ("t", dx, dy) — сдвиг; ("r", cx0, cy0, cx1, cy1) — поворот на 180° вокруг (cx0, cy0) и перенос в (cx1, cy1).
KITCHEN = ("r", 19.52, 5.805, 1.39, -0.155)   # кухня развёрнута: столешница к западной стене, окно на юге
LIVING = ("t", -10.76, -4.71)                 # гостиная: ТВ к стене коридора, диван лицом к нему
BATH = ("t", 0.0, 1.91)                       # ванна у западной стены, раковина у южной
HALL = ("t", -2.31, 1.8)                      # от прежней входной двери к новой
FURNISH = [
    (KITCHEN, ["det_kitchen_counter", "det_stove", "det_sink", "det_microwave", "det_kettle",
               "det_cutting_board", "det_backsplash", "det_upper_cabinets", "det_fridge",
               "det_kitchen_table", "det_kitchen_chair_1", "det_kitchen_chair_2",
               "det_kitchen_chair_3", "det_table_items", "det_pendant_lamp"]),
    (LIVING, ["det_liv_sofa", "det_liv_coffee_table", "det_liv_rug", "det_liv_tv_stand", "det_liv_tv",
              "det_liv_bookcase", "det_liv_floor_lamp", "det_liv_big_plant", "det_liv_ceiling_lamp"]),
    (BATH, ["det_bath_tub", "det_bath_sink", "det_bath_mirror", "det_bath_mat", "det_bath_lamp"]),
    (("r", 3.0, 0.51, 1.31, 3.89), ["det_wc_toilet"]),   # унитаз спиной к северной стене
    (HALL, ["det_doormat", "det_intercom"]),
    # картины-заглушки коридора заменены плакатами (коллекция «Коридор · плакаты», вне layout2)
]
# Подвесная лампа у стола: низ плафона на 35 см под потолком. Висела на 65 см и торчала в кадре
# кухни-гостиной (разработчик, 03.12.2026): плафон поднимается, штанга укорачивается
PENDANT_DROP = 0.35
RUNNER_X = (2.4, 6.3)                                    # дорожка до коврика у двери

M_CORR = "pal_wall_steel_dark"    # коридор, как его сторона стены y=4.3
M_BATH = "pal_plastic_teal_light" # плитка — тот же цвет, что был в прежней ванной
M_LIVE = "pal_wall_cream"
M_OUT = "pal_wall_steel_mid"
M_EDGE = "pal_wall_steel_mid"     # торцы проёмов
F_BATH = "pal_wood_steel_light"
F_LIVE = "pal_wood_grey"
CEIL = "pal_wall_steel_light"

# Плотность узора: метров на один повтор текстуры. Взята с северных стен, которые видны
# в главных кадрах, — остальные стены подтягиваются к ним.
TILE = {
    "pal_wall_blue_dark_ornament": 3.6,
    "pal_wall_steel_dark_ornament": 3.6,        # комната героя с 03.12.2026 (тот же узор)
    "wallpaper_trees_green": 3.1,
}
WALLS_TO_FIX = ("ext_n_sill0.004", "ext_n_sill0.005", "ext_n_sill0.008", "ext_n_sill0.001",
                "стена_1", "стена_1.001")


def mat(name):
    m = bpy.data.materials.get(name)
    if m is None:
        raise KeyError(f"нет материала {name}")
    return m


def coll(name, parent=None):
    c = bpy.data.collections.get(name)
    if c is None:
        c = bpy.data.collections.new(name)
        (parent or bpy.context.scene.collection).children.link(c)
    return c


def move_to(ob, c):
    for old in list(ob.users_collection):
        old.objects.unlink(ob)
    c.objects.link(ob)


def wbox(bm, x0, y0, z0, x1, y1, z1, mats_by_side, slots):
    """Коробка с материалом по сторонам: ключи '-x', '+x', '-y', '+y', 'z'."""
    r = bmesh.ops.create_cube(bm, size=1.0)
    for v in r["verts"]:
        v.co = Vector((x0 + (v.co.x + 0.5) * (x1 - x0), y0 + (v.co.y + 0.5) * (y1 - y0),
                       z0 + (v.co.z + 0.5) * (z1 - z0)))
    faces = {f for v in r["verts"] for f in v.link_faces}
    for f in faces:
        f.normal_update()
        n = f.normal
        key = ("+x" if n.x > 0 else "-x") if abs(n.x) > 0.5 else (("+y" if n.y > 0 else "-y") if abs(n.y) > 0.5 else "z")
        f.material_index = slots[mats_by_side.get(key, M_EDGE)]


def wall(name, axis, at, a0, a1, thick_lo, thick_hi, side_lo, side_hi, openings=(), c=None):
    """Стена вдоль оси `axis` ('x' или 'y') на координате `at`, от a0 до a1.

    Толщина от at-thick_lo до at+thick_hi. side_lo — материал стороны меньших координат,
    side_hi — больших. Проём: (от, до, низ, верх).
    """
    names = sorted({side_lo, side_hi, M_EDGE})
    slots = {n: i for i, n in enumerate(names)}
    bm = bmesh.new()
    lo, hi = at - thick_lo, at + thick_hi
    if axis == "x":
        sides = {"-y": side_lo, "+y": side_hi}
        piece = lambda s0, s1, z0, z1: wbox(bm, s0, lo, z0, s1, hi, z1, sides, slots)  # noqa: E731
    else:
        sides = {"-x": side_lo, "+x": side_hi}
        piece = lambda s0, s1, z0, z1: wbox(bm, lo, s0, z0, hi, s1, z1, sides, slots)  # noqa: E731
    cur = a0
    for o0, o1, z0, z1 in sorted(openings):
        if o0 - cur > 1e-4:
            piece(cur, o0, 0.0, H)
        if z0 > 1e-4:
            piece(o0, o1, 0.0, z0)
        if H - z1 > 1e-4:
            piece(o0, o1, z1, H)
        cur = o1
    if a1 - cur > 1e-4:
        piece(cur, a1, 0.0, H)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for n in names:
        me.materials.append(mat(n))
    ob = bpy.data.objects.new(name, me)
    c.objects.link(ob)
    world_uv(ob)
    return ob


def slab(name, rects, z0, z1, material, c):
    """Пол или потолок из одного или нескольких прямоугольников (x0, y0, x1, y1)."""
    bm = bmesh.new()
    for x0, y0, x1, y1 in rects:
        wbox(bm, x0, y0, z0, x1, y1, z1, {}, {M_EDGE: 0})
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat(material))
    ob = bpy.data.objects.new(name, me)
    c.objects.link(ob)
    world_uv(ob, tile=1.0)
    return ob


def world_uv(ob, tile=None):
    """Развёртка от мировых координат: одинаковый масштаб узора на всех гранях.

    Грань смотрит вдоль X — берём (y, z), вдоль Y — (x, z), вверх — (x, y). Знак выбран так,
    чтобы узор не отражался зеркально, если смотреть на стену из комнаты.
    """
    me = ob.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv = me.uv_layers.active.data
    mw = ob.matrix_world
    rot = mw.to_3x3()
    for p in me.polygons:
        mname = me.materials[p.material_index].name if me.materials and me.materials[p.material_index] else ""
        t = tile if tile is not None else TILE.get(mname)
        if t is None:
            continue
        n = (rot @ p.normal).normalized()
        for li in p.loop_indices:
            co = mw @ me.vertices[me.loops[li].vertex_index].co
            if abs(n.z) > 0.7:
                u, v = co.x, co.y
            elif abs(n.x) >= abs(n.y):
                u, v = (co.y if n.x > 0 else -co.y), co.z
            else:
                u, v = (-co.x if n.y > 0 else co.x), co.z
            uv[li].uv = (u / t, v / t)


def bbox(ob):
    bpy.context.view_layer.update()
    cs = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    return Vector([min(c[i] for c in cs) for i in range(3)]), Vector([max(c[i] for c in cs) for i in range(3)])


def place(ob, cx=None, cy=None, z0=None):
    """Сдвинуть объект так, чтобы центр его рамки встал в (cx, cy), а низ — на z0."""
    lo, hi = bbox(ob)
    d = Vector((0, 0, 0))
    if cx is not None:
        d.x = cx - (lo.x + hi.x) / 2
    if cy is not None:
        d.y = cy - (lo.y + hi.y) / 2
    if z0 is not None:
        d.z = z0 - lo.z
    ob.location += d


def copy(src_name, new_name, c, rot_z=0.0):
    src = bpy.data.objects[src_name]
    ob = src.copy()            # данные общие: правка модели окна видна во всех копиях
    ob.name = new_name
    ob.parent = None
    c.objects.link(ob)
    ob.rotation_euler.z = src.rotation_euler.z + rot_z
    ob.hide_render = False
    ob.hide_viewport = False
    ob.hide_set(False)
    return ob


def fit_box(ob, lo, hi):
    """Переложить простую коробку (пол, потолок) в новые границы, сохранив её материал."""
    olo, ohi = bbox(ob)
    me = ob.data
    inv = ob.matrix_world.inverted()
    for v in me.vertices:
        w = ob.matrix_world @ v.co
        nw = Vector([lo[i] + (w[i] - olo[i]) / max(ohi[i] - olo[i], 1e-6) * (hi[i] - lo[i]) for i in range(3)])
        v.co = inv @ nw
    me.update()


def split_faces(ob, axis, value):
    """Разрезать меш плоскостью axis=value (в мировых координатах), чтобы покрасить части по-разному."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    inv = ob.matrix_world.inverted()
    co = Vector((0, 0, 0))
    no = Vector((0, 0, 0))
    co["xyz".index(axis)] = value
    no["xyz".index(axis)] = 1.0
    co, no = inv @ co, (inv.to_3x3() @ no).normalized()
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, dist=1e-4)
    bm.to_mesh(ob.data)
    bm.free()


def paint(ob, material, test):
    """Перекрасить грани, центр которых (в мировых координатах) проходит test(c, n)."""
    me = ob.data
    m = mat(material)
    if m.name not in me.materials:
        me.materials.append(m)
    idx = list(me.materials).index(m)
    rot = ob.matrix_world.to_3x3()
    for p in me.polygons:
        c = ob.matrix_world @ p.center
        n = (rot @ p.normal).normalized()
        if test(c, n):
            p.material_index = idx


# Двери и их проёмы: (объект двери, объект полотна или None — полотно внутри модели,
# стена, ось вдоль стены, проём от, до, верх). Полотно стоит посередине стены толщиной 12 см;
# без коробки из коридора видны тёмные торцы проёма, и они читаются как щель.
DOORS = [
    ("det_door_room_hero.001", "det_door_room_hero", "ext_n_sill0.005", "x", 2.3, 3.191, 2.1),
    ("det_door_kitchen", None, "ext_n_sill0.005", "x", 4.3, 5.2, 2.1),
    ("l2_door_bath", None, "l2_bath_e", "y", BATH_DOOR[0], BATH_DOOR[1], BATH_DOOR[2]),
    ("l2_door_front", None, "l2_ext_e", "y", FRONT_DOOR[0], FRONT_DOOR[1], FRONT_DOOR[2]),
]
M_FRAME = "pal_wall_cream"       # цвет наличников
LEAF_GAP = 0.002                 # зазор полотна в коробке, м


def leaf_span(ob, axis):
    """Границы полотна вдоль стены: самый высокий деревянный остров модели."""
    me = ob.data
    mw = ob.matrix_world
    ai = "xyz".index(axis)
    best = None
    bm = bmesh.new()
    bm.from_mesh(me)
    seen = set()
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, isl = [v], []
        while stack:
            x = stack.pop()
            if x.index in seen:
                continue
            seen.add(x.index)
            isl.append(x)
            stack.extend(e.other_vert(x) for e in x.link_edges)
        ws = [mw @ x.co for x in isl]
        h = max(w.z for w in ws) - min(w.z for w in ws)
        mats = {me.materials[f.material_index].name for x in isl for f in x.link_faces}
        if h > 2.0 and not any(m.startswith("pal_wall") for m in mats):
            span = (min(w[ai] for w in ws), max(w[ai] for w in ws))
            if best is None or span[1] - span[0] > best[1] - best[0]:
                best = span
    bm.free()
    return best


def fit_leaf(door, leaf, axis, a0, a1):
    """Растянуть полотно по проёму (с зазором LEAF_GAP) и поставить дверь по его центру."""
    target = leaf or door
    lo, hi = leaf_span(target, axis) if leaf is None else (bbox(target)[0]["xyz".index(axis)], bbox(target)[1]["xyz".index(axis)])
    k = (a1 - a0 - 2 * LEAF_GAP) / (hi - lo)
    # ось масштаба объекта, которая в мире смотрит вдоль стены
    rot = target.matrix_world.to_3x3().normalized()
    ai = "xyz".index(axis)
    local = max(range(3), key=lambda i: abs(rot.col[i][ai]))
    if abs(k - 1.0) > 1e-4:
        target.scale[local] *= k
    lo, hi = leaf_span(target, axis) if leaf is None else (bbox(target)[0][ai], bbox(target)[1][ai])
    shift = (a0 + a1) / 2 - (lo + hi) / 2
    for ob in {door, target}:
        ob.location[ai] += shift


def paint_reveals(wall_ob, axis, a0, a1, top):
    """Торцы проёма (бока и низ перемычки) — цветом наличника: так проём читается как дверная коробка."""
    paint(wall_ob, M_FRAME, lambda p, n: (
        (abs(n["xyz".index(axis)]) > 0.9 and min(abs(p["xyz".index(axis)] - a0), abs(p["xyz".index(axis)] - a1)) < 0.01 and p.z < top)
        or (abs(n.z) > 0.9 and abs(p.z - top) < 0.01 and a0 < p["xyz".index(axis)] < a1)))


def fix_normals(ob):
    """Нормали наружу. У части старых стен грани вывёрнуты: цел-шейдер считает их отвёрнутыми
    от света и красит тёмным — в проёме двери это выглядело как щель."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def round_handles(me):
    """Скруглить ручку: пластина с полукруглыми концами, шейка и рычаг — круглые в сечении.

    Ручка в модели — три бруска металла. Каждый брусок скругляется фаской по рёбрам вдоль
    своей длинной оси. Меш общий у копий двери — делаем один раз (метка на меше).
    """
    if me.get("handles_rounded"):
        return
    bm = bmesh.new()
    bm.from_mesh(me)
    metal = {i for i, m in enumerate(me.materials) if m and m.name.startswith("pal_metal")}
    seen = set()
    islands = []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, isl = [v], []
        while stack:
            x = stack.pop()
            if x.index in seen:
                continue
            seen.add(x.index)
            isl.append(x)
            stack.extend(e.other_vert(x) for e in x.link_edges)
        if all(f.material_index in metal for x in isl for f in x.link_faces):
            islands.append(isl)
    # толщина полотна — по оси, где у модели меньше всего размах: это нормаль двери
    span = [max(v.co[i] for v in bm.verts) - min(v.co[i] for v in bm.verts) for i in range(3)]
    normal = 0 if span[0] < span[1] else 1
    tangent = 1 - normal
    for isl in islands:
        d = [max(v.co[i] for v in isl) - min(v.co[i] for v in isl) for i in range(3)]
        if d[2] > 0.1:            # пластина: скругляем рёбра вдоль нормали
            along, r = normal, 0.49 * min(d[tangent], d[2])
        elif d[tangent] > 0.08:   # рычаг: рёбра вдоль длины
            along, r = tangent, 0.49 * min(d[normal], d[2])
        else:                     # шейка
            along, r = normal, 0.49 * min(d[tangent], d[2])
        edges = {e for v in isl for e in v.link_edges}
        sel = []
        for e in edges:
            vec = (e.verts[1].co - e.verts[0].co)
            if vec.length > 1e-6 and abs(vec.normalized()[along]) > 0.99:
                sel.append(e)
        if sel:
            bmesh.ops.bevel(bm, geom=sel, offset=r, offset_type="OFFSET", segments=6,
                            profile=0.5, affect="EDGES", clamp_overlap=True)
    bm.to_mesh(me)
    bm.free()
    me["handles_rounded"] = True


CASING_W = 0.07      # наличник: ширина и толщина — как у моделей дверей
CASING_T = 0.015


def casing(name, wall_ob, axis, a0, a1, top, c):
    """Наличник вокруг проёма с обеих сторон стены: внутренний край точно по краю проёма.

    Свой наличник у моделей дверей стоял от проёма с зазором, и после подгонки полотна между
    ними проглядывала стена — поэтому наличник строится от проёма, а у моделей он удалён.
    """
    lo, hi = bbox(wall_ob)
    n = "y" if axis == "x" else "x"
    ni = "xyz".index(n)
    faces = (lo[ni], hi[ni])                               # обе грани стены
    bm = bmesh.new()
    slots = {M_FRAME: 0, M_EDGE: 0}       # все грани планок — цвета наличника

    def board(t0, t1, z0, z1, d0, d1):
        if axis == "x":
            wbox(bm, t0, d0, z0, t1, d1, z1, {}, slots)
        else:
            wbox(bm, d0, t0, z0, d1, t1, z1, {}, slots)

    for d0, d1 in ((faces[0] - CASING_T, faces[0]), (faces[1], faces[1] + CASING_T)):
        board(a0 - CASING_W, a0, 0.0, top + CASING_W, d0, d1)
        board(a1, a1 + CASING_W, 0.0, top + CASING_W, d0, d1)
        board(a0, a1, top, top + CASING_W, d0, d1)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat(M_FRAME))
    ob = bpy.data.objects.new(name, me)
    c.objects.link(ob)
    paint_reveals(wall_ob, axis, a0, a1, top)


def strip_casing(me):
    """Убрать из модели двери её собственный наличник (острова цвета наличника)."""
    if me.get("casing_removed"):
        return
    bm = bmesh.new()
    bm.from_mesh(me)
    frame = {i for i, m in enumerate(me.materials) if m and m.name == M_FRAME}
    seen, kill = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, isl = [v], []
        while stack:
            x = stack.pop()
            if x.index in seen:
                continue
            seen.add(x.index)
            isl.append(x)
            stack.extend(e.other_vert(x) for e in x.link_edges)
        if all(f.material_index in frame for x in isl for f in x.link_faces):
            kill.extend(isl)
    bmesh.ops.delete(bm, geom=kill, context="VERTS")
    bm.to_mesh(me)
    bm.free()
    me["casing_removed"] = True


def doors(c):
    for door_n, leaf_n, wall_n, axis, a0, a1, top in DOORS:
        door = bpy.data.objects[door_n]
        leaf = bpy.data.objects[leaf_n] if leaf_n else None
        fit_leaf(door, leaf, axis, a0, a1)
        fix_normals(bpy.data.objects[wall_n])
        round_handles(door.data)
        strip_casing(door.data)
        casing("l2_casing_" + door_n.replace("det_door_", "").replace("l2_door_", ""),
               bpy.data.objects[wall_n], axis, a0, a1, top, c)


SKIRT_H = 0.03       # плинтус: как в комнатах героя и Джейн
SKIRT_T = 0.012
SKIRT_CORR = M_FRAME                 # в коридоре — цвета наличников: двери и низ стен одной линией
SKIRT_LIVE = "pal_wood_steel_light"  # в кухне-гостиной светлый: серое дерево пола и кремовые стены его съели бы


def raise_pendant(ob, drop=PENDANT_DROP):
    """Поднять плафон: вершины ниже середины штанги сдвигаются вверх, низ плафона — на drop под потолком."""
    mw = ob.matrix_world
    inv = mw.inverted()
    zs = [(mw @ v.co).z for v in ob.data.vertices]
    lift = (H - drop) - min(zs)
    if lift <= 0.0:
        return
    cut = (min(zs) + H) / 2
    for v, z in zip(ob.data.vertices, zs):
        if z < cut:
            w = mw @ v.co
            w.z += lift
            v.co = inv @ w
    ob.data.update()


def skirting(c):
    """Плинтус по граням стен коридора и кухни-гостиной, с разрывами у дверей и арки.

    Отрезок: (ось стены, координата грани, от, до, куда смотрит грань: +1/-1, материал).
    Разрыв у проёма — на ширину наличника, плинтус упирается в него. Санузел без плинтуса: не в MVP.
    """
    for ob in list(c.objects):
        if ob.name.startswith("l2_skirting"):
            bpy.data.objects.remove(ob, do_unlink=True)
    x_w, x_e = BATH_X1 + 0.12, EAST          # грани стен коридора (замерены лучом)
    y_s, y_n = CORR_Y0 + 0.06, 4.24
    pad = CASING_W
    gaps_n = [(d[4] - pad, d[5] + pad) for d in DOORS if d[3] == "x"]   # двери комнат в северной стене
    runs = [
        ("x", y_n, x_w, x_e, -1, SKIRT_CORR, gaps_n),
        ("x", y_s, x_w, x_e, +1, SKIRT_CORR, [(ARCH[0] - pad, ARCH[1] + pad)]),
        ("y", x_w, y_s, y_n, +1, SKIRT_CORR, [(BATH_DOOR[0] - pad, BATH_DOOR[1] + pad)]),
        ("y", x_e, y_s, y_n, -1, SKIRT_CORR, [(FRONT_DOOR[0] - pad, FRONT_DOOR[1] + pad)]),
        # кухня-гостиная: запад, юг, восток, санузел (две стены), коридор с аркой
        ("y", 0.15, SOUTH, BATH_Y0 - 0.06, +1, SKIRT_LIVE, []),
        ("x", SOUTH, 0.15, EAST, +1, SKIRT_LIVE, []),
        ("y", EAST, SOUTH, CORR_Y0 - 0.06, -1, SKIRT_LIVE, []),
        ("x", BATH_Y0 - 0.06, 0.15, x_w, -1, SKIRT_LIVE, []),
        ("y", x_w, BATH_Y0 - 0.06, CORR_Y0 - 0.06, +1, SKIRT_LIVE, []),
        ("x", CORR_Y0 - 0.06, x_w, EAST, -1, SKIRT_LIVE, [(ARCH[0] - pad, ARCH[1] + pad)]),
    ]
    # потолочный плинтус: две ступени (узкая высокая и широкая низкая) читаются как карниз; коридор
    # и кухня-гостиная видны в кадре вместе с потолком, и без него стык стены и потолка плоский, как
    # в макете (в кухне-гостиной — с 03.12.2026, разработчик)
    cornice = [(0.015, H - 0.07, H), (0.04, H - 0.035, H)]
    for room, material in (("corr", SKIRT_CORR), ("live", SKIRT_LIVE)):
        bm = bmesh.new()
        slots = {material: 0, M_EDGE: 0}
        for axis, at, a0, a1, sign, m, gaps in runs:
            if m != material:
                continue
            profiles = [(SKIRT_T, 0.0, SKIRT_H, gaps)]
            profiles += [(t, z0, z1, []) for t, z0, z1 in cornice]       # над дверями разрывов нет
            for t, z0, z1, gg in profiles:
                lo, hi = (at, at + t) if sign > 0 else (at - t, at)
                cur = a0
                for g0, g1 in sorted(gg) + [(a1, a1)]:
                    if g0 - cur > 0.01:
                        if axis == "x":
                            wbox(bm, cur, lo, z0, g0, hi, z1, {}, slots)
                        else:
                            wbox(bm, lo, cur, z0, hi, g0, z1, {}, slots)
                    cur = max(cur, g1)
        me = bpy.data.meshes.new("l2_skirting_" + room)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(mat(material))
        ob = bpy.data.objects.new("l2_skirting_" + room, me)
        c.objects.link(ob)
        world_uv(ob, tile=1.0)


def main():
    scene = bpy.context.scene
    arch = bpy.data.collections["architecture"]
    c = coll(COLL, arch)
    for ob in list(c.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    ref = bpy.data.collections[REF]
    ceilings = bpy.data.collections["ceilings"]
    # потолки живут в `ceilings`, а не в `layout2`, — без этого повторный запуск плодит .001, .002…
    for ob in list(ceilings.objects):
        if ob.name.startswith(("l2_bath_ceil", "l2_living_ceil")):
            bpy.data.objects.remove(ob, do_unlink=True)

    # --- старое южнее комнат: в справочную коллекцию (не удаляем — вдруг пригодится)
    for n in ("in_s_s0", "in_s_lin0", "in_s_s1", "in_s_lin1", "in_s_s2", "in_s_lin2", "in_s_end",
              "in_s_end.001", "det_door_bath", "det_door_wc", "det_door_room_mate"):
        ob = bpy.data.objects.get(n)
        if ob and ref not in ob.users_collection:
            move_to(ob, ref)
    for n in ("bath_ceil", "wc_ceil", "kitchen_ceil", "living_ceil", "hall_ceil", "room_mate_ceil"):
        ob = bpy.data.objects.get(n)
        if ob and ob.name in ceilings.objects:
            move_to(ob, ref)

    # --- наружные стены новой части
    xs0, xs1 = -0.15, EAST + 0.30
    win_open = [(x, x + WIN_W, *WIN_Z) for x in SOUTH_WINDOWS]
    wall("l2_ext_s", "x", SOUTH, xs0, xs1, T_OUT, 0.0, M_OUT, M_LIVE, win_open, c)
    wall("l2_ext_w", "y", 0.0, SOUTH - T_OUT, 0.0, 0.15, 0.15, M_OUT, M_LIVE, (), c)
    wall("l2_ext_e", "y", EAST, SOUTH - T_OUT, 4.36, 0.0, 0.30, M_LIVE, M_OUT,
         [(FRONT_DOOR[0], FRONT_DOOR[1], 0.0, FRONT_DOOR[2])], c)
    # восточная стена у коридора внутри — цвета коридора, у кухни — кремовая
    paint(bpy.data.objects["l2_ext_e"], M_CORR, lambda p, n: n.x < -0.5 and p.y > CORR_Y0)

    # --- перегородки
    wall("l2_corr_s", "x", CORR_Y0, BATH_X1 + 0.06, EAST, 0.06, 0.06, M_LIVE, M_CORR,
         [(ARCH[0], ARCH[1], 0.0, ARCH[2])], c)
    wall("l2_bath_s", "x", BATH_Y0, 0.15, BATH_X1 + 0.12, 0.06, 0.06, M_LIVE, M_BATH, (), c)
    wall("l2_bath_e_low", "y", BATH_X1 + 0.06, BATH_Y0 + 0.06, CORR_Y0 - 0.06, 0.06, 0.06,
         M_BATH, M_LIVE, (), c)
    wall("l2_bath_e", "y", BATH_X1 + 0.06, CORR_Y0 - 0.06, 4.24, 0.06, 0.06, M_BATH, M_CORR,
         [(BATH_DOOR[0], BATH_DOOR[1], 0.0, BATH_DOOR[2])], c)

    # --- существующие стены: санузел теперь там, где был конец коридора
    west = bpy.data.objects["ext_n_sill0.004"]
    split_faces(west, "y", BATH_Y0)
    paint(west, M_BATH, lambda p, n: abs(n.x) > 0.5 and p.x > 0.1 and BATH_Y0 < p.y < 4.3)
    paint(west, M_LIVE, lambda p, n: abs(n.x) > 0.5 and p.x > 0.1 and p.y < BATH_Y0)
    north = bpy.data.objects["ext_n_sill0.005"]
    split_faces(north, "x", BATH_X1 + 0.06)
    paint(north, M_BATH, lambda p, n: abs(n.y) > 0.5 and p.y < 4.3 and p.x < BATH_X1 + 0.06)

    # --- полы и потолки
    slab("l2_bath_floor", [(0.0, BATH_Y0, BATH_X1 + 0.06, 4.3)], -0.04, 0.0, F_BATH, c)
    slab("l2_living_floor", [(0.0, SOUTH, EAST, BATH_Y0), (BATH_X1, BATH_Y0, EAST, CORR_Y0)],
         -0.04, 0.0, F_LIVE, c)
    fit_box(bpy.data.objects["corridor_floor"], Vector((BATH_X1, CORR_Y0, -0.04)), Vector((EAST, 4.3, 0.0)))
    fit_box(bpy.data.objects["corridor_ceil"], Vector((BATH_X1, CORR_Y0, H)), Vector((EAST, 4.3, H + 0.06)))
    for name, rects in (("l2_bath_ceil", [(0.0, BATH_Y0, BATH_X1 + 0.06, 4.3)]),
                        ("l2_living_ceil", [(0.0, SOUTH, EAST, BATH_Y0), (BATH_X1, BATH_Y0, EAST, CORR_Y0)])):
        ob = slab(name, rects, H, H + 0.06, CEIL, c)
        move_to(ob, ceilings)

    # --- двери: модели из прежней планировки
    d = copy("det_door_kitchen", "l2_door_bath", c, math.pi / 2)   # как у Джейн; наличник и ручка — в коридор
    place(d, BATH_X1 + 0.06, (BATH_DOOR[0] + BATH_DOOR[1]) / 2, 0.0)
    d = copy("det_door_front", "l2_door_front", c)
    place(d, EAST + 0.15, (FRONT_DOOR[0] + FRONT_DOOR[1]) / 2, 0.0)

    # --- окна на южной стене: та же модель, что в комнате героя, развёрнута на 180°
    for i, x in enumerate(SOUTH_WINDOWS):
        w = copy("окно", f"l2_window_{i}", c, math.pi)
        place(w, x + WIN_W / 2, SOUTH - 0.20, WIN_Z[0])
        s = copy("Подоконник_1", f"l2_sill_{i}", c, math.pi)
        place(s, x + WIN_W / 2, SOUTH - 0.07, None)

    # --- коридор: дорожка, полка, светильники
    runner = bpy.data.objects["det_runner"]
    lo, hi = bbox(runner)
    runner.scale.x *= (RUNNER_X[1] - RUNNER_X[0]) / (hi.x - lo.x)
    runner.scale.y *= 0.85 / (hi.y - lo.y)
    place(runner, sum(RUNNER_X) / 2, (CORR_Y0 + 4.3) / 2, None)
    shelf = bpy.data.objects["det_corridor_shelf"]
    shelf.rotation_euler.z = math.pi / 2      # спиной к южной стене, лицом в коридор
    lo, hi = bbox(shelf)
    place(shelf, 6.15, CORR_Y0 + 0.06 + (hi.y - lo.y) / 2, None)
    for n, (x, y) in (("det_ceiling_lamp_1", (3.6, (CORR_Y0 + 4.3) / 2)),
                      ("det_ceiling_lamp_2", (5.9, (CORR_Y0 + 4.3) / 2))):
        place(bpy.data.objects[n], x, y, None)
    lamp0 = bpy.data.objects.get("det_ceiling_lamp_0")   # был в западном конце коридора, там теперь санузел
    if lamp0 and ref not in lamp0.users_collection:
        move_to(lamp0, ref)

    # --- обстановка: копии из прежней планировки
    for tr, names in FURNISH:
        for n in names:
            src = bpy.data.objects.get(n)
            if src is None:
                print("[layout2] нет объекта", n)
                continue
            ob = copy(n, "l2_" + n[4:] if n.startswith("det_") else "l2_" + n, c)
            if tr[0] == "t":
                ob.location = src.matrix_world.translation + Vector((tr[1], tr[2], 0.0))
            else:
                _, cx0, cy0, cx1, cy1 = tr
                p = src.matrix_world.translation
                ob.location = Vector((cx1 - (p.x - cx0), cy1 - (p.y - cy0), p.z))
                ob.rotation_euler.z = src.rotation_euler.z + math.pi

    pend = bpy.data.objects.get("l2_pendant_lamp")
    if pend is not None:
        raise_pendant(pend)

    # --- двери: полотно точно по проёму, торцы проёма цвета наличника, круглые ручки
    doors(c)
    casing("l2_arch_casing", bpy.data.objects["l2_corr_s"], "x", ARCH[0], ARCH[1], ARCH[2], c)
    skirting(c)

    # --- текстуры стен комнат: одна плотность узора на материал
    for n in WALLS_TO_FIX:
        ob = bpy.data.objects.get(n)
        if ob:
            world_uv(ob)

    print("[layout2] готово: санузел %.1f м², коридор %.1f м², кухня-гостиная %.1f м²" % (
        BATH_X1 * (4.3 - BATH_Y0), (EAST - BATH_X1) * (4.3 - CORR_Y0),
        EAST * (BATH_Y0 - SOUTH) + (EAST - BATH_X1) * (CORR_Y0 - BATH_Y0)))


# LAYOUT2_ONLY в пространстве имён exec: "skirting" — только плинтусы, "pendant" — только подъём подвесной лампы;
# остальная сцена (и ручные правки) не трогается
if globals().get("LAYOUT2_ONLY") == "pendant":
    raise_pendant(bpy.data.objects["l2_pendant_lamp"])
elif globals().get("LAYOUT2_ONLY") == "skirting":
    skirting(coll(COLL, bpy.data.collections["architecture"]))
else:
    main()
