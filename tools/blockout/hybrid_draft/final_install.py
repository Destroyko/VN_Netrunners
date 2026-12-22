"""Готовый кадр — в игру: картинка под именем фона, маски и координаты экрана в данных.

    python tools/blockout/hybrid_draft/final_install.py ПАПКА_FRAMES [ИМЯ …]    (без имён — всё, что готово)
    … --dry    — только сказать, что будет сделано

Зовёт final_batch.sh после каждого кадра. Повторный запуск ничего не портит. Комната героя встаёт целиком, все
восемь кадров одной камеры сразу: у новых кадров монитор стоит чуть иначе, а координаты экрана в данных одни на все.
"""

import filecmp
import json
import os
import shutil
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
BG = os.path.join(ROOT, "assets", "backgrounds")
RES = "res://assets/"
WARD_BLUR = 10      # первый кадр палаты: герой ещё не проснулся

# начало имени → папка фонов (первое совпадение)
FOLDERS = [("bg_ward", "intro"), ("bg_corridor_arrival", "intro"), ("bg_room_empty", "intro"), ("bg_corridor", "corridor"),
           ("bg_kitchen", "kitchen"), ("bg_living", "kitchen"), ("bg_roommate_room", "roommate_room"), ("bg_room", "room")]
# камера комнаты героя → локация, объект с экраном, углы экрана в новых кадрах (room_masks.py --screens)
SCREENS = {
    "main": ("loc_room", "to_desk", [[0.4348, 0.4562], [0.5428, 0.4513], [0.5454, 0.5565], [0.4372, 0.5661]]),
    "pc": ("loc_room_desk", "monitor", [[0.0629, 0.2861], [0.4382, 0.199], [0.4669, 0.5358], [0.1189, 0.7218]]),
}
# кадр с персонажем → локация и строка `background.with`; встаёт, когда готов и пустой кадр той же поры
WITH = {
    "bg_kitchen_morning_sitting": ("loc_kitchen", "bg_kitchen_morning", {
        "character": "roommate", "pose": "sitting", "image": RES + "backgrounds/kitchen/bg_kitchen_morning_sitting.png",
        "empty": RES + "backgrounds/kitchen/bg_kitchen_morning.png",
        "mask": RES + "masks/kitchen/loc_kitchen_chr_roommate_sitting.png"}),
    "bg_roommate_room_night_at_pc": ("loc_roommate_room", "bg_roommate_room_night", {
        "character": "roommate", "pose": "at_pc", "image": RES + "backgrounds/roommate_room/bg_roommate_room_night_at_pc.png",
        "empty": RES + "backgrounds/roommate_room/bg_roommate_room_night.png",
        "mask": RES + "masks/roommate_room/loc_roommate_room_chr_roommate_at_pc.png"}),
}


def target(name):
    return os.path.join(BG, next(f for start, f in FOLDERS if name.startswith(start)), name + ".png")


def one_line(value):
    return json.dumps(value, ensure_ascii=False)


def edit(location, change, dry):
    """Правка данных локации строкой, а не пересборкой JSON: переносы и заметки файла остаются как были."""
    path = os.path.join(ROOT, "data", "locations", location + ".json")
    with open(path, encoding="utf-8", newline="") as f:
        old = f.read()
    new = change(old, json.loads(old))
    if new == old:
        return
    json.loads(new)
    if not dry:
        with open(path, "w", encoding="utf-8", newline="") as f:
            f.write(new)
    print("данные: %s" % location)


def set_screen(object_id, quad):
    def change(text, data):
        cur = next(o for o in data["objects"] if o["id"] == object_id)["screen"]
        if cur == quad:
            return text
        assert text.count(one_line(cur)) == 1, object_id
        return text.replace(one_line(cur), one_line(quad))
    return change


def add_with(row):
    def change(text, data):
        bg = data["background"]
        if any(w["character"] == row["character"] and w["pose"] == row["pose"] for w in bg.get("with", [])):
            return text
        if bg.get("with"):
            last = '"%s"}' % bg["with"][-1]["mask"]
            assert text.count(last) == 1
            return text.replace(last, last + ",\n      " + one_line(row))
        anchor = '"image": "%s"' % bg["image"]
        assert text.count(anchor) == 1
        return text.replace(anchor, anchor + ', "with": [\n    %s\n  ]' % one_line(row))
    return change


def put(src, dst, dry):
    if os.path.exists(dst) and filecmp.cmp(src, dst, False):
        return
    if not dry:
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copyfile(src, dst)
    print("в игру: %s" % os.path.relpath(dst, ROOT).replace("\\", "/"))


def main():
    args = [a for a in sys.argv[1:] if a != "--dry"]
    dry = "--dry" in sys.argv
    frames = args[0]
    ready = {f[:-4] for f in os.listdir(frames) if f.endswith(".png")}
    for name in sorted(set(args[1:]) or ready):
        src = os.path.join(frames, name + ".png")
        camera = next((c for c in SCREENS if name.startswith("bg_room_%s_" % c)), "")
        if camera:
            group = ["bg_room_%s_%s_pc_%s" % (camera, t, p) for t in ("morning", "day", "evening", "night") for p in ("on", "off")]
            missing = [g for g in group if g not in ready]
            if missing:
                print("ждёт остальных кадров камеры %s: %d" % (camera, len(missing)))
                continue
            for g in group:
                put(os.path.join(frames, g + ".png"), target(g), dry)
            location, object_id, quad = SCREENS[camera]
            edit(location, set_screen(object_id, quad), dry)
            continue
        put(src, target(name), dry)
        if name == "bg_ward_wake_sharp" and not dry:
            from PIL import Image, ImageFilter
            Image.open(src).convert("RGB").filter(ImageFilter.GaussianBlur(WARD_BLUR)).save(target("bg_ward_wake"))
            print("в игру: bg_ward_wake (размыт)")
        for shot, (location, empty, row) in WITH.items():
            if name in (shot, empty) and shot in ready and empty in ready:
                edit(location, add_with(row), dry)


if __name__ == "__main__":
    main()
