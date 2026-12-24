"""Нарезает кадр меню на планы для игры: base, light, id и scene.json (docs/art/city-scene.md).

Запуск:  blender -b <city_scene.blend> -P tools/city/render_layers.py -- --out assets/backgrounds/city/dusk
                 [--view low] [--look dusk] [--scale 0.5] [--samples 16]

План — полоса расстояний от камеры, вырезанная ближней и дальней границей обзора. Черновой размер — scale 0.5;
полный — только после «да» разработчика.
"""
import argparse
import gzip
import heapq
import json
import sys
from pathlib import Path

import bpy
import numpy as np
import OpenImageIO as oiio
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).parent))
import city_look  # noqa: E402
import relief as R  # noqa: E402
from render_scene import VIEWS, camera  # noqa: E402

SCREEN = (2560, 1080)
FRAME = 1920                       # ширина кадра 16:9 той же высоты: к ней привязан фокус камеры
# План: откуда и докуда от камеры, метры, и расстояние, по которому считается ход. Начало с запасом под соседний план.
LAYERS = {
    "far": (4300, 200000, 9000), "mid": (2050, 4600, 3000), "towers": (1080, 2350, 1560), "river": (620, 1200, 1000),
    "near": (5, 720, 520),
}

# Для игры: дымка поверх плана и доля живых окон. Вдали группа окон мельче точки, мерцание там дало бы рябь.
AIR = {"far": {"haze": 0.10, "twinkle": 0}, "mid": {"haze": 0.12, "twinkle": 0.15}, "towers": {"haze": 0.06}}


def read(path):
    source = oiio.ImageInput.open(str(path))
    pixels = source.read_image(oiio.FLOAT)
    source.close()
    return pixels


def write(path, pixels):
    data = np.ascontiguousarray((pixels.clip(0, 1) * 255 + 0.5).astype(np.uint8))
    h, w, c = data.shape
    out = oiio.ImageOutput.create(str(path))
    out.open(str(path), oiio.ImageSpec(w, h, c, oiio.UINT8))
    out.write_image(data)
    out.close()


def widen_beacons(ident, reach=2):
    """Красный огонь в номерах шире самого огня: иначе середина мигает, а край свечения горит всегда."""
    out, red = ident.copy(), np.rint(ident[..., 2] * 255) == 2
    for dy in range(-reach, reach + 1):
        for dx in range(-reach, reach + 1):
            spot = np.roll(red, (dy, dx), (0, 1))
            out[spot] = np.roll(ident, (dy, dx), (0, 1))[spot]
    out[red] = ident[red]
    return out


def claim_glow(ident, light, passes=2):
    """Кайма вокруг окна получает номер самого окна, иначе после гашения вокруг него остаётся светлая рамка.

    За проход номер переходит на одну точку: от соседа, который ярче хотя бы вдвое.
    """
    glow = light.max(axis=2)
    for _ in range(passes):
        best, source = glow * 2 + 0.02, ident.copy()
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                near, other = np.roll(glow, (dy, dx), (0, 1)), np.roll(ident, (dy, dx), (0, 1))
                take = (near > best) & (other[..., 2] > 0)
                source[take], best = other[take], np.where(take, near, best)
        # Красные огни уже расширены, их не трогаем.
        keep = np.rint(ident[..., 2] * 255) == 2
        source[keep] = ident[keep]
        ident = source
    return ident


def claim_zone(ident, light, passes):
    """То же для зоны и любого яркого места: у фонарей своего вида нет, и от погасшего оставался светлый ободок."""
    glow, ident = light.max(axis=2), ident.copy()
    for _ in range(passes):
        best, zone = np.maximum(glow + 0.02, 0.55), ident[..., 0].copy()
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                near = np.roll(glow, (dy, dx), (0, 1))
                take = near > best
                zone[take], best = np.roll(ident[..., 0], (dy, dx), (0, 1))[take], np.where(take, near, best)
        ident[..., 0] = zone
    return ident


def shot(scene, path, samples, raw=False):
    scene.eevee.taa_render_samples = samples
    scene.render.filter_size = 0.01 if raw else 1.5
    scene.render.dither_intensity = 0 if raw else 1
    scene.view_settings.view_transform = "Raw" if raw else "Standard"
    scene.render.filepath = str(path)
    scene.update_tag()
    bpy.ops.render.render(write_still=True)
    return read(path)


