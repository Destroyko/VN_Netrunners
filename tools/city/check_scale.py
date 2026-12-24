"""Проверка масштаба города: высоты домов против данных и размер моделей, поставленных в сцену.

Запуск:  blender -b <city_scene.blend> -P tools/city/check_scale.py

Смотрит дома меню (`houses`): верх каждого дома должен совпадать с высотой из данных, этаж — укладываться в FLOOR.
У отдельных моделей (city_*) масштаб обязан быть 1: растянутая модель — это этажи и окна другого размера.
Код выхода 1, если есть нарушители.
"""
import gzip
import json
import math
import sys
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).parent
sys.path.insert(0, str(HERE))
from city_look import CELL_H  # noqa: E402

FLOOR = (2.4, 5.5)      # разумная высота этажа, метры; у домов ниже двух этажей не проверяем
SLACK = 0.3             # допуск на округление координат, метры


def main():
    with gzip.open(HERE / "city.json.gz", "rt", encoding="utf-8") as f:
        city = json.load(f)
    mesh = bpy.data.objects["houses"].data
    co = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", co)
    # Над вершиной контура должны быть низ стены (земля минус 8 м) и верх на высоте из данных. У соседних домов вершины
    # общие, поэтому храним все высоты над точкой.
    xy = np.round(co.reshape(-1, 3), 1)
    first = {}
    for x, y, z in xy.tolist():
        key = (round(x, 1), round(y, 1))
        first.setdefault(key, set()).add(round(z, 1))
    bad, checked, floors = [], 0, []
    center = next(i for i, d in enumerate(json.loads((HERE / "districts.json").read_text(encoding="utf-8"))["districts"])
                  if d["id"] == "center")
    for n, b in enumerate(city["buildings"]):
        if b["d"] == center:
            checked += 1
            obj = bpy.data.objects.get(f"city_b_{n}")
            # Шпили и надстройки поднимаются над крышей, но не больше чем на треть дома; ниже данных дом быть не может.
            top = max((v.co.z for v in obj.data.vertices), default=0) if obj else 0
            if not b["h"] - 1.5 <= top <= b["h"] * 1.35 + 8:
                bad.append((n, "центр, высота в данных", b["h"], "у модели", round(top, 1)))
            elif b["h"] > 7 and obj["city_floors"] and not FLOOR[0] <= obj["city_floor_h"] <= FLOOR[1]:
                bad.append((n, "центр, этаж", round(obj["city_floor_h"], 1)))
            continue
        near = bpy.data.objects.get(f"front_{n}")
        if near:
            # Дом ближнего берега: карниз на высоте из данных, выше только крыша и труба. Гаражи ниже намеренно.
            checked += 1
            top, eaves = near["city_top"], near["city_eaves"]
            if eaves > b["h"] + SLACK or (eaves < b["h"] - SLACK and not near["city_shed"]) or top > eaves + 9:
                bad.append((n, "ближний берег, высота в данных", b["h"], "карниз", round(eaves, 1), "верх", round(top, 1)))
            elif not near["city_shed"] and not FLOOR[0] <= near["city_storey"] <= FLOOR[1]:
                bad.append((n, "ближний берег, этаж", round(near["city_storey"], 1)))
            continue
        ends = [first.get((round(-x, 1), round(y, 1))) for x, y in b["r"][0]]
        ends = [e for e in ends if e]
        if not ends or b["h"] >= 75:
            continue                    # у башен уступы: их верх не над контуром, проверяются глазами и моделью
        checked += 1
        gap = min(abs(top - low - 8 - b["h"]) for e in ends for low in e for top in e)
        if gap > SLACK:
            bad.append((n, "высота в данных", b["h"], "расхождение", round(gap, 1)))
        floor = b["h"] / max(1, round(b["h"] / CELL_H))
        floors.append(floor)
        if b["h"] > 7 and not FLOOR[0] <= floor <= FLOOR[1]:
            bad.append((n, b["h"], f"этаж {floor:.1f}"))
    models = [o for o in bpy.data.objects if o.name.startswith(("city_", "front_")) and not o.name.startswith("front_tree") and o.type == "MESH"]
    for o in models:
        if any(not math.isclose(v, 1, abs_tol=0.01) for v in o.matrix_world.to_scale()):
            bad.append((o.name, "масштаб", tuple(round(v, 2) for v in o.matrix_world.to_scale())))
    print(f"домов проверено {checked} из {len(city['buildings'])}, моделей {len(models)}, "
          f"этаж {min(floors):.1f}…{max(floors):.1f} м, нарушителей {len(bad)}")
    for row in bad[:20]:
        print("  ", *row)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
