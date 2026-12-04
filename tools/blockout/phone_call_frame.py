"""Звонок: телефон у правого уха героя — накладка поверх кадра на время диалога (04.12.2026).

    & "...blender.exe" -b assets\\_source\\blockout\\smartphone_example.blend ^
        --python tools\\blockout\\phone_call_frame.py [-- --res 2560,1440 --samples 128 --blur 7 --raw]
    ... -- --setup     один раз: камера call_cam с комнатой фоном, файл сохраняется

Разработчик: герой держит телефон у правого уха; руки не видно, с правого края экрана торчит кусок
телефона, на экране — обычный экран разговора (аватар, значки, красная кнопка с трубкой). Глаз смотрит на сцену, поэтому телефон
слегка размыт. Один вариант света (дневной); вечерние и ночные — если понадобятся.

Модель — та же, что у `phone_frames.py`; рендер файл не меняет и не сохраняет (сохраняет только
`--setup`). Позу ставит разработчик руками: камера `call_cam` в файле модели (её создаёт `--setup`
в позе POSE, фоном — дневной кадр комнаты), телефон и камеру двигают в виде из камеры. Без неё
камера ставится по POSE от экрана телефона: повёрнута вбок (экран смотрит к уху, то есть влево),
наклонена (верх телефона уходит вправо, к уху) и сдвинута так, что телефон обрезан правым краем
кадра. Экран звонка рисуется в numpy (светится сам, свет комнаты его не меняет). Размытие и
обрезка — после рендера, в numpy.

Выход в `assets/ui/phone/`:
- `phone_call.png` — телефон, размытый, обрезанный по непрозрачному (правый край — край кадра);
- `phone_call.json` — где он лежит в кадре 2560×1440 (`x, y, w, h`), игра масштабирует под окно.
`--raw` дополнительно пишет неразмытый полный кадр в `renders/phone/phone_call_raw.png` для проверки.
"""

import json
import math
import os
import sys

import bpy
import mathutils
import numpy as np

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import palette as P  # noqa: E402
import phone_frames as F  # noqa: E402

ROOT = F.ROOT
OUT = os.path.join(ROOT, "assets", "ui", "phone")
RAW = os.path.join(F.OUT, "phone_call_raw.png")

# Поза телефона в кадре. yaw — поворот экрана от зрителя к уху (градусы), roll — наклон (верх вправо),
# dist — от камеры до экрана (м), lens — фокусное (мм, как у кадров комнаты по смыслу: близкий предмет),
# at — где в кадре центр экрана (доли ширины и высоты от левого верхнего угла)
POSE = {"yaw": 26.0, "roll": 18.0, "dist": 0.45, "lens": 30.0, "at": (0.91, 0.36)}
PHASE = "day"
CAMERA = "call_cam"
BACKDROP = os.path.join(ROOT, "assets", "backgrounds", "room", "bg_room_main_day_pc_off.png")
# Экран звонка (разработчик, 04.12.2026): как у обычного телефона во время разговора — строка
# состояния, круглый аватар с силуэтом, полоски вместо имени и времени (картинка одна на все звонки,
# а с размытием текст всё равно не читается), два ряда значков и красная кнопка с трубкой. Без бликов.
# Цвета — из палитры; strength — яркость свечения экрана.
SCREEN = {"bg": "blue_deep", "avatar": "grey", "figure": "silver", "text": "snow", "dim": "grey",
          "icon": "silver", "button": "red_vivid", "glyph": "snow", "strength": 1.0}
SCREEN_PX = 512


