"""Гибрид: цвета материалов из EEVEE (cel без света) × настоящий свет из Cycles (всё серое).
env: SUN "x,y,z,power", SUNCOL, CS (сэмплы Cycles), KEEPFILL=1 (оставить rf_fill/rf_bounce), RES, WIN (множитель окон)."""
import bpy, sys, os, math
import numpy as np
sys.path.append("C:/PROJECTS/VN-netrunners/tools/blockout")
import apartment_light as A, room_frames as R, living_frames as L, cel_shader as C
cam, phase, out = sys.argv[sys.argv.index("--") + 1:][:3]
E = os.environ.get
os.makedirs(out, exist_ok=True)
sc = bpy.context.scene
w, h = (int(v) for v in E("RES", "960,540").split(","))
sc.render.resolution_x, sc.render.resolution_y = w, h
def close_cam():
    """Пробная камера на персонажа: CLOSECAM="x,y,z,tx,ty,tz,lens"."""
    import mathutils
    v = [float(t) for t in E("CLOSECAM").split(",")]
    cd = bpy.data.cameras.new("exp_close"); cd.lens = v[6]; cd.sensor_fit = "AUTO"
    co = bpy.data.objects.new("exp_close", cd); sc.collection.objects.link(co)
    co.location = v[:3]
    d = mathutils.Vector(v[3:6]) - mathutils.Vector(v[:3])
    co.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    return co
sc.camera = close_cam() if cam == "close" else bpy.data.objects[cam]
ph = L.PHASES["day"]
ph["window"] = (ph["window"][0], ph["window"][1] * float(E("WIN", "1")))
for kv in filter(None, E("PH", "").split(",")):
    k, v = kv.split("="); L.PHASES[phase if phase != "morning" else "day"][k] = float(v)
# числа фазы комнаты Джейн (monitor, screen, garland, …): JPH="monitor=0.6,screen=1.2" — для проб
import jane_frames as JF_
for kv in filter(None, E("JPH", "").split(",")):
    k, v = kv.split("="); JF_.PHASES[phase if phase != "morning" else "day"][k] = float(v)
JOBJS = []
if E("JANE"):
    # персонаж в позе кадра (poses/<JANE>.json); пятна-тени под ним не нужны: тень настоящая, из Cycles
    import character as CH, sprite_scene as SP
    if E("POSEDIR"):
        CH.POSES_DIR = E("POSEDIR")   # пробные позы вне репозитория
    JOBJS = CH.place_pose(E("JANE"))
    SP.smooth(list(JOBJS) + [o for o in bpy.data.objects if o.get("ch_outline_of") and o not in JOBJS])
    import scene_cloth
    scene_cloth.apply(JOBJS, E("JANE"))      # складки одежды под позу кадра (SCENE_CLOTH=0 — без них)
    for o in bpy.data.objects:
        if o.name.startswith("jane_floor_shadow") or o.name.startswith("jane_contact"):
            o.hide_render = True
if E("DRESS"):
    # одноразовый вид первого дня: boxes — коробки в коридоре, empty — комната героя без вещей
    import first_day
    first_day.apply(E("DRESS"))
if E("CURTOPEN"):
    # шторы Джейн чуть раздвинуты (кадр коридора днём, разработчик 21.12.2026): каждая половина ткани сжимается
    # к своему краю, посередине щель CURTOPEN м — в проём её двери идёт дневной свет окна
    import jane_frames as JC0_
    co_ = bpy.data.objects.get(JC0_.CURTAIN)
    if co_ is not None:
        vs_ = co_.data.vertices
        xs_ = [v.co.x for v in vs_]; x0_, x1_ = min(xs_), max(xs_); xc_ = (x0_ + x1_) / 2
        g_ = float(E("CURTOPEN")) / 2 / (co_.matrix_world.to_scale().x or 1.0)
        for v in vs_:
            if v.co.x < xc_:
                v.co.x = x0_ + (v.co.x - x0_) * (1 - g_ / (xc_ - x0_))
            else:
                v.co.x = x1_ - (x1_ - v.co.x) * (1 - g_ / (x1_ - xc_))
        co_.data.update()
# коридор: в Cycles свет гостиной идёт через арку сам (в EEVEE его отключали ради буфера теней)
A.VISIBLE["corridor"] = ("corridor", "living")
# коридор без окон: днём свет из арки доходит только до середины, у входа темно — лампы горят и днём
# (разработчик 18.12.2026). Только в кадрах коридора: принятые кадры кухни видят его через арку без них.
# Коридор во всех фазах выглядит одинаково, меняется только свет из арки: мощность ламп задаёт frame.sh
# (CORW = 5 Вт × 16 / яркость сборки фазы)
if A.room_of(sc.camera) == "corridor":
    import corridor_frames as K
    for k_ in K.POWER:
        K.POWER[k_] = float(E("CORW", "5"))
    print("[corridor] lamps", K.POWER, flush=True)
