"""Перенос позы на модель с другими пропорциями: кисть снова касается тела там же, где касалась.

Поза хранит повороты костей. После правки внешности (длина рук, ширина бёдер, грудь) те же повороты приводят
кисть в другое место: ладонь висит перед бедром или уходит в тело. Скрипт ставит обе модели в позу и для каждой
кисти, которая касалась тела или одежды (ладонь ближе CONTACT к поверхности), запоминает касание по старой модели:
  - кость-якорь — ближайшая к ладони кость тела или другой руки;
  - точку поверхности под ладонью и отступ ладони от неё — в осях якоря;
  - поворот кисти — относительно якоря, локоть — относительно груди.
На новой модели точка якоря проецируется на её поверхность, ладонь ставится с тем же отступом, а плечо и
предплечье доводятся аналитически (два звена): каждое поворачивается кратчайшим поворотом из своего прежнего
направления в новое — без IK-ограничений, поэтому кручение руки сохраняется (IK поверх согнутой руки его срывал).
Кисть получает прежний поворот относительно якоря; пальцы, корпус, голова и свободная рука не меняются.

    blender -b --factory-startup --python tools/blockout/pose_retarget.py -- --pose jane_sprite_calm \
        --old assets/_source/blockout/vroid/jane_v1/jane_home.vrm [--write]

Новая модель — текущий экспорт наряда позы (character.model). Без --write только отчёт: расстояние ладони до
поверхности на старой модели, на новой до правки и после, поворот запястья и кручение предплечья.
"""
import bpy
import json
import math
import os
import sys

import mathutils
from mathutils.bvhtree import BVHTree

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import character as CH  # noqa: E402

# ладонь ближе этого к поверхности (м) — касание; дальше — рука свободна, её не трогаем
CONTACT = 0.04
SIDES = ("L", "R")
ARM_PARTS = ("UpperArm", "LowerArm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little")
# кости, к которым может прикасаться кисть (своя рука исключается)
ANCHORS = ["J_Bip_C_Hips", "J_Bip_C_Spine", "J_Bip_C_Chest", "J_Bip_C_UpperChest", "J_Bip_C_Neck",
           "J_Bip_C_Head"] + [f"J_Bip_{s}_{b}" for s in SIDES for b in ("UpperLeg", "UpperArm", "LowerArm", "Hand")]


def _own(side, name):
    return f"_{side}_" in name and any(p in name for p in ARM_PARTS)


def load(path, bones):
    objs = CH.place(path, (0.0, 0.0), name=os.path.basename(path), shading="none", shadow=False, bones=bones)
    arm = next(o for o in objs if o.type == "ARMATURE")
    meshes = [o for o in objs if o.type == "MESH" and "Hair" not in o.name]
    return arm, meshes


def surface(meshes, side):
    """Поверхность тела и одежды без своей руки: BVH по позе."""
    dg = bpy.context.evaluated_depsgraph_get()
    verts, polys = [], []
    for o in meshes:
        e = o.evaluated_get(dg)
        me = e.to_mesh()
        names = {g.index: g.name for g in o.vertex_groups}
        own = set()
        if len(o.data.vertices) == len(me.vertices):
            for v in o.data.vertices:
                if v.groups:
                    g = max(v.groups, key=lambda g: g.weight)
                    if _own(side, names.get(g.group, "")):
                        own.add(v.index)
        base = len(verts)
        verts += [o.matrix_world @ v.co for v in me.vertices]
        polys += [[base + i for i in p.vertices] for p in me.polygons if not any(i in own for i in p.vertices)]
        e.to_mesh_clear()
    return BVHTree.FromPolygons(verts, polys)


def signed(bvh, p):
    """Расстояние до поверхности со знаком: минус — точка внутри (кисть ушла в тело)."""
    q, n, _i, d = bvh.find_nearest(p)
    return d if (p - q).dot(n) >= 0 else -d


def W(arm, name):
    return arm.matrix_world @ arm.pose.bones[name].matrix


