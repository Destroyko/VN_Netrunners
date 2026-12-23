"""Материалы моделей города: фасад с окнами, гладкие части, свечение, красный огонь, реклама.

Светом управляют свойства, а не правка материалов:
  объект  city_off   0..1 — гашение: 0 горит, 1 темно, между ними гаснет кусками по шесть этажей;
  сцена   city_clock 0..1 — замкнутый цикл: мерцание окон, красные огни, смена рекламы;
  сцена   city_gain  −1..  — прибавка к яркости всех огней: −1 выключает всё (день), 0 как есть;
  сцена   city_coarse 0..  — окна крупнее в (1 + n) раз, если издали они мельче точки кадра.
  сцена   city_lit   −1..  — прибавка к доле горящих окон: 0,25 — на четверть больше;
  сцена   city_pass  0/1 — служебный проход: чистое излучение с номерами (G — группа окон, B — вид огня из KIND).
Отсутствующее свойство читается как 0, поэтому без настройки город просто горит.
Shader to RGB нет намеренно: Cycles его не считает, а грани домов и так дают ступенчатый свет.
"""
import bpy

FACADE, SOLID, GLOW, BEACON, AD = range(5)
NAMES = ("city_facade", "city_solid", "city_glow", "city_beacon", "city_ad")
KIND = {"none": 0.0, "window": 1 / 255, "beacon": 2 / 255, "ad": 3 / 255}   # канал B прохода city_pass
FLICKER = 0.12          # доля окон, которые за цикл один раз переключаются
FLOORS_AT_ONCE = 6      # кусок башни, гаснущий разом
BLINKS = 8              # вспышек красного огня за цикл
COOL, WARM, ODD = (0.62, 0.84, 1.0), (1.0, 0.62, 0.28), (0.45, 0.55, 1.0)
GLASS = (0.035, 0.055, 0.085)
# Около единицы: выше цвет выгорает в белый. Ярче всю сцену делает city_gain.
WINDOW_POWER, GLOW_POWER, BEACON_POWER, AD_POWER = 1.1, 0.95, 1.5, 0.95


class Net:
    """Короткая запись узлов: каждая функция ставит узел и возвращает его выход."""

    def __init__(self, name):
        self.mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
        self.mat.use_nodes = True
        self.nt = self.mat.node_tree
        self.nt.nodes.clear()

    def node(self, kind, **props):
        n = self.nt.nodes.new(kind)
        for k, v in props.items():
            setattr(n, k, v)
        return n

    def feed(self, socket, value):
        if hasattr(value, "node"):
            self.nt.links.new(value, socket)
        elif isinstance(value, tuple) and socket.type == "RGBA":
            socket.default_value = (*value, 1.0)[:4]
        else:
            socket.default_value = value

    def m(self, op, *args):
        n = self.node("ShaderNodeMath", operation=op)
        for socket, a in zip(n.inputs, args):
            self.feed(socket, a)
        return n.outputs[0]

    def attr(self, name, kind="GEOMETRY"):
        return self.node("ShaderNodeAttribute", attribute_name=name, attribute_type=kind).outputs

    def split(self, color):
        n = self.node("ShaderNodeSeparateColor")
        self.feed(n.inputs[0], color)
        return n.outputs

    def noise(self, x, y, w):
        vec = self.node("ShaderNodeCombineXYZ")
        self.feed(vec.inputs[0], x)
        self.feed(vec.inputs[1], y)
        n = self.node("ShaderNodeTexWhiteNoise", noise_dimensions="4D")
        self.feed(n.inputs["Vector"], vec.outputs[0])
        self.feed(n.inputs["W"], w)
        return n.outputs["Value"], self.split(n.outputs["Color"])

    def mix(self, k, a, b):
        n = self.node("ShaderNodeMix", data_type="RGBA")
        for i, v in ((0, k), (6, a), (7, b)):
            self.feed(n.inputs[i], v)
        return n.outputs[2]

    def scale(self, color, k):
        n = self.node("ShaderNodeVectorMath", operation="SCALE")
        self.feed(n.inputs[0], color)
        self.feed(n.inputs["Scale"], k)
        return n.outputs[0]

    def random(self):
        return self.node("ShaderNodeObjectInfo").outputs["Random"]

    def clock(self):
        return self.attr("city_clock", "VIEW_LAYER")["Fac"]

    def alive(self, threshold):
        """1, пока city_off не дошёл до порога (0..1)."""
        edge = self.m("MULTIPLY_ADD", threshold, 0.94, 0.03)
        return self.m("LESS_THAN", self.attr("city_off", "INSTANCER")["Fac"], edge)

    def finish(self, base, light, kind=KIND["none"], group=0.0):
        """Рассеянный цвет + свечение; при city_pass = 1 вместо них номера группы и вида огня."""
        service = self.m("GREATER_THAN", self.attr("city_pass", "VIEW_LAYER")["Fac"], 0.5)
        gain = self.m("MAXIMUM", self.m("ADD", self.attr("city_gain", "VIEW_LAYER")["Fac"], 1.0), 0.0)
        light = self.scale(light, gain)
        diffuse, emit = self.node("ShaderNodeBsdfDiffuse"), self.node("ShaderNodeEmission")
        code = self.node("ShaderNodeCombineColor")
        self.feed(code.inputs[1], group)
        self.feed(code.inputs[2], kind)
        self.feed(diffuse.inputs[0], self.mix(service, base, (0.0, 0.0, 0.0)))
        self.feed(emit.inputs[0], self.mix(service, light, code.outputs[0]))
        add, out = self.node("ShaderNodeAddShader"), self.node("ShaderNodeOutputMaterial")
        self.nt.links.new(diffuse.outputs[0], add.inputs[0])
        self.nt.links.new(emit.outputs[0], add.inputs[1])
        self.nt.links.new(add.outputs[0], out.inputs[0])
        return self.mat


