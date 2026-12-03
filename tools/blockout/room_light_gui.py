"""Свет всей квартиры в окне Blender: открыть во вкладке «Скриптинг» и нажать «Запустить скрипт» (Alt+P).

Один переключатель на время суток: включается свет во всех комнатах сразу (apartment_light.py).
Меняйте строки ниже и запускайте снова: свет и вид переключаются на месте.

    PHASE  — day, evening, night, morning или off (убрать свет, который добавил скрипт);
    CAMERA — камера кадра: frame_main, frame_pc (герой), frame_jane, frame_living_kitchen,
             frame_living_sofa, frame_corridor_entry, frame_corridor_room; "" — активная камера сцены. По камере
             выбирается настройка кадра (небо, отклик материалов, солнце) её комнаты;
    PC     — on или off: компьютеры героя и Джейн включены (экраны, их свет) или выключены.

Окно 3D переключается в режим Rendered (EEVEE), вид идёт через камеру кадра.
Двигать мебель и красить материалы можно и в этом режиме: рендер обновляется сам.
Сохраняя файл, поставьте PHASE = "off" и запустите ещё раз: иначе источники света rf_*
останутся в сцене. Порядок работы: docs/art/blender/light.md.
"""

import importlib
import sys

import bpy

PHASE = "night"
CAMERA = "frame_living_kitchen"
PC = "on"

TOOLS = r"C:\PROJECTS\VN-netrunners\tools\blockout"
if TOOLS not in sys.path:
    sys.path.append(TOOLS)

import room_frames  # noqa: E402
import jane_frames  # noqa: E402
import living_frames  # noqa: E402
import corridor_frames  # noqa: E402
import apartment_light  # noqa: E402

# правки скриптов подхватываются без перезапуска Blender; apartment_light — последним, он импортирует остальные
for mod in (room_frames, jane_frames, living_frames, corridor_frames, apartment_light):
    importlib.reload(mod)

apartment_light.gui(PHASE, CAMERA or None, PC)
for area in bpy.context.screen.areas:
    if area.type == "VIEW_3D":
        for sp in area.spaces:
            if sp.type == "VIEW_3D":
                sp.shading.type = "MATERIAL" if PHASE == "off" else "RENDERED"
                if PHASE != "off":
                    sp.region_3d.view_perspective = "CAMERA"
print("[свет] %s, камера: %s" % (PHASE, bpy.context.scene.camera.name if bpy.context.scene.camera else "-"))
