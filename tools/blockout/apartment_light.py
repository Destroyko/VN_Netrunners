"""Свет всей квартиры по фазам суток — один переключатель (03.12.2026).

Раньше свет собирал скрипт своей комнаты и гасил всё остальное: в кадре гостиной не горел коридор, в
кадре коридора — комнаты за открытыми дверями. Теперь каждый скрипт кадра отдаёт только свои
источники (`room_lights`), а этот модуль включает их по фазе одним тумблером (разработчик). С 04.12.2026
в кадре горит только своя комната, у кухни и гостиной ещё коридор (`VISIBLE`): свет всей квартиры
сразу нагружал буфер теней, а лампа без тени светит сквозь стены.

Общее для квартиры ставится здесь один раз: небо мира, вид из окон (`room_exterior.apply_phase`),
фонари и луна (`street_light`), солнце. Отклик материалов на свет (`cel_shader.set_light_response`),
небо и солнце — настройка кадра, как экспозиция у камеры: они берутся из PHASES комнаты, которую
снимает кадр (`ROOMS`). У северной гостиной вечернее небо сиреневое и солнца нет, у южных комнат —
своё солнце; при съёмке одной комнаты остальные видны только через двери.

Фазы: day, evening, night (утро — свет дня, вид из окна утренний), off — убрать всё добавленное.

В открытом Blender — `room_light_gui.py` во вкладке «Скриптинг» или
    import apartment_light as A; A.gui("night")            # комната — по активной камере
    A.gui("evening", "frame_jane"); A.gui("off")
"""

import os
import sys

import bpy

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import bl_common as B  # noqa: E402
import cel_shader as C  # noqa: E402
import corridor_frames as K  # noqa: E402
import jane_frames as J  # noqa: E402
import living_frames as L  # noqa: E402
import matte_wallpaper as W  # noqa: E402
import room_exterior as X  # noqa: E402
import room_frames as R  # noqa: E402

# Комнаты: чьи источники включаются (все) и чья настройка кадра берётся (комната кадра). Коридор без
# окон: его кадр настроен как гостиная, откуда в него идёт дневной свет
ROOMS = {
    "hero": R,
    "jane": J,
    "living": L,
    "corridor": K,
}
LOOK = {"hero": R, "jane": J, "living": L, "corridor": L}
# Чей свет включается в кадре комнаты (04.12.2026, разработчик: свет всей квартиры сразу — откатить).
# Только своя комната; кухне и гостиной — ещё коридор: его свет виден через арку в ночных кадрах кухни
# (ради этого свет и объединяли 03.12). Весь свет квартиры сразу нагружал буфер теней EEVEE, а лампа
# без тени светит сквозь стены
VISIBLE = {
    "hero": ("hero",),
    "jane": ("jane",),
    "living": ("living", "corridor"),
    "corridor": ("corridor",),
}

# Камера -> комната кадра (для gui без явной комнаты)
CAMERA_ROOM = (
    ("frame_corridor", "corridor"),
    ("frame_living", "living"),
    ("frame_jane", "jane"),
    ("frame_main", "hero"),
    ("frame_pc", "hero"),
    ("rf_main", "hero"),
    ("rf_pc", "hero"),
)

HIDDEN = "_al_lights"                 # прежнее hide_render источников сцены: {имя: bool}


def clear():
    """Убрать всё, что добавлено, и вернуть источникам сцены прежнее состояние."""
    for mod in (K, L, J, R):          # R.clear последним: он удаляет rf_* и сбрасывает отклик
        mod.clear()
    sc = bpy.context.scene
    for name, hidden in dict(sc.get(HIDDEN, {})).items():
        ob = bpy.data.objects.get(name)
        if ob is not None:
            ob.hide_render = bool(hidden)
    if HIDDEN in sc:
        del sc[HIDDEN]


