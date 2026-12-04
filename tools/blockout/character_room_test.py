"""Проба персонажа VRoid в комнате квартиры при разном свете (04.12.2026).

Палата светлая и ровная, в ней не видно, как модель ведёт себя вечером под лампой и ночью у монитора.
Скрипт ставит модель в общий кадр комнаты (героя или Джейн) и рендерит фазы суток. Сцена не сохраняется.

    & "...\blender.exe" -b assets\_source\blockout\apartment_lit.blend ^
        --python tools\blockout\character_room_test.py -- --vrm "путь.vrm" --res 960,540 --samples 32

Файлы: <папка>/ch_<комната>_<материалы>_<фаза>_pc_<on|off>.png.
"""

import os
import sys

import bpy

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import bl_common as B  # noqa: E402
import character as CH  # noqa: E402
import jane_frames as J  # noqa: E402
import room_frames as R  # noqa: E402

# Место модели по умолчанию. Комната Джейн: ковёр между кроватью и стулом — там, где она по расписанию
# вечером и ночью (кровать справа, стол с монитором слева)
SPOT = {"hero": (1.75, 5.75), "jane": (5.35, 6.2)}


def frame(room, phase):
    """Камера и постобработка кадра комнаты."""
    if room == "jane":
        cam = J.ensure_camera()
        J.post(phase)
        return cam
    cam = R.make_camera("main")
    R.post(R.PHASES[phase].get("vignette", 0.0), "main")
    return cam


def extra(p):
    p.add_argument("--vrm", required=True, help="модель VRoid (.vrm)")
    p.add_argument("--room", choices=["hero", "jane"], default="jane")
    p.add_argument("--at", default="", help="место модели: x,y (по умолчанию — SPOT комнаты)")
    p.add_argument("--shading", choices=["cel", "vrm"], default="cel")
    p.add_argument("--phases", default="day:on,evening:on,night:on",
                   help="фаза:пк через запятую")
    p.add_argument("--res", default="960,540")
    p.add_argument("--outline-px", type=float, default=CH.OUTLINE_PX, help="толщина контура, пиксели при 2560; 0 — без контура")
    p.add_argument("--samples", type=int, default=32)


def main():
    a = B.args(extra)
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = (int(v) for v in a.res.split(","))
    at = tuple(float(v) for v in a.at.split(",")) if a.at else SPOT[a.room]
    cam_loc = (J.CAMERAS if a.room == "jane" else R.CAMERAS)["main"]["loc"]
    objs = CH.place(B.resolve(a.vrm), at, look_at=cam_loc[:2], name="ch_test", shading=a.shading)
    out = B.resolve(a.out) if a.out else os.path.join(os.getcwd(), "ch_test")
    os.makedirs(out, exist_ok=True)
    for job in a.phases.split(","):
        phase, pc = job.split(":")
        import apartment_light as A
        A.setup(phase, a.room, a.samples, pc == "on")
        sc.camera = frame(a.room, phase)
        if a.shading == "cel":
            CH.outline_width(objs, sc.camera, a.outline_px)
            for o in objs:
                if CH.OUTLINE_MOD in getattr(o, "modifiers", ()):
                    o.modifiers[CH.OUTLINE_MOD].show_render = a.outline_px > 0
            print("[ch] ключ света %s: %.3f" % (phase, CH.measure_key(objs, os.path.join(out, "_key.exr"))))
        path = os.path.join(out, "ch_%s_%s_%s_pc_%s.png" % (a.room, a.shading, phase, pc))
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
        print("[ch] %s" % path)


if __name__ == "__main__":
    main()
