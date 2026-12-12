"""Два кадра комнаты героя со светом: общий вид и вид на ПК.

Работает поверх рабочей сцены и ничего в ней не сохраняет: камеры и свет создаются на
время рендера, файл остаётся за разработчиком. Свои камеры можно положить в сцену под
именами `room_main` и `room_pc` — тогда скрипт возьмёт их, а не расчётные.

    & "...\\blender.exe" -b assets\\_source\\blockout\\apartment_work_palette.blend ^
        --python tools\\blockout\\room_frames.py -- --phase evening --render main,pc

Кадры:
- main — кровать, стол, шкаф, настенная полка и календарь в одном кадре, чтобы не крутиться
  по комнате в поисках предмета;
- pc — системный блок и стол: сюда вставляется флешка.

Свет собирается из трёх источников, как в настоящей комнате: окно (небо), лампа и монитор.
Силы и цвета по фазам суток — таблица PHASES ниже; подбор идёт по рендеру глазами.
Файлы: <папка>/room_<кадр>_<фаза>.png.
"""

import math
import os
import sys

import bmesh
import bpy
import mathutils

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import bl_common as B  # noqa: E402
import cel_shader as C  # noqa: E402
import palette as P  # noqa: E402
import matte_wallpaper as W  # noqa: E402
import room_exterior as X  # noqa: E402

# Расчётные камеры: положение, цель, фокусное. Комната по x 0–3,3 и y 4,5–7,3, окно в стене y≈7,3
# ext_blur — размытие того, что за окном, в пикселях кадра шириной 1920. Улица — пиксели с
# материалами ext_* (маска Cryptomatte), а не диафрагма камеры и не порог глубины: диафрагма мылила
# бы стол, а порог глубины — дальние предметы комнаты (холодильник в глубине кухни)
CAMERAS = {
    "main": {"loc": (1.46, 4.66, 1.49), "target": (1.918, 7.016, 1.039), "lens": 17.0, "ext_blur": 6.0},
    "pc":   {"loc": (1.3, 5.9, 1.40), "target": (2.2, 6.95, 0.90), "lens": 32.0, "ext_blur": 14.0},
}

# Окно: центр и размер светящегося прямоугольника снаружи стены
WINDOW = {"centre": (1.96, 7.95, 1.65), "size": (1.6, 2.0)}
# Монитор: экран смотрит на -y, лампа монитора стоит перед ним
MONITOR = {"centre": (1.87, 6.75, 0.98), "size": (0.5, 0.28)}

# Фазы суток. sky — цвет и сила мира; window — свет из окна; lamp — торшер (мощность, цвет,
# радиус действия); monitor — свет монитора, едва заметный; fill — подсветка потолка.
# floor и tint — отклик материалов на свет (cel_shader.light_group): до какой доли тон гаснет
# без света и насколько цвет света окрашивает поверхность
PHASES = {
    # День: свет в комнату идёт из окна. Небо мира светит на всё без учёта стен (EEVEE не
    # затеняет его комнатой), поэтому оно слабое: при силе 1,0 комната освещалась как под
    # открытым небом, а floor 1,0 убирал отклик на свет вовсе — ни теней, ни градиентов
    # sun — солнце: цвет, сила, куда идёт луч (x к востоку, -y в комнату, -z вниз), угол
    # диска в градусах. Окно слабее: пока оно заливало комнату до верхней ступени cel-света,
    # солнце ничего не добавляло, и полос от жалюзи не было видно
    "day":     {"sky": ((0.62, 0.72, 0.90), 0.1), "window": ((1.00, 0.97, 0.92), 300.0),
                "lamp": 0.0, "lamp_color": (1.0, 0.5, 0.12), "lamp_reach": 1.2,
                "monitor": 0.0, "fill": 10.0, "floor": 0.5, "tint": 0.0,
                "shadow": 0.2, "night": (0.5, 0.6, 1.0), "grad": 0.55, "vignette": 0.2,
                "sun": ((1.0, 0.94, 0.82), 9.0, (-0.5, -0.75, -0.45), 0.6)},
    "evening": {"sky": ((0.80, 0.45, 0.35), 0.15), "window": ((1.00, 0.55, 0.30), 380.0),
                "lamp": 26.0, "lamp_color": (1.0, 0.42, 0.10), "lamp_reach": 1.2, "halo": 0.0, "lamp_side": 1.0,
                "monitor": 3.0, "fill": 8.0, "floor": 0.55, "tint": 0.6, "rack_led": 5.0,
                "shadow": 0.35, "night": (0.55, 0.5, 0.95), "grad": 0.6, "vignette": 0.28},
    "night":   {"sky": ((0.05, 0.08, 0.20), 0.02), "window": ((0.25, 0.40, 1.00), 5.0),
                "lamp": 26.0, "lamp_color": (1.0, 0.38, 0.08), "lamp_reach": 1.2, "halo": 0.0, "lamp_side": 1.0,
                "monitor": 1.5, "fill": 0.0, "floor": 0.07, "tint": 0.85, "rack_led": 5.0,
                "shadow": 0.6, "night": (0.22, 0.40, 1.0), "grad": 0.65, "vignette": 0.3},
}