def build(phase, room="living", pc=True):
    """Свет фазы во всей квартире; настройка кадра — по комнате room."""
    sc = bpy.context.scene
    # состояние источников сцены — до clear(): скрипты кадров при уборке включают лампы ассетов
    orig = dict(sc[HIDDEN]) if HIDDEN in sc else {o.name: o.hide_render for o in bpy.data.objects if o.type == "LIGHT"}
    clear()
    light_phase = "day" if phase == "morning" else phase
    ph = LOOK[room].PHASES[light_phase]
    w = sc.world or bpy.data.worlds.new("World")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    color, strength = ph["sky"]
    bg.inputs["Color"].default_value = (*color, 1.0)
    bg.inputs["Strength"].default_value = strength
    # источники сцены (ассетов) гасим: свет собирают комнаты, свои лампы ассетов включают сами
    sc[HIDDEN] = orig
    for o in bpy.data.objects:
        if o.type == "LIGHT":
            o.hide_render = True
    X.apply_phase(phase)                             # вид из всех окон: юг и север
    X.street_light(light_phase)                      # фонари и луна — за южными окнами
    C.unify_light_groups()
    C.set_light_response(ph["floor"], ph["tint"], ph["shadow"], ph["night"], ph["grad"])
    W.apply()
    if ph.get("sun"):
        R.sun_light(ph["sun"])
    for name in VISIBLE[room]:
        ROOMS[name].room_lights(light_phase, pc)


def render_settings(samples=64):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.eevee.taa_render_samples = samples
    # Окно Blender считает сэмплы отдельно (по умолчанию 16): на тёмном пластике это крупное зерно
    sc.eevee.taa_samples = 128
    B.flat_color(sc)
    # Тени: при малом числе лучей слабо освещённые поверхности зернят, поэтому лучей и шагов больше
    sc.eevee.shadow_ray_count = 8
    sc.eevee.shadow_step_count = 24
    sc.eevee.shadow_resolution_scale = 2.0
    # Буфер теней — наибольший (по умолчанию 512 МБ): вечером и ночью в комнате героя его не хватало на
    # полном разрешении, лампы теряли тени и светили сквозь стены и жалюзи, каждый прогон по-разному
    # (04.12.2026). Лог рендера пишет «буфер теней заполнен» — после правок света проверять его
    sc.eevee.shadow_pool_size = "1024"
    # EEVEE обрезает свет там, где его сила падает ниже порога: граница видна кругом на стене
    sc.eevee.light_threshold = 0.00001


def setup(phase, room="living", samples=64, pc=True):
    """Настройки рендера и свет фазы. pc — компьютеры героя и Джейн включены."""
    render_settings(samples)
    R.set_pc(pc)
    build(phase, room, pc)


def room_of(camera):
    name = camera.name if camera is not None else ""
    for prefix, room in CAMERA_ROOM:
        if name.startswith(prefix):
            return room
    return "living"


def post(phase, camera):
    """Постобработка кадра (размытие улицы, виньетка, AO) — как у скрипта его комнаты."""
    room = room_of(camera)
    if room == "hero":
        view = "pc" if "pc" in camera.name else "main"
        R.post(R.PHASES["day" if phase == "morning" else phase].get("vignette", 0.0), view)
    elif room == "jane":
        J.post(phase)
    elif room == "corridor":
        K.post(phase)
    else:
        name = camera.name[len("frame_living_"):] if camera.name.startswith("frame_living_") else "kitchen"
        L.post(phase, name if name in L.CAMERAS else "kitchen")


def gui(phase="night", camera=None, pc="on"):
    """Один переключатель света в окне Blender: phase — day, evening, night, morning или off.
    camera — имя камеры кадра; без него берётся активная камера сцены, комната — по её имени."""
    sc = bpy.context.scene
    if phase == "off":
        clear()
        return
    cam = bpy.data.objects.get(camera) if camera else sc.camera
    if cam is not None:
        sc.camera = cam
    setup(phase, room_of(cam), samples=32, pc=(pc != "off"))
    post(phase, cam)
