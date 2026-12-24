"""Материалы, небо и воздух сцены города. Вид (закат или ночь) переключает apply_look()."""
import math

import bpy

# haze — цвет воздуха у горизонта, reach — на каком расстоянии он забирает две трети цвета, sky — небо от горизонта вверх.
LOOKS = {
    "dusk": dict(haze=(0.150, 0.105, 0.165), reach=6000, sun=(1.0, 0.52, 0.34), sun_power=0.55, fill=(0.30, 0.36, 0.62),
                 fill_power=0.30, glow=1.0,
                 sky=[(0.0, (0.80, 0.33, 0.15)), (0.05, (0.52, 0.22, 0.20)), (0.13, (0.19, 0.13, 0.22)),
                      (0.28, (0.055, 0.075, 0.17)), (0.6, (0.016, 0.028, 0.085))]),
    # Ночь финала: небо почти чёрное, у горизонта зарево самого города (dome), оно гаснет вместе с огнями.
    "night": dict(haze=(0.020, 0.015, 0.020), reach=7000, sun=(0.45, 0.58, 1.0), sun_power=0.10, fill=(0.20, 0.17, 0.22),
                  fill_power=0.13, glow=0.0, light=1.3, dome=(0.120, 0.058, 0.030), city_air=0.8,
                  sky=[(0.0, (0.0060, 0.0060, 0.0110)), (0.08, (0.0040, 0.0048, 0.0100)), (0.3, (0.0022, 0.0030, 0.0080)),
                       (0.6, (0.0014, 0.0020, 0.0060))]),
}
# Карта снята с пяти километров: воздух прозрачнее, огни ярче, иначе город сливается в серое поле.
LOOKS["map"] = dict(haze=(0.040, 0.036, 0.075), reach=26000, sun=(0.50, 0.62, 1.0), sun_power=0.35, fill=(0.16, 0.22, 0.42),
                    fill_power=0.30, glow=0.0, light=2.6, center=-0.55,
                    sky=[(0.0, (0.085, 0.060, 0.100)), (0.08, (0.050, 0.045, 0.090)), (0.3, (0.018, 0.022, 0.055)),
                         (0.6, (0.008, 0.011, 0.032))])
SUNSET_AZ = math.radians(-62)     # куда село солнце: слева за башнями в кадре меню
CELL_W, CELL_H = 4.0, 3.6


class Nodes:
    """Короткая запись узлов: числа и сокеты вперемешку."""

    def __init__(self, tree):
        self.tree = tree
        tree.nodes.clear()

    def new(self, kind, *inputs, **props):
        node = self.tree.nodes.new(kind)
        for k, v in props.items():
            setattr(node, k, v)
        for i, v in enumerate(inputs):
            self.put(node.inputs[i], v)
        return node

    def put(self, socket, value):
        if isinstance(value, bpy.types.NodeSocket):
            self.tree.links.new(value, socket)
        elif value is not None:
            socket.default_value = value

    def math(self, op, *inputs):
        return self.new("ShaderNodeMath", *inputs, operation=op).outputs[0]

    def vec(self, op, a, b=None, scale=None):
        node = self.new("ShaderNodeVectorMath", a, b, operation=op)
        if scale is not None:
            self.put(node.inputs["Scale"], scale)
        return node.outputs["Value" if op in ("DOT_PRODUCT", "LENGTH") else 0]

    def mix(self, k, a, b):
        node = self.new("ShaderNodeMix", data_type="RGBA")
        for i, v in ((0, k), (6, a), (7, b)):
            self.put(node.inputs[i], v)
        return node.outputs[2]

    def attr(self, name, kind="GEOMETRY"):
        return self.new("ShaderNodeAttribute", attribute_name=name, attribute_type=kind)

    def scene(self, name):
        return self.attr(name, "VIEW_LAYER").outputs["Fac"]