def palm(arm, side):
    pb = arm.pose.bones
    return arm.matrix_world @ ((pb[f"J_Bip_{side}_Hand"].head + pb[f"J_Bip_{side}_Middle1"].head) / 2)


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-12)))
    return (a + ab * t - p).length


def anchor(arm, side, p):
    best = None
    for n in ANCHORS:
        if _own(side, n) or n not in arm.pose.bones:
            continue
        pb = arm.pose.bones[n]
        d = seg_dist(p, arm.matrix_world @ pb.head, arm.matrix_world @ pb.tail)
        if best is None or d < best[0]:
            best = (d, n)
    return best[1]


def contact(arm, meshes, side):
    """Касание кисти на модели в позе или None."""
    p = palm(arm, side)
    q, n, _i, d = surface(meshes, side).find_nearest(p)
    if q is None or d > CONTACT:
        return None
    a = anchor(arm, side, p)
    A = W(arm, a)
    C = W(arm, "J_Bip_C_UpperChest")
    rot_a = A.to_quaternion()
    return {
        "anchor": a,
        "q": A.inverted() @ q,                         # точка поверхности в осях якоря
        "off": rot_a.inverted() @ (p - q),             # отступ ладони от поверхности
        "hand": rot_a.inverted() @ W(arm, f"J_Bip_{side}_Hand").to_quaternion(),
        "elbow": C.inverted() @ (arm.matrix_world @ arm.pose.bones[f"J_Bip_{side}_LowerArm"].head),
        "dist": signed(surface(meshes, side), p),
    }


def _rotate_bone(arm, name, pivot_world, rot):
    """Повернуть кость в позе вокруг точки (мир) на кватернион (мир)."""
    pb = arm.pose.bones[name]
    mw = arm.matrix_world
    inv = mw.inverted()
    piv = inv @ pivot_world
    r = (inv.to_3x3() @ rot.to_matrix() @ mw.to_3x3()).to_4x4()
    pb.matrix = mathutils.Matrix.Translation(piv) @ r @ mathutils.Matrix.Translation(-piv) @ pb.matrix
    bpy.context.view_layer.update()


def solve(arm, meshes, side, c):
    """Довести руку side новой модели до касания c."""
    pb = arm.pose.bones
    mw = arm.matrix_world
    A = W(arm, c["anchor"])
    rot_a = A.to_quaternion()
    guess = A @ c["q"]
    q, _n, _i, _d = surface(meshes, side).find_nearest(guess)
    q = q if q is not None else guess
    p_new = q + rot_a @ c["off"]
    hand_rot = rot_a @ c["hand"]
    # запястье: ладонь в осях кисти этой модели
    H = W(arm, f"J_Bip_{side}_Hand")
    v_h = H.inverted() @ palm(arm, side)
    w = p_new - (hand_rot.to_matrix() @ v_h)
    s = mw @ pb[f"J_Bip_{side}_UpperArm"].head
    e0 = mw @ pb[f"J_Bip_{side}_LowerArm"].head
    h0 = mw @ pb[f"J_Bip_{side}_Hand"].head
    l1, l2 = (e0 - s).length, (h0 - e0).length
    d = min((w - s).length, (l1 + l2) * 0.999)
    u = (w - s).normalized()
    pole = W(arm, "J_Bip_C_UpperChest") @ c["elbow"]
    v = (pole - s) - u * (pole - s).dot(u)
    v = v.normalized() if v.length > 1e-6 else (e0 - s - u * (e0 - s).dot(u)).normalized()
    a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
    e = s + u * a + v * math.sqrt(max(l1 * l1 - a * a, 0.0))
    w = s + u * d
    _rotate_bone(arm, f"J_Bip_{side}_UpperArm", s, (e0 - s).rotation_difference(e - s))
    e1 = mw @ pb[f"J_Bip_{side}_LowerArm"].head
    h1 = mw @ pb[f"J_Bip_{side}_Hand"].head
    _rotate_bone(arm, f"J_Bip_{side}_LowerArm", e1, (h1 - e1).rotation_difference(w - e1))
    hb = pb[f"J_Bip_{side}_Hand"]
    loc = hb.matrix.translation.copy()
    m = (mw.inverted().to_3x3() @ hand_rot.to_matrix()).to_4x4()
    m.translation = loc
    hb.matrix = m
    bpy.context.view_layer.update()
    return (palm(arm, side) - p_new).length