def facade():
    n = Net(NAMES[FACADE])
    uv = n.node("ShaderNodeSeparateXYZ")
    n.feed(uv.inputs[0], n.node("ShaderNodeUVMap", uv_map="wall").outputs[0])
    size = n.m("ADD", n.m("FLOOR", n.attr("city_coarse", "VIEW_LAYER")["Fac"]), 1.0)
    u, v = n.m("DIVIDE", uv.outputs[0], size), n.m("DIVIDE", uv.outputs[1], size)
    cu, cv = n.m("FLOOR", u), n.m("FLOOR", v)
    tone, win = n.attr("tone"), n.attr("win")
    share, warm, gap_u = n.split(win["Color"])[:3]
    pane = n.m("MULTIPLY",
               n.m("LESS_THAN", n.m("ABSOLUTE", n.m("SUBTRACT", n.m("FRACT", u), 0.5)), n.m("MULTIPLY", gap_u, 0.501)),
               n.m("LESS_THAN", n.m("ABSOLUTE", n.m("SUBTRACT", n.m("FRACT", v), 0.5)),
                   n.m("MULTIPLY", win["Alpha"], 0.501)))
    rnd = n.random()
    seed = n.m("MULTIPLY", rnd, 1000.0)
    a, a3 = n.noise(cu, cv, seed)
    b, b3 = n.noise(cu, cv, n.m("ADD", seed, 17.3))
    # В офисах свет ложится этажами: где-то засиделся целый этаж, где-то темно.
    level = n.noise(0.0, cv, n.m("ADD", seed, 41.7))[0]
    by_floor = n.m("MULTIPLY_ADD", n.m("POWER", level, 2.0), 2.6, 0.13)
    share = n.m("MULTIPLY", share, n.m("ADD", n.m("MULTIPLY", tone["Alpha"], n.m("SUBTRACT", by_floor, 1.0)), 1.0))
    # Соседние окна чаще горят вместе — одна контора или квартира; без этого фасад рябит, как конфетти.
    near = n.noise(n.m("FLOOR", n.m("DIVIDE", cu, 4.0)), cv, n.m("ADD", seed, 63.2))[0]
    share = n.m("MULTIPLY", share, n.m("MULTIPLY_ADD", n.m("POWER", near, 2.0), 2.4, 0.2))
    share = n.m("MULTIPLY", share, n.m("ADD", n.attr("city_lit", "VIEW_LAYER")["Fac"], 1.0))
    lit = n.m("LESS_THAN", a, share)
    # Окно из мерцающей доли переключается в свой момент и возвращается: последний кадр цикла сходится с первым.
    since = n.m("FRACT", n.m("ADD", n.m("SUBTRACT", n.clock(), b3[1]), 1.0))
    turned = n.m("MULTIPLY", n.m("LESS_THAN", b, FLICKER),
                 n.m("LESS_THAN", since, n.m("MULTIPLY_ADD", b3[2], 0.5, 0.15)))
    lit = n.m("ABSOLUTE", n.m("SUBTRACT", lit, turned))
    block = n.noise(n.m("FLOOR", n.m("DIVIDE", cv, float(FLOORS_AT_ONCE))), 0.0, n.m("ADD", seed, 77.1))[0]
    power = n.m("MULTIPLY", n.m("MULTIPLY", n.m("MULTIPLY", lit, pane), n.alive(block)),
                n.m("MULTIPLY", n.m("MULTIPLY_ADD", a3[1], 0.75, 0.25), WINDOW_POWER))
    color = n.mix(n.m("LESS_THAN", a3[2], warm), COOL, WARM)
    color = n.mix(n.m("LESS_THAN", a3[0], 0.02), color, ODD)
    shade = n.scale(tone["Color"], n.m("MULTIPLY_ADD", rnd, 0.35, 0.82))
    # Группа — три окна этажа рядом; номер 1…255 случайный, соседние группы почти всегда разные.
    group = n.noise(n.m("FLOOR", n.m("DIVIDE", cu, 3.0)), cv, n.m("ADD", seed, 5.9))[0]
    group = n.m("DIVIDE", n.m("ADD", n.m("FLOOR", n.m("MULTIPLY", group, 254.99)), 1.0), 255.0)
    return n.finish(n.mix(n.m("MULTIPLY", pane, 0.8), shade, GLASS), n.scale(color, power),
                    n.m("MULTIPLY", pane, KIND["window"]), n.m("MULTIPLY", pane, group))