# Зоны погасания финала: по порядку, в каком их разумно гасить. Башни — последними.
ZONES = ["far_left", "far_right", "side_left", "side_right", "front_left", "front_right", "front_mid", "slopes",
         "bridge_left", "bridge_right", "embankment", "center_west", "center_east", "center_mid", "center"]
TOWER = 85              # с этой высоты дом центра гаснет вместе с башнями


class Zones:
    """Номер зоны по месту точки в городе. Районы карты для финала не годятся: половины их в этом кадре нет."""

    def __init__(self, view, blend):
        folder = blend.with_suffix("")
        self.eye, look = np.array(view["at"], float), np.array(view["look"], float)
        self.along = (look - self.eye) / np.linalg.norm(look - self.eye)
        self.decks = R.Decks.__new__(R.Decks)
        rows = json.loads((folder / "bridges.json").read_text(encoding="utf-8"))
        self.decks.paths, self.decks.wide = [np.array(b["path"]) for b in rows], [b["wide"] for b in rows]
        with np.load(max(folder.glob("ground_*.npz"), key=lambda p: p.stat().st_mtime)) as data:
            # Вода целиком у набережной: граница двух зон посреди реки видна прямой линией.
            self.center, light = (data["inner_zone"] == 2) & (data["inner_water"] == 0), data["near_light"]
        self.towers, self.houses = np.zeros_like(self.center), np.zeros_like(self.center)
        x, y = (R.INNER[k] + (np.arange(R.INNER["n"]) + .5) * R.INNER["step"] for k in ("x0", "y0"))

        def fill(mask, ring):
            ring = np.asarray(ring, float)
            i, j = (np.nonzero((v > ring[:, k].min() - 2) & (v < ring[:, k].max() + 2))[0] for v, k in ((x, 0), (y, 1)))
            inside, row = np.zeros((len(j), len(i)), bool), y[j][:, None]
            for (ax, ay), (bx, by) in zip(ring, np.roll(ring, -1, 0)):
                if ay != by:
                    inside ^= ((ay > row) != (by > row)) & (x[i] < (bx - ax) * (row - ay) / (by - ay) + ax)
            mask[np.ix_(j, i)] |= inside

        for site in json.loads((Path(__file__).parent / "center_sites.json").read_text(encoding="utf-8")):
            if site["height"] >= TOWER:
                # Чуть шире контура: вывеска и карниз выступают за стену.
                fill(self.towers, [(site["x"] + px * 1.12, site["y"] + py * 1.12) for px, py in site["ring"]])
        with gzip.open(Path(__file__).parent / "city.json.gz", "rt", encoding="utf-8") as f:
            for house in json.load(f)["buildings"]:
                ring = np.array(house["r"][0], float) * (-1, 1)
                away = ring - ring.mean(0)
                fill(self.houses, ring + away / np.linalg.norm(away, axis=1)[:, None].clip(1) * 3)
        # Вывеска стоит перед стеной: на высоте вокруг башни только её огни, поэтому там контур шире.
        self.signs = self.towers.copy()
        for _ in range(4):
            wide = self.signs.copy()
            for shift, axis in ((1, 0), (-1, 0), (1, 1), (-1, 1)):
                wide |= np.roll(self.signs, shift, axis)
            self.signs = wide
        self.near = self.split_near(light.max(axis=2), json.loads((folder / "front_lots.json").read_text(encoding="utf-8")))

    def rule(self, ahead, side):
        """Зоны ближнего берега по месту: расстояние от камеры и в сторону от взгляда."""
        number = {name: k for k, name in enumerate(ZONES, 1)}
        front = np.select([side < -60, side > 170], [number["front_left"], number["front_right"]], number["front_mid"])
        # Слева открытый склон виден целиком, делить его на две зоны нельзя: шов ничем не прикрыт.
        return np.where(ahead > 510, np.where(side < 40, number["front_left"], number["slopes"]), front)

    def split_near(self, light, lots, skip=4):
        """Граница зон идёт по самым тёмным местам между фонарями: прямая линия резала бы освещённую улицу.

        Зону получает каждый фонарь, от него она растекается по земле, сначала по светлому (водораздел).
        """
        grid, step = light[::skip, ::skip].astype(int), R.NEAR["step"] * skip
        n = len(grid)
        with gzip.open(Path(__file__).parent / "city.json.gz", "rt", encoding="utf-8") as f:
            city = json.load(f)
        out, queue = np.zeros((n, n), np.uint8), []

        def cell(x, y):
            return int((y - R.NEAR["y0"]) / step), int((x - R.NEAR["x0"]) / step)

        for x, y, *_ in city["lamps"]:
            j, i = cell(-x, y)
            if 0 <= j < n and 0 <= i < n:
                out[j, i] = self.rule(*self.place(-x, y))
                heapq.heappush(queue, (-grid[j, i], len(queue), j, i))
        order = len(queue)
        while queue:
            _, _, j, i = heapq.heappop(queue)
            for a, b in ((j + 1, i), (j - 1, i), (j, i + 1), (j, i - 1)):
                if 0 <= a < n and 0 <= b < n and not out[a, b]:
                    out[a, b], order = out[j, i], order + 1
                    heapq.heappush(queue, (-grid[a, b], order, a, b))
        # Дом гаснет целиком, даже если граница прошла под ним.
        ground = out.copy()
        for number, house in enumerate(city["buildings"]):
            # Дома ближнего ряда стоят по плану участков, а не там, где на карте.
            ring = np.array(lots.get(str(number), np.array(house["r"][0]) * (-1, 1)))
            if not len(ring):
                continue
            (j, i), (a, b), (c, d) = cell(*ring.mean(0)), cell(*(ring.min(0) - 1.5)), cell(*(ring.max(0) + 1.5))
            if 0 <= a and 0 <= b and c < n - 1 and d < n - 1:
                out[a:c + 1, b:d + 1] = ground[j, i]
        return out

    def place(self, x, y):
        dx, dy = x - self.eye[0], y - self.eye[1]
        return dx * self.along[0] + dy * self.along[1], dx * self.along[1] - dy * self.along[0]

    def at(self, place):
        x, y, z = place[..., 0], place[..., 1], place[..., 2]
        ahead, side = self.place(x, y)
        number = {name: k for k, name in enumerate(ZONES, 1)}
        out = np.where(side < 0, number["side_left"], number["side_right"])
        out[ahead > 3600] = np.where(side < 0, number["far_left"], number["far_right"])[ahead > 3600]
        out[(ahead > 700) & (ahead < 1500)] = number["embankment"]
        n, step = len(self.near), R.NEAR["step"] * R.NEAR["n"] / len(self.near)
        j, i = (((v - R.NEAR[k]) / step).astype(int) for v, k in ((y, "y0"), (x, "x0")))
        known = (j >= 0) & (i >= 0) & (j < n) & (i < n)
        ours = np.where(known, self.near[j.clip(0, n - 1), i.clip(0, n - 1)], self.rule(ahead, side))
        out[ahead <= 700] = ours[ahead <= 700]
        j, i = (((v - R.INNER[k]) / R.INNER["step"]).astype(int).clip(0, R.INNER["n"] - 1) for v, k in ((y, "y0"), (x, "x0")))
        center = self.center[j, i]
        out[center] = np.select([side < -270, side > 190], [number["center_west"], number["center_east"]], number["center_mid"])[center]
        out[self.towers[j, i] | (self.signs[j, i] & ~self.houses[j, i] & (z > 60))] = number["center"]
        # Настил и всё над ним: фермы, фонари. Набережная под съездом остаётся своей зоной.
        # Дом вплотную к съезду выше настила, но гаснет со своим кварталом.
        over = z - self.decks.at(x, y, 4)[0]
        deck = (ahead > 0) & (ahead < 1700) & (over > -3.5) & ~((over > 2) & self.houses[j, i])
        out[deck] = np.where(side < 0, number["bridge_left"], number["bridge_right"])[deck]
        return out


