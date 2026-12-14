"""Одежда VRoid в позе: ткань не проходит сквозь тело, широкий рукав висит под своим весом.

В VRoid одежду держит физика, в Blender её нет: при сильном сгибе ткань остаётся внутри ноги, а рукав при
поднятой руке висит трубой. Модификатор узлов «cloth_fit» сразу после скелета чинит это в любой позе:
  1. рукав (вершины ткани с весом кости плеча) сужается к коже на долю Sleeve tight, а остаток зазора
     уходит вниз — как свободное кольцо
     на горизонтальной палке: верх ложится на руку, низ провисает. У плечевого шва вес плеча меньше —
     там рукав почти не двигается;
  2. всё, что после этого оказалось внутри кожи неглубоко (до Depth) или ближе 2·Gap, выносится в полосу
     Gap…2·Gap над кожей с сохранением порядка слоёв; глубже — нога прошла сквозь штанину, ткань там закрыта телом и остаётся внутри.
  3. слои одежды друг над другом (топ поверх пояса шорт): там, где нижний слой подходит к верхнему ближе
     Layer gap или выходит над ним, он утапливается под верхний. Порядок слоёв считается по модели в покое
     (layers): какой слой в среднем дальше от кожи там, где они рядом.
Раструб рукава у руки поперёк тела укладывается костью раструба в позе (sleeve_bones.py).

Одна сетка VRoid хранит кожу и одежду материалами, поэтому кожа отделяется по слотам материала SKIN.
Оболочка контура получает тот же модификатор — иначе в поправленных местах контур просвечивает сквозь ткань.
"""
import bpy

NAME = "cloth_fit"
# слои рядом: вершина одного слоя ближе этого к другому слою (м) — они лежат друг на друге
LAYER_NEAR = 0.006
# кости, чей вес делает ткань рукавом (сужение к коже и провисание)
SLEEVE_BONES = ("UpperArm",)