def extra(p):
    p.add_argument("--res", default="2560,1440", help="размер кадра: ширина,высота")
    p.add_argument("--samples", type=int, default=256)
    p.add_argument("--grain", type=float, default=0.004, help="зерно плёнки: сигма шума в долях яркости, 0 — без зерна")
    p.add_argument("--pc", default="both", help="on, off или both: состояние ПК (экран и его свет)")


def make_camera(name):
    """Своя камера frame_<кадр> из сцены или расчётная."""
    own = bpy.data.objects.get("frame_" + name)
    if own is not None and own.type == "CAMERA":
        return own
    spec = CAMERAS[name]
    cd = bpy.data.cameras.new("rf_" + name)
    cd.lens = spec["lens"]
    cd.clip_start = 0.05
    ob = bpy.data.objects.new("rf_" + name, cd)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = spec["loc"]
    tgt = mathutils.Vector(spec["target"])
    ob.rotation_euler = (tgt - ob.location).to_track_quat("-Z", "Y").to_euler()
    return ob


def area(name, centre, size, color, power, facing, spread=180.0, specular=1.0):
    """Прямоугольный источник. facing — куда светит: единичный вектор."""
    la = bpy.data.lights.new(name, "AREA")
    la.shape = "RECTANGLE"
    la.size, la.size_y = size
    la.color = color
    la.energy = power
    la.spread = math.radians(spread)
    # Блик от света в cel-материале — ступенчатое пятно: у близких ламп он выглядит
    # как луч прожектора на мебели, поэтому у них блик убавляем
    la.specular_factor = specular
    ob = bpy.data.objects.new(name, la)
    ob.location = centre
    ob.rotation_euler = mathutils.Vector(facing).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(ob)
    return ob


def shade_glow(on):
    """Абажур торшера светится, когда лампа включена: без этого свет ниоткуда не берётся."""
    ob = bpy.data.objects.get("FloorLamp_Cover")
    if ob is None or not ob.material_slots:
        return
    if "_shade_off" not in ob:
        ob["_shade_off"] = ob.material_slots[0].material.name if ob.material_slots[0].material else ""
    if on:
        name = "rf_shade_glow"
        mat = bpy.data.materials.get(name)
        if mat is None:
            mat = bpy.data.materials.new(name)
            mat.use_nodes = True
            # цвет задан прямо, а не из палитры: светлый оранжевый палитры при свечении
            # выгорает в жёлтый, а абажуру нужен тёплый оранжевый
            C.build(mat.node_tree, (1.0, 0.45, 0.12), kind="glow")
            for n in mat.node_tree.nodes:
                if n.type == "EMISSION":
                    n.inputs["Strength"].default_value = 0.75
        ob.material_slots[0].material = mat
        # абажур не должен закрывать собственный свет: тень от него гасила бы всю комнату
        ob.visible_shadow = False
    else:
        ob.visible_shadow = True
        orig = bpy.data.materials.get(ob["_shade_off"])
        if orig is not None:
            ob.material_slots[0].material = orig


HALO_RADIUS = 0.42           # м: ореол вокруг абажура; не шире расстояния от лампы до боковой стены (0,44 м)