if "knees" in E("JANE", ""):
    # Джейн за ПК на досуге: на экранах сайт и видео (characters-in-scenes.md)
    import jane_frames as J_
    J_.SCREEN_MODE = "leisure"
# мониторы Джейн горят только в кадре, где она за компьютером (characters-in-scenes.md)
# в комнате Джейн ПК горит, только когда она за ним (поза _pc_); пустая комната днём — экраны тёмные
# PCOFF=1 — кадр «ПК выключен»; PCON=1 — комната Джейн без неё, но мониторы горят (фон разговора у ПК)
pc_on = not (A.room_of(sc.camera) == "jane" and "_pc_" not in E("JANE", "") and not E("PCON")) and not E("PCOFF")
# ALBS — выборки EEVEE прохода цветов: при 32 мягкие тени ламп оставляли в цвете материалов мелкое зерно, днём оно
# видно на полу, стенах и шторах; выборки Cycles его не убирают (22.12.2026)
A.setup(phase, A.room_of(sc.camera), int(E("ALBS", "32")), pc_on)
if E("CASEK") and bpy.data.objects.get("rf_case_light"):
    # свет кулеров сквозь сетку корпуса: мощность подобрана под EEVEE, в Cycles пятно на столе ярче самой
    # сетки (разработчик, 21.12.2026) — множитель CASEK
    bpy.data.objects["rf_case_light"].data.energy *= float(E("CASEK"))
if A.room_of(sc.camera) == "hero" and R.PHASES.get(phase, {}).get("lamp", 0.0) > 0.0:
    # торшер героя — как в гостиной: сквозь плотный абажур малая доля света цвета ткани, свет лампочки уходит
    # конусами вверх и вниз, спад 1/r; абажур светится слабо своим цветом (разработчик, 21.12.2026: светил шаром)
    lp_ = R.PHASES[phase]["lamp"]
    lamp_ = bpy.data.objects.get("FloorLamp_Light"); cov_ = bpy.data.objects.get("FloorLamp_Cover")
    fab_ = bpy.data.materials[cov_["_shade_off"]].diffuse_color[:3]
    tint_ = [1 - L.LAMP_TINT + L.LAMP_TINT * c / max(max(fab_), 1e-6) for c in fab_]
    thr_ = tuple(c * t for c, t in zip(L.LAMP_COLOR, tint_))
    # абажур героя тоньше гостиного: пропускает больше (HEROTHR, доля), и светится тёплым оранжевым (21.12.2026)
    lamp_.data.energy = lp_ * float(E("HEROTHR", "0.12")); lamp_.data.color = thr_; L._soft_falloff(lamp_.data)
    for n_ in ("rf_lamp_up", "rf_lamp_down"):
        sp_ = bpy.data.objects.get(n_)
        if sp_ is not None:
            sp_.data.energy = lp_ * L.LAMP_CONE; sp_.data.color = L.LAMP_COLOR
            sp_.data.spot_size = math.radians(100.0); sp_.data.spot_blend = 0.6; L._soft_falloff(sp_.data)
    cov_.material_slots[0].material = JF_.glow_material("rf_living_hero_shade", (1.0, 0.45, 0.12), float(E("HEROSHADE", "0.8")))
    for i_, sl_ in enumerate(cov_.material_slots):
        if sl_.material and sl_.material.name.startswith("pal_glow"):
            sl_.material = JF_.glow_material("rf_living_hero_bulb", L.LAMP_COLOR, 3.0)
if E("JANE") and E("CELKEY"):
    # ключ света персонажа — замер в этом кадре, как у спрайтов (character.measure_key). Без замера ключ 1,0, в
    # тёмной комнате весь свет ниже порога, и персонаж целиком уходил в теневую текстуру — без аниме-теней (18.12)
    print("[jane] ключ света", CH.measure_key(list(JOBJS), out + "/_key.exr"), flush=True)
# солнце — только из рецепта фазы (SUN): у комнаты Джейн своё дневное солнце (9) для старого рендера EEVEE, и
# поверх рецепта оно давало пересвет «как без потолка» (разработчик 19.12.2026)
for o_ in [o for o in bpy.data.objects if o.type == "LIGHT" and o.data.type == "SUN" and o.name.startswith("rf_sun")]:
    bpy.data.objects.remove(o_)
x, y, z, p = (float(v) for v in E("SUN", "0.35,0.65,-0.65,4").split(","))
R.sun_light((tuple(float(v) for v in E("SUNCOL", "1.0,0.82,0.58").split(",")), p, (x, y, z), float(E("SUNANG", "0.6"))))
for n_ in filter(None, E("HIDE", "").split(",")):
    bpy.data.objects[n_].hide_render = True       # отладка: убрать предмет или свет из кадра