def twist(q, axis=mathutils.Vector((0, 1, 0))):
    """Кручение кватерниона вокруг оси кости (Y), градусы."""
    p = mathutils.Vector((q.x, q.y, q.z)).project(axis)
    t = mathutils.Quaternion((q.w, p.x, p.y, p.z)).normalized()
    ang = 2 * math.degrees(math.atan2(mathutils.Vector((t.x, t.y, t.z)).dot(axis), t.w))
    return (ang + 180) % 360 - 180


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument("--pose", required=True)
    ap.add_argument("--old", required=True, help="модель, под которую поза ставилась")
    ap.add_argument("--write", action="store_true")
    a = ap.parse_args(argv)
    path = os.path.join(CH.POSES_DIR, a.pose + ".json")
    with open(path, encoding="utf-8") as f:
        pose = json.load(f)
    person, outfit = pose["model"]
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    old_arm, old_meshes = load(os.path.abspath(a.old), pose["bones"])
    contacts = {s: contact(old_arm, old_meshes, s) for s in SIDES}
    for o in old_meshes + [old_arm]:
        o.hide_set(True)
        o.hide_viewport = True
    new_arm, new_meshes = load(CH.model(person, outfit), pose["bones"])
    report = []
    # сначала рука, которая держится за тело, потом та, что держится за другую руку
    order = sorted(SIDES, key=lambda s: bool(contacts[s]) and "_UpperArm" in contacts[s]["anchor"]
                   or bool(contacts[s]) and "_LowerArm" in contacts[s]["anchor"])
    for side in order:
        c = contacts[side]
        if c is None:
            report.append(f"{side}: свободна, не трогаю")
            continue
        before = signed(surface(new_meshes, side), palm(new_arm, side))
        old_q = {n: new_arm.pose.bones[n].rotation_quaternion.copy() for n in
                 (f"J_Bip_{side}_UpperArm", f"J_Bip_{side}_LowerArm", f"J_Bip_{side}_Hand")}
        for _ in range(3):        # якорь может сам сдвинуться (рука за руку): пара повторов
            miss = solve(new_arm, new_meshes, side, c)
        after = signed(surface(new_meshes, side), palm(new_arm, side))
        la, ha = f"J_Bip_{side}_LowerArm", f"J_Bip_{side}_Hand"
        report.append(
            f"{side}: якорь {c['anchor']}; ладонь до поверхности: старая {c['dist'] * 100:.1f} см, "
            f"новая до правки {before * 100:.1f}, после {after * 100:.1f} (промах {miss * 100:.1f}); "
            f"кручение предплечья {twist(old_q[la]):.0f}° → {twist(new_arm.pose.bones[la].rotation_quaternion):.0f}°, "
            f"сгиб запястья {math.degrees(old_q[ha].angle):.0f}° → "
            f"{math.degrees(new_arm.pose.bones[ha].rotation_quaternion.angle):.0f}°")
        if a.write:
            for n in old_q:
                pose["bones"].setdefault(n, {})["q"] = [round(x, 5) for x in new_arm.pose.bones[n].rotation_quaternion]
    print("RETARGET", a.pose)
    for r in report:
        print("RETARGET", r)
    if a.write:
        # правка строк костей на месте: файл позы остаётся в своём виде, в истории видны только руки
        import re
        with open(path, encoding="utf-8", newline="") as f:
            text = f.read()
        for n, b in pose["bones"].items():
            q = json.dumps(b["q"])
            text, k = re.subn(r'("%s": \{"q": )\[[^\]]*\]' % re.escape(n), lambda m: m.group(1) + q, text)
            if not k:
                raise RuntimeError(f"нет строки кости {n} в {path}")
        with open(path, "w", encoding="utf-8", newline="") as f:
            f.write(text)


if __name__ == "__main__":
    main()