def lamp_halo(power):
    """Ореол вокруг абажура: будто внутри горит лампочка, а не светится сама ткань.

    Плоский диск с мягким радиальным свечением стоит перед абажуром лицом к комнате (обе
    камеры смотрят вдоль +y). Шар пробивал бы стену и давал на ней резкий край. Виден только
    камере: на свет, тени и блики сцены он не влияет. power — яркость ореола; 0 — без ореола."""
    shade = bpy.data.objects.get("FloorLamp_Cover")
    if shade is None or power <= 0.0:
        return
    bpy.context.view_layer.update()
    # центр абажура — по граням его слота (слот 0), а не по всему торшеру со стойкой
    pts = [shade.matrix_world @ shade.data.vertices[vi].co
           for poly in shade.data.polygons if poly.material_index == 0 for vi in poly.vertices]
    centre = mathutils.Vector((sum(v[i] for v in pts) / len(pts) for i in range(3)))
    centre.z = (min(v.z for v in pts) + max(v.z for v in pts)) / 2.0
    r = HALO_RADIUS
    bm = bmesh.new()
    bm.faces.new([bm.verts.new(c) for c in ((-r, 0, -r), (r, 0, -r), (r, 0, r), (-r, 0, r))])
    me = bpy.data.meshes.new("rf_halo")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("rf_halo", me)
    ob.location = (centre.x, centre.y - 0.12, centre.z)
    bpy.context.scene.collection.objects.link(ob)
    ob.visible_shadow = False
    ob.visible_glossy = False
    ob.visible_diffuse = False
    ob.visible_transmission = False
    ob.visible_volume_scatter = False

    mat = bpy.data.materials.get("rf_halo") or bpy.data.materials.new("rf_halo")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    # 1 в центре диска, 0 на краю: расстояние от центра по сгенерированным координатам
    tc = nt.nodes.new("ShaderNodeTexCoord")
    off = nt.nodes.new("ShaderNodeVectorMath")
    off.operation = "SUBTRACT"
    off.inputs[1].default_value = (0.5, 0.5, 0.5)
    nt.links.new(tc.outputs["Generated"], off.inputs[0])
    ln = nt.nodes.new("ShaderNodeVectorMath")
    ln.operation = "LENGTH"
    nt.links.new(off.outputs[0], ln.inputs[0])
    fall = nt.nodes.new("ShaderNodeMath")
    fall.operation = "MULTIPLY_ADD"
    fall.use_clamp = True
    fall.inputs[1].default_value = -2.0
    fall.inputs[2].default_value = 1.0
    nt.links.new(ln.outputs["Value"], fall.inputs[0])
    pw = nt.nodes.new("ShaderNodeMath")
    pw.operation = "POWER"
    pw.inputs[1].default_value = 2.2
    nt.links.new(fall.outputs[0], pw.inputs[0])
    k = nt.nodes.new("ShaderNodeMath")
    k.operation = "MULTIPLY"
    k.use_clamp = True
    k.inputs[1].default_value = 0.55
    nt.links.new(pw.outputs[0], k.inputs[0])
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (1.0, 0.52, 0.18, 1.0)
    em.inputs["Strength"].default_value = power
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(k.outputs[0], mix.inputs[0])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    try:
        mat.surface_render_method = "BLENDED"
        mat.use_backface_culling = True
    except Exception:
        pass
    me.materials.append(mat)


def lamp_cones(power, color, half_angle=50.0, blend=0.7):
    """Свет торшера двумя конусами: вверх и вниз из отверстий абажура.

    У настоящего абажура открыты верх и низ: пятно на стене над лампой и под ней, а по бокам
    свет слабый. Точечная лампа светила бы шаром. half_angle — половина угла конуса,
    blend — мягкость края (0 — резкий)."""
    lamp = bpy.data.objects.get("FloorLamp_Light")
    if lamp is None or power <= 0.0:
        return
    bpy.context.view_layer.update()
    pos = lamp.matrix_world.translation.copy()
    for name, tilt in (("rf_lamp_up", math.pi), ("rf_lamp_down", 0.0)):
        la = bpy.data.lights.new(name, "SPOT")
        la.energy = power
        la.color = color
        la.spot_size = math.radians(half_angle * 2.0)
        la.spot_blend = blend
        la.shadow_soft_size = 0.15
        la.specular_factor = 0.0
        la.use_custom_distance = True
        la.cutoff_distance = 8.0
        ob = bpy.data.objects.new(name, la)
        ob.location = pos
        ob.rotation_euler = (tilt, 0.0, 0.0)       # прожектор по умолчанию смотрит вниз (-z)
        bpy.context.scene.collection.objects.link(ob)


def clear_post():
    sc = bpy.context.scene
    ng = bpy.data.node_groups.get("rf_post")
    if ng is not None:
        if sc.compositing_node_group is ng:
            sc.compositing_node_group = None
        bpy.data.node_groups.remove(ng)


# Затенение в углах и у оснований предметов (ambient occlusion) — проход рендера, а не узел в шейдере:
# внутри Shader to RGB EEVEE отдаёт AO единицей (23.11.2026), а проход считается по геометрии и от
# цел-шейдера не зависит. AO — сила (0 выключает, 0,8 уже грязно); AO_LOSS — сколько теряет каждый
# канал в полной тени: красный больше, синий меньше, тень холоднее — как у шейдера (раздел «Свет и тени»)
AO = 0.5
AO_LOSS = (1.0, 0.9, 0.7)


EXT_PREFIX = "ext_"   # материалы улицы за окнами (room_exterior.py, north_exterior.py)


def street_matte(n, ng):
    """Маска улицы: покрытие пикселя материалами ext_* по проходу Cryptomatte (сглаженная по краю)."""
    sc = bpy.context.scene
    vl = bpy.context.view_layer
    vl.use_pass_cryptomatte_material = True
    names = sorted({m.name for m in bpy.data.materials if m.name.startswith(EXT_PREFIX) and m.users})
    cm = n.new("CompositorNodeCryptomatteV2")
    cm.source = "RENDER"
    cm.scene = sc
    cm.layer_name = vl.name + ".CryptoMaterial"
    cm.matte_id = ",".join(names)
    return cm.outputs["Matte"]