if E("WALL"):
    hx = E("WALL").lstrip("#")
    srgb = [int(hx[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb]
    src = bpy.data.materials["pal_wall_sand_mid"]
    m2 = src.copy(); m2.name = "exp_wall"
    ramp = next(n for n in m2.node_tree.nodes if n.type == "VALTORGB")
    top = list(ramp.color_ramp.elements[-1].color)[:3]
    for e in ramp.color_ramp.elements:
        e.color = (*[e.color[i] / top[i] * lin[i] for i in range(3)], 1.0)
    for n in ("l2_ext_e", "l2_ext_s", "l2_ext_w"):
        for slot in bpy.data.objects[n].material_slots:
            if slot.material == src:
                slot.material = m2
if E("ALB_TULLE"):
    # тюль в кадре цветов: 0 — убран, иначе множитель альфы sheer-материала
    v = float(E("ALB_TULLE"))
    for n in L.TULLE:
        ob = bpy.data.objects.get(n)
        if ob is None:
            continue
        if v <= 0:
            ob.hide_render = True
fmt = sc.render.image_settings
fmt.file_format = "OPEN_EXR"; fmt.color_depth = "32"; fmt.color_mode = "RGBA"
# стекло не освещается светом окон: край конуса лампы в проёме ложился на стекло треугольником
for o in bpy.data.objects:
    if o.type == "LIGHT" and o.name.startswith("rf_window") and o.light_linking.receiver_collection:
        rc = o.light_linking.receiver_collection
        for wn in [w["name"] for w in L.WINDOWS]:
            wo = bpy.data.objects.get(wn)
            if wo is not None and wo.name not in rc.objects:
                rc.objects.link(wo)
        for item in rc.collection_objects:
            item.light_linking.link_state = "EXCLUDE"
# блики ламп в проходе цветов не нужны: на стекле они давали светлые треугольники
for o in bpy.data.objects:
    if o.type == "LIGHT":
        o.data.specular_factor = 0.0
# стекло в проходе цветов выключено: его глянец давал светлые треугольники, за окном и так экстерьер
gl = bpy.data.materials.new("exp_glass_off"); gl.use_nodes = True
gt = gl.node_tree; gt.nodes.clear()
gt.links.new(gt.nodes.new("ShaderNodeBsdfTransparent").outputs[0], gt.nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
gl.surface_render_method = "BLENDED"
for mm in [m for m in bpy.data.materials if m is not gl]:
    nm = mm.name.lower()
    if "glass_window" in nm or "стекл" in nm:
        mm.user_remap(gl)
if E("NOPOST"):
    sc.render.use_compositing = False
if E("CEL"):
    # проход cel как в рабочих кадрах: форма света на персонаже двумя тонами (вариант А)
    sc.render.filepath = out + "/cel.exr"
    keep_ = []
    if E("CELFILL"):
        # проба: в проходе cel ключевой свет — гирлянда, остальные источники слабее (доля CELFILL):
        # при свете со всех сторон cel почти везде давал светлый тон, и аниме-теней на персонаже не было
        for o_ in sc.objects:
            if o_.type == "LIGHT" and not o_.name.startswith("rf_bulb"):
                keep_.append((o_, o_.data.energy)); o_.data.energy *= float(E("CELFILL"))
    bpy.ops.render.render(write_still=True)
    for o_, e_ in keep_:
        o_.data.energy = e_
# 1. цвета: отклик на свет плоский — тон материала как есть
C.set_light_response(floor=1.0, tint=0.0, shadow=0.0, grad=0.0)
if E("JALB"):
    # персонаж в проходе цветов — светлая текстура (Lit), как на спрайте: узел ch_tone смешивает светлую и теневую
    # текстуру по свету сцены, и в тусклой кухне кожа уходила в розовую тень. Смешивание фиксируется на светлой
    for mm in [m for m in bpy.data.materials if m.name.startswith("ch_") and not m.name.startswith("ch_outline")]:
        tn = mm.node_tree.nodes.get("ch_tone")
        if tn is None:
            continue
        fac = tn.inputs[0]
        for l in list(fac.links):
            mm.node_tree.links.remove(l)
        fac.default_value = float(E("JALB"))
# проход света (REAL, BAKE) цвета не пишет: раньше он затирал albedo.exr прохода цветов, и настройки персонажа
# из прохода цветов (JALB) в кадр не попадали (17.12.2026)
if not (E("REAL") or E("BAKE")):
    sc.render.filepath = out + "/albedo.exr"
    bpy.ops.render.render(write_still=True)
if E("MASK") and JOBJS:
    # маска персонажа — его родными материалами, всё остальное вырезом (holdout): прозрачность кадра и есть то,
    # что от персонажа видно, с учётом прозрачности его текстур и того, что его заслоняет
    jn = {o.name for o in JOBJS}
    held = []
    for o in sc.objects:
        if o.type in ("MESH", "CURVE", "CURVES") and not o.hide_render and o.name not in jn and o.get("ch_outline_of") not in jn:
            o.is_holdout = True; held.append(o)
    ft = sc.render.film_transparent; sc.render.film_transparent = True
    pc = sc.render.use_compositing; sc.render.use_compositing = False
    sc.render.filepath = out + "/janemask_h.exr"
    bpy.ops.render.render(write_still=True)
    # вещи в руках с soft_light в позе (телефон): своя маска — recomp даёт им смягчённый свет персонажа
    import json as js_
    with open(CH.POSES_DIR + "/" + E("JANE") + ".json", encoding="utf-8") as f_:
        soft_ = [k for k, v in js_.load(f_).get("wear", {}).items() if v.get("soft_light")]
    worn_ = set()
    for k in soft_:
        if k in bpy.data.objects:
            worn_ |= {p.name + ".worn" for p in [bpy.data.objects[k]] + list(bpy.data.objects[k].children_recursive)}
    if worn_:
        for o in sc.objects:
            if o.type in ("MESH", "CURVE", "CURVES") and not o.hide_render:
                if o not in held:
                    held.append(o)
                o.is_holdout = o.name not in worn_
        sc.render.filepath = out + "/wornmask.exr"
        bpy.ops.render.render(write_still=True)
    for o in held:
        o.is_holdout = False
    sc.render.film_transparent = ft; sc.render.use_compositing = pc
if E("MASK"):
    # маска окна: стекло белое, всё остальное чёрное; тюль убран, шторы и рама закрывают стекло как в кадре
    # красный канал — стекло окна, зелёный — светящиеся абажуры и лента. Запускать отдельно от Cycles:
    # подмена материалов здесь не откатывается
    def emis(name, c):
        mm = bpy.data.materials.new(name); mm.use_nodes = True
        t = mm.node_tree; t.nodes.clear()
        em = t.nodes.new("ShaderNodeEmission"); em.inputs["Color"].default_value = (*c, 1.0)
        mo2 = t.nodes.new("ShaderNodeOutputMaterial"); t.links.new(em.outputs[0], mo2.inputs["Surface"])
        return mm
    # окно — то, где сквозь стекло видна улица (материалы ext_* и небо мира); само стекло прозрачное,
    # иначе в маску попадал бортик рамы за стеклом и выходил неосвещённой холодной полосой
    mw_, mb_, mg_ = emis("mask_w", (1, 0, 0)), emis("mask_b", (0, 0, 0)), emis("mask_g", (0, 1, 0))
    # слоты экранов мониторов — для отдельной маски экрана (scrmask.exr) после маски окна
    scr_slots_ = [(o, i) for o in bpy.data.objects if o.type == "MESH" for i, sl in enumerate(o.material_slots)
                  if sl.material and (sl.material.name.startswith("rf_jane_screen") or sl.material.name == R.SCREEN)]
    mt_ = bpy.data.materials.new("mask_t"); mt_.use_nodes = True
    tt = mt_.node_tree; tt.nodes.clear()
    tt.links.new(tt.nodes.new("ShaderNodeBsdfTransparent").outputs[0], tt.nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
    mt_.surface_render_method = "BLENDED"
    # синий канал — рама, подоконник и откос окна: в сборке их можно приглушить отдельно
    mbl_ = emis("mask_bl", (0, 0, 1))
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        if o.name.startswith(("l2_window_", "l2_sill_")) or o.name in ("l2_ext_s", "окно.001", "Подоконник_1.001"):
            for sl in o.material_slots:
                nm0 = sl.material.name.lower() if sl.material else ""
                if "glass" in nm0:
                    continue
                if o.name == "l2_ext_s" and "wall_cream" not in nm0:
                    continue
                sl.material = mbl_
    for mm in [m for m in bpy.data.materials if m not in (mw_, mb_, mg_, mt_, mbl_)]:
        nm = mm.name.lower()
        # экраны мониторов в маску ламп не идут: сборка заливает лампы ровным свечением, и консоль пропала бы
        if nm.startswith("rf_") and "glow" in nm or nm.startswith("rf_living_"):
            mm.user_remap(mg_)
        elif "glass_window" in nm or nm == "exp_glass_off":
            mm.user_remap(mt_)
        else:
            mm.user_remap(mw_ if nm.startswith("ext_") else mb_)
    wo = bpy.data.worlds.new("mask_world"); wo.use_nodes = True
    wt = wo.node_tree; wt.nodes.clear()
    bg = wt.nodes.new("ShaderNodeBackground"); bg.inputs["Color"].default_value = (1, 0, 0, 1)
    wt.links.new(bg.outputs[0], wt.nodes.new("ShaderNodeOutputWorld").inputs["Surface"])
    sc.world = wo
    sc.render.film_transparent = False
    hid = []
    for n in L.TULLE:
        ob = bpy.data.objects.get(n)
        if ob is not None and not ob.hide_render:
            ob.hide_render = True; hid.append(ob)
    sc.render.filepath = out + "/winmask.exr"
    bpy.ops.render.render(write_still=True)
    for ob in hid:
        ob.hide_render = False
    if scr_slots_:
        # маска экрана: на стыке светящегося экрана и тёмной рамки деление света давало цветные точки — сборка
        # чинит эту полосу по маске (разработчик, 21.12.2026)
        ms_ = emis("mask_s", (1, 1, 1))
        for o, i in scr_slots_:
            o.material_slots[i].material = ms_
        for mm in (mw_, mg_, mbl_):
            mm.user_remap(mb_)
        bg.inputs["Color"].default_value = (0, 0, 0, 1)
        sc.render.filepath = out + "/scrmask.exr"
        bpy.ops.render.render(write_still=True)

if E("ALBEDO_ONLY"):
    sys.exit(0)
# 2. свет: Cycles, все поверхности серые
orig = {o.name: [m.name.lower() for m in o.data.materials if m] for o in bpy.data.objects if o.type == "MESH"}
bpy.context.view_layer.update()
# южнее квартиры (дома напротив, земля) — в кадрах кухни-гостиной не видно, прячем; у Джейн окно на юг: без них
# окно видело открытое небо целиком, и потолок разносил его по комнате — свет «сверху» (разработчик 19.12.2026)
# комната героя — на той же южной стороне, окно туда же (21.12.2026)
jane_room_ = A.room_of(sc.camera) in ("jane", "hero")
for o in bpy.data.objects:
    if o.type == "MESH":
        mats = orig.get(o.name, [])
        ys_ = [(o.matrix_world @ __import__("mathutils").Vector(c)).y for c in o.bound_box]
        ymax, ymin = max(ys_), min(ys_)
        if o.name.endswith("_outline") or (o.name in L.TULLE and not E("TULLE")) or ymax < -2.1 or (ymin > 7.7 and not jane_room_) or o.name.startswith(("shadow_", "decal_")):
            o.hide_render = True
if not E("KEEPFILL"):
    # отражённый свет-подделка (заливка, отскок, коридор) — в Cycles отражения настоящие
    for n in ("rf_fill", "rf_bounce", "rf_corridor_bounce_0", "rf_corridor_bounce_1"):
        ob = bpy.data.objects.get(n)
        if ob is not None:
            ob.hide_render = True
white = bpy.data.materials.new("exp_white")
white.use_nodes = True
bsdf = next(n for n in white.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
bsdf.inputs["Base Color"].default_value = (*[float(E("BASE", "0.8"))] * 3, 1.0)
bsdf.inputs["Roughness"].default_value = 1.0
bsdf.inputs["Specular IOR Level"].default_value = 0.0
clear = bpy.data.materials.new("exp_clear")
clear.use_nodes = True
nt = clear.node_tree; nt.nodes.clear()
tr = nt.nodes.new("ShaderNodeBsdfTransparent"); mo = nt.nodes.new("ShaderNodeOutputMaterial")
# стекло прозрачное и для камеры: бортик рамы за стеклом должен получить свет (окно берётся по маске)
nt.links.new(tr.outputs[0], mo.inputs["Surface"])
# стекло прозрачное, остальное серое: подмена самого материала (и в Geometry Nodes)
# светящиеся абажуры и лента остаются светящимися: иначе лампа в кадре серая, хотя комнату освещает
glow = bpy.data.materials.new("exp_glow"); glow.use_nodes = True
gt2 = glow.node_tree; gt2.nodes.clear()
ge = gt2.nodes.new("ShaderNodeEmission"); ge.inputs["Strength"].default_value = float(E("GLOW", "6"))
gt2.links.new(ge.outputs[0], gt2.nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
for mm in [m for m in bpy.data.materials if m.name not in ("exp_white", "exp_clear", "exp_glow") and not m.name.startswith("exp_real_")]:
    nm = mm.name.lower()
    if nm.startswith("rf_living_" + L.LAMP_SHADE):
        # абажур торшера светится своим цветом (свет сквозь зелёную ткань), не белым
        em0 = next(n for n in mm.node_tree.nodes if n.type == "EMISSION")
        gs = bpy.data.materials.new("exp_glow_shade"); gs.use_nodes = True
        gn = gs.node_tree; gn.nodes.clear(); ge2 = gn.nodes.new("ShaderNodeEmission")
        ge2.inputs["Color"].default_value = em0.inputs["Color"].default_value[:]
        ge2.inputs["Strength"].default_value = float(E("GLOW", "6")) * em0.inputs["Strength"].default_value
        gn.links.new(ge2.outputs[0], gn.nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
        mm.user_remap(gs)
        continue
    if nm.startswith("rf_") and "glow" in nm or nm.startswith("rf_living_"):
        mm.user_remap(glow)
        continue
    if nm.startswith("rf_jane_screen") or nm == R.SCREEN.lower():   # экран Джейн и монитор героя
        # экран монитора: картинка светится сама, свет на неё не влияет — в проходе света ровное свечение
        # силой 1/яркость сборки (SCRGLOW из frame.sh): после сборки экран своего цвета, а не белый
        sg = bpy.data.materials.new("exp_glow_screen"); sg.use_nodes = True
        sn = sg.node_tree; sn.nodes.clear(); se = sn.nodes.new("ShaderNodeEmission")
        se.inputs["Strength"].default_value = float(E("SCRGLOW", "1"))
        if E("SCRWB"):
            # баланс белого сборки тонирует и экран (днём — в бежевый): свечение экрана заранее в обратный цвет
            wb_ = [float(v) for v in E("SCRWB").split(",")]
            y_ = 0.2126 * wb_[0] + 0.7152 * wb_[1] + 0.0722 * wb_[2]
            se.inputs["Color"].default_value = (*[y_ / c for c in wb_], 1.0)
        so_ = sn.nodes.new("ShaderNodeOutputMaterial")
        if float(E("SCRLIGHT", "1")) != 1.0:
            # свет экрана на комнату (стол, клавиатура) сильнее, чем видит камера: свечение для камеры подобрано
            # под цвет экрана после сборки и как источник света слабое (разработчик, 21.12.2026: в старых кадрах
            # стол от монитора был светлее). Камера — se, остальные лучи — se2 в SCRLIGHT раз сильнее
            se2 = sn.nodes.new("ShaderNodeEmission")
            se2.inputs["Color"].default_value = se.inputs["Color"].default_value[:]
            se2.inputs["Strength"].default_value = se.inputs["Strength"].default_value * float(E("SCRLIGHT"))
            lps_ = sn.nodes.new("ShaderNodeLightPath"); mxs_ = sn.nodes.new("ShaderNodeMixShader")
            sn.links.new(lps_.outputs["Is Camera Ray"], mxs_.inputs[0])
            sn.links.new(se2.outputs[0], mxs_.inputs[1]); sn.links.new(se.outputs[0], mxs_.inputs[2])
            sn.links.new(mxs_.outputs[0], so_.inputs["Surface"])
        else:
            sn.links.new(se.outputs[0], so_.inputs["Surface"])
        mm.user_remap(sg)
        continue
    if "glass_window" in nm or nm == "exp_glass_off":
        mm.user_remap(clear)
    elif "shadow" in nm and getattr(mm, "surface_render_method", "") == "BLENDED":
        # нарисованная тень-подложка (картины): в цветах полупрозрачная, а здесь стала бы серой пластинкой в
        # 3 мм от стены, и её край шёл по стене прямоугольником (разработчик 17.12.2026)
        mm.user_remap(clear)
    elif mm.name.startswith("ch_") and not mm.name.startswith("ch_outline"):
        # материал персонажа: ровный серый, но с прозрачностью своей текстуры — иначе кончики прядей, ресницы
        # и блики глаз стали бы непрозрачными пластинами и отбрасывали тень
        src_ = next((n for n in mm.node_tree.nodes if n.type == "TEX_IMAGE" and n.image and n.outputs["Alpha"].is_linked), None)
        cm = bpy.data.materials.new("exp_real_" + mm.name); cm.use_nodes = True
        ct = cm.node_tree; ct.nodes.clear()
        db = ct.nodes.new("ShaderNodeBsdfDiffuse"); db.inputs["Color"].default_value = (*[float(E("BASE", "0.45"))] * 3, 1.0)
        mo_ = ct.nodes.new("ShaderNodeOutputMaterial")
        if src_ is not None:
            tx = ct.nodes.new("ShaderNodeTexImage"); tx.image = src_.image; tx.interpolation = src_.interpolation
            uvn = next((l.from_node for l in src_.inputs["Vector"].links), None) if src_.inputs["Vector"].is_linked else None
            if uvn is not None and uvn.type == "UVMAP":
                um = ct.nodes.new("ShaderNodeUVMap"); um.uv_map = uvn.uv_map; ct.links.new(um.outputs[0], tx.inputs["Vector"])
            tr_ = ct.nodes.new("ShaderNodeBsdfTransparent"); mx_ = ct.nodes.new("ShaderNodeMixShader")
            ct.links.new(tx.outputs["Alpha"], mx_.inputs[0]); ct.links.new(tr_.outputs[0], mx_.inputs[1]); ct.links.new(db.outputs[0], mx_.inputs[2])
            ct.links.new(mx_.outputs[0], mo_.inputs["Surface"])
        else:
            ct.links.new(db.outputs[0], mo_.inputs["Surface"])
        mm.user_remap(cm)
    elif E("REAL"):
        # настоящий цвет материала: отражённый свет нужной силы и цвета (шторы не светят на стену как белая стена)
        col = tuple(mm.diffuse_color)[:3]
        if all(abs(c - 0.8) < 1e-3 for c in col):
            col = (float(E("BASE", "0.45")),) * 3
        rm = bpy.data.materials.new("exp_real_" + mm.name); rm.use_nodes = True
        rt = rm.node_tree; rt.nodes.clear()
        # отражённые лучи видят настоящий цвет (у ткани — приглушённый: она почти впитывает свет,
        # разработчик 16.12.2026); камера — ровный серый: деление на тёмный цвет вытаскивало пятна денойзера
        k_ = float(E("FABRIC", "0.5")) if ("fabric" in nm or "ткан" in nm) else 1.0
        # отсвет вдвое бледнее цвета поверхности: синие стены перекрашивали отражённым светом стену с окном,
        # и она выходила насыщеннее боковой (разработчик 16.12.2026)
        sat_ = float(E("BOUNCESAT", "0.5")); y_ = 0.2126 * col[0] + 0.7152 * col[1] + 0.0722 * col[2]
        col = tuple(y_ + (c - y_) * sat_ for c in col)
        dk = rt.nodes.new("ShaderNodeBsdfDiffuse"); dk.inputs["Color"].default_value = (*[c * k_ for c in col], 1.0)
        gr = rt.nodes.new("ShaderNodeBsdfDiffuse"); gr.inputs["Color"].default_value = (*[float(E("BASE", "0.45"))] * 3, 1.0)
        lp_ = rt.nodes.new("ShaderNodeLightPath"); mx_ = rt.nodes.new("ShaderNodeMixShader")
        mo_ = rt.nodes.new("ShaderNodeOutputMaterial")
        rt.links.new(lp_.outputs["Is Camera Ray"], mx_.inputs[0])
        rt.links.new(dk.outputs[0], mx_.inputs[1]); rt.links.new(gr.outputs[0], mx_.inputs[2])
        rt.links.new(mx_.outputs[0], mo_.inputs["Surface"])
        mm.user_remap(rm)
    else:
        mm.user_remap(white)
# шторы комнаты Джейн днём просвечивают: доля CURTSHEER света проходит сквозь ткань рассеянно, с её цветом.
# Без этого непрозрачные шторы оставляли комнате только щель между ними (разработчик, 21.12.2026)
if E("CURTSHEER") and E("REAL"):
    import jane_frames as JC_
    cur_ = bpy.data.objects.get(JC_.CURTAIN)
    for sl_ in (cur_.material_slots if cur_ is not None else []):
        m0_ = sl_.material
        if m0_ is None or "fabric" not in m0_.name:
            continue
        m1_ = m0_.copy(); m1_.name = "exp_sheer_" + m0_.name; nt_ = m1_.node_tree
        out_ = next(n for n in nt_.nodes if n.type == "OUTPUT_MATERIAL")
        src_ = out_.inputs["Surface"].links[0].from_socket
        tl_ = nt_.nodes.new("ShaderNodeBsdfTranslucent")
        c_ = tuple(m0_.diffuse_color)[:3] if not m0_.name.startswith("exp_real_") else None
        base_ = bpy.data.materials.get(m0_.name.replace("exp_real_", "", 1))
        c_ = tuple(base_.diffuse_color)[:3] if base_ is not None else (0.9, 0.6, 0.55)
        tl_.inputs["Color"].default_value = (*c_, 1.0)
        mxs_ = nt_.nodes.new("ShaderNodeMixShader"); mxs_.inputs[0].default_value = float(E("CURTSHEER"))
        nt_.links.new(src_, mxs_.inputs[1]); nt_.links.new(tl_.outputs[0], mxs_.inputs[2])
        nt_.links.new(mxs_.outputs[0], out_.inputs["Surface"])
        sl_.material = m1_
# тюль рассеивает солнце: часть света проходит насквозь, часть — рассеянно
if E("TULLE"):
    tul = bpy.data.materials.new("exp_tulle"); tul.use_nodes = True
    nt = tul.node_tree; nt.nodes.clear()
    t1 = nt.nodes.new("ShaderNodeBsdfTransparent"); t2 = nt.nodes.new("ShaderNodeBsdfTranslucent")
    t2.inputs["Color"].default_value = (0.95, 0.95, 0.95, 1.0)
    mx = nt.nodes.new("ShaderNodeMixShader"); mo = nt.nodes.new("ShaderNodeOutputMaterial")
    mx.inputs[0].default_value = float(E("TULLE"))
    nt.links.new(t1.outputs[0], mx.inputs[1]); nt.links.new(t2.outputs[0], mx.inputs[2])
    nt.links.new(mx.outputs[0], mo.inputs["Surface"])
    for n in L.TULLE:
        ob = bpy.data.objects.get(n)
        if ob is not None:
            ob.visible_camera = False      # свет рассеивает, а в кадре окно берётся из прохода цветов
            for slot in ob.material_slots:
                slot.material = tul
if E("NOWIN"):
    for o in bpy.data.objects:
        if o.type == "LIGHT" and o.name.startswith(("rf_window", "rf_curtain_back")):
            o.hide_render = True
if E("SKY"):
    r_, g_, b_, st = (float(v) for v in E("SKY").split(","))
    bg = next(n for n in sc.world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (r_, g_, b_, 1.0)
    bg.inputs["Strength"].default_value = st
sc.render.engine = "CYCLES"
# видеокарта: в файле сцены Cycles стоит на процессоре, и проход света шёл ~45 мин (17.12.2026)
if E("CPU") != "1":
    cp_ = bpy.context.preferences.addons["cycles"].preferences
    for t_ in ("OPTIX", "CUDA"):
        try:
            cp_.compute_device_type = t_
        except TypeError:
            continue
        cp_.get_devices()
        gpus_ = [d for d in cp_.devices if d.type == t_]
        if gpus_:
            for d in cp_.devices:
                d.use = d.type == t_
            sc.cycles.device = "GPU"
            print("[hybrid] Cycles: %s %s" % (t_, gpus_[0].name), flush=True)
            break
sc.cycles.samples = int(E("CS", "128"))
sc.cycles.use_denoising = True
if E("NOADAPT"):
    # адаптивные выборки останавливались в тёмных углах раньше времени: денойзер оставлял чёрные пятна
    # (под креслом днём в комнате Джейн, 21.12.2026) — все выборки в каждый пиксель
    sc.cycles.use_adaptive_sampling = False
if E("BORDER"):
    # проба куска кадра: x0,x1,y0,y1 в долях (y снизу)
    b_ = [float(v) for v in E("BORDER").split(",")]
    sc.render.use_border = True; sc.render.use_crop_to_border = False
    sc.render.border_min_x, sc.render.border_max_x, sc.render.border_min_y, sc.render.border_max_y = b_
sc.cycles.max_bounces = 6
sc.render.film_transparent = True
if E("BAKE"):
    # проба запечённого света: те же материалы и свет, но вместо кадра камеры — атлас освещённости
    exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "bake_light.py"), encoding="utf-8").read())
    sys.exit(0)
if E("LIGHTDBG"):
    for o_ in bpy.data.objects:
        if o_.type == "LIGHT" and not o_.hide_render:
            ld_ = o_.data
            print("[light]", o_.name, ld_.type, round(ld_.energy, 3), [round(c, 2) for c in ld_.color], "nodes" if ld_.use_nodes else "", round(math.degrees(ld_.spot_size), 1) if ld_.type == "SPOT" else "", flush=True)
    sys.exit(0)
if E("REAL"):
    # свет = (кадр − свечение) / цвет поверхности (DiffCol): кадр Cycles очищен денойзером, деление даёт чистый свет
    vl = sc.view_layers[0]; vl.use_pass_diffuse_color = True; vl.use_pass_emit = True
    f = sc.render.image_settings; f.media_type = "MULTI_LAYER_IMAGE"; f.file_format = "OPEN_EXR_MULTILAYER"; f.color_depth = "32"
    sc.render.filepath = out + "/light_ml.exr"
    bpy.ops.render.render(write_still=True)
    import OpenImageIO as oiio
    inp = oiio.ImageInput.open(out + "/light_ml.exr"); ch = {}; k = 0
    while inp.seek_subimage(k, 0):
        sp = inp.spec(); px = inp.read_image(oiio.FLOAT).reshape(sp.height, sp.width, -1)
        for i, n in enumerate(sp.channelnames): ch[n.split(".", 1)[-1]] = px[..., i]
        k += 1
    inp.close()
    get = lambda p: np.stack([ch[p + "." + c] for c in "RGB"], axis=2)
    comb = get("Combined"); dc = get("Diffuse Color"); em = get("Emission"); al_ = ch["Combined.A"]
    lit = np.where(dc > 0.02, (comb - em) / np.maximum(dc, 0.02), comb)
    o = oiio.ImageOutput.create(out + "/light.exr")
    o.open(out + "/light.exr", oiio.ImageSpec(lit.shape[1], lit.shape[0], 4, oiio.FLOAT))
    o.write_image(np.concatenate([lit, al_[..., None]], axis=2).astype(np.float32)); o.close()
    sys.exit(0)
sc.render.filepath = out + "/light.exr"
bpy.ops.render.render(write_still=True)
# 3. сборка
def load(p):
    im = bpy.data.images.load(p)
    a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
    return a
al = load(out + "/albedo.exr"); li = load(out + "/light.exr")
light = li[..., :3] / 0.8
lum = light.mean(axis=2)[li[..., 3] > 0.5]
gain = float(E("GAIN", "0")) or 0.85 / np.percentile(lum, 75)
print("GAIN", gain, "p50", np.percentile(lum, 50), "p95", np.percentile(lum, 95))
res = al[..., :3] * light * gain
# холодная тень: где света мало, цвет тянется к холодному
cool = float(E("COOL", "0.2"))
ll = np.clip(light.mean(axis=2, keepdims=True) * gain, 0, 1)
tint = np.array([0.82, 0.9, 1.08], np.float32)
res = res * (1 + (tint - 1) * cool * (1 - ll) ** 2 / max(cool, 1e-6) * cool) if cool > 0 else res
mask = (li[..., 3:4] > 0.5)
res = np.where(mask, res, al[..., :3])
k = 0.8
res = np.where(res < k, res, k + (1 - k) * np.tanh((res - k) / (1 - k)))
img = bpy.data.images.new("hyb", w, h, float_buffer=True)
img.colorspace_settings.name = "Linear Rec.709"
img.pixels[:] = np.concatenate([res, np.ones((h, w, 1), np.float32)], axis=2).ravel()
fmt.file_format = "PNG"; fmt.color_depth = "8"
img.save_render(out + "/hybrid.png", scene=sc)