def haze_group():
    """Воздух: поверхность с расстоянием уходит в цвет неба, огни — вдвое слабее."""
    tree = bpy.data.node_groups.get("city_haze")
    if tree:
        return tree
    tree = bpy.data.node_groups.new("city_haze", "ShaderNodeTree")
    n = Nodes(tree)
    for name, kind in (("Surface", "NodeSocketShader"), ("Light", "NodeSocketColor")):
        tree.interface.new_socket(name, in_out="INPUT", socket_type=kind)
    tree.interface.new_socket("Shader", in_out="OUTPUT", socket_type="NodeSocketShader")
    inp = n.new("NodeGroupInput")
    look = n.new("ShaderNodeRGB")
    look.name = "haze_color"
    reach = n.new("ShaderNodeValue")
    reach.name = "haze_reach"
    far = n.new("ShaderNodeCameraData").outputs["View Distance"]
    # Воздух гуще у земли: верхушки башен чище подножий.
    z = n.new("ShaderNodeSeparateXYZ", n.new("ShaderNodeNewGeometry").outputs["Position"]).outputs["Z"]
    dense = n.math("MULTIPLY_ADD", n.math("EXPONENT", n.math("MULTIPLY", z, -1 / 160)), 0.6, 0.6)
    amount = n.math("SUBTRACT", 1.0, n.math("EXPONENT", n.math("MULTIPLY", n.math("DIVIDE", n.math("MULTIPLY", far, dense),
                                                                                       reach.outputs[0]), -1.0)))
    # Ночью воздух светится от самого города: эта доля гаснет вместе с огнями.
    share = n.new("ShaderNodeValue")
    share.name = "haze_city"
    lamps_on = n.math("MINIMUM", n.scene("city_light"), 1.0)
    air = n.new("ShaderNodeEmission", look.outputs[0], n.math("SUBTRACT", 1.0, n.math("MULTIPLY", share.outputs[0],
                                                                                     n.math("SUBTRACT", 1.0, lamps_on))))
    body = n.new("ShaderNodeMixShader", amount, inp.outputs["Surface"], air.outputs[0])
    keep = n.math("MULTIPLY", n.math("SUBTRACT", 1.0, n.math("MULTIPLY", amount, 0.55)), n.scene("city_light"))
    light = n.new("ShaderNodeEmission", inp.outputs["Light"], keep)
    n.new("NodeGroupOutput", n.new("ShaderNodeAddShader", body.outputs[0], light.outputs[0]).outputs[0])
    return tree


