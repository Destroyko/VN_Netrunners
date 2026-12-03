"""Кадры коридора со светом по фазам суток (03.12.2026).

Окон в коридоре нет. Днём его освещает то, что доходит из кухни-гостиной через арку; вечером и ночью
горят две потолочные лампы коридора: конусом вниз, плафон светится. Свет кухни-гостиной — тот же, что в
`living_frames.py` (через арку видна гостиная, и её свет падает в коридор), сюда добавляются только
лампы коридора. Сцену скрипт не сохраняет: всё созданное убирает `clear()`.

    & "...\\blender.exe" -b assets\\_source\\blockout\\apartment_lit.blend ^
        --python tools\\blockout\\corridor_frames.py -- --phase night

В открытом Blender: `import corridor_frames as K; K.gui("night", "entry")`, убрать свет — `K.gui("off")`.
Файлы: <папка>/corridor_<кадр>_<фаза>.png, кадры — entry и room.
"""

import os
import sys

import bpy

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import bl_common as B  # noqa: E402
import jane_frames as J  # noqa: E402
import living_frames as L  # noqa: E402
import room_frames as R  # noqa: E402

# Коридор: x 2,13…7,07, y 2,66…4,27, потолок 2,70. Камеры уже стоят в сцене: от входной двери к
# ванной (entry) и от ванной к входной двери (room)
CAMERAS = {
    "entry": {"camera": "frame_corridor_entry"},
    "room": {"camera": "frame_corridor_room"},
}

# Потолочные лампы коридора (низ рассеивателя z 2,645): слот 1 — рассеиватель. Свет — чуть ниже него,
# конусом вниз: лампа плоская и прижата к потолку, потолок от неё почти не светлеет
LAMPS = [
    {"object": "det_ceiling_lamp_2", "slot": 1, "light": (5.90, 3.45, 2.62)},
    {"object": "det_ceiling_lamp_2.001", "slot": 1, "light": (3.60, 3.45, 2.62)},
]
# плоский плафон светит почти на всю полусферу: при 150° верх стен под потолком выпадал из конуса и
# ночью оставался тёмной полосой вдоль потолка (разработчик)
LAMP_CONE = 175.0
LAMP_COLOR = (1.0, 0.76, 0.52)       # тёплая, чуть светлее подвеса в гостиной
# Вт каждой лампы по фазам; днём выключены — коридор освещает гостиная. Ночью при 35 Вт стены
# оставались почти такими же тёмными, как без ламп: лампа горела, а коридор не светлел
POWER = {"day": 0.0, "evening": 50.0, "night": 70.0}
# Отражённый от пола свет на потолок коридора: лампы светят вниз, и потолок вокруг горящей лампы
# оставался чёрным. Широкий источник у пола вверх освещает только потолок и плинтус (связь света,
# INCLUDE), доля от мощности ламп. Без плинтуса потолок светился, а потолочный плинтус по краям
# оставался тёмным (разработчик); при доле 0,5 потолок выходил светлее стен
CEILING = ("corridor_ceil", "l2_skirting_corr")
BOUNCE_COLL = "rf_corridor_bounce"
BOUNCE = 0.25


def ensure_camera(name):
    return bpy.data.objects[CAMERAS[name]["camera"]]


def clear():
    L.clear()                                         # rf_*, свет и тени гостиной
    c = bpy.data.collections.get(BOUNCE_COLL)
    if c is not None:
        bpy.data.collections.remove(c)
    for spec in LAMPS:
        ob = bpy.data.objects.get(spec["object"])
        if ob is not None:
            J.restore_slots(ob)


def build_light(phase):
    clear()
    L.build_light(phase)
    power = POWER[phase]
    if power <= 0.0:
        return
    for i, spec in enumerate(LAMPS):
        L._spot("rf_corridor_%d" % i, spec["light"], power, LAMP_COLOR, LAMP_CONE, 0.0)
        ob = bpy.data.objects.get(spec["object"])
        if ob is not None:
            L._hide_shadow((spec["object"],))         # плафон не гасит собственный свет
            J.swap_slot(ob, spec["slot"], J.glow_material("rf_corridor_glow", LAMP_COLOR, 0.8))
    receivers = [bpy.data.objects[n] for n in CEILING if n in bpy.data.objects]
    if receivers:
        inc = bpy.data.collections.new(BOUNCE_COLL)
        for ob in receivers:
            inc.objects.link(ob)
        for item in inc.collection_objects:
            item.light_linking.link_state = "INCLUDE"
        b = R.area("rf_corridor_bounce", (4.6, 3.45, 0.3), (4.6, 1.4), LAMP_COLOR, power * BOUNCE,
                   (0.0, 0.0, 1.0), specular=0.0)
        b.light_linking.receiver_collection = inc
        b.data.use_shadow = False


def setup(phase, samples=64):
    L.setup(phase, samples)                           # движок, утро = день со своим видом из окна
    light_phase = "day" if phase == "morning" else phase
    build_light(light_phase)
    if phase == "morning":
        L.X.apply_phase("morning")


def post(phase):
    R.post(L.PHASES["day" if phase == "morning" else phase].get("vignette", 0.0))


def gui(phase="night", name="entry"):
    """Свет в окне Blender через камеру коридора; phase="off" убирает всё, что добавлено."""
    if phase == "off":
        clear()
        return
    setup(phase, samples=32)
    bpy.context.scene.camera = ensure_camera(name)
    post(phase)


def main():
    a = B.args(R.extra)
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = (int(v) for v in a.res.split(","))
    root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    out = a.out if os.path.isabs(a.out) else os.path.join(root, a.out) if a.out else \
        os.path.join(root, "assets", "_source", "blockout", "renders", "corridor")
    os.makedirs(out, exist_ok=True)
    setup(a.phase, a.samples)
    post(a.phase)
    for name in CAMERAS:
        sc.camera = ensure_camera(name)
        path = os.path.join(out, "corridor_%s_%s.png" % (name, a.phase))
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
        if a.grain > 0.0:
            R.add_grain(path, a.grain)
        print("[corridor] %s" % path)
    clear()


if __name__ == "__main__":
    main()
