"""Общая сцена предметов инвентаря: один свет, одна камера, один шейдер на все вещи (docs/art/items.md).

Предмет — функция в `item_models.py`, которая возвращает список деталей. Здесь — всё общее: аниме-шейдинг
в два тона, как у Джейн, контур, рамка кадра по габаритам, рендер на прозрачном фоне.

    blender -b --factory-startup --python tools/blockout/item_scene.py -- --item book usb coffee
Ключи: `--variants` — все варианты, `--export` — принятое в assets/items, `--clay` — форма без шейдера с трёх сторон, `--res 512`, `--out <папка>`, `--save` — сохранить
items.blend (предметы рядом, каждый в своей коллекции).
"""

import argparse
import colorsys
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import bl_common as B  # noqa: E402
import palette as P  # noqa: E402

BLEND = "assets/_source/blockout/items.blend"
OUT = "tools/out/items"
GAME = "assets/items"               # сюда — принятые картинки, их берёт инвентарь (поле picture в данных)
RES = 512
SAMPLES = 32
MARGIN = 0.07                       # поле с каждой стороны, доля кадра
ELEVATION = 24.0                    # камера смотрит чуть сверху: виден верх предмета
CAM_DIST = 2.0
# Свет — слева сверху спереди, как у спрайтов Джейн (sprite_scene.KEY). Он записан в материале вектором:
# ламп в сцене нет, граница тени ровная и одинаковая на любой машине и при любом числе сэмплов
LIGHT = -Vector((0.55, 0.75, -0.55)).normalized()
SHADE_AT = 0.22                     # N·L ниже — своя тень
SHADE_SOFT = 0.05                   # полуширина перехода: пятно с чуть мягким краем
OUTLINE_DARK = 0.3                  # цвет контура c²·OUTLINE_DARK, как у спрайтов
OUTLINE_IN = 2.2                    # px при 512: линии между деталями
OUTLINE_OUT = 5.0                   # px при 512: силуэт; толще, чтобы дожил до размера ячейки
# Блик: рисованное пятно с резким краем. (порог N·H, доля белого)
GLOSS = {"paper": None, "card": None, "plastic": (0.975, 0.45), "metal": (0.94, 0.75)}
EDGE_LIGHT = {"paper": 0.25, "card": 0.18, "plastic": 0.35, "metal": 0.6}   # светлая фаска


# --- Цвет -------------------------------------------------------------------
def rgb8(color):
    h = P.COLORS.get(color, color).lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def lin(c):
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def shade_of(c):
    """Тень рисованная: цветной предмет темнеет и становится насыщеннее, серый и белый уходят в холод."""
    h, s, v = colorsys.rgb_to_hsv(*c)
    tinted = colorsys.hsv_to_rgb(h, min(1.0, s * 1.22 + 0.02), v * 0.76)
    cold = (c[0] * 0.74, c[1] * 0.76, c[2] * 0.86)
    k = min(1.0, s / 0.3)
    return tuple(a * k + b * (1.0 - k) for a, b in zip(tinted, cold))


def lighter(c, k):
    return tuple(x + (1.0 - x) * k for x in c)


def view_dir():
    """Направление от предмета на камеру."""
    e = math.radians(ELEVATION)
    return Vector((0.0, -math.cos(e), math.sin(e)))


