"""Поза из Blender обратно в файл позы: после ручной доводки в Pose Mode (sprites.blend, кадры сцен).

Запуск в открытом Blender (консоль Python или MCP):
    import sys; sys.path.append(r"C:/PROJECTS/VN-netrunners/tools/blockout")
    import pose_capture; pose_capture.write("jane_sprite_cross")

Пишется раздел bones: все кости с поворотом или сдвигом (остальные в покое — так их ставит
character.apply_bones). В шапке обновляются место персонажа (place.xy и высота z: скелет сдвинули целиком; look_at — по его
повороту) и вещи сцены из props, если их двигали; остальное (about, model)
не меняется. Вещь на персонаже (wear) — если её копию «<часть>.worn» подвинули, повернули или растянули,
сдвиг входит в матрицу вещи. Глаза (J_Adj_*_FaceEye) берутся
из файла: сборка спрайта ставит их сама по взгляду эмоции, в сцене они уже не позы.
Формат прежний — одна кость на строку, чтобы в истории была видна правка, а не переформатирование.
"""
import json
import math
import os
import re

import bpy
import mathutils

POSES_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "poses")
KEEP = ("J_Adj_L_FaceEye", "J_Adj_R_FaceEye")


def bones_of(arm):
    out = {}
    for pb in arm.pose.bones:
        q = pb.rotation_quaternion if pb.rotation_mode == "QUATERNION" else pb.matrix_basis.to_quaternion()
        q = [round(x, 5) + 0.0 for x in q]
        loc = [round(x, 5) + 0.0 for x in pb.location]
        moved = any(abs(x) > 1e-5 for x in loc)
        if q != [1.0, 0.0, 0.0, 0.0] or moved:
            out[pb.name] = {"q": q, **({"loc": loc} if moved else {})}
    return out


def write(pose_name, arm=None, eyes=False):
    """eyes — глаза выставлены руками: берутся из Blender, и поза помечается eyes_by_hand (сборка спрайта их не
    поворачивает сама, кроме эмоций со взглядом в сторону)."""
    arm = arm or next(o for o in bpy.data.objects if o.type == "ARMATURE")
    path = os.path.join(POSES_DIR, pose_name + ".json")
    with open(path, encoding="utf-8", newline="") as f:
        text = f.read()
    old = json.loads(text)["bones"]
    new = bones_of(arm)
    for k in KEEP:
        if eyes:
            continue
        if k in old:
            new[k] = old[k]
        else:
            new.pop(k, None)
    lines = [f'    {json.dumps(n)}: {json.dumps(b)}' for n, b in new.items()]
    body = '"bones": {\n' + ",\n".join(lines) + "\n  }\n}\n"
    text = text.replace("\r\n", "\n")          # строки ищутся по \n: с CRLF замена шапки промахивалась
    i = text.index('"bones": {')
    head, moved = _header(text[:i], json.loads(text), arm)
    if eyes and '"eyes_by_hand"' not in head:
        head = head.replace('\n  "place": ', '\n  "eyes_by_hand": true,\n  "place": ', 1)
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(head + body)
    changed = sorted(n for n in set(old) | set(new) if old.get(n) != new.get(n))
    return {"file": path, "bones": len(new), "changed": changed, "moved": moved}


def _line(head, key, indent, value):
    """Заменить в шапке строку `<indent>"key": {...}` новым значением (запятая в конце сохраняется)."""
    k = json.dumps(key, ensure_ascii=False)
    pat = re.compile("^" + indent + re.escape(k) + r": \{.*?\}(,?)$", re.M)
    if not pat.search(head):
        raise ValueError("нет строки %s в шапке позы" % k)
    return pat.sub(lambda m: indent + k + ": " + json.dumps(value, ensure_ascii=False) + m.group(1), head, count=1)


def _header(head, pose, arm):
    """Место персонажа и вещи сцены — как они стоят сейчас в Blender."""
    moved = []
    pl = dict(pose["place"])
    xy = [round(arm.location.x, 4) + 0.0, round(arm.location.y, 4) + 0.0]
    z = round(arm.location.z, 4) + 0.0
    if "look_at" in pl:
        # взгляд — точка на прежнем расстоянии по направлению -y скелета (так его ставит character.place)
        r = arm.rotation_euler.z
        dist = math.hypot(pl["look_at"][0] - pl["xy"][0], pl["look_at"][1] - pl["xy"][1])
        look = [round(xy[0] + math.sin(r) * dist, 4) + 0.0, round(xy[1] - math.cos(r) * dist, 4) + 0.0]
    else:
        look = None
    if (max(abs(a - b) for a, b in zip(xy, pl["xy"])) > 1e-4 or abs(z - pl.get("z", 0.0)) > 1e-4
            or (look and max(abs(a - b) for a, b in zip(look, pl["look_at"])) > 1e-3)):
        pl["xy"] = xy
        if look:
            pl["look_at"] = look
        if abs(z) > 1e-4:
            pl["z"] = z
        else:
            pl.pop("z", None)
        head = _line(head, "place", "  ", pl)
        moved.append("place")
    for name, tr in pose.get("props", {}).items():
        ob = bpy.data.objects.get(name)
        if ob is None:
            continue
        now = {"location": [round(v, 4) + 0.0 for v in ob.location],
               "rotation_euler": [round(v, 5) + 0.0 for v in ob.rotation_euler]}
        if any(abs(a - b) > 1e-4 for k in now for a, b in zip(now[k], tr[k])):
            head = _line(head, name, "    ", now)
            moved.append(name)
    for name, w in pose.get("wear", {}).items():
        found = _worn_offset(name, w, arm)
        if found is None:
            continue
        d, built = found
        # от матрицы, с которой копию собрали (character.wear пишет её в копию): повторная запись не прибавляет
        # сдвиг второй раз
        rel = mathutils.Matrix([built[i * 4:i * 4 + 4] for i in range(4)])
        m = d @ rel
        if all(abs(a - b) < 1e-5 for a, b in zip([m[i][j] for i in range(4) for j in range(4)], w["matrix"])):
            continue
        w = dict(w, matrix=[round(m[i][j], 6) + 0.0 for i in range(4) for j in range(4)])
        head = _line(head, name, "    ", w)
        moved.append(name)
    return head, moved


def _worn_offset(name, w, arm):
    """Насколько копию вещи на персонаже («<часть>.worn», character.wear) сдвинули от кости: матрица в осях
    кости и матрица, с которой копию собрали, или None. Копии одной вещи двигают вместе — берётся первая."""
    ob = bpy.data.objects.get(name)
    pb = arm.pose.bones.get(w["bone"])
    if ob is None or pb is None:
        return None
    for part in [ob] + list(ob.children_recursive):
        copy = bpy.data.objects.get(part.name + ".worn")
        if copy is not None:
            d = (arm.matrix_world @ pb.matrix).inverted() @ copy.matrix_world
            return d, list(copy.get("wear_matrix", w["matrix"]))
    return None