def post(vignette, frame=None, ao=AO):
    """Постобработка кадра в компоновщике: размытие улицы за окном и мягкая виньетка.

    Улица — пиксели материалов `ext_*` (маска Cryptomatte): она размывается нормированной сверткой, то есть
    только по пикселям улицы, и цвет жалюзи и рамы в неё не подмешивается. Комната остаётся
    резкой. Затем края темнее на долю vignette. Группа rf_post создаётся на время рендера и
    убирается в clear(); чужой компоновщик сцены не трогается."""
    sc = bpy.context.scene
    clear_post()
    spec = CAMERAS.get(frame or "", {})
    blur_px = spec.get("ext_blur", 0.0) * sc.render.resolution_x / 1920.0
    if (vignette <= 0.0 and blur_px <= 0.0 and ao <= 0.0) or sc.compositing_node_group is not None:
        return
    vl = bpy.context.view_layer
    vl.use_pass_z = True
    vl.use_pass_ambient_occlusion = ao > 0.0
    ng = bpy.data.node_groups.new("rf_post", "CompositorNodeTree")
    ng.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    n = ng.nodes
    rl = n.new("CompositorNodeRLayers")
    rl.scene = sc
    rl.layer = vl.name
    out = n.new("NodeGroupOutput")
    colour = rl.outputs["Image"]

    def mix(blend, a, b, fac=1.0):
        node = n.new("ShaderNodeMix")
        node.data_type = "RGBA"
        node.blend_type = blend
        node.inputs[0].default_value = fac
        ng.links.new(a, node.inputs[6])
        ng.links.new(b, node.inputs[7])
        return node.outputs[2]

    def blur(src, px):
        node = n.new("CompositorNodeBlur")
        node.inputs["Size"].default_value = (px, px)
        ng.links.new(src, node.inputs["Image"])
        return node.outputs[0]

    if ao > 0.0:
        # k = ao·(1 − AO): 0 на открытом месте, до ao в углу; множитель канала = 1 − k·AO_LOSS
        k = n.new("ShaderNodeMath")
        k.operation = "MULTIPLY_ADD"
        k.inputs[1].default_value = -ao
        k.inputs[2].default_value = ao
        ng.links.new(rl.outputs["Ambient Occlusion"], k.inputs[0])
        tint = n.new("ShaderNodeMix")
        tint.data_type = "RGBA"
        tint.blend_type = "MIX"
        tint.inputs[6].default_value = (1.0, 1.0, 1.0, 1.0)
        tint.inputs[7].default_value = (1.0 - AO_LOSS[0], 1.0 - AO_LOSS[1], 1.0 - AO_LOSS[2], 1.0)
        ng.links.new(k.outputs[0], tint.inputs[0])
        colour = mix("MULTIPLY", colour, tint.outputs[2])

    if blur_px > 0.0:
        far = street_matte(n, ng)
        masked = mix("MULTIPLY", colour, far)
        street = mix("DIVIDE", blur(masked, blur_px), blur(far, blur_px))
        edge = blur(far, 1.5)
        node = n.new("ShaderNodeMix")
        node.data_type = "RGBA"
        node.blend_type = "MIX"
        ng.links.new(edge, node.inputs[0])
        ng.links.new(colour, node.inputs[6])
        ng.links.new(street, node.inputs[7])
        colour = node.outputs[2]

    if vignette > 0.0:
        ell = n.new("CompositorNodeEllipseMask")
        ell.inputs["Position"].default_value = (0.5, 0.5)
        ell.inputs["Size"].default_value = (1.25, 1.25)
        shade = blur(ell.outputs[0], 260.0 * sc.render.resolution_x / 1280.0)
        ma = n.new("ShaderNodeMath")
        ma.operation = "MULTIPLY_ADD"
        ma.inputs[1].default_value = vignette
        ma.inputs[2].default_value = 1.0 - vignette
        ng.links.new(shade, ma.inputs[0])
        colour = mix("MULTIPLY", colour, ma.outputs[0])

    ng.links.new(colour, out.inputs[0])
    sc.compositing_node_group = ng


SCREEN = "pal_glow_screen"


def set_pc(on):
    """Монитор включён или выключен: экран светится серо-белым или чёрный.

    Номер слота экрана запоминается на объекте (`_screen_slot`) при первом вызове,
    пока в слоте ещё стоит материал свечения: в выключенном виде там чёрный пластик.
    """
    ob = bpy.data.objects.get("Foot")
    glow = bpy.data.materials.get(SCREEN)
    black = bpy.data.materials.get("pal_plastic_black")
    if ob is None or glow is None or black is None:
        return False
    if "_screen_slot" not in ob:
        for i, sl in enumerate(ob.material_slots):
            if sl.material == glow:
                ob["_screen_slot"] = i
    if "_screen_slot" not in ob:
        return False
    ob.material_slots[ob["_screen_slot"]].material = glow if on else black
    return True