def spread_zone(zone, empty, passes=6):
    """Свет, вылезший за силуэт, получает зону соседней точки: с номером 0 не остаётся ничего."""
    zone = np.where(empty, 0, zone)
    for _ in range(passes):
        for shift, axis in ((1, 0), (-1, 0), (1, 1), (-1, 1)):
            zone = np.where(zone == 0, np.roll(zone, shift, axis), zone)
    return zone


def places(scene, path):
    """Координаты города в каждой точке кадра."""
    kind = scene.render.image_settings
    scene.view_layers[0].use_pass_position = True
    kind.media_type = "MULTI_LAYER_IMAGE"
    kind.file_format, kind.color_depth = "OPEN_EXR_MULTILAYER", "32"
    scene.eevee.taa_render_samples, scene.render.filter_size = 1, 0.01
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    kind.media_type = "IMAGE"
    kind.file_format, kind.color_mode, kind.color_depth = "PNG", "RGBA", "8"
    scene.view_layers[0].use_pass_position = False
    source = oiio.ImageInput.open(str(path))
    # Проходы лежат отдельными частями файла.
    part, seen = 0, []
    while source.seek_subimage(part, 0):
        names = list(source.spec().channelnames)
        seen += names
        if "Position" in " ".join(names) + str(source.spec().getattribute("name")):
            pixels = source.read_image(part, 0, 0, len(names), oiio.FLOAT)
            source.close()
            order = [next(i for i, c in enumerate(names) if c.split(".")[-1] == axis) for axis in "XYZ"]
            return pixels[..., order]
        part += 1
    raise RuntimeError(f"в файле нет прохода Position: {seen}")