# --- Материалы --------------------------------------------------------------
def _emit(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    em, out = nt.nodes.new("ShaderNodeEmission"), nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m, nt, em


def toon(color, kind="plastic", role="face"):
    """Материал детали. role: face — поверхность, edge — фаска (светлее), shade — всегда в тени
    (полоска тени под краем другой детали), glow — светится."""
    name = "it_%s_%s_%s" % (kind, color, role)
    m = bpy.data.materials.get(name)
    if m is not None:
        return m
    m, nt, em = _emit(name)
    base = rgb8(color)
    lit, dark = base, shade_of(base)
    if role == "glow":
        em.inputs["Color"].default_value = (*lin(lighter(base, 0.35)), 1.0)
        return m
    if role == "shade":
        em.inputs["Color"].default_value = (*lin(dark), 1.0)
        return m
    if role == "edge":
        k = EDGE_LIGHT[kind]
        lit, dark = lighter(lit, k), lighter(dark, k * 0.35)
    new, link = nt.nodes.new, nt.links.new
    geo = new("ShaderNodeNewGeometry")

    def facing(vec, lo, hi):
        d = new("ShaderNodeVectorMath")
        d.operation = "DOT_PRODUCT"
        link(geo.outputs["Normal"], d.inputs[0])
        d.inputs[1].default_value = vec
        r = new("ShaderNodeMapRange")
        r.interpolation_type = "SMOOTHSTEP"
        r.inputs["From Min"].default_value, r.inputs["From Max"].default_value = lo, hi
        link(d.outputs["Value"], r.inputs["Value"])
        return r.outputs[0]

    def mix(fac, a, b):
        x = new("ShaderNodeMix")
        x.data_type = "RGBA"
        link(fac, x.inputs[0])
        for sock, v in ((x.inputs[6], a), (x.inputs[7], b)):
            if isinstance(v, tuple):
                sock.default_value = (*lin(v), 1.0)
            else:
                link(v, sock)
        return x.outputs[2]

    col = mix(facing(LIGHT, SHADE_AT - SHADE_SOFT, SHADE_AT + SHADE_SOFT), dark, lit)
    gloss = GLOSS[kind]
    if gloss and role == "face":
        half = (LIGHT + view_dir()).normalized()
        f = facing(half, gloss[0] - 0.004, gloss[0] + 0.004)
        col = mix(f, col, lighter(base, gloss[1]))
    link(col, em.inputs["Color"])
    return m


def outline_mat(color):
    name = "it_line_%s" % color
    m = bpy.data.materials.get(name)
    if m is None:
        m, _, em = _emit(name)
        em.inputs["Color"].default_value = (*(c * c * OUTLINE_DARK for c in lin(rgb8(color))), 1.0)
        m.use_backface_culling = True
    return m


# --- Детали -----------------------------------------------------------------
class Part:
    """Деталь: сетка и её цвет. bevel — фаска в метрах (0 — без неё), line — рисовать ли контур."""

    def __init__(self, name, bm, color, kind="plastic", bevel=0.0, line=True, role="face", smooth=35.0):
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        self.name, self.bm, self.color, self.kind = name, bm, color, kind
        self.bevel, self.line, self.role, self.smooth = bevel, line, role, smooth

    def build(self, coll, pose):
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        me.materials.append(toon(self.color, self.kind, self.role))
        me.materials.append(toon(self.color, self.kind, "edge") if self.role == "face" else me.materials[0])
        ob = bpy.data.objects.new(self.name, me)
        coll.objects.link(ob)
        ob.matrix_world = pose
        for f in me.polygons:
            f.use_smooth = True
        me.set_sharp_from_angle(angle=math.radians(self.smooth))
        if self.bevel:
            m = ob.modifiers.new("bevel", "BEVEL")
            m.width, m.segments, m.material = self.bevel, 2, 1
            m.limit_method, m.angle_limit = "ANGLE", math.radians(40)
        ob["line"] = self.line
        ob["color"] = self.color
        return ob


def hull(ob, coll, width, back, tag):
    """Оболочка контура: копия детали, раздутая на width и вывернутая. back — сдвиг от камеры: камера
    ортографическая, поэтому отодвинутая оболочка видна только за краем всего предмета."""
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-6)
    bm.normal_update()
    moves = [(v, v.normal * width * min(v.calc_shell_factor(), 2.0)) for v in bm.verts]
    for v, d in moves:
        v.co += d
    bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    me.materials.clear()
    me.materials.append(outline_mat(ob["color"]))
    for f in me.polygons:
        f.material_index = 0
    h = bpy.data.objects.new(ob.name + tag, me)
    coll.objects.link(h)
    h.matrix_world = Matrix.Translation(-view_dir() * back) @ ob.matrix_world
    return h


# --- Сцена ------------------------------------------------------------------
def setup(res):
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.resolution_x = sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.eevee.taa_render_samples = SAMPLES
    sc.render.dither_intensity = 0.0            # заливки ровные: шум дизеринга раздувал файл втрое
    B.flat_color(sc)
    cd = bpy.data.cameras.new("item_cam")
    cd.type = "ORTHO"
    cd.clip_start, cd.clip_end = 0.1, 5.0       # короткий диапазон: слои рисунка обложки в 0,1 мм не мерцают
    cam = bpy.data.objects.new("item_cam", cd)
    cam.rotation_euler = (math.radians(90.0 - ELEVATION), 0.0, 0.0)
    sc.collection.objects.link(cam)
    sc.camera = cam
    return cam