class Canvas:
    """Рисование заливками по расстоянию до фигуры: координаты в долях ширины экрана, y — сверху."""

    def __init__(self, w, h, colour):
        ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
        self.x = (xs + 0.5) / w
        self.y = (h - 1 - ys + 0.5) / w                 # строки Blender снизу вверх
        self.edge = 1.2 / w                             # сглаживание ~1 пиксель
        self.rgb = np.zeros((h, w, 3), np.float32)
        self.rgb[...] = rgb(colour)

    def fill(self, d, colour, alpha=1.0):
        cover = np.clip(0.5 - d / self.edge, 0.0, 1.0)[..., None] * alpha
        self.rgb = self.rgb * (1.0 - cover) + rgb(colour) * cover

    def circle(self, cx, cy, r):
        return np.hypot(self.x - cx, self.y - cy) - r

    def box(self, cx, cy, hw, hh, r=0.0):
        qx = np.abs(self.x - cx) - hw + r
        qy = np.abs(self.y - cy) - hh + r
        return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r

    def segment(self, ax, ay, bx, by, r):
        ex, ey = bx - ax, by - ay
        k = np.clip(((self.x - ax) * ex + (self.y - ay) * ey) / (ex * ex + ey * ey), 0.0, 1.0)
        return np.hypot(self.x - ax - k * ex, self.y - ay - k * ey) - r

    def ring(self, cx, cy, r, t, a0, a1):
        """Дуга окружности толщиной 2t между углами a0..a1 (градусы, 0 — вправо, против часовой, y вверх)."""
        d = np.abs(np.hypot(self.x - cx, self.y - cy) - r) - t
        ang = np.degrees(np.arctan2(-(self.y - cy), self.x - cx))
        return np.where((ang >= a0) & (ang <= a1), d, 1e3)


def rgb(name):
    return np.array(P.srgb(P.COLORS[name])[:3], np.float32)


def handset_sdf(c, cx, cy, size, tilt):
    """Трубка: дуга с наушником и микрофоном на концах (капсулы к центру дуги)."""
    a = math.radians(tilt)
    u = ((c.x - cx) * math.cos(a) + (c.y - cy) * math.sin(a)) / size
    v = (-(c.x - cx) * math.sin(a) + (c.y - cy) * math.cos(a)) / size
    v = -v                                              # y экрана вниз, дуга выгнута вверх
    centre, radius, band, span = (0.0, -1.15), 1.3, 0.2, math.radians(34.0)
    d = np.full(u.shape, 1e3, np.float32)
    for t in np.linspace(-span, span, 40):
        d = np.minimum(d, np.hypot(u - centre[0] - radius * math.sin(t), v - centre[1] - radius * math.cos(t)) - band)
    for sign in (-1.0, 1.0):
        t0, t1 = sign * span, sign * (span + math.radians(6.0))
        ax, ay = centre[0] + (radius + 0.06) * math.sin(t0), centre[1] + (radius + 0.06) * math.cos(t0)
        bx, by = centre[0] + (radius - 0.40) * math.sin(t1), centre[1] + (radius - 0.40) * math.cos(t1)
        ex, ey = bx - ax, by - ay
        k = np.clip(((u - ax) * ex + (v - ay) * ey) / (ex * ex + ey * ey), 0.0, 1.0)
        d = np.minimum(d, np.hypot(u - ax - k * ex, v - ay - k * ey) - 0.27)
    return d * size