def material(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    return mat, Nodes(mat.node_tree)


def finish(n, surface, light, district=0.0, group=0.0, kind=0.0):
    """Собирает выход материала. При city_pass 1 вместо света — номера: квартал, группа окон, вид огня."""
    node = n.new("ShaderNodeGroup", node_tree=haze_group())
    n.put(node.inputs["Surface"], surface)
    n.put(node.inputs["Light"], light)
    code = n.new("ShaderNodeCombineColor", n.math("DIVIDE", district, 255.0), n.math("DIVIDE", group, 255.0), kind)
    ident = n.new("ShaderNodeEmission", code.outputs[0])
    n.new("ShaderNodeOutputMaterial",
          n.new("ShaderNodeMixShader", n.scene("city_pass"), node.outputs[0], ident.outputs[0]).outputs[0])


def district_of(n):
    """Дома хранят (номер квартала + 1) / 8 в зелёном канале ident."""
    return n.math("ROUND", n.math("MULTIPLY", n.new("ShaderNodeSeparateColor", n.attr("ident").outputs["Color"]).outputs[1], 8.0))


def house_material():
    """Стены и окна. Окно горит, если его случайное число меньше доли из window; малая часть мерцает."""
    mat, n = material("city_house")
    uv = n.new("ShaderNodeSeparateXYZ", n.new("ShaderNodeUVMap", uv_map="wall").outputs[0])
    ident = n.new("ShaderNodeSeparateColor", n.attr("ident").outputs["Color"])
    window = n.attr("window")
    u, v = n.math("DIVIDE", uv.outputs[0], CELL_W), n.math("DIVIDE", uv.outputs[1], CELL_H)
    frame = n.math("MULTIPLY", n.math("LESS_THAN", n.math("FRACT", u), 0.62), n.math("LESS_THAN", n.math("FRACT", v), 0.60))
    # Номера дома и стены округляем: атрибут по грани чуть дрожит, и случайное число менялось бы внутри одного окна.
    house, side = (n.math("ROUND", n.math("MULTIPLY", ident.outputs[i], k)) for i, k in ((0, 9770.0), (2, 910.0)))
    cell = n.new("ShaderNodeCombineXYZ", n.math("FLOOR", u), n.math("FLOOR", v), side)
    noise = n.new("ShaderNodeTexWhiteNoise", noise_dimensions="4D")
    n.put(noise.inputs["Vector"], cell.outputs[0])
    n.put(noise.inputs["W"], house)
    part = n.new("ShaderNodeSeparateColor", noise.outputs["Color"])
    lit = n.math("LESS_THAN", noise.outputs["Value"], window.outputs["Alpha"])
    # Мерцающие: у каждого окна своя фаза, за цикл city_clock гаснет один раз примерно на треть времени.
    phase = n.math("FRACT", n.math("ADD", part.outputs[0], n.scene("city_clock")))
    steady = n.math("MAXIMUM", n.math("GREATER_THAN", part.outputs[1], 0.14), n.math("GREATER_THAN", phase, 0.35))
    solid = n.math("GREATER_THAN", window.outputs["Alpha"], 1.5)           # вывеска или кромка: сплошной свет
    power = n.math("MULTIPLY", n.math("MULTIPLY", frame, lit), n.math("MULTIPLY_ADD", part.outputs[2], 0.75, 0.35))
    power = n.math("MAXIMUM", n.math("MULTIPLY", power, steady), solid)
    light = n.vec("SCALE", window.outputs["Color"], scale=n.math("MULTIPLY", power, 1.15))
    glass = n.math("MULTIPLY", frame, n.math("GREATER_THAN", window.outputs["Alpha"], 0.001))
    body = n.mix(n.math("MULTIPLY", glass, 0.45), n.attr("color").outputs["Color"], (0.05, 0.07, 0.11, 1))
    # Группа — три окна этажа рядом: игра зажигает и гасит их вместе.
    trio = n.new("ShaderNodeCombineXYZ", n.math("FLOOR", n.math("DIVIDE", u, 3.0)), n.math("FLOOR", v), side)
    lot = n.new("ShaderNodeTexWhiteNoise", noise_dimensions="4D")
    n.put(lot.inputs["Vector"], trio.outputs[0])
    n.put(lot.inputs["W"], house)
    plain = n.math("SUBTRACT", 1.0, solid)          # светящаяся кромка крыши — постоянный свет, вид 0
    group = n.math("ADD", n.math("FLOOR", n.math("MULTIPLY", lot.outputs["Value"], 254.0)), 1.0)
    finish(n, n.new("ShaderNodeBsdfDiffuse", body).outputs[0], light, district_of(n),
           n.math("MULTIPLY", group, plain), n.math("DIVIDE", plain, 255.0))
    return mat


def lamp_material(name, power, blink=False):
    mat, n = material("city_" + name)
    if blink:
        shift = n.math("FRACT", n.math("MULTIPLY", n.new("ShaderNodeSeparateXYZ", n.new("ShaderNodeNewGeometry").outputs[
            "Position"]).outputs[0], 0.0137))
        wave = n.math("SINE", n.math("MULTIPLY", n.math("ADD", n.math("MULTIPLY", n.scene("city_clock"), 4.0), shift), math.tau))
        power = n.math("MULTIPLY", n.math("MULTIPLY_ADD", wave, 0.45, 0.55), power)
    finish(n, n.new("ShaderNodeBsdfDiffuse", (0.20, 0.19, 0.20, 1)).outputs[0],
           n.vec("SCALE", n.attr("color").outputs["Color"], scale=power), district_of(n), 1.0 if blink else 0.0,
           2 / 255 if blink else 0.0)
    return mat


def ground_material(images, inner, outer, near):
    """Земля и вода одним мешем: берег берётся из картинки с точностью 1,5 м, а не по сетке."""
    mat, n = material("city_ground")
    pos = n.new("ShaderNodeSeparateXYZ", n.new("ShaderNodeNewGeometry").outputs["Position"])
    picked = []
    for name, grid in (("inner", inner), ("outer", outer), ("near", near)):
        size = grid["step"] * grid["n"]
        u, v = (n.math("DIVIDE", n.math("SUBTRACT", pos.outputs[i], grid[k]), size) for i, k in ((0, "x0"), (1, "y0")))
        at = n.new("ShaderNodeCombineXYZ", u, v).outputs[0]
        base, light = (n.new("ShaderNodeTexImage", at, image=im, extension="EXTEND") for im in images[name])
        picked.append((base, light))
        if name == "near":
            # Карту подробный берег не трогает: его включает render_scene.py свойством city_near.
            close = n.math("MULTIPLY", n.math("MULTIPLY", n.math("COMPARE", u, 0.5, 0.497), n.math("COMPARE", v, 0.5, 0.497)),
                           n.scene("city_near"))
        if name == "inner":
            # Номер квартала — без сглаживания: между 5 и 0 на границе иначе появляются чужие 1…4.
            exact = n.new("ShaderNodeTexImage", at, image=images[name][1], extension="EXTEND", interpolation="Closest")
            inside = n.math("MULTIPLY", n.math("COMPARE", u, 0.5, 0.498), n.math("COMPARE", v, 0.5, 0.498))
    (b1, l1), (b2, l2), (b3, l3) = picked
    base, light = n.mix(inside, b2.outputs[0], b1.outputs[0]), n.mix(inside, l2.outputs[0], l1.outputs[0])
    base, light = n.mix(close, base, b3.outputs[0]), n.mix(close, light, l3.outputs[0])
    land = n.math("ADD", n.math("MULTIPLY", inside, b1.outputs[1]),
                  n.math("MULTIPLY", n.math("SUBTRACT", 1.0, inside), b2.outputs[1]))
    ripple = n.new("ShaderNodeTexNoise", n.vec("MULTIPLY", n.new("ShaderNodeNewGeometry").outputs["Position"], (1, 1, 0)))
    ripple.inputs["Scale"].default_value, ripple.inputs["Detail"].default_value = 0.09, 3
    bump = n.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = 0.25, 1.0
    n.put(bump.inputs["Height"], ripple.outputs[0])
    water = n.new("ShaderNodeBsdfPrincipled")
    water.inputs["Base Color"].default_value = (0.012, 0.018, 0.035, 1)
    water.inputs["Roughness"].default_value = 0.16
    n.put(water.inputs["Normal"], bump.outputs[0])
    soil = n.new("ShaderNodeBsdfDiffuse", base)
    zone = n.math("ROUND", n.math("MULTIPLY", n.math("MULTIPLY", exact.outputs[1], inside), 255.0))
    finish(n, n.new("ShaderNodeMixShader", land, water.outputs[0], soil.outputs[0]).outputs[0], light, zone)
    return mat


def make_sky(world, look):
    world.use_nodes = True
    n = Nodes(world.node_tree)
    ray = n.new("ShaderNodeTexCoord").outputs["Generated"]
    xyz = n.new("ShaderNodeSeparateXYZ", ray)
    up = n.math("MAXIMUM", xyz.outputs[2], 0.0)
    ramp = n.new("ShaderNodeValToRGB", up)
    stops = ramp.color_ramp.elements
    while len(stops) < len(look["sky"]):
        stops.new(0.5)
    for stop, (at, color) in zip(stops, look["sky"]):
        stop.position, stop.color = at, (*color, 1)
    # Зарево держится у места заката, в стороны небо холоднее.
    side = n.vec("DOT_PRODUCT", ray, (math.sin(SUNSET_AZ), math.cos(SUNSET_AZ), 0))
    warm = n.math("MULTIPLY", n.new("ShaderNodeMapRange", side, 0.1, 1.0, 0.0, 1.0).outputs[0], look["glow"])
    low = n.math("EXPONENT", n.math("MULTIPLY", up, -14.0))
    cold = n.mix(0.55, ramp.outputs[0], (*look["haze"], 1))
    sky = n.mix(n.math("MULTIPLY", n.math("SUBTRACT", look["glow"], warm), low), ramp.outputs[0], cold)
    # Облака на плоскости: к горизонту сами сжимаются в полосы.
    flat = n.vec("DIVIDE", ray, n.new("ShaderNodeCombineXYZ", *[n.math("ADD", up, 0.045)] * 3).outputs[0])
    puff = n.new("ShaderNodeTexNoise", n.vec("MULTIPLY", flat, (0.55, 0.9, 0)))
    puff.inputs["Scale"].default_value, puff.inputs["Detail"].default_value = 0.8, 5
    dense = n.new("ShaderNodeMapRange", puff.outputs[0], 0.50, 0.68, 0.0, 0.75, interpolation_type="SMOOTHSTEP").outputs[0]
    dark = n.vec("SCALE", n.mix(0.5, sky, (*look["haze"], 1)), scale=0.62)
    seen = n.mix(n.math("MULTIPLY", dense, n.math("MINIMUM", n.math("MULTIPLY", up, 25.0), 1.0)), sky, dark)
    if "dome" in look:
        # Зарево: полоса у горизонта и слабый отсвет выше, облака снизу чуть подсвечены.
        lift = n.math("ADD", n.math("MULTIPLY", n.math("EXPONENT", n.math("MULTIPLY", up, -24.0)), 0.52),
                      n.math("MULTIPLY", n.math("EXPONENT", n.math("MULTIPLY", up, -6.0)), 0.045))
        lift = n.math("MULTIPLY", lift, n.math("MULTIPLY_ADD", dense, 0.7, 1.0))
        lift = n.math("MULTIPLY", lift, n.math("MINIMUM", n.scene("city_light"), 1.0))
        seen = n.vec("ADD", seen, n.vec("SCALE", (*look["dome"],), scale=lift))
    # Камера видит нарисованное небо, а на дома падает ровный свет: иначе закат красит всё в оранжевый.
    show = n.new("ShaderNodeBackground", seen)
    fill = n.new("ShaderNodeBackground", (*look["fill"], 1), look["fill_power"])
    path = n.new("ShaderNodeLightPath")
    seen_by = n.math("MAXIMUM", path.outputs["Is Camera Ray"], path.outputs["Is Glossy Ray"])
    n.new("ShaderNodeOutputWorld", n.new("ShaderNodeMixShader", seen_by, fill.outputs[0], show.outputs[0]).outputs[0])


def apply_look(scene, name):
    look = LOOKS[name]
    group = haze_group()
    group.nodes["haze_color"].outputs[0].default_value = (*look["haze"], 1)
    group.nodes["haze_reach"].outputs[0].default_value = look["reach"]
    group.nodes["haze_city"].outputs[0].default_value = look.get("city_air", 0.0)
    scene.world = scene.world or bpy.data.worlds.new("sky")
    make_sky(scene.world, look)
    sun = bpy.data.objects.get("sun")
    if not sun:
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        scene.collection.objects.link(sun)
    sun.data.energy, sun.data.color, sun.data.angle = look["sun_power"], look["sun"], 0.05
    sun.data.specular_factor = 0          # иначе на реке яркое пятно от солнца, которое уже село
    # Низко и сбоку: одна грань домов тёплая, другая в холодной тени.
    sun.rotation_euler = (math.radians(74), 0, math.radians(180) - SUNSET_AZ - math.radians(35))
    scene.view_settings.view_transform = "Standard"
    scene["city_pass"], scene["city_light"] = 0.0, look.get("light", 1.0)
    # У домов центра своя яркость (city_gain): вместе с общей прибавкой карты они выгорали бы в белый.
    scene["city_gain"] = look.get("center", 0.0)