# Подсветка системного блока (30.11.2026, разработчик: комната героя скучная рядом с комнатой Джейн, а это
# первое впечатление от игры). Светится сетка на боковой стенке, повёрнутой в комнату: дно её отверстий
# (грани на глубине пары миллиметров под внешней поверхностью, в прямоугольнике CASE_GRILLE) копируется
# на время рендера в отдельный объект со свечением — горят ровно точки, что есть в модели. Сетка сквозная,
# за ней кулеры: перед ней слабый свет наружу. Подсветка крышки узором была и убрана — «слишком
# футуристично». Цвет — акцент комнаты героя teal_vivid (palette.ROOMS, accent): контраст с оранжевым
# покрывалом и тёплым торшером. Только при включённом ПК. CASE_GLOW по фазе: (сила свечения, Вт света)
CASE = "Cube.024"
CASE_COLOR = "teal_vivid"
CASE_GLOW = {"day": (1.35, 0.0), "evening": (2.7, 1.65), "night": (2.7, 1.65)}   # на треть тише первого варианта (разработчик)
CASE_GRILLE = {"y": (6.925, 7.028), "z": (0.805, 0.932)}   # сетка на стенке x ≈ 2,29 (мир)
CASE_DEPTH = (0.0015, 0.0025)        # глубина дна отверстий в долях толщины корпуса (локальная ось X)
# Светодиод питания на правой колонке: зелёный, только при включённом ПК (разработчик)
SPEAKER = "Logitech Speaker.002"
SPEAKER_LED = {"colour": "green_vivid", "radius": 0.0035, "up": 0.022, "glow": 6.0}


def _glow_mat(name, rgb, strength):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    C._build_glow(mat.node_tree, rgb, strength)
    return mat


def case_glow(phase):
    """Свечение сетки системного блока, свет кулеров наружу и светодиод колонки; rf_* убирает clear()."""
    glow, power = CASE_GLOW.get("day" if phase == "morning" else phase, (0.0, 0.0))
    ob = bpy.data.objects.get(CASE)
    if ob is None or glow <= 0.0:
        return
    bpy.context.view_layer.update()
    me = ob.data
    mw = ob.matrix_world
    cs = [mathutils.Vector(c) for c in ob.bound_box]
    lo = min(c[0] for c in cs)
    w = max(c[0] for c in cs) - lo
    (y0, y1), (z0, z1) = CASE_GRILLE["y"], CASE_GRILLE["z"]
    keep = set()
    for p in me.polygons:
        if CASE_DEPTH[0] * w < p.center[0] - lo < CASE_DEPTH[1] * w:
            c = mw @ p.center
            if y0 < c.y < y1 and z0 < c.z < z1:
                keep.add(p.index)
    b = bmesh.new()
    b.from_mesh(me)
    b.faces.ensure_lookup_table()
    bmesh.ops.delete(b, geom=[f for f in b.faces if f.index not in keep], context="FACES")
    nm = bpy.data.meshes.new("rf_case_grille")
    b.to_mesh(nm)
    b.free()
    col = P.srgb(P.COLORS[CASE_COLOR])
    nm.materials.clear()
    nm.materials.append(_glow_mat("rf_case_grille", col, glow))
    for p in nm.polygons:
        p.material_index = 0
    grille = bpy.data.objects.new("rf_case_grille", nm)
    grille.matrix_world = mw
    grille.location.x -= 0.0004                      # чуть наружу, чтобы не спорить с дном отверстий
    grille.visible_shadow = False
    bpy.context.scene.collection.objects.link(grille)

    if power > 0.0:                                  # свет кулеров сквозь сетку — в комнату, не на сам корпус
        x = min((mw @ c).x for c in cs)
        la = area("rf_case_light", (x - 0.01, (y0 + y1) / 2, (z0 + z1) / 2), (y1 - y0, z1 - z0), col, power,
                  (-1.0, 0.0, 0.0), spread=120.0, specular=0.0)
        la.data.use_custom_distance = True
        la.data.cutoff_distance = 1.2

    sp = bpy.data.objects.get(SPEAKER)
    if sp is not None:
        scs = [sp.matrix_world @ mathutils.Vector(c) for c in sp.bound_box]
        cx = (min(c.x for c in scs) + max(c.x for c in scs)) / 2
        fy = min(c.y for c in scs)                   # передняя грань колонки смотрит в комнату (-y)
        bz = min(c.z for c in scs)
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=SPEAKER_LED["radius"])
        lm = bpy.data.meshes.new("rf_speaker_led")
        bm.to_mesh(lm)
        bm.free()
        lm.materials.append(_glow_mat("rf_speaker_led", P.srgb(P.COLORS[SPEAKER_LED["colour"]]), SPEAKER_LED["glow"]))
        led = bpy.data.objects.new("rf_speaker_led", lm)
        led.location = (cx, fy + SPEAKER_LED["radius"] * 0.4, bz + SPEAKER_LED["up"])
        led.visible_shadow = False
        bpy.context.scene.collection.objects.link(led)