def call_screen(w, h):
    """Экран звонка: RGBA float в линейном цвете, строки снизу вверх (как пиксели Blender)."""
    S = SCREEN
    c = Canvas(w, h, S["bg"])
    H = h / w                                           # высота экрана в долях ширины
    # строка состояния: точки сети слева, батарея справа
    for i in range(3):
        c.fill(c.circle(0.10 + i * 0.035, 0.07, 0.011), S["icon"])
    c.fill(c.box(0.86, 0.07, 0.04, 0.016, 0.006), S["icon"])
    # аватар: круг, в нём голова и плечи (плечи обрезаны кругом)
    ax, ay, ar = 0.5, H * 0.20, 0.21
    c.fill(c.circle(ax, ay, ar), S["avatar"])
    c.fill(c.circle(ax, ay - 0.05, 0.075), S["figure"])
    c.fill(np.maximum(c.circle(ax, ay + 0.17, 0.15), c.circle(ax, ay, ar)), S["figure"])
    # имя и время разговора — полоски
    c.fill(c.box(0.5, H * 0.345, 0.22, 0.022, 0.02), S["text"])
    c.fill(c.box(0.5, H * 0.39, 0.07, 0.013, 0.012), S["dim"])
    # первый ряд: микрофон, клавиатура, динамик
    r1, r2 = H * 0.52, H * 0.63
    cols = (0.22, 0.5, 0.78)
    mx = cols[0]
    c.fill(c.segment(mx, r1 - 0.035, mx, r1 + 0.0, 0.022), S["icon"])
    c.fill(c.ring(mx, r1 - 0.005, 0.04, 0.007, -180.0, 0.0), S["icon"])
    c.fill(c.segment(mx, r1 + 0.035, mx, r1 + 0.055, 0.007), S["icon"])
    for i in range(3):
        for j in range(3):
            c.fill(c.circle(cols[1] - 0.04 + i * 0.04, r1 - 0.04 + j * 0.04, 0.011), S["icon"])
    sx = cols[2] - 0.03
    c.fill(c.box(sx, r1, 0.014, 0.018, 0.003), S["icon"])
    tri = np.maximum(np.maximum(c.x - (sx + 0.04), -(c.x - sx)),
                     np.abs(c.y - r1) - (0.018 + (c.x - sx) * 0.9))
    c.fill(tri, S["icon"])
    for rr in (0.03, 0.055):
        c.fill(c.ring(sx + 0.03, r1, rr, 0.006, -45.0, 45.0), S["icon"])
    # второй ряд: плюс, видео-окна (сетка), контакт
    px = cols[0]
    c.fill(c.box(px, r2, 0.045, 0.007), S["icon"])
    c.fill(c.box(px, r2, 0.007, 0.045), S["icon"])
    c.fill(np.maximum(c.box(cols[1], r2, 0.045, 0.035, 0.006), -c.box(cols[1], r2 + 0.008, 0.035, 0.022, 0.003)),
           S["icon"])
    c.fill(c.box(cols[1], r2 + 0.008, 0.033, 0.005), S["icon"])
    c.fill(c.circle(cols[2], r2 - 0.02, 0.02), S["icon"])
    c.fill(np.maximum(c.circle(cols[2], r2 + 0.045, 0.04), c.y - (r2 + 0.045) - 0.0) , S["icon"])
    # красная кнопка с белой трубкой (лежит: разговор идёт, кнопка — положить трубку)
    by = H * 0.83
    c.fill(c.circle(0.5, by, 0.11), S["button"])
    c.fill(handset_sdf(c, 0.5, by + 0.012, 0.062, 0.0), S["glyph"])
    img = np.ones((h, w, 4), np.float32)
    img[..., :3] = c.rgb
    return img


