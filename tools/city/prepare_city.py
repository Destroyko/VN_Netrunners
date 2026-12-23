"""Превращает parquet из fetch_overture.py в компактный city.json.gz для Blender.

Запуск:  python prepare_city.py <папка_с_parquet>
Нужно:   pip install pyarrow shapely

Берутся только записи с источником OpenStreetMap. Координаты — метры от origin из districts.json.
"""
import gzip
import json
import math
import random
import statistics
import sys
from pathlib import Path

import pyarrow.parquet as pq
from shapely import constrained_delaunay_triangles, from_wkb, transform
from shapely.geometry import Point, Polygon
from shapely.ops import unary_union
from shapely.strtree import STRtree

HERE = Path(__file__).parent
CFG = json.loads((HERE / "districts.json").read_text(encoding="utf-8"))
LON0, LAT0 = CFG["origin"]
KX = 111320 * math.cos(math.radians(LAT0))
KY = 110950
FLOOR_M = 3.6
ROADS = {"motorway": 16, "trunk": 14, "primary": 13, "secondary": 11, "tertiary": 9,
         "residential": 6, "unclassified": 6}
# Шаг фонарей и машин вдоль дороги, метры. Машин на жилых улицах нет: с такой высоты их не видно.
LAMP_STEP = {"motorway": 45, "trunk": 45, "primary": 38, "secondary": 38}
LAMP_STEP_SMALL = 48
CAR_STEP = {"motorway": 42, "trunk": 46, "primary": 60, "secondary": 90}
# Главные ленты света: сквозь весь город, от переднего плана до горизонта.
ARTERIES = {"Penn-Lincoln Parkway East", "Penn-Lincoln Parkway West", "Parkway North", "Veterans Bridge",
            "Allegheny Valley Expressway", "Crosstown Boulevard", "Fort Pitt Bridge", "East Carson Street", "West Carson Street"}
ARTERY_STEP = 11
# Окраины: только то, что попадает в кадр, дома — коробками без контура, мелочь пропускаем.
OUTSKIRT_MIN_AREA = 85
# На какой полосе у границы (в обе стороны) свет квартала смешивается с остальным городом.
BORDER = 230
GREEN = {"park", "cemetery", "recreation_ground", "grass", "nature_reserve", "golf_course", "garden"}


def to_m(geom):
    return transform(geom, lambda xy: (xy - (LON0, LAT0)) * (KX, KY))


def from_osm(table):
    keep = [any(s["property"] == "" and s["dataset"] == "OpenStreetMap" for s in row)
            for row in table["sources"].to_pylist()]
    return table.filter(keep)


def load(folder, kind, columns):
    table = from_osm(pq.read_table(Path(folder) / f"{kind}.parquet"))
    geoms = [to_m(g) for g in from_wkb(table["geometry"].to_pylist())]
    return geoms, [table[c].to_pylist() for c in columns]


def polygons(geom):
    return [g for g in getattr(geom, "geoms", [geom]) if isinstance(g, Polygon) and g.area > 1]


def rings(poly):
    return [[[round(x, 1), round(y, 1)] for x, y in ring.coords[:-1]]
            for ring in [poly.exterior, *poly.interiors]]


def in_view(x, y):
    """Клин обзора камеры из districts.json с запасом по бокам."""
    view = CFG["outskirts"]
    dx, dy = x - view["eye"][0], y - view["eye"][1]
    turn = (math.degrees(math.atan2(dx, dy)) - view["look"] + 180) % 360 - 180
    return math.hypot(dx, dy) < view["far"] and abs(turn) < view["half_angle"]


def outskirt_box(poly, height):
    """Дом окраины: [x, y, ширина, глубина, угол, высота]."""
    a, b, c = list(poly.minimum_rotated_rectangle.exterior.coords)[:3]
    return [round((a[0] + c[0]) / 2), round((a[1] + c[1]) / 2), round(math.dist(a, b)), round(math.dist(b, c)),
            round(math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))), round(height)]


def triangles(geom):
    """Готовые треугольники: разбивка в Blender путается на дорожной сети с тысячами дыр."""
    points, index, tris = [], {}, []
    for poly in polygons(geom):
        for tri in constrained_delaunay_triangles(poly).geoms:
            face = []
            for x, y in tri.exterior.coords[:-1]:
                key = (round(x, 1), round(y, 1))
                if key not in index:
                    index[key] = len(points)
                    points.append(key)
                face.append(index[key])
            if len(set(face)) == 3:
                tris.append(face)
    return {"v": points, "t": tris}


def along(line, step, offset, rng):
    """Точки вдоль дороги со сдвигом вбок; сторона чередуется знаком offset."""
    at = rng.uniform(0, step)
    side = 1
    while at < line.length:
        p, q = line.interpolate(at), line.interpolate(at + 1)
        dx, dy = q.x - p.x, q.y - p.y
        size = math.hypot(dx, dy)
        if size > 0:
            yield p.x - dy / size * offset * side, p.y + dx / size * offset * side, side
        side = -side
        at += step * rng.uniform(0.85, 1.15)


def light_look(point, districts, rng):
    """Чьим светом светит точка (-1 — остальной город). У границы — жребий: контур квартала не читается."""
    gaps = [(d.exterior.distance(point) * (1 if d.contains(point) else -1), i) for i, d in enumerate(districts)]
    gap, index = max(gaps)
    return index if rng.random() < (gap + BORDER) / (2 * BORDER) else -1