# Лента под полками стеллажа (hero_rack.py): цвет одной ленты на все полки, сила — rack_led в PHASES
# (Вт на отрезок). Светит вниз на полку под собой; блика нет, как у прочих близких ламп.
# Цвет — акцент комнаты героя (бирюза, как сетка системника): фиолетовый — свет комнаты Джейн, и в
# кадре героя он выходил третьим цветом рядом с тёплым торшером и бирюзой ПК (разработчик, 04.12.2026).
# Источник шире полоски ленты (soft — ширина по глубине полки, сдвиг к середине полки): от узкого
# источника тени полок на стене у окна выходили резкой лесенкой. Свет на этой стене нужен (так
# реалистично), широкий источник лишь размывает края ступеней; отрезок света во всю длину ленты
# (gap 0: прежняя обрезка у окна не давала свету дойти до стены у окна).
# Тени у источников точные (shadow_res, filter): источник висит в 2 мм под доской, и с тенью по
# умолчанию свет протекал сквозь доски на пол под стеллажом.
# skip — сколько нижних лент без света: самая нижняя светила в упор на коробку на нижней доске, и
# верх коробки горел полосой; низ стеллажа в тени (разработчик, 04.12.2026). Профиль ленты остаётся.
# end — точечный свет у конца каждой ленты (доля силы ленты, end_inset — отступ от конца): лента светит
# вниз, стена у окна стоит к ней торцом и получала свет вскользь — была серой рядом с бирюзовой стеной
# за стеллажом (разработчик, 04.12.2026).
RACK_LED = {"colour": "teal_vivid", "glow": 4.0, "reach": 0.9, "spread": 160.0, "gap": 0.0,
            "soft": 0.25, "shift": 0.10, "shadow_res": 0.0005, "filter": 0.1, "skip": 1,
            "end": 0.3, "end_inset": 0.03}


def rack_led(power):
    """Свечение ленты и её свет. Нет профиля ленты в кадре (пустая комната) — ленты нет."""
    import hero_rack as HR
    if power <= 0.0:
        return
    col, w = tuple(P.srgb(P.COLORS[RACK_LED["colour"]]))[:3], HR.LED["size"][0]
    for k, (x, y0, y1, z) in enumerate(HR.led_strips()):
        prof = bpy.data.objects.get("rack_led_profile_%d" % k)
        if prof is None or prof.hide_render or k < RACK_LED["skip"]:
            continue
        ly1 = y1 - RACK_LED["gap"]
        la = area("rf_rack_led_%d" % k, (x + RACK_LED["shift"], (y0 + ly1) / 2, z - 0.002),
                  (RACK_LED["soft"], ly1 - y0), col, power,
                  (0.0, 0.0, -1.0), spread=RACK_LED["spread"], specular=0.0)
        la.data.use_custom_distance = True
        la.data.cutoff_distance = RACK_LED["reach"]
        la.data.use_shadow_jitter = True
        la.data.shadow_jitter_overblur = 0.0
        la.data.shadow_filter_radius = RACK_LED["filter"]
        la.data.use_absolute_resolution = True
        la.data.shadow_maximum_resolution = RACK_LED["shadow_res"]
        if RACK_LED["end"] > 0.0:
            # конец ленты у стены у окна: светит во все стороны, иначе стена у окна получает свет вскользь
            ed = bpy.data.lights.new("rf_rack_led_end_%d" % k, "POINT")
            ed.color = col
            ed.energy = power * RACK_LED["end"]
            ed.shadow_soft_size = 0.02
            ed.specular_factor = 0.0
            ed.use_custom_distance = True
            ed.cutoff_distance = RACK_LED["reach"]
            ed.use_shadow_jitter = True
            ed.shadow_jitter_overblur = 0.0
            ed.shadow_filter_radius = RACK_LED["filter"]
            ed.use_absolute_resolution = True
            ed.shadow_maximum_resolution = RACK_LED["shadow_res"]
            eo = bpy.data.objects.new("rf_rack_led_end_%d" % k, ed)
            eo.location = (x + RACK_LED["shift"], y1 - RACK_LED["end_inset"], z - 0.01)
            bpy.context.scene.collection.objects.link(eo)
        bm = bmesh.new()
        vs = [bm.verts.new((x + dx, yy, z - 0.0006)) for dx, yy in
              ((-w * 0.35, y0), (w * 0.35, y0), (w * 0.35, y1), (-w * 0.35, y1))]
        bm.faces.new(vs)
        me = bpy.data.meshes.new("rf_rack_led_strip_%d" % k)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(_glow_mat("rf_rack_led_glow", col, RACK_LED["glow"]))
        ob = bpy.data.objects.new("rf_rack_led_strip_%d" % k, me)
        ob.visible_shadow = False
        bpy.context.scene.collection.objects.link(ob)


