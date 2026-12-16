"""Поза из Blender обратно в файл позы: после ручной доводки в Pose Mode (sprites.blend, кадры сцен).

Запуск в открытом Blender (консоль Python или MCP):
    import sys; sys.path.append(r"C:/PROJECTS/VN-netrunners/tools/blockout")
    import pose_capture; pose_capture.write("jane_sprite_cross")

Пишется раздел bones: все кости с поворотом или сдвигом (остальные в покое — так их ставит
character.apply_bones). Шапка файла (about, model, place, вещи) не меняется. Глаза (J_Adj_*_FaceEye) берутся
из файла: сборка спрайта ставит их сама по взгляду эмоции, в сцене они уже не позы.
Формат прежний — одна кость на строку, чтобы в истории была видна правка, а не переформатирование.
"""
import json
import os
import re

import bpy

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


def write(pose_name, arm=None):
    arm = arm or next(o for o in bpy.data.objects if o.type == "ARMATURE")
    path = os.path.join(POSES_DIR, pose_name + ".json")
    with open(path, encoding="utf-8", newline="") as f:
        text = f.read()
    old = json.loads(text)["bones"]
    new = bones_of(arm)
    for k in KEEP:
        if k in old:
            new[k] = old[k]
        else:
            new.pop(k, None)
    lines = [f'    {json.dumps(n)}: {json.dumps(b)}' for n, b in new.items()]
    body = '"bones": {\n' + ",\n".join(lines) + "\n  }\n}\n"
    i = text.index('"bones": {')
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(text[:i] + body)
    changed = sorted(n for n in set(old) | set(new) if old.get(n) != new.get(n))
    return {"file": path, "bones": len(new), "changed": changed}
