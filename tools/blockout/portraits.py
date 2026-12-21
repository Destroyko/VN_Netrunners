"""Портреты Джейн для игры одной командой: все позы × эмоции, к каждой эмоции с полем talk — пара «говорит».

    blender -b --factory-startup --python-exit-code 1 -P tools/blockout/portraits.py -- --out <папка>
    … --pose jane_sprite_cross --emotion neutral soft      — часть набора

Имя файла — как ждёт игра (DialogueSprite): chr_roommate_<наряд>_<поза>_<эмоция>[_talk].png. Сцена собирается
один раз на позу (sprite_scene.build со складками sprite_cloth), ключ света и толщина контура — по первому кадру;
перед каждой эмоцией поза костей возвращается к исходной (иначе повороты головы взгляда в сторону накапливались бы).
Пишет в --out: в assets/portraits переносить после просмотра.
"""
import argparse
import json
import os
import sys

import bpy

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import character as CH  # noqa: E402
import cloth_shadow  # noqa: E402
import sprite_scene as SP  # noqa: E402

POSES = ["jane_sprite_cross", "jane_sprite_calm", "jane_sprite_hold",
         "jane_sprite_calm_outdoor", "jane_sprite_hold_outdoor"]
EMOTIONS = ["neutral", "smile", "serious", "look_away", "soft", "smirk", "doubt", "worried", "surprise"]


def file_name(pose, emotion, talk):
    p = SP.pose_data(pose)
    outfit = p["model"][1]
    short = pose.removeprefix("jane_sprite_").removesuffix("_outdoor")
    return f"chr_roommate_{outfit}_{short}_{emotion}{'_talk' if talk else ''}.png"


def snapshot(arm):
    return {b.name: (b.rotation_quaternion.copy(), b.location.copy(), b.rotation_euler.copy(), b.scale.copy())
            for b in arm.pose.bones}


def restore(arm, snap):
    for name, (q, loc, eul, sc) in snap.items():
        b = arm.pose.bones[name]
        b.rotation_quaternion, b.location, b.rotation_euler, b.scale = q, loc, eul, sc
    bpy.context.view_layer.update()


def run(pose, emotions, out):
    objs = SP.build("jane", "", pose)
    arm = next(o for o in objs if o.type == "ARMATURE")
    snap = snapshot(arm)
    with open(CH.EMOTIONS, encoding="utf-8") as f:
        data = json.load(f)
    first = True
    for e in emotions:
        for talk in ([False, True] if data[e].get("talk") else [False]):
            restore(arm, snap)
            SP.set_emotion(objs, pose, e, talk)
            path = os.path.join(out, file_name(pose, e, talk))
            print("PORTRAIT", path, flush=True)
            if first:
                SP.render(objs, path)     # ключ света, контур под камеру, тень края
                first = False
            else:
                # SP.render второй раз утолщал бы контур волос ещё раз; свет и контур уже выставлены
                bpy.context.scene.render.filepath = path
                bpy.ops.render.render(write_still=True)
                cloth_shadow.apply(objs, path)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--pose", nargs="+", default=POSES, choices=POSES)
    ap.add_argument("--emotion", nargs="+", default=EMOTIONS, choices=EMOTIONS)
    a = ap.parse_args(argv)
    os.makedirs(a.out, exist_ok=True)
    for pose in a.pose:
        run(pose, a.emotion, a.out)
    print("PORTRAITS DONE", flush=True)