def screen_quad(cam):
    """Углы экрана в кадре (доли 0..1, начало слева сверху) для слоя экрана в игре.

    Берутся грани объекта монитора со слотом экрана. Формат тот же, что у screen_quads.py.
    """
    from bpy_extras.object_utils import world_to_camera_view
    ob = bpy.data.objects.get("Foot")
    if ob is None or "_screen_slot" not in ob:
        return None
    sc = bpy.context.scene
    idx = ob["_screen_slot"]
    pts = {}
    for poly in ob.data.polygons:
        if poly.material_index != idx:
            continue
        for vi in poly.vertices:
            w = ob.matrix_world @ ob.data.vertices[vi].co
            pts[vi] = w
    if len(pts) < 4:
        return None
    pr = []
    for w in pts.values():
        c = world_to_camera_view(sc, cam, w)
        pr.append((round(c.x, 4), round(1.0 - c.y, 4), c.z))
    tl = min(pr, key=lambda q: q[0] + q[1])
    br = max(pr, key=lambda q: q[0] + q[1])
    tr = max(pr, key=lambda q: q[0] - q[1])
    bl = min(pr, key=lambda q: q[0] - q[1])
    corners = [[tl[0], tl[1]], [tr[0], tr[1]], [br[0], br[1]], [bl[0], bl[1]]]
    inside = all(0.0 <= c[0] <= 1.0 and 0.0 <= c[1] <= 1.0 for c in corners)
    return {"corners": corners, "fully_visible": inside}


def clear():
    """Убрать всё, что скрипт добавил в сцену: источники и расчётные камеры, абажур вернуть."""
    for ob in list(bpy.data.objects):
        if ob.name.startswith("rf_"):
            data = ob.data
            bpy.data.objects.remove(ob)
            if data is not None and data.users == 0:
                if isinstance(data, bpy.types.Mesh):
                    bpy.data.meshes.remove(data)
                else:
                    (bpy.data.lights if ob_is_light(data) else bpy.data.cameras).remove(data)
    clear_post()
    lamp = bpy.data.objects.get("FloorLamp_Light")
    if lamp is not None:
        lamp.hide_render = False
    shade_glow(False)
    C.set_light_response(1.0, 0.0, 0.0)


def ob_is_light(data):
    return isinstance(data, bpy.types.Light)


def build_light(phase, pc=True):
    """Свет всей квартиры с настройкой кадра комнаты героя (apartment_light.py)."""
    import apartment_light as A
    A.build(phase, "hero", pc)


def room_lights(phase, pc=True):
    """Свои источники комнаты героя: торшер, окно, системный блок, монитор, подсветка. Небо, отклик
    материалов, солнце, улицу и луну ставит apartment_light.build — общие для всей квартиры."""
    ph = PHASES[phase]
    lamp = bpy.data.objects.get("FloorLamp_Light")
    if lamp is not None:
        # Основная часть света уходит конусами вверх и вниз через отверстия абажура
        # (lamp_cones), через стенки идёт только доля lamp_side
        lamp.data.energy = ph["lamp"] * ph.get("lamp_side", 1.0)
        lamp.data.color = ph["lamp_color"]
        lamp.data.shadow_soft_size = 0.2
        lamp.data.specular_factor = 0.0
        # Свет лампы живёт в радиусе метров: в cel-ступенях любой слабый источник
        # даёт резкое пятно через всю комнату, поэтому его обрезаем по расстоянию
        # Радиус влияния EEVEE считает сам по силе света, и у слабой лампы он мал: граница
        # даёт на стене резкий круг (цвет света внутри и снаружи разный). Радиус задан
        # больше комнаты, затухание остаётся естественным
        lamp.data.use_custom_distance = True
        lamp.data.cutoff_distance = 8.0
        lamp.hide_render = ph["lamp"] <= 0.0
        shade_glow(ph["lamp"] > 0.0)
        lamp_halo(ph.get("halo", 0.0))
        lamp_cones(ph["lamp"] * 1.2, ph["lamp_color"])

    X.frame_shadows(("окно",))             # тень рамы окна; стекло тень не отбрасывает
    wcol, wpow = ph["window"]
    # блик окна отключён: светящийся прямоугольник за стеклом отражался в нём и заливал вид белым
    area("rf_window", WINDOW["centre"], WINDOW["size"], wcol, wpow, (0.0, -1.0, 0.0), specular=0.0)
    rack_led(ph.get("rack_led", 0.0))      # лента под полками стеллажа: только вечером и ночью
    if pc:
        case_glow(phase)                   # подсветка сетки системного блока и светодиод колонки
    if ph["monitor"] > 0.0 and pc:
        mon = area("rf_monitor", MONITOR["centre"], MONITOR["size"], (0.80, 0.84, 0.92),
                   ph["monitor"], (0.0, -1.0, -0.15), spread=70.0, specular=0.0)
        mon.data.use_custom_distance = True
        mon.data.cutoff_distance = 0.9
    # слабая подсветка сверху: без неё углы уходят в чёрное и теряют форму
    area("rf_fill", (1.7, 5.9, 2.55), (2.4, 2.4), (1.0, 0.95, 0.9), ph["fill"], (0.0, 0.0, -1.0))


