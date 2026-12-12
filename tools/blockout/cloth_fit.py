"""Одежда VRoid в позе: ткань не проходит сквозь тело, широкий рукав висит под своим весом.

В VRoid одежду держит физика, в Blender её нет: при сильном сгибе ткань остаётся внутри ноги, а рукав при
поднятой руке висит трубой. Модификатор узлов «cloth_fit» сразу после скелета чинит это в любой позе:
  1. рукав (вершины ткани с весом кости плеча) сужается к коже на долю Sleeve tight, а остаток зазора
     уходит вниз — как свободное кольцо
     на горизонтальной палке: верх ложится на руку, низ провисает. У плечевого шва вес плеча меньше —
     там рукав почти не двигается;
  2. всё, что после этого оказалось внутри кожи неглубоко (до Depth) или ближе Gap, выносится на
     поверхность; глубже — нога прошла сквозь штанину, ткань там закрыта телом и остаётся внутри.
Одна сетка VRoid хранит кожу и одежду материалами, поэтому кожа отделяется по слотам материала SKIN.
Оболочка контура получает тот же модификатор — иначе в поправленных местах контур просвечивает сквозь ткань.
"""
import bpy

NAME = "cloth_fit"


def _group(skin, cloth):
    ng = bpy.data.node_groups.new(NAME, "GeometryNodeTree")
    ng.interface.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    ng.interface.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    for nm, val in (("Gap", 0.003), ("Reach", 0.04), ("Depth", 0.008), ("Sleeve tight", 0.5), ("Sleeve drop", 1.0), ("Sleeve max", 0.06)):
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
        a = n("GeometryNodeInputNamedAttribute", data_type="FLOAT"); a.inputs["Name"].default_value = f"J_Bip_{side}_UpperArm"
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
    need = m("MULTIPLY", m("MULTIPLY", m("MAXIMUM", m("SUBTRACT", gi.outputs["Gap"], g2), 0.0), m("LESS_THAN", dist2, gi.outputs["Reach"])), shallow)
    s2 = n("GeometryNodeSetPosition"); L.new(s1.outputs[0], s2.inputs["Geometry"])
    L.new(cloth_sel(), s2.inputs["Selection"]); L.new(vm("SCALE", nor2, need), s2.inputs["Offset"])
    L.new(s2.outputs[0], go.inputs[0])
    return ng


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
    key = f"{NAME}:{skin}:{cloth}"
    ng = bpy.data.node_groups.get(key) or _group(skin, cloth)
    ng.name = key
    mod.node_group = ng
    arm_i = next((i for i, md in enumerate(body.modifiers) if md.type == "ARMATURE"), 0)
    while body.modifiers.find(NAME) > arm_i + 1:
        body.modifiers.move(body.modifiers.find(NAME), body.modifiers.find(NAME) - 1)
    return mod