def screen_plate(ob, centre, normal, up, right):
    """Экран звонка: картинка проецируется на грани экрана по его осям.

    Координаты картинки считаются из мировой позиции точки (проекция на «право» и «верх» экрана),
    поэтому скругление углов берётся от самой модели, а развёртка модели не нужна."""
    me = ob.data
    index = [i for i, sl in enumerate(ob.material_slots) if sl.material and sl.material.name == F.SCREEN_MATERIAL][0]
    pts = np.array([tuple(ob.matrix_world @ me.vertices[v].co)
                    for p in me.polygons if p.material_index == index for v in p.vertices])
    c = np.array(tuple(centre))
    ru = [(pts - c) @ np.array(tuple(axis)) for axis in (right, up)]
    x0, x1, y0, y1 = ru[0].min(), ru[0].max(), ru[1].min(), ru[1].max()
    w_px = SCREEN_PX
    h_px = int(round(SCREEN_PX * (y1 - y0) / (x1 - x0)))
    img = bpy.data.images.new("pc_screen", w_px, h_px, alpha=True, float_buffer=True)
    img.colorspace_settings.name = "Linear Rec.709"
    img.pixels.foreach_set(call_screen(w_px, h_px).ravel())
    img.pack()

    mat = bpy.data.materials.new("pc_screen")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    L = nt.links
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    rel = nt.nodes.new("ShaderNodeVectorMath")
    rel.operation = "SUBTRACT"
    rel.inputs[1].default_value = tuple(centre)
    L.new(geo.outputs["Position"], rel.inputs[0])
    uvs = []
    for axis, lo, hi in ((right, x0, x1), (up, y0, y1)):
        dot = nt.nodes.new("ShaderNodeVectorMath")
        dot.operation = "DOT_PRODUCT"
        dot.inputs[1].default_value = tuple(axis)
        L.new(rel.outputs[0], dot.inputs[0])
        m = nt.nodes.new("ShaderNodeMapRange")
        m.clamp = True
        m.inputs["From Min"].default_value = lo
        m.inputs["From Max"].default_value = hi
        L.new(dot.outputs["Value"], m.inputs["Value"])
        uvs.append(m)
    comb = nt.nodes.new("ShaderNodeCombineXYZ")
    L.new(uvs[0].outputs[0], comb.inputs["X"])
    L.new(uvs[1].outputs[0], comb.inputs["Y"])
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.extension = "EXTEND"
    L.new(comb.outputs[0], tex.inputs["Vector"])
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = SCREEN["strength"]
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    L.new(tex.outputs["Color"], em.inputs["Color"])
    L.new(em.outputs[0], out.inputs["Surface"])
    ob.material_slots[index].material = mat
    return mat


def camera(centre, normal, up, right, res):
    """Камера кадра. Если в файле есть `call_cam` (её ставит разработчик) — рендер с неё как есть;
    иначе — по POSE от экрана телефона."""
    sc = bpy.context.scene
    if CAMERA in bpy.data.objects:
        cam = bpy.data.objects[CAMERA]
    else:
        cam = pose_camera(centre, normal, up, right, res, "pc_cam")
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = True
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    return cam


def pose_camera(centre, normal, up, right, res, name):
    sc = bpy.context.scene
    yaw, roll = math.radians(POSE["yaw"]), math.radians(POSE["roll"])
    back = (normal * math.cos(yaw) + right * math.sin(yaw)).normalized()   # от экрана к камере
    view = -back
    cam_up = mathutils.Matrix.Rotation(-roll, 3, view) @ (up - view * up.dot(view)).normalized()
    cam_right = view.cross(cam_up).normalized()
    cd = bpy.data.cameras.new(name)
    cd.lens = POSE["lens"]
    cd.sensor_fit = "HORIZONTAL"
    cd.sensor_width = 36.0
    cd.clip_start = 0.01
    aspect = res[1] / res[0]
    cd.shift_x = -(POSE["at"][0] - 0.5)
    cd.shift_y = (POSE["at"][1] - 0.5) * aspect
    cam = bpy.data.objects.new(name, cd)
    sc.collection.objects.link(cam)
    cam.location = centre + back * POSE["dist"]
    cam.rotation_euler = mathutils.Matrix((cam_right, cam_up, back)).transposed().to_euler()
    return cam


def setup(centre, normal, up, right):
    """Один раз: камера `call_cam` в позе POSE с дневным кадром комнаты фоном — разработчик двигает
    телефон или камеру руками в виде из камеры и сохраняет файл. Повторно не пересоздаётся."""
    sc = bpy.context.scene
    if CAMERA in bpy.data.objects:
        print("[phone_call] %s уже есть" % CAMERA)
        return
    cam = pose_camera(centre, normal, up, right, (2560, 1440), CAMERA)
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = 2560, 1440
    img = bpy.data.images.load(BACKDROP)
    cd = cam.data
    cd.show_background_images = True
    bg = cd.background_images.new()
    bg.image = img
    bg.display_depth = "BACK"
    bg.alpha = 1.0
    cd.passepartout_alpha = 0.9
    bpy.ops.wm.save_mainfile()
    print("[phone_call] %s поставлена, файл сохранён" % CAMERA)


