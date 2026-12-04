"""Пол с рисунком: доски ламината и плитка — узором в шейдере, без картинок (03.12.2026).

Ровная заливка пола не читается ни деревом, ни плиткой. Здесь на материал палитры
накладывается сетка швов: доски — длинные, вразбежку, каждая чуть своего тона; плитка —
квадраты с затиркой. Узор считается от мировых координат (пол горизонтальный, X и Y),
поэтому UV не нужны и швы совпадают на соседних кусках пола. Цвет остаётся палитровым:
швы и разброс тона только темнят и светлят его до того, как шейдер считает свет.

Материалы — `pal_<тип>_<цвет>_planks<размер>` и `pal_<тип>_<цвет>_tiles<размер>`: отдельные от мебели
того же цвета (иначе доски легли бы и на шкаф). Имя с хвостом `refresh_palette.py` не
трогает, поэтому после правки `cel_shader.py` этот скрипт запускают ещё раз — он
пересобирает свои материалы (порядок — docs/art/blender/palette-scene.md).

Запуск в открытом Blender (Консоль Python):
    exec(open(r"C:\\PROJECTS\\VN-netrunners\\tools\\blockout\\floor_pattern.py", encoding="utf-8").read(), {"bpy": bpy})
или без окна: blender -b <сцена> --python tools\\blockout\\floor_pattern.py -- --save
"""

import os
import sys

import bmesh
import bpy

sys.path.append(r"C:\PROJECTS\VN-netrunners\tools\blockout")
import cel_shader as C  # noqa: E402
import palette as P  # noqa: E402

# Пол каждой комнаты: объект -> узор. split — разрезать пол по оси и положить на часть
# второй узор (зонирование кухни-гостиной: плитка у гарнитура, дальше ламинат).
PLANKS = {"type": "planks", "kind": "wood", "length": 1.2, "width": 0.19, "seam": 0.004,
          "dark": 0.72, "vary": 0.07}
TILES_60 = {"type": "tiles", "kind": "plastic", "size": 0.6, "seam": 0.004, "dark": 0.80,
            "vary": 0.025}
TILES_30 = dict(TILES_60, size=0.3, seam=0.003)

FLOORS = {
    # кухня-гостиная: плитка полосой 1,25 м от стены с гарнитуром (гарнитур до x 0,75)
    "l2_living_floor": {"main": dict(PLANKS, color="sand_mid"),
                        "split": {"axis": 0, "at": 1.40, "below": dict(TILES_60, color="silver")}},
    "l2_bath_floor": {"main": dict(TILES_30, color="steel_light")},
    "corridor_floor": {"main": dict(PLANKS, color="brown_deep")},
    "room_hero_floor": {"main": dict(PLANKS, color="sand_dark")},
    "kitchen_floor": {"main": dict(PLANKS, color="sand_dark")},   # пол комнаты Джейн (старое имя)
}


# --- узлы -----------------------------------------------------------------------

def _math(nt, op, a, b=None, loc=(0, 0)):
    n = nt.nodes.new("ShaderNodeMath")
    n.operation = op
    n.location = loc
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            n.inputs[i].default_value = v
        else:
            nt.links.new(v, n.inputs[i])
    return n.outputs[0]


def _cells(nt, coord, size, offset=None, x0=-1600, y0=-900):
    """Номер ячейки и положение внутри неё (0..1) вдоль одной оси."""
    s = coord if offset is None else _math(nt, "ADD", coord, offset, (x0, y0))
    q = _math(nt, "DIVIDE", s, size, (x0 + 160, y0))
    return _math(nt, "FLOOR", q, None, (x0 + 320, y0)), _math(nt, "FRACT", q, None, (x0 + 320, y0 - 140))


def _seam(nt, frac, size, width, loc):
    """1 на шве (у начала ячейки), 0 внутри."""
    return _math(nt, "LESS_THAN", frac, width / size, loc)