def sun_light(sun):
    """Солнце: узкий источник даёт резкие тени предметов и полосы света сквозь жалюзи.
    Окно — большой мягкий прямоугольник, его тени размыты и полос не дают. Блик отключён
    по той же причине, что у окна: ступенчатое пятно на мебели читается прожектором.
    sun — (цвет, сила, куда идёт луч, угол диска в градусах) из PHASES комнаты кадра."""
    scol, spower, sdir, sangle = sun
    la = bpy.data.lights.new("rf_sun", "SUN")
    la.color = scol
    la.energy = spower
    la.angle = math.radians(sangle)
    la.specular_factor = 0.0
    ob = bpy.data.objects.new("rf_sun", la)
    ob.rotation_euler = mathutils.Vector(sdir).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(ob)


def setup(phase, samples=64, pc=True):
    """Настройки рендера и свет фазы. Одинаково для командной строки и окна Blender."""
    import apartment_light as A
    A.setup(phase, "hero", samples, pc)


def add_grain(path, strength):
    """Лёгкое зерно поверх готового кадра: шум яркости, одинаковый по каналам.

    Рендер почти чистый, и картинка выглядит стерильно; зерно даёт ощущение плёнки. Шум
    детерминирован (зерно от имени файла), поэтому перерендер того же кадра даёт тот же файл."""
    import zlib
    import numpy as np
    img = bpy.data.images.load(path)
    img.colorspace_settings.name = "Non-Color"       # значения как в файле, без пересчёта
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(-1, 4)
    rng = np.random.default_rng(zlib.crc32(os.path.basename(path).encode("utf-8")))
    noise = rng.normal(0.0, strength, (w * h, 1)).astype(np.float32)
    px[:, :3] = np.clip(px[:, :3] + noise, 0.0, 1.0)
    img.pixels.foreach_set(px.reshape(-1))
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def gui(phase="night", view="main", pc="on"):
    """Показать свет в окне Blender (скрипт для вкладки Scripting: room_light_gui.py).

    phase: day, evening, night или off (убрать всё, что добавил скрипт).
    view: main или pc — смотреть через расчётную камеру; none — вид не трогать.
    Окна 3D переключаются в режим Rendered. Сцену с включённым светом лучше не сохранять:
    источники rf_* останутся в файле (убираются запуском с phase=off).
    """
    if phase == "off":
        import apartment_light as A
        A.clear()                                     # свет всей квартиры
        for area in bpy.context.screen.areas:
            if area.type == "VIEW_3D":
                for sp in area.spaces:
                    if sp.type == "VIEW_3D":
                        sp.shading.type = "MATERIAL"
        return
    setup(phase, samples=32, pc=(pc != "off"))
    if view != "none":
        bpy.context.scene.camera = make_camera(view)
        post(PHASES["day" if phase == "morning" else phase].get("vignette", 0.0), view)
    for area in bpy.context.screen.areas:
        if area.type == "VIEW_3D":
            for sp in area.spaces:
                if sp.type == "VIEW_3D":
                    sp.shading.type = "RENDERED"
                    if view != "none":
                        sp.region_3d.view_perspective = "CAMERA"


def main():
    a = B.args(extra)
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = (int(v) for v in a.res.split(","))

    wanted = [x.strip() for x in (a.render or "main,pc").split(",") if x.strip()]
    root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    out = a.out if os.path.isabs(a.out) else os.path.join(root, a.out) if a.out else \
        os.path.join(root, "assets", "_source", "blockout", "renders", "room")
    os.makedirs(out, exist_ok=True)
    modes = ["on", "off"] if a.pc == "both" else [a.pc]
    quads = {}
    for mode in modes:
        setup(a.phase, a.samples, pc=(mode == "on"))
        for name in wanted:
            cam = make_camera(name)
            sc.camera = cam
            post(PHASES["day" if a.phase == "morning" else a.phase].get("vignette", 0.0), name)
            path = os.path.join(out, "room_%s_%s_pc_%s.png" % (name, a.phase, mode))
            sc.render.filepath = path
            bpy.ops.render.render(write_still=True)
            if a.grain > 0.0:
                add_grain(path, a.grain)
            print("[room] %s" % path)
            quads[name] = screen_quad(cam)
    # Положение экрана не зависит от фазы и состояния ПК: одно на кадр
    import json
    with open(os.path.join(out, "room_screen.json"), "w", encoding="utf-8") as fh:
        json.dump({"pc": quads}, fh, ensure_ascii=False, indent=2)


if __name__ == "__main__":
    main()