def _group(skin, cloth, layers=()):
    ng = bpy.data.node_groups.new(NAME, "GeometryNodeTree")
    ng.interface.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    ng.interface.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    for nm, val in (("Gap", 0.003), ("Reach", 0.04), ("Depth", 0.008), ("Sleeve tight", 0.5), ("Sleeve drop", 1.0), ("Sleeve max", 0.06), ("Layer gap", 0.0015), ("Layer reach", 0.003),):
        ng.interface.new_socket(nm, in_out="INPUT", socket_type="NodeSocketFloat").default_value = val
    N, L = ng.nodes, ng.links
    gi = N.new("NodeGroupInput"); go = N.new("NodeGroupOutput")

    def n(t, **kw):
        x = N.new(t)
        for k, v in kw.items():
            setattr(x, k, v)
        return x

    def link(v, sock):
        if isinstance(v, (int, float)):
            sock.default_value = v if sock.type != "VECTOR" else (v, v, v)
        else:
            L.new(v, sock)

    def m(op, a, b=None, clamp=False):
        x = n("ShaderNodeMath", operation=op, use_clamp=clamp)
        link(a, x.inputs[0])
        if b is not None:
            link(b, x.inputs[1])
        return x.outputs[0]

    def vm(op, a, b=None, out="Vector"):
        x = n("ShaderNodeVectorMath", operation=op)
        link(a, x.inputs[0])
        if b is not None:
            link(b, x.inputs[1] if op != "SCALE" else x.inputs["Scale"])
        return x.outputs[out]

    def idx_sel(indices):
        """Грани по номерам слотов материала: у оболочки контура в слотах объекта стоят другие материалы,
        а номера граней те же — поправка совпадает с моделью."""
        mi = n("GeometryNodeInputMaterialIndex").outputs[0]
        sel = None
        for i in indices:
            eq = n("FunctionNodeCompare", data_type="INT", operation="EQUAL")
            a, b = [x for x in eq.inputs if x.enabled][:2]
            L.new(mi, a); b.default_value = i
            if sel is None:
                sel = eq.outputs[0]
            else:
                b = n("FunctionNodeBooleanMath", operation="OR"); L.new(sel, b.inputs[0]); L.new(eq.outputs[0], b.inputs[1])
                sel = b.outputs[0]
        return sel

    def cloth_sel():
        return idx_sel(cloth)

    def nearest(geo):
        """Зазор до кожи вдоль её нормали, нормаль кожи и расстояние — для текущей позиции вершины."""
        sep = n("GeometryNodeSeparateGeometry", domain="FACE"); L.new(geo, sep.inputs["Geometry"]); L.new(idx_sel(skin), sep.inputs["Selection"])
        pos = n("GeometryNodeInputPosition").outputs[0]
        sp = n("GeometryNodeSampleNearestSurface", data_type="FLOAT_VECTOR"); L.new(sep.outputs["Selection"], sp.inputs["Mesh"]); L.new(pos, sp.inputs["Value"])
        sn = n("GeometryNodeSampleNearestSurface", data_type="FLOAT_VECTOR"); L.new(sep.outputs["Selection"], sn.inputs["Mesh"])
        L.new(n("GeometryNodeInputNormal").outputs[0], sn.inputs["Value"])
        nor = vm("NORMALIZE", sn.outputs["Value"])
        off = vm("SUBTRACT", pos, sp.outputs["Value"])
        return vm("DOT_PRODUCT", off, nor, out="Value"), nor, vm("LENGTH", off, out="Value")

    # 1. рукав провисает
    g, nor, dist = nearest(gi.outputs["Geometry"])
    w = None
    for side in ("L", "R"):
        for bone in SLEEVE_BONES:
            a = n("GeometryNodeInputNamedAttribute", data_type="FLOAT"); a.inputs["Name"].default_value = f"J_Bip_{side}_{bone}"
            w = a.outputs["Attribute"] if w is None else m("ADD", w, a.outputs["Attribute"], clamp=True)
    slack = m("MINIMUM", m("MAXIMUM", m("SUBTRACT", g, gi.outputs["Gap"]), 0.0), gi.outputs["Sleeve max"])
    drop = m("MULTIPLY", m("MULTIPLY", slack, w), gi.outputs["Sleeve drop"])
    down = n("ShaderNodeCombineXYZ"); L.new(m("MULTIPLY", drop, -1.0), down.inputs["Z"])
    # рукав у VRoid широкий: часть зазора убираем к коже, остаток уходит в провисание
    tight = vm("SCALE", nor, m("MULTIPLY", m("MULTIPLY", slack, w), m("MULTIPLY", gi.outputs["Sleeve tight"], -1.0)))
    off1 = vm("ADD", vm("SCALE", down.outputs[0], m("SUBTRACT", 1.0, gi.outputs["Sleeve tight"])), tight)
    s1 = n("GeometryNodeSetPosition"); L.new(gi.outputs["Geometry"], s1.inputs["Geometry"])
    L.new(cloth_sel(), s1.inputs["Selection"]); L.new(off1, s1.inputs["Offset"])

    # 2. ткань наружу из кожи
    g2, nor2, dist2 = nearest(s1.outputs[0])
    # глубоко ушедшую ткань не трогаем: там нога прошла сквозь штанину, ткань закрыта телом, а вынутая
    # наружу ложится на кожу чёрными клочьями
    shallow = m("GREATER_THAN", g2, m("MULTIPLY", gi.outputs["Depth"], -1.0))
    # зазор от -Depth до 2·Gap сжимается в полосу Gap…2·Gap с сохранением порядка: слои одежды друг над другом
    # (топ поверх пояса шорт) не прижимаются к одному расстоянию Gap — иначе они в одной плоскости и нижний
    # проступает пятнами сквозь верхний. Выше 2·Gap ткань не трогаем; на границе полосы сдвиг нулевой
    hi = m("MULTIPLY", gi.outputs["Gap"], 2.0)
    t = m("DIVIDE", m("ADD", g2, gi.outputs["Depth"]), m("ADD", hi, gi.outputs["Depth"]))
    want = m("ADD", gi.outputs["Gap"], m("MULTIPLY", t, gi.outputs["Gap"]))
    band = m("MULTIPLY", shallow, m("LESS_THAN", g2, hi))
    need = m("MULTIPLY", m("MULTIPLY", m("MAXIMUM", m("SUBTRACT", want, g2), 0.0), m("LESS_THAN", dist2, gi.outputs["Reach"])), band)
    s2 = n("GeometryNodeSetPosition"); L.new(s1.outputs[0], s2.inputs["Geometry"])
    L.new(cloth_sel(), s2.inputs["Selection"]); L.new(vm("SCALE", nor2, need), s2.inputs["Offset"])

    # 3. нижний слой под верхний
    geo = s2.outputs[0]
    for outer, inner in layers:
        _, nor3, _ = nearest(geo)
        sep = n("GeometryNodeSeparateGeometry", domain="FACE"); L.new(geo, sep.inputs["Geometry"]); L.new(idx_sel([outer]), sep.inputs["Selection"])
        sp = n("GeometryNodeSampleNearestSurface", data_type="FLOAT_VECTOR"); L.new(sep.outputs["Selection"], sp.inputs["Mesh"])
        L.new(n("GeometryNodeInputPosition").outputs[0], sp.inputs["Value"])
        off = vm("SUBTRACT", n("GeometryNodeInputPosition").outputs[0], sp.outputs["Value"])
        d = vm("DOT_PRODUCT", off, nor3, out="Value")                  # >0 — нижний слой снаружи верхнего
        close = m("LESS_THAN", vm("LENGTH", off, out="Value"), gi.outputs["Layer reach"])
        sink = m("MULTIPLY", m("MAXIMUM", m("ADD", d, gi.outputs["Layer gap"]), 0.0), close)
        s3 = n("GeometryNodeSetPosition"); L.new(geo, s3.inputs["Geometry"]); L.new(idx_sel([inner]), s3.inputs["Selection"])
        L.new(vm("SCALE", nor3, m("MULTIPLY", sink, -1.0)), s3.inputs["Offset"])
        geo = s3.outputs[0]

    L.new(geo, go.inputs[0])
    return ng