def solid():
    n = Net(NAMES[SOLID])
    return n.finish(n.scale(n.attr("tone")["Color"], n.m("MULTIPLY_ADD", n.random(), 0.35, 0.82)), (0.0, 0.0, 0.0))


def glow():
    n = Net(NAMES[GLOW])
    tone = n.attr("tone")
    power = n.m("MULTIPLY", n.m("MULTIPLY", tone["Alpha"], GLOW_POWER), n.alive(n.random()))
    return n.finish(n.scale(tone["Color"], 0.2), n.scale(tone["Color"], power))


def beacon():
    n = Net(NAMES[BEACON])
    wave = n.m("SINE", n.m("MULTIPLY", n.m("ADD", n.m("MULTIPLY", n.clock(), float(BLINKS)), n.random()), 6.283185))
    pulse = n.m("MULTIPLY_ADD", n.m("POWER", n.m("MULTIPLY_ADD", wave, 0.5, 0.5), 2.0), 0.9, 0.1)
    power = n.m("MULTIPLY", n.m("MULTIPLY", pulse, BEACON_POWER), n.alive(n.random()))
    return n.finish((0.2, 0.01, 0.01), n.scale((1.0, 0.07, 0.04), power), KIND["beacon"])


def ad(image):
    n = Net(NAMES[AD])
    uv = n.node("ShaderNodeSeparateXYZ")
    n.feed(uv.inputs[0], n.node("ShaderNodeUVMap", uv_map="wall").outputs[0])
    # tone.r — ширина клетки атласа; 0 у вывесок: их картинка постоянная.
    step, rnd = n.attr("tone")["Color"], n.random()
    step = n.split(step)[0]
    second = n.m("GREATER_THAN", n.m("FRACT", n.m("ADD", n.clock(), rnd)), 0.5)
    pick = n.m("ADD", n.m("FLOOR", n.m("MULTIPLY", n.m("FRACT", n.m("MULTIPLY", rnd, 37.0)), 8.0)), second)
    vec = n.node("ShaderNodeCombineXYZ")
    n.feed(vec.inputs[0], n.m("FRACT", n.m("MULTIPLY_ADD", pick, step, uv.outputs[0])))
    n.feed(vec.inputs[1], uv.outputs[1])
    tex = n.node("ShaderNodeTexImage", image=image)
    n.feed(tex.inputs[0], vec.outputs[0])
    power = n.m("MULTIPLY", AD_POWER, n.alive(n.random()))
    return n.finish((0.02, 0.02, 0.03), n.scale(tex.outputs[0], power), KIND["ad"])


def make(ads_png):
    image = bpy.data.images.load(str(ads_png), check_existing=True)
    image.pack()
    return [facade(), solid(), glow(), beacon(), ad(image)]