def box_blur(a, r, axis):
    """Сумма по окну 2r+1 вдоль оси через накопленную сумму, края — повтором крайнего пикселя."""
    pad = [(0, 0)] * a.ndim
    pad[axis] = (r + 1, r)
    c = np.cumsum(np.pad(a, pad, mode="edge"), axis=axis)
    n = a.shape[axis]
    hi = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=axis)
    lo = np.take(c, np.arange(0, n), axis=axis)
    return (hi - lo) / (2 * r + 1)


def soften(rgba, radius):
    """Размытие, близкое к гауссу (три прохода окна), по премультиплицированному цвету: края не темнеют."""
    if radius <= 0:
        return rgba
    pm = rgba.copy()
    pm[..., :3] *= pm[..., 3:4]
    r = max(1, int(round(radius / math.sqrt(3.0))))
    for _ in range(3):
        for axis in (0, 1):
            pm = box_blur(pm, r, axis)
    out = pm.copy()
    a = np.maximum(out[..., 3:4], 1e-6)
    out[..., :3] = np.where(out[..., 3:4] > 1e-6, out[..., :3] / a, 0.0)
    return np.clip(out, 0.0, 1.0)


def save(rgba, path):
    h, w = rgba.shape[:2]
    img = bpy.data.images.new(os.path.basename(path), w, h, alpha=True)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

    def opt(name, default):
        return argv[argv.index(name) + 1] if name in argv else default

    res = tuple(int(v) for v in opt("--res", "2560,1440").split(","))
    samples = int(opt("--samples", "128"))
    blur = float(opt("--blur", "7")) * res[0] / 2560.0     # радиус задан для кадра 2560
    out_dir = opt("--out", OUT)
    sc = bpy.context.scene
    ob = bpy.data.objects[F.BODY]
    centre, normal, up, right, _ = F.screen_frame(ob)
    if "--setup" in argv:
        setup(centre, normal, up, right)
        return
    F.rebuild_materials()
    screen_plate(ob, centre, normal, up, right)
    camera(centre, normal, up, right, res)
    F.lights(PHASE, centre, normal, up, right)
    sc.eevee.taa_render_samples = samples
    tmp = os.path.join(F.OUT, "phone_call_tmp.png")
    os.makedirs(F.OUT, exist_ok=True)
    F.render(tmp)
    img = bpy.data.images.load(tmp)
    w, h = img.size
    rgba = np.array(img.pixels[:], np.float32).reshape(h, w, 4)
    bpy.data.images.remove(img)
    os.remove(tmp)
    if "--raw" in argv:
        save(rgba, RAW)
    rgba = soften(rgba, blur)
    rows = np.where(rgba[..., 3].max(axis=1) > 0.004)[0]
    cols = np.where(rgba[..., 3].max(axis=0) > 0.004)[0]
    y0, y1 = rows.min(), rows.max() + 1                 # строки снизу вверх
    x0 = cols.min()
    crop = rgba[y0:y1, x0:w]
    os.makedirs(out_dir, exist_ok=True)
    save(crop, os.path.join(out_dir, "phone_call.png"))
    scale = 2560.0 / w
    info = {"frame": [2560, 1440],
            "x": int(round(x0 * scale)), "y": int(round((h - y1) * scale)),
            "w": int(round((w - x0) * scale)), "h": int(round((y1 - y0) * scale)),
            "note": "Телефон у уха на время звонка: картинка лежит в прямоугольнике x, y, w, h кадра "
                    "2560×1440 (правый край — край кадра), игра масштабирует под окно."}
    with open(os.path.join(out_dir, "phone_call.json"), "w", encoding="utf-8") as fh:
        json.dump(info, fh, ensure_ascii=False, indent=2)
    print("[phone_call] %s" % info)


if __name__ == "__main__":
    main()
