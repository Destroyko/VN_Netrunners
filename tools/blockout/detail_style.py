"""Свести предметы к одной детализации: подтянуть простые модели к соседям.

Отчёт `detail_report.py` показывает выбросы. Здесь — что с ними делать. Пока одно правило,
«подтянуть»: у ассета много жёстких рёбер (`hard` больше HARD_MAX), а у его сеток нет фаски —
каждой такой сетке ставятся
- `style_bevel` — фаска BEVEL_WIDTH в BEVEL_SEGMENTS сегмента по рёбрам острее BEVEL_ANGLE: на ребре
  появляется узкая полоса, которая ловит свет, как у моделей с фасками;
- `style_normals` — взвешенные нормали: плоские грани остаются плоскими, свет на фаске мягче.
Так собран холодильник кухни, его взяли образцом.

Перегруженное облегчает `decimate_heavy.py` (модификатор `decimate_auto`).

Всё — модификаторами: сетка не меняется, любой `style_*` можно выключить или поправить руками.
Повторный запуск снимает прошлые `style_*` и ставит заново.

    & "...blender.exe" -b assets\\_source\\blockout\\apartment_lit.blend ^
        --python tools\\blockout\\detail_style.py -- [--groups "Кухня · техника"] [--save]

Без `--save` только печатает, что поставил бы (сцена не сохраняется). В открытом Blender:
`import detail_style as D; D.apply(D.GROUPS)`, убрать — `D.clear(D.GROUPS)`.
"""

import math
import os
import sys

import bpy

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import detail_report as DR  # noqa: E402

GROUPS = DR.GROUPS
HARD_MAX = 6.0                    # выше — у ассета острые рёбра без фасок (см. detail_report)
DENS_MAX = 50.0                   # плотнее — острые рёбра это складки ткани и лепестки, не углы коробки
BEVEL_WIDTH = 0.004               # м, в мире: под масштаб объекта пересчитывается
BEVEL_SEGMENTS = 2
BEVEL_ANGLE = math.radians(40.0)
PREFIX = "style_"


def _has_bevel(ob):
    return any(m.type == "BEVEL" and not m.name.startswith(PREFIX) for m in ob.modifiers)


def soften(ob):
    """Фаска и взвешенные нормали на одну сетку."""
    scale = max(abs(s) for s in ob.matrix_world.to_scale()) or 1.0
    bev = ob.modifiers.new(PREFIX + "bevel", "BEVEL")
    bev.width = BEVEL_WIDTH / scale
    bev.segments = BEVEL_SEGMENTS
    bev.limit_method = "ANGLE"
    bev.angle_limit = BEVEL_ANGLE
    bev.use_clamp_overlap = True
    bev.harden_normals = False
    wn = ob.modifiers.new(PREFIX + "normals", "WEIGHTED_NORMAL")
    wn.keep_sharp = True


def clear(groups):
    for _g, _name, obs in DR.assets(groups):
        for ob in obs:
            for m in [m for m in ob.modifiers if m.name.startswith(PREFIX)]:
                ob.modifiers.remove(m)


def apply(groups, camera=""):
    """Поставить style_* выбросам. Возвращает список (ассет, что сделано)."""
    clear(groups)
    rows = DR.report(groups, camera)
    done = []
    found = {name: obs for _g, name, obs in DR.assets(groups)}
    for _g, name, m in rows:
        if m["hard"] <= HARD_MAX or m["dens"] > DENS_MAX:
            continue
        bare = [ob for ob in found[name] if not _has_bevel(ob)]
        if not bare or len(bare) < len(found[name]) / 2:
            continue                       # у ассета уже свои фаски: правит автор модели
        for ob in bare:
            soften(ob)
        done.append((name, "фаска и нормали: %d сеток" % len(bare)))
    for name, what in done:
        print("[style] %-42s %s" % (name[:42], what))
    return done


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    groups = argv[argv.index("--groups") + 1].split(",") if "--groups" in argv else GROUPS
    apply([g.strip() for g in groups], "frame_living_kitchen")
    if "--save" in argv:
        bpy.ops.wm.save_mainfile()
        print("[style] сохранено: %s" % bpy.data.filepath)


if __name__ == "__main__":
    main()