def share_houses(scene):
    """Каждый дом центра и каждая высотка — ровно в одном плане: полосы перекрываются, и на краю пути башня двоилась бы."""
    bpy.context.view_layer.update()
    into, owner = scene.camera.matrix_world.inverted(), {}
    for obj in bpy.data.collections["houses"].objects:
        if obj.name == "houses":
            continue
        depth = [-(into @ (obj.matrix_world @ Vector(c))).z for c in obj.bound_box]
        near, far = min(depth), max(depth)
        # Берём план, где дом помещается целиком, иначе граница полосы его разрежет; из двух — ближний.
        inside = {name: min(far, end) - max(near, start) for name, (start, end, _) in LAYERS.items()}
        best = max(inside.values())
        owner[obj] = [name for name, size in inside.items() if size > best - 0.5][-1]
    return owner


def lanes(scene, travels, blend):
    """Видимые куски магистралей по планам, в точках плана. За домом линия рвётся."""
    cam = scene.camera
    bpy.context.view_layer.update()
    into, graph = cam.matrix_world.inverted(), bpy.context.evaluated_depsgraph_get()
    focus = cam.data.lens / 36 * FRAME
    found, line, last, key = {name: [] for name in LAYERS}, [], None, None

    def close():
        if len(line) > 2 and max(abs(line[-1][0] - line[0][0]), abs(line[-1][1] - line[0][1])) > 24:
            found[key[0]].append({"points": line[::3] + [line[-1]], "width": round(max(1, 9 * focus / depth), 1),
                                  "away": key[1], "district": 0})

    depth = 1
    for x, y, z, dx, dy in json.loads((blend.with_suffix("") / "roads.json").read_text(encoding="utf-8")):
        at = Vector((x, y, z))
        local = into @ at
        now, spot = None, None
        if local.z < -30:
            name = next(n for n, limit in reversed(LAYERS.items()) if -local.z < limit[1])
            px = focus * local.x / -local.z + (SCREEN[0] + travels[name]) / 2
            py = SCREEN[1] / 2 - focus * local.y / -local.z
            ray = at - cam.location
            hit, place, *_ = scene.ray_cast(graph, cam.location, ray.normalized(), distance=ray.length - 6)
            if not hit and 0 <= px <= SCREEN[0] + travels[name] and 0 <= py <= SCREEN[1]:
                now = (name, dx * (x - cam.location.x) + dy * (y - cam.location.y) > 0)
                spot = [round(px), round(py)]
        if now != key or last is None or (at - last).length > 40:
            if key:
                close()
            line, key = [], now
        if spot:
            line.append(spot)
            depth = -local.z
        last = at
    if key:
        close()
    return found


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--view", default="low", choices=VIEWS)
    ap.add_argument("--look", default="dusk", choices=city_look.LOOKS)
    ap.add_argument("--scale", type=float, default=0.5)
    ap.add_argument("--samples", type=int, default=16)
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    args.out.mkdir(parents=True, exist_ok=True)
    work = Path(bpy.app.tempdir)
    scene = bpy.context.scene
    city_look.apply_look(scene, args.look)
    camera(scene, args.view)(0)
    cam = scene.camera.data
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.use_raytracing = True
    scene.render.image_settings.file_format, scene.render.image_settings.color_mode = "PNG", "RGBA"
    scene.render.use_persistent_data = True
    cam.sensor_fit = "HORIZONTAL"
    focus = cam.lens / 36 * FRAME
    layers = []
    # Каймы номеров заданы в точках черновика: в полном размере то же свечение вдвое шире.
    wide = max(1, round(args.scale / 0.5))

    def frame(travel):
        width = round((SCREEN[0] + travel) * args.scale / 2) * 2
        scene.render.resolution_x, scene.render.resolution_y = width, round(SCREEN[1] * args.scale)
        cam.sensor_width = 36 * (width / args.scale) / FRAME

    # Небо: город убираем, остаётся один фон.
    hidden = [c for c in scene.collection.children if c.name != "cameras" and not c.hide_render]
    for c in hidden:
        c.hide_render = True
    frame(40)
    full = city_look.LOOKS[args.look].get("light", 1.0)
    night = "dome" in city_look.LOOKS[args.look]
    zones = Zones(VIEWS[args.view], Path(bpy.data.filepath)) if night else None
    scene["city_light"] = 0.0
    dark = shot(scene, work / "sky.png", args.samples)[..., :3]
    write(args.out / "sky_base.png", dark)
    if night:
        # Зарево над городом — тоже его свет: игра гасит его вместе с зонами.
        scene["city_light"] = full
        write(args.out / "sky_light.png", (shot(scene, work / "sky.png", args.samples)[..., :3] - dark).clip(0, 1))
    layers.append({"id": "sky", "y": 0, "travel": 40, "haze": 0})
    for c in hidden:
        c.hide_render = False

    scene.render.film_transparent = True
    owner = share_houses(scene)
    for name, (start, end, middle) in LAYERS.items():
        travel = round(focus * VIEWS[args.view]["path"] / middle / 4) * 4
        frame(travel)
        cam.clip_start, cam.clip_end = start, end
        for obj, home in owner.items():
            obj.hide_render = home != name
        scene["city_light"] = 0.0
        base = shot(scene, work / "base.png", args.samples)
        scene["city_light"] = full
        lit = shot(scene, work / "lit.png", args.samples)
        scene["city_pass"] = 1.0
        ident = shot(scene, work / "id.png", 1, raw=True)
        scene["city_pass"] = 0.0
        if night:
            ident[..., 0] = spread_zone(zones.at(places(scene, work / "place.exr")), ident[..., 3] < 0.5, 6 * wide) / 255
        write(args.out / f"{name}_base.png", base)
        light = (lit[..., :3] - base[..., :3]).clip(0, 1)         # oiio уже умножил цвет на прозрачность
        write(args.out / f"{name}_light.png", light)
        lights = ident[..., 3:] > 0.5
        ident = np.dstack([ident[..., :1] * (night | lights), ident[..., 1:3] * lights])
        ident = claim_glow(widen_beacons(ident, 2 * wide), light, 2 * wide)
        write(args.out / f"{name}_id.png", claim_zone(ident, light, 2 * wide) if night else ident)
        layers.append({"id": name, "y": 0, "travel": travel, "haze": 0, **AIR.get(name, {})})
        print("план", name, "ход", travel, flush=True)
    cam.clip_start, cam.clip_end = 5, 200000
    for obj in owner:
        obj.hide_render = False
    roads = lanes(scene, {row["id"]: row["travel"] for row in layers}, Path(bpy.data.filepath))
    for row in layers:
        if roads.get(row["id"]):
            row["lanes"] = roads[row["id"]]
            print("дороги", row["id"], len(row["lanes"]), flush=True)
    districts = json.loads((Path(__file__).parent / "districts.json").read_text(encoding="utf-8"))["districts"]
    about = {"size": list(SCREEN), "scale": args.scale, "draft": args.scale < 1, "districts": ZONES if night else [d["id"] for d in districts],
             "layers": layers}
    if night:
        # Дымку между планами рисует игра: ночью её цвет тёмный, и почти весь её свет — от города.
        haze = city_look.LOOKS[args.look]["haze"]
        srgb = [12.92 * v if v < 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055 for v in haze]
        about["haze_color"] = "".join(f"{round(v * 255):02x}" for v in srgb)
        about["haze_from_city"] = city_look.LOOKS[args.look]["city_air"]
    (args.out / "scene.json").write_text(json.dumps(about, ensure_ascii=False), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
