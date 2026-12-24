"""Пути машин для живого города в меню: assets/backgrounds/city/lanes.json (docs/tech/city-backdrop.md).

Запуск:  blender -b <city_scene.blend> -P tools/city/car_paths.py -- --out assets/backgrounds/city/lanes.json

Сцену только читает. Файл общий для заката и ночи: камера у них одна. Поменялись камера, дома или мосты — запустить снова.

Линий дорог в city.json.gz нет, но фонари записаны подряд вдоль каждой дороги, по очереди с двух сторон: середины между
соседними дают осевую. Оживлённая дорога — та, вдоль которой в данных стоят машины.
"""
import argparse
import gzip
import json
import math
import sys
import time
from collections import Counter
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).parent))
import relief as R  # noqa: E402
from render_layers import FRAME, LAYERS, SCREEN  # noqa: E402
from render_scene import VIEWS, camera  # noqa: E402

GAP = 62                # дальше соседнего фонаря — уже другая дорога
JOIN, TURN = 95, 0.75   # склеить куски дороги: расстояние и косинус поворота
STEP = {"near": 5, "river": 7, "towers": 9, "mid": 14, "far": 30}
HALF_ROAD = 3.2         # от осевой до середины своей полосы
REACH = 9000


def chains(rows):
    """Осевые линии дорог в координатах сцены (город отражён: x меняет знак)."""
    out, now = [], []
    for row in rows:
        spot = np.array([-row[0], row[1]])
        if now and np.hypot(*(spot - now[-1])) > GAP:
            out.append(now)
            now = []
        now.append(spot)
    out.append(now)
    lines = []
    for dots in out:
        if len(dots) < 3:
            continue
        mids = [(a + b) / 2 for a, b in zip(dots, dots[1:])]
        # Резкий излом — фонари перескочили на соседнюю улицу.
        line = [mids[0]]
        for spot in mids[1:]:
            if len(line) > 1 and cos(line[-1] - line[-2], spot - line[-1]) < 0.3:
                lines.append(line)
                line = []
            line.append(spot)
        lines.append(line)
    return [np.array(line) for line in lines if len(line) > 1]


def cos(a, b):
    return float(a @ b / (np.hypot(*a) * np.hypot(*b) + 1e-6))


def join(lines):
    """Куски одной дороги — одной линией, иначе машины появлялись бы на каждом перекрёстке."""
    lines = [line for line in lines]
    alive = np.ones(len(lines), bool)
    ends = np.array([[line[0], line[-1]] for line in lines])
    for k in range(len(lines)):
        if not alive[k]:
            continue
        for _ in range(2):              # сначала продолжаем конец, потом, перевернув, начало
            while True:
                line, best = lines[k], None
                way = line[-1] - line[-2]
                gaps = np.hypot(*(ends - line[-1]).transpose(2, 0, 1))
                gaps[~alive] = gaps[k] = 1e9
                for j, tail in zip(*np.nonzero(gaps < JOIN)):
                    other = lines[j][::-1] if tail else lines[j]
                    size = gaps[j, tail]
                    if cos(way, other[1] - other[0]) > TURN and (size < 8 or cos(way, other[0] - line[-1]) > TURN):
                        if best is None or size < best[0]:
                            best = (size, j, other)
                if best is None:
                    break
                lines[k], alive[best[1]] = np.vstack([line, best[2]]), False
            lines[k] = lines[k][::-1]
    return [line for line, keep in zip(lines, alive) if keep]


def road_grid(city, eye, half=1400, step=1.0):
    """Растр настоящих дорог вокруг камеры: по нему осевая встаёт на середину полотна."""
    grid = {"n": int(2 * half / step), "step": step, "x0": eye[0] - half, "y0": eye[1] - half}
    return R.raster(city["roads"], grid), grid


def centre(line, roads, grid):
    """Сдвинуть точки поперёк дороги на середину полотна, если оно рядом."""
    out = line.copy()
    for k, spot in enumerate(line):
        way = line[min(k + 1, len(line) - 1)] - line[max(k - 1, 0)]
        side = np.array([-way[1], way[0]]) / (np.hypot(*way) + 1e-6)
        reach = np.arange(-9, 9.5, 1.0)
        i, j = (((spot[a] + reach * side[a] - grid[key]) / grid["step"]).astype(int) for a, key in ((0, "x0"), (1, "y0")))
        good = (i >= 0) & (j >= 0) & (i < grid["n"]) & (j < grid["n"])
        if not good.all():
            continue
        on = roads[j, i] > 0
        if 3 <= on.sum() <= 17:
            out[k] = spot + side * reach[on].mean()
    return out


def resample(line, step):
    size = np.hypot(*np.diff(line, axis=0).T)
    keep = np.concatenate([[True], size > 0.5])
    line = line[keep]
    at = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(line, axis=0).T))])
    marks = np.arange(0, at[-1], step)
    return np.stack([np.interp(marks, at, line[:, a]) for a in (0, 1)], 1), marks


