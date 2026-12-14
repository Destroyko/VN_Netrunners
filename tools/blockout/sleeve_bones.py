"""Кости раструбов: широкий рукав у запястья укладывается в позе руками.

Одежда VRoid без физики: в позе раструб рукава висит, как в стойке, — уходит в тело или торчит в воздух. На каждое
предплечье ставится кость J_Sleeve_<L|R> (от локтя к запястью, дочерняя предплечью). Ткань рукава плавно
переходит на неё: у локтя ткань идёт за предплечьем, к краю — за костью раструба. Поворот кости в позе
(Pose Mode) кладёт раструб, как он лёг бы в жизни; поворот пишется в файл позы вместе с остальными костями.
Кость ставится при сборке персонажа (character.place) до позы; в покое её поворот нулевой — без правки
раструб висит, как раньше.
"""
import bpy

SIDES = ("L", "R")
NAME = "J_Sleeve_{}"
# доля веса предплечья, которая переходит на кость раструба, растёт вдоль предплечья: 0 до START, 1 после END
# (доли длины от локтя к запястью); вес кисти на ткани переходит целиком — край рукава не крутится с кистью
START, END = 0.2, 0.85


def bone_name(side):
    return NAME.format(side)


def add(arm, meshes):
    """Поставить кости раструбов на скелет arm и перевесить на них ткань рукавов в meshes (в покое)."""
    if all(bone_name(s) in arm.data.bones for s in SIDES):
        return
    view = bpy.context.view_layer
    prev = view.objects.active
    view.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    ebs = arm.data.edit_bones
    for s in SIDES:
        fore = ebs[f"J_Bip_{s}_LowerArm"]
        b = ebs.new(bone_name(s))
        b.head, b.tail, b.roll = fore.head.copy(), fore.tail.copy(), fore.roll
        b.parent = fore
        b.use_deform = True
    bpy.ops.object.mode_set(mode="OBJECT")
    view.objects.active = prev
    for s in SIDES:
        bone = arm.data.bones[bone_name(s)]
        head = arm.matrix_world @ bone.head_local
        axis = arm.matrix_world @ bone.tail_local - head
        for ob in meshes:
            _weigh(ob, s, head, axis)


def _weigh(ob, side, head, axis):
    me = ob.data
    cloth = {i for i, m in enumerate(me.materials) if m and "CLOTH" in m.name}
    fore, hand = ob.vertex_groups.get(f"J_Bip_{side}_LowerArm"), ob.vertex_groups.get(f"J_Bip_{side}_Hand")
    if not cloth or fore is None:
        return
    verts = {v for p in me.polygons if p.material_index in cloth for v in p.vertices}
    sleeve = ob.vertex_groups.get(bone_name(side)) or ob.vertex_groups.new(name=bone_name(side))
    mw, ll = ob.matrix_world, axis.length_squared
    for vi in verts:
        v = me.vertices[vi]
        w = {g.group: g.weight for g in v.groups}
        wf, wh = w.get(fore.index, 0.0), w.get(hand.index, 0.0) if hand else 0.0
        if wf + wh <= 0.0:
            continue
        t = (mw @ v.co - head).dot(axis) / ll
        k = min(max((t - START) / (END - START), 0.0), 1.0)
        k = k * k * (3 - 2 * k)
        sleeve.add([vi], wf * k + wh, "REPLACE")
        fore.add([vi], wf * (1 - k), "REPLACE")
        if hand and wh:
            hand.remove([vi])