def layers(body, cloth, skin):
    """Пары слоёв (верхний, нижний) по сетке в покое: для вершин слоя A рядом со слоем B — знак смещения от B
    вдоль нормали кожи; если чаще наружу (медиана > 0), A лежит поверх B."""
    from mathutils.bvhtree import BVHTree
    import statistics
    me = body.data
    co = [v.co.copy() for v in me.vertices]

    def tree(slots):
        return BVHTree.FromPolygons(co, [list(p.vertices) for p in me.polygons if p.material_index in slots])
    sk = tree(skin)
    of = {}
    for p in me.polygons:
        for v in p.vertices:
            of.setdefault(p.material_index, set()).add(v)
    pairs = []
    for a in cloth:
        for b in cloth:
            if a >= b:
                continue
            tb = tree([b]); s = []
            for vi in of.get(a, ()):
                hit = tb.find_nearest(co[vi], LAYER_NEAR)
                k = sk.find_nearest(co[vi])
                if hit[0] is not None and k[0] is not None:
                    s.append((co[vi] - hit[0]).dot(k[1]))
            if len(s) >= 10:
                pairs.append((a, b) if statistics.median(s) > 0 else (b, a))
    return pairs


def apply(body, after=None):
    """Повесить cloth_fit на сетку персонажа сразу после модификатора скелета. Слоты ищутся по материалам
    сетки (у оболочки контура материалы объекта другие, у сетки — те же)."""
    names = [m.name if m else "" for m in body.data.materials]
    skin = [i for i, nm in enumerate(names) if "SKIN" in nm]
    cloth = [i for i, nm in enumerate(names) if "CLOTH" in nm]
    if not skin or not cloth:
        return None
    old = body.modifiers.get(NAME)
    if old:
        body.modifiers.remove(old)
    mod = body.modifiers.new(NAME, "NODES")
    lay = layers(body, cloth, skin)
    key = f"{NAME}:{skin}:{cloth}:{lay}"
    ng = bpy.data.node_groups.get(key) or _group(skin, cloth, lay)
    ng.name = key
    mod.node_group = ng
    arm_i = next((i for i, md in enumerate(body.modifiers) if md.type == "ARMATURE"), 0)
    while body.modifiers.find(NAME) > arm_i + 1:
        body.modifiers.move(body.modifiers.find(NAME), body.modifiers.find(NAME) - 1)
    return mod