def pattern_factor(nt, spec):
    """Множитель тона: швы темнее, каждая доска или плитка — своего оттенка."""
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    geo.location = (-2000, -900)
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    sep.location = (-1820, -900)
    nt.links.new(geo.outputs["Position"], sep.inputs[0])
    x, y = sep.outputs["X"], sep.outputs["Y"]
    if spec["type"] == "planks":
        row, fy = _cells(nt, y, spec["width"], y0=-1100)
        # разбежка: сдвиг ряда — дробная часть номера ряда на золотое сечение, ряды не совпадают
        shift = _math(nt, "MULTIPLY", _math(nt, "FRACT", _math(nt, "MULTIPLY", row, 0.618,
                                                                   (-1000, -1300)),
                                             None, (-840, -1300)),
                      spec["length"], (-680, -1300))
        col, fx = _cells(nt, x, spec["length"], shift, x0=-520, y0=-1100)
        s1 = _seam(nt, fy, spec["width"], spec["seam"], (-40, -1000))
        s2 = _seam(nt, fx, spec["length"], spec["seam"], (-40, -1160))
    else:
        row, fy = _cells(nt, y, spec["size"], y0=-1100)
        col, fx = _cells(nt, x, spec["size"], x0=-1600, y0=-1400)
        s1 = _seam(nt, fy, spec["size"], spec["seam"], (-40, -1000))
        s2 = _seam(nt, fx, spec["size"], spec["seam"], (-40, -1160))
    seam = _math(nt, "MAXIMUM", s1, s2, (140, -1080))
    # шов: 1 -> dark, 0 -> 1
    seam_k = _math(nt, "MULTIPLY_ADD", seam, spec["dark"] - 1.0, (320, -1080))
    seam_k.node.inputs[2].default_value = 1.0
    # тон ячейки: белый шум от (ряд, номер) — одинаков в пределах доски или плитки
    cv = nt.nodes.new("ShaderNodeCombineXYZ")
    cv.location = (-40, -1320)
    nt.links.new(row, cv.inputs["X"])
    nt.links.new(col, cv.inputs["Y"])
    wn = nt.nodes.new("ShaderNodeTexWhiteNoise")
    wn.noise_dimensions = "3D"
    wn.location = (140, -1320)
    nt.links.new(cv.outputs[0], wn.inputs["Vector"])
    tone = _math(nt, "MULTIPLY_ADD", wn.outputs["Value"], 2.0 * spec["vary"], (320, -1320))
    tone.node.inputs[2].default_value = 1.0 - spec["vary"]
    return _math(nt, "MULTIPLY", seam_k, tone, (500, -1200))


def material(spec):
    size = spec.get("size") or spec["width"]
    name = "%s_%s%d" % (P.mat_name(spec["kind"], spec["color"]), spec["type"], round(size * 100))
    mat = bpy.data.materials.get(name)
    if mat is None or mat.library is not None:
        mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    light = C.build(nt, P.srgb(P.COLORS[spec["color"]]), kind=spec["kind"])
    C.surface(mat, spec["kind"])
    mat.diffuse_color = (*light, 1.0)
    # узор встаёт перед узлом света: на вход Tone идёт тон, умноженный на рисунок
    lg = next(n for n in nt.nodes if n.type == "GROUP" and "Tone" in n.inputs)
    src = lg.inputs["Tone"].links[0].from_socket
    k = pattern_factor(nt, spec)
    mul = nt.nodes.new("ShaderNodeVectorMath")
    mul.operation = "SCALE"
    mul.location = (240, -160)
    nt.links.new(src, mul.inputs[0])
    nt.links.new(k, mul.inputs["Scale"])
    nt.links.new(mul.outputs[0], lg.inputs["Tone"])
    return mat


# --- геометрия ------------------------------------------------------------------

def split_floor(ob, axis, at):
    """Разрезать пол плоскостью axis = at (мировые координаты); грани ниже — слот 1."""
    mw = ob.matrix_world
    inv = mw.inverted()
    co = [0.0, 0.0, 0.0]
    co[axis] = at
    no = [0.0, 0.0, 0.0]
    no[axis] = 1.0
    local_co = inv @ __import__("mathutils").Vector(co)
    local_no = (inv.to_3x3().transposed() @ __import__("mathutils").Vector(no)).normalized()
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=local_co, plane_no=local_no)
    # повторный запуск режет по уже готовому шву: склеить совпавшие вершины и убрать
    # грани нулевой площади
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
    for f in bm.faces:
        c = mw @ f.calc_center_median()
        f.material_index = 1 if c[axis] < at else 0
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def main():
    done = []
    for name, cfg in FLOORS.items():
        ob = bpy.data.objects.get(name)
        if ob is None:
            print("[floor] нет объекта:", name)
            continue
        mats = [material(cfg["main"])]
        if "split" in cfg:
            mats.append(material(cfg["split"]["below"]))
        # сначала слоты, потом разрез: очистка слотов сбрасывает номера материалов граней
        ob.data.materials.clear()
        for m in mats:
            ob.data.materials.append(m)
        if "split" in cfg:
            split_floor(ob, cfg["split"]["axis"], cfg["split"]["at"])
        else:
            for p in ob.data.polygons:
                p.material_index = 0
        done.append("%s: %s" % (name, ", ".join(m.name for m in mats)))
    for line in done:
        print("[floor]", line)
    if "--save" in sys.argv:
        bpy.ops.wm.save_mainfile()
    return done


RESULT = main()
