"""Камеры коридора для планировки 2 (30.11.2026) и уборка камер прежней планировки.

Два кадра коридора:
  frame_corridor_entry — от входной двери на запад: двери комнат героя и Джейн, арка в кухню-гостиную;
                         кадр при входе в квартиру с улицы (разработчик, 03.12.2026);
  frame_corridor_room  — от двери комнаты героя на восток: дверь Джейн, арка, входная дверь.

Камеры прежней планировки (кроме комнаты героя: frame_main, frame_pc) уходят в
`_ref_old_layout/old_cameras`, а не удаляются: по ним видно, какие кадры были задуманы.
Камеры ставятся только если их ещё нет — подобранный руками ракурс скрипт не сбивает.

Запуск в открытом Blender (MCP или Text Editor):
    exec(open(r"C:\\PROJECTS\\VN-netrunners\\tools\\blockout\\corridor_cameras.py", encoding="utf-8").read(), {"bpy": bpy})
"""

import bpy
import mathutils

# Коридор: x 2,16…6,94, y 2,66…4,24. Входная дверь в восточной стене, дверь героя x 2,3…3,19 в северной
CAMERAS = {
    "frame_corridor_entry": {"loc": (6.72, 3.55, 1.5), "target": (2.16, 3.4, 1.15), "lens": 18.0},
    "frame_corridor_room": {"loc": (2.45, 3.5, 1.5), "target": (6.94, 3.35, 1.15), "lens": 18.0},
}
KEEP = {"frame_main", "frame_pc"} | set(CAMERAS)


def ensure(name, spec, coll):
    ob = bpy.data.objects.get(name)
    if ob is not None:
        return ob
    cd = bpy.data.cameras.new(name)
    cd.lens = spec["lens"]
    cd.clip_start = 0.05
    ob = bpy.data.objects.new(name, cd)
    coll.objects.link(ob)
    ob.location = spec["loc"]
    tgt = mathutils.Vector(spec["target"])
    ob.rotation_euler = (tgt - ob.location).to_track_quat("-Z", "Y").to_euler()
    return ob


def main():
    cams = bpy.data.collections["cameras"]
    ref = bpy.data.collections["_ref_old_layout"]
    old = bpy.data.collections.get("old_cameras") or bpy.data.collections.new("old_cameras")
    if old.name not in ref.children:
        ref.children.link(old)
    moved = []
    for ob in list(cams.objects):
        if ob.type == "CAMERA" and ob.name not in KEEP:
            cams.objects.unlink(ob)
            old.objects.link(ob)
            moved.append(ob.name)
    made = [ensure(n, s, cams).name for n, s in CAMERAS.items()]
    print("[corridor_cameras] в old_cameras: %s; камеры коридора: %s" % (", ".join(moved), ", ".join(made)))


main()