def frame(cam, obs):
    """Предмет по центру кадра и во весь кадр: масштаб у вещей свой, флешка и книга в ячейке одного размера."""
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    rot = cam.rotation_euler.to_matrix()
    right, up = rot @ Vector((1, 0, 0)), rot @ Vector((0, 1, 0))
    pts = [ob.matrix_world @ v.co for ob in obs for v in ob.evaluated_get(dg).data.vertices]
    xs, ys = [p.dot(right) for p in pts], [p.dot(up) for p in pts]
    size = max(max(xs) - min(xs), max(ys) - min(ys)) / (1.0 - 2.0 * MARGIN)
    cam.location = right * (max(xs) + min(xs)) / 2 + up * (max(ys) + min(ys)) / 2 + view_dir() * CAM_DIST
    cam.data.ortho_scale = size
    return size


def build(name, variant=None):
    """Собрать предмет: коллекция, детали, контуры, кадр. Возвращает объекты деталей."""
    import item_models as M
    cam = bpy.context.scene.camera
    coll = bpy.data.collections.new("item_" + name)
    bpy.context.scene.collection.children.link(coll)
    parts, pose = M.ITEMS[name](**(variant or {}))
    obs = [p.build(coll, pose) for p in parts]
    px = frame(cam, obs) / RES
    for ob in [o for o in obs if o["line"]]:
        hull(ob, coll, OUTLINE_IN * px, 0.0, "_line")
        hull(ob, coll, OUTLINE_OUT * px, 0.5, "_rim")
    return obs, coll


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def clay(obs, coll, stem):
    """Форма отдельно от шейдера: серая глина с трёх сторон, без контуров."""
    sc = bpy.context.scene
    keep = set(obs)
    for o in coll.objects:
        o.hide_render = o not in keep
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light, sh.color_type, sh.show_cavity = "STUDIO", "SINGLE", True
    sh.single_color = (0.72, 0.72, 0.74)
    base = [o.matrix_world.copy() for o in obs]
    for i, yaw in enumerate((0, 70, 180)):
        for o, m in zip(obs, base):
            o.matrix_world = Matrix.Rotation(math.radians(yaw), 4, "Z") @ m
        frame(sc.camera, obs)
        render("%s_clay%d.png" % (stem, i))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    import item_models as M
    p = argparse.ArgumentParser()
    p.add_argument("--item", nargs="*", default=list(M.ITEMS))
    p.add_argument("--variants", action="store_true", help="ещё и варианты цвета (item_models.VARIANTS)")
    p.add_argument("--export", action="store_true", help="принятое — в игру: все варианты в assets/items")
    p.add_argument("--clay", action="store_true")
    p.add_argument("--res", type=int, default=RES)
    p.add_argument("--out", default=OUT)
    p.add_argument("--save", action="store_true")
    a = p.parse_args(argv)
    out = B.resolve(GAME if a.export else a.out)
    os.makedirs(out, exist_ok=True)
    many = a.variants or a.export
    # у предмета с вариантами в игру идут только они: базовый вид повторяет первый вариант
    jobs = [(n, "", None) for n in a.item if not (many and n in M.VARIANTS)]
    if many:
        jobs += [(n, "_" + k, v) for n in a.item for k, v in M.VARIANTS.get(n, {}).items()]
    setup(a.res)
    for i, (name, suffix, variant) in enumerate(jobs):
        obs, coll = build(name, variant)
        stem = os.path.join(out, "item_" + name + suffix)
        if a.clay:
            clay(obs, coll, stem)
        else:
            render(stem + ".png")
        coll.hide_render = True
    if a.save:
        # для просмотра руками: предметы в ряд, контуры силуэта отодвинуты и в виде сбоку мешают — спрятаны
        for i, coll in enumerate(c for c in bpy.context.scene.collection.children):
            coll.hide_render = False
            for o in coll.objects:
                o.location.x += i * 0.3
                if o.name.split(".")[0].endswith("_rim"):
                    o.hide_set(True)
        bpy.ops.wm.save_as_mainfile(filepath=B.resolve(BLEND))


if __name__ == "__main__":
    main()