def arteries(geoms, names):
    """Точки главных магистралей [x, y, dx, dy]: направление движения отличает фары от габаритов."""
    points = []
    # Тоннели не вырезаем: холмов в модели нет, дорога там лежит на виду.
    for line, name in zip(geoms, names):
        if not name or name["primary"] not in ARTERIES or not any(in_view(*c) for c in line.coords):
            continue
        for k in range(int(line.length / ARTERY_STEP)):
            p, q = line.interpolate(k * ARTERY_STEP), line.interpolate(k * ARTERY_STEP + 2)
            size = math.hypot(q.x - p.x, q.y - p.y) or 1
            points.append([round(p.x, 1), round(p.y, 1), round((q.x - p.x) / size, 2), round((q.y - p.y) / size, 2)])
    return points


def street_lights(geoms, classes, frame, districts, rng):
    """Фонари [x, y, квартал, шоссе ли, чьим светом] и машины [x, y, едет к нам (1) или от нас (0)]."""
    lamps, cars = [], []
    for line, kind in zip(geoms, classes):
        if kind not in ROADS or not (frame.intersects(line) or any(in_view(*c) for c in line.coords)):
            continue
        big = int(kind in ("motorway", "trunk"))
        for x, y, _ in along(line, LAMP_STEP.get(kind, LAMP_STEP_SMALL), ROADS[kind] / 2, rng):
            district = next((i for i, d in enumerate(districts) if d.contains(Point(x, y))), -1)
            lamps.append([round(x, 1), round(y, 1), district, big,
                          light_look(Point(x, y), districts, rng)])
        if kind in CAR_STEP:
            for x, y, side in along(line, CAR_STEP[kind], ROADS[kind] / 4, rng):
                cars.append([round(x, 1), round(y, 1), int(side > 0)])
    return lamps, cars


def main():
    folder = sys.argv[1]
    rng = random.Random(7)
    districts = [Polygon([((x - LON0) * KX, (y - LAT0) * KY) for x, y in d["outline"]]) for d in CFG["districts"]]
    frame, wide = (Polygon([((x - LON0) * KX, (y - LAT0) * KY) for x, y in [(w, s), (e, s), (e, n), (w, n)]])
                   for w, s, e, n in (CFG["bbox"], CFG["wide_bbox"]))

    geoms, (heights, floors, under) = load(folder, "building", ["height", "num_floors", "is_underground"])
    items, outskirts = [], []
    for geom, height, floor, hidden in zip(geoms, heights, floors, under):
        if hidden:
            continue
        x, y = geom.centroid.x, geom.centroid.y
        if not frame.contains(geom.centroid):
            if geom.area > OUTSKIRT_MIN_AREA and in_view(x, y):
                outskirts.append(outskirt_box(geom, height or (floor * FLOOR_M if floor else rng.uniform(6, 10))))
        else:
            items += [(p.simplify(0.6), height or (floor * FLOOR_M if floor else None)) for p in polygons(geom)]

    # Высота неизвестна у большинства мелких домов: берём медиану ближайших известных с похожей площадью.
    known = [(p, h) for p, h in items if h]
    tree = STRtree([p.centroid for p, _ in known])
    buildings = []
    for poly, height in items:
        guessed = height is None
        if guessed:
            near = [known[i] for i in tree.query(poly.centroid.buffer(250))]
            alike = [h for p, h in near if 0.5 < p.area / poly.area < 2]
            base = statistics.median(alike) if len(alike) >= 3 else (7 if poly.area < 250 else 10)
            height = min(base, 30) * rng.uniform(0.85, 1.2)
        center = Point(poly.centroid)
        district = next((i for i, d in enumerate(districts) if d.contains(center)), -1)
        buildings.append({"r": rings(poly), "h": round(height, 1), "d": district,
                          "k": light_look(center, districts, rng), "g": int(guessed)})

    geoms, _ = load(folder, "water", [])
    water = unary_union([p for g in geoms for p in polygons(g)]).intersection(wide).simplify(2)
    geoms, (classes,) = load(folder, "land_use", ["class"])
    green = unary_union([p.buffer(0) for g, c in zip(geoms, classes) if c in GREEN for p in polygons(g)])
    green = green.intersection(wide).difference(water).simplify(2)
    geoms, (classes, names) = load(folder, "segment", ["class", "names"])
    roads = unary_union([g.buffer(ROADS[c] / 2, cap_style="flat", quad_segs=2)
                         for g, c in zip(geoms, classes)
                         if c in ROADS and (frame.intersects(g) or c in LAMP_STEP)])
    lamps, cars = street_lights(geoms, classes, frame, districts, rng)
    roads = roads.intersection(wide).simplify(1)
    slabs = [triangles(d.difference(water).difference(roads)) for d in districts]

    city = {
        "attribution": "© OpenStreetMap contributors (ODbL), via Overture Maps Foundation",
        "buildings": buildings,
        "outskirts": outskirts,
        "water": triangles(water),
        "green": triangles(green.difference(roads)),
        "roads": triangles(roads),
        "slabs": slabs,
        "lamps": lamps,
        "cars": cars,
        "arteries": arteries(geoms, names),
    }
    with gzip.open(HERE / "city.json.gz", "wt", encoding="utf-8", compresslevel=9) as f:
        json.dump(city, f, separators=(",", ":"), ensure_ascii=False)
    print("окраины", len(outskirts))
    print("фонарей", len(lamps), "машин", len(cars))
    print("зданий", len(buildings), "высота угадана у", sum(b["g"] for b in buildings))
    for i, d in enumerate(CFG["districts"]):
        own = [b for b in buildings if b["d"] == i]
        print(d["id"], len(own), "угадано", sum(b["g"] for b in own), "макс", max(b["h"] for b in own))


if __name__ == "__main__":
    main()