class Scene:
    def __init__(self, view):
        self.scene = bpy.context.scene
        camera(self.scene, view)(0)
        # Луч видит то, что включено в окне Blender, а набор карты спрятан только для рендера.
        for group in bpy.data.collections:
            group.hide_viewport = group.hide_render
        for obj in self.scene.objects:
            obj.hide_viewport = obj.hide_render or obj.name.startswith(("front_poles", "lamps", "streets", "beacons", "bridge_light"))
        bpy.context.view_layer.update()
        self.graph = bpy.context.evaluated_depsgraph_get()
        cam = self.scene.camera
        found = json.loads((Path(bpy.data.filepath).with_suffix("") / "bridges.json").read_text(encoding="utf-8"))
        self.decks = R.Decks.__new__(R.Decks)
        self.decks.wide, self.decks.paths = [d["wide"] for d in found], [np.array(d["path"]) for d in found]
        self.eye, self.into = cam.location.copy(), cam.matrix_world.inverted()
        self.focus = cam.data.lens / 36 * FRAME
        self.travel = {name: round(self.focus * VIEWS[view]["path"] / mid / 4) * 4 for name, (_, _, mid) in LAYERS.items()}

    def height(self, x, y, course):
        """Высота полотна: мост, если дорога идёт вдоль него, иначе земля. Поперёк моста дорога проходит под ним."""
        z, way = self.decks.at(np.array([x]), np.array([y]), 1.0)
        if np.isfinite(z[0]) and abs(way[0] @ course) > 0.8:
            return float(z[0])
        top = 400.0
        for _ in range(24):
            hit, place, _, _, obj, _ = self.scene.ray_cast(self.graph, Vector((x, y, top)), Vector((0, 0, -1)))
            if not hit or obj.name.startswith("water"):
                return None
            if obj.name.startswith("ground"):
                return place.z
            top = place.z - 0.05
        return None

    why = ""

    def look(self, at):
        """План и точка на нём; None — вне кадра или закрыто домом того же плана. Ближний план закроет сам."""
        local = self.into @ at
        depth = -local.z
        name = next((n for n, limit in reversed(LAYERS.items()) if depth < limit[1]), None)
        if depth < 30 or name is None:
            return None
        wide = SCREEN[0] + self.travel[name]
        px, py = self.focus * local.x / depth + wide / 2, SCREEN[1] / 2 - self.focus * local.y / depth
        if not (-20 <= px <= wide + 20 and 0 <= py <= SCREEN[1] + 10):
            self.why = "вне кадра"
            return None
        ray = at - self.eye
        start = self.eye + ray * min(0.98, LAYERS[name][0] / depth)
        rest = at - start
        hit = self.scene.ray_cast(self.graph, start, rest.normalized(), distance=max(0.1, rest.length - 2.5))
        if hit[0]:
            self.why = hit[4].name.rstrip("0123456789._")
            return None
        return name, px, py, depth


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--view", default="low", choices=VIEWS)
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    city = json.loads(gzip.open(Path(__file__).parent / "city.json.gz").read())
    world = Scene(args.view)
    eye = np.array(world.eye[:2])
    toward = np.array(VIEWS[args.view]["look"]) - eye
    toward = toward / np.hypot(*toward)
    roads, grid = road_grid(city, eye)
    cars = np.array([[-x, y] for x, y, _ in city["cars"]])
    lines = [line for line in chains(city["lamps"]) if any(-200 < (p - eye) @ toward < REACH for p in line)]
    print("кусков дорог", len(lines), flush=True)
    started = time.time()

    def flow(line):
        return bool(np.median([np.hypot(*(cars - p).T).min() for p in line[:: max(1, len(line) // 8)]]) < 32)

    # Вдали видны только потоки; оживлённые дороги склеиваем между собой, чтобы поток не сворачивал во двор.
    kinds = [(line, flow(line)) for line in lines]
    kinds = [(line, busy) for line, busy in kinds if busy or np.hypot(*(line[len(line) // 2] - eye)) < 2600]
    lines = [(line, busy) for busy in (True, False) for line in join([row for row, k in kinds if k == busy])]
    print("после склейки", len(lines), f"{time.time() - started:.0f} с", flush=True)
    found, closed = {name: [] for name in LAYERS}, Counter()
    for number, (line, busy) in enumerate(lines):
        line = centre(line, roads, grid)
        near = min(np.hypot(*(p - eye)) for p in line)
        step = STEP["near" if near < 720 else "river" if near < 1200 else "towers" if near < 2350 else "mid" if near < 4600 else "far"]
        for turn, way in enumerate((line, line[::-1])):
            dots, marks = resample(way, step)
            if len(dots) < 3:
                continue
            course = np.gradient(dots, axis=0)
            course /= np.hypot(*course.T)[:, None] + 1e-6
            lane = dots + np.stack([course[:, 1], -course[:, 0]], 1) * HALF_ROAD
            run, plane = [], None

            def close():
                if len(run) > 2:
                    found[plane].append({"road": number * 2 + turn, "busy": busy, "points": list(run)})

            for spot, mark, d in zip(lane, marks, course):
                z = world.height(*spot, d)
                seen = world.look(Vector((*spot, z + 1.0))) if z is not None else None
                # Ближний берег — спальный район: машин на нём нет (разработчик, 24.12.2026).
                seen = None if seen and seen[0] == "near" else seen
                name = seen[0] if seen else None
                if z is not None and seen is None and np.hypot(*(spot - eye)) < 700:
                    closed[world.why] += 1
                if name != plane:
                    close()
                    run, plane = [], name
                if seen:
                    view = world.eye - Vector((*spot, z))
                    facing = (d[0] * view.x + d[1] * view.y) / (math.hypot(view.x, view.y) + 1e-6)
                    run.append([round(seen[1], 1), round(seen[2], 1), round(float(mark), 1),
                                round(9 * world.focus / seen[3], 1), round(facing, 2)])
            close()
    for name, rows in found.items():
        print(name, "кусков", len(rows), "метров", round(sum(r["points"][-1][2] - r["points"][0][2] for r in rows)), flush=True)
    print("ближе 700 м не видно из-за:", closed.most_common(8), f"{time.time() - started:.0f} с", flush=True)
    args.out.write_text(json.dumps(found, separators=(",", ":")), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
