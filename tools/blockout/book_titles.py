"""«Надписи» на корешках и обложках книг: псевдотекст текстурой, на ближних книгах героя — выдуманные названия.

Разработчик (18.12.2026, ideas/inbox.md «Надписи на книгах»): книги в квартире — одноцветные бруски. Читать их с
ракурсов не нужно, но пустота заметна.

Как устроено. Рисунок — краска на самой книге: сетка не меняется (Line Art тот же), в воздухе и за краем ничего
висеть не может. Каждой сетке книги достаётся своя клетка общей картинки-атласа: полоска корешка и лицевая
обложка в настоящих пропорциях, координаты — слой UV `book_text`. Красный канал атласа — светлая краска, зелёный —
тёмная; группа узлов `VN_BookInk` осветляет или темнит ими ТОН книги до узла света, поэтому цвет надписи всегда
от цвета книги, и ночью она гаснет вместе с ней. Материал книги — копия палитрового (`pal_paper_X` →
`book_pal_paper_X`), сам палитровый не тронут: им покрашены и другие вещи.

Схема, размеры и краска — от имени сетки (зерно постоянное: повторный запуск даёт те же книги). Копии книг
гостиной на стеллаже и полке героя делят с ней сетку и получают те же надписи сами. Книги из `REAL` подписаны
настоящими словами; `build(real=False)` — псевдотекст везде.

В открытом Blender: `import book_titles as T; T.build()`, вернуть одноцветные — `T.clear()`.
Файл сцены скрипт не сохраняет. По умолчанию — книги гостиной, полка Джейн и журналы; другие:
`T.build(T.living_books() + T.other_books() + [ещё объекты])`. У каких корешок определить не удалось — в `skipped`.
"""

import os
import random
import tempfile
import zlib

import blf
import bpy
import imbuf
import numpy as np
from mathutils import Vector

UV = "book_text"
IMAGE = "book_titles_atlas"
GROUP = "VN_BookInk"
PREFIX = "book_"
SIZE = 4096
SPINE_PX = 2800                 # пикселей на метр: корешок 3 × 28 см — 84 × 784
COVER_PX = 1000
JANE_SHELF, MAGAZINES = "Hanging shelf", "Stacked Magazine Set"
STRENGTH = 0.8                  # общая сила краски
FONT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "fonts", "IBMPlexMono-SemiBold.ttf")
# Настоящие названия — только там, где в кадре комнаты героя буквы можно разобрать (разработчик, 22.12.2026):
# вблизи псевдобуквы похожи на незнакомый алфавит. Сетка → строки названия, автор или том; всё выдумано, английский
REAL = {
    "Cube.157": (("NETWORKS", "WITHOUT", "PANIC"), "VOL. 1"),
    "Cube.177": (("GHOST", "ROUTES"), "I. HALVERN"),
    "Cube.174": (("LAST", "NIGHT", "TRAM"), "O. BRASK"),
    "Cube.176": (("PACKETS", "& LANTERNS"), "R. QUILL"),
    "Cube.156": (("SLOW", "SIGNAL", "CITY"), "M. TARN"),
    "Cube.178": (("COLD", "START", "MANUAL"), "VOL. 2"),
    "Cube.186": (("RAIN ON", "COPPER"), "E. VOSK"),
    "Cube.180": (("PORT", "OF QUIET"), "L. ARDEN"),
    "Cube.209": (("SPARE", "KEYS"), "N. OLLER"),
    "Cube.211": (("BLUE", "HOUR", "SHIFT"), "J. MERROW"),
}
BLANK = 0.15                    # доля книг без надписей


def living_books():
    """Книги гостиной: одна модель (20 граней) в разных размерах."""
    return sorted((o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("TV Unit")
                   and len(o.data.polygons) == 20), key=lambda o: o.name)


def other_books():
    """Книги на полке Джейн, её журналы и журналы на столике гостиной. Полка и стеллаж героя — копии книг гостиной."""
    out = [o for name in (JANE_SHELF, MAGAZINES) for o in bpy.data.collections[name].all_objects
           if o.type == "MESH" and not o.hide_render and "paper" in _cover(o.data)[1]]
    return sorted(out + [o for o in bpy.data.objects if o.name.startswith("coffee_magazine")], key=lambda o: o.name)


# ---------- где у книги корешок ------------------------------------------------------

def _cover(me):
    """Слот и имя материала обложки: им покрыта большая часть книги, остальное — страницы."""
    area = {}
    for p in me.polygons:
        area[p.material_index] = area.get(p.material_index, 0.0) + p.area
    i = max(area, key=area.get)
    m = me.materials[i] if i < len(me.materials) else None
    return i, m.name if m else ""


SPINE_DOT = 0.75                # у тонких книг корешок сложен из двух граней под углом до 33°


def _axes(ob):
    """Оси самой книги, а не коробки вокруг неё: у прислонённых и лежащих книг наклон записан в сетке, и по коробке
    надпись съезжала за край корешка. Толщина — нормаль самой большой грани, высота — длинная сторона
    обложки (у стоящей книги — вверх)."""
    me = ob.data
    big = max(me.polygons, key=lambda p: p.area)
    t = big.normal.normalized()
    a = t.orthogonal().normalized()
    b = t.cross(a)
    co = np.array([v.co for v in me.vertices])
    pa, pb = co @ np.array(a), co @ np.array(b)
    best = None
    for k in range(180):                            # поворот с самым маленьким охватывающим прямоугольником
        c, s = np.cos(np.pi * k / 360), np.sin(np.pi * k / 360)
        x, y = np.ptp(pa * c + pb * s), np.ptp(pb * c - pa * s)
        if best is None or x * y < best[0]:
            best = (x * y, a * c + b * s if x > y else b * c - a * s)
    h = best[1]
    h = (h - t * h.dot(t)).normalized()
    if (ob.matrix_world.to_3x3() @ h).z < 0:
        h = -h
    return t, h, t.cross(h)


def _axes_living(me):
    """У модели гостиной порядок граней один: 8 и 9 — корешок, 12 и 13 — верхний обрез. По площади не угадать: низ у
    неё тоже цвета обложки, а у почти квадратных книг он не меньше корешка."""
    f = me.polygons
    out = (f[8].normal + f[9].normal).normalized()
    h = f[12].normal
    h = (h - out * h.dot(out)).normalized()
    return h, out


def _span(me, d):
    q = [v.co.dot(d) for v in me.vertices]
    return min(q), max(q)


def frame_of(ob):
    """Оси и размеры книги: t — толщина, w — наружу из корешка, h — высота. None — корешок непонятен."""
    me = ob.data
    slot = _cover(me)[0]
    if me in {o.data for o in living_books()}:
        h, out = _axes_living(me)
    elif len(me.polygons) == 6:                     # журнал-коробка: обложкой вверх
        h, out = Vector((0, 1, 0)), Vector((-1, 0, 0))
    else:
        t, h, w = _axes(ob)
        side = {}
        for name, d in (("w+", w), ("w-", -w)):     # корешок — наружная грань обложки; загнутые внутрь не считаем
            lo, hi = _span(me, d)
            side[name] = sum(p.area for p in me.polygons if p.material_index == slot and p.normal.dot(d) > SPINE_DOT
                             and p.center.dot(d) > hi - 0.1 * (hi - lo))
        if min(side.values()) > 0.6 * max(side.values()):
            return None                             # обложка видна с двух торцов — корешок не угадываем
        out = w if side["w+"] > side["w-"] else -w
        up = (ob.matrix_world.to_3x3() @ h.cross(out)).normalized().z
        if up < -0.7:                               # лежит — лицевой обложкой вверх
            h = -h
    t = h.cross(out)                                # вправо, если смотреть на корешок
    fr = {"t": t, "w": out, "h": h, "lo": {}, "hi": {}, "dim": {}}
    m = ob.matrix_world.to_3x3()
    for k in "twh":
        lo, hi = fr["lo"][k], fr["hi"][k] = _span(me, fr[k])
        fr["dim"][k] = (hi - lo) * (m @ fr[k]).length
    return fr


# ---------- рисунок ------------------------------------------------------------------

# «Буквы» — наборы штрихов (x0, y0, x1, y1) в долях буквы: похожи на письмо, настоящих слов не складывают
_L, _R, _T, _B, _M = (0, 0, .3, 1), (.7, 0, 1, 1), (0, .78, 1, 1), (0, 0, 1, .22), (0, .4, 1, .62)
GLYPHS = ((_L, _R, _T), (_L, _R, _M), (_L, _R, _B), (_L, _T), (_L, _T, _B), (_L, _T, _M, _B), (_L, _R, _T, _B),
          ((.35, 0, .65, 1), _T), ((.35, 0, .65, 1),), (_R, _T, _M), (_L, _M, (.7, 0, 1, .5)))


def _raster(text):
    """Строка шрифтом игры → доли краски, обрезано по буквам; строки сверху вниз."""
    i = blf.load(FONT)
    blf.size(i, 160)
    w, h = blf.dimensions(i, text)
    im = imbuf.new((int(w) + 80, 320))
    with blf.bind_imbuf(i, im, display_name="sRGB"):
        blf.position(i, 40, 90, 0)
        blf.color(i, 1, 1, 1, 1)
        blf.draw_buffer(i, text)
    path = os.path.join(tempfile.gettempdir(), "book_title_line_%d.png" % os.getpid())
    imbuf.write(im, filepath=path)
    img = bpy.data.images.load(path, check_existing=False)
    a = np.array(img.pixels[:], np.float32).reshape(img.size[1], img.size[0], 4)[::-1, :, 0]
    bpy.data.images.remove(img)
    os.remove(path)
    ys, xs = np.where(a > 0.5)
    return a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]


def _resize(a, h, w):
    """Уменьшение усреднением: буквы без лесенки."""
    c = np.pad(a, ((1, 0), (1, 0))).cumsum(0).cumsum(1)
    y, x = np.linspace(0, a.shape[0], h + 1), np.linspace(0, a.shape[1], w + 1)
    def at(yy, xx):
        y0, x0 = np.minimum(yy.astype(int), a.shape[0] - 1), np.minimum(xx.astype(int), a.shape[1] - 1)
        fy, fx = (yy - y0)[:, None], (xx - x0)[None]
        g = lambda i, j: c[np.ix_(i, j)]
        return (g(y0, x0) * (1 - fy) * (1 - fx) + g(y0 + 1, x0) * fy * (1 - fx)
                + g(y0, x0 + 1) * (1 - fy) * fx + g(y0 + 1, x0 + 1) * fy * fx)
    q = at(y, x)
    return (q[1:, 1:] - q[:-1, 1:] - q[1:, :-1] + q[:-1, :-1]) / ((a.shape[0] / h) * (a.shape[1] / w))


class Cell:
    """Клетка атласа: оси x — поперёк, y — снизу вверх, в долях клетки. a — доля краски."""

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.a = np.zeros((h, w), np.float32)
        self.real = None                            # очередь настоящих строк вместо псевдотекста

    def rect(self, x0, y0, x1, y1, v=1.0):
        i0, i1 = int(round(y0 * self.h)), int(round(y1 * self.h))
        j0, j1 = int(round(x0 * self.w)), int(round(x1 * self.w))
        self.a[max(i0, 0):max(i1, i0 + 1), max(j0, 0):max(j1, j0 + 1)] = v

    def dot(self, x, y, r, v=1.0, ring=0.0):
        """Кружок издательства; r — доля ширины клетки."""
        yy, xx = np.mgrid[0:self.h, 0:self.w]
        d = np.hypot(xx + 0.5 - x * self.w, yy + 0.5 - y * self.h) / self.w
        self.a[(d <= r) & (d >= ring * r)] = v

    def words(self, rnd, x0, x1, y0, y1, v=1.0, along=True):
        """Строка псевдотекста в прямоугольнике: слова из штрихов-«букв» разной высоты.
        along — строка идёт вдоль корешка (сверху вниз), иначе поперёк, слева направо."""
        if self.real is not None:
            if self.real:
                self.text(self.real.pop(0), x0, x1, y0, y1, v, along)
            return
        cross = (x1 - x0) * self.w if along else (y1 - y0) * self.h      # высота строки в пикселях
        length = (y1 - y0) * self.h if along else (x1 - x0) * self.w
        step = max(cross * 0.62, 3.0)                                    # шаг букв
        n = int(length / step)
        pos, left = 0, rnd.randint(3, 8)
        while pos < n:
            if left == 0:
                pos += 1
                left = rnd.randint(2, 8)
                continue
            s0, s1 = pos * step / length, (pos + 0.76) * step / length
            tall = rnd.random() < 0.25                                   # буква с выносным элементом
            top = 1.0 if tall else 0.74
            for gx0, gy0, gx1, gy1 in rnd.choice(GLYPHS):
                l0, l1 = s0 + (s1 - s0) * gx0, s0 + (s1 - s0) * gx1      # вдоль строки
                c0, c1 = gy0 * top, gy1 * top                            # по высоте буквы
                if along:                                                # верх букв — вправо
                    self.rect(x0 + (x1 - x0) * c0, y1 - (y1 - y0) * l1, x0 + (x1 - x0) * c1, y1 - (y1 - y0) * l0, v)
                else:
                    self.rect(x0 + (x1 - x0) * l0, y0 + (y1 - y0) * c0, x0 + (x1 - x0) * l1, y0 + (y1 - y0) * c1, v)
            pos += 1
            left -= 1


def _text(self, line, x0, x1, y0, y1, v, along):
    a = _raster(line)
    bw, bh = (x1 - x0) * self.w, (y1 - y0) * self.h
    cross, length = (bw, bh) if along else (bh, bw)
    k = min(cross / a.shape[0], length / a.shape[1])           # целиком внутри своего прямоугольника
    a = _resize(a, max(int(a.shape[0] * k), 1), max(int(a.shape[1] * k), 1))
    if along:
        a = np.rot90(a, -1)                                    # сверху вниз, верх букв вправо
        j = int(x0 * self.w + (bw - a.shape[1]) / 2)
    else:
        j = int(x0 * self.w)
    i = int(y1 * self.h) - a.shape[0]                          # строка начинается у верхнего края
    a = a[::-1]
    old = self.a[i:i + a.shape[0], j:j + a.shape[1]]
    self.a[i:i + a.shape[0], j:j + a.shape[1]] = old * (1 - a) + v * a


Cell.text = _text


def draw_spine(rnd, w, h, thick, real=None):
    c = Cell(w, h)
    if real:
        c.real = [" ".join(real[0]), real[1]]
    scheme = rnd.choice(("line", "bands", "plaque", "block", "stack" if thick > 0.032 else "line"))
    a, b = (0.27, 0.73) if thick > 0.02 else (0.2, 0.8)
    if scheme == "line":
        end = rnd.uniform(0.38, 0.5)
        c.words(rnd, a, b, end, 0.92)
        if rnd.random() < 0.7:
            c.words(rnd, 0.36, 0.64, 0.2, end - 0.07, 0.75)
        c.dot(0.5, 0.09, 0.24, 0.9, ring=rnd.choice((0.0, 0.6)))
    elif scheme == "bands":
        for y in (0.9, 0.12):
            c.rect(0, y, 1, y + 0.022)
            c.rect(0, y - 0.022, 1, y - 0.014)
        c.words(rnd, a, b, rnd.uniform(0.3, 0.42), 0.84)
    elif scheme == "plaque":
        y0 = rnd.uniform(0.42, 0.52)
        c.rect(0, y0, 1, 0.9, 0.85)
        c.words(rnd, a, b, y0 + 0.04, 0.86, 0.0)
        c.words(rnd, 0.36, 0.64, 0.17, y0 - 0.08, 0.75)
        c.rect(0, 0.07, 1, 0.082)
    elif scheme == "block":
        y0 = rnd.uniform(0.74, 0.82)
        c.rect(0, y0, 1, 1, 0.8)
        c.dot(0.5, (y0 + 1) / 2, 0.24, 0.0)
        c.words(rnd, a, b, rnd.uniform(0.16, 0.3), y0 - 0.05)
    else:                                                       # толстая: короткие строки поперёк
        y, line = 0.88, 0.17 * w / h
        if real:
            c.real = [real[1], " ".join(real[0])]              # автор мелко сверху, название крупно вдоль
        for _ in range(1 if real else rnd.randint(2, 4)):
            c.words(rnd, 0.14, 0.86 if real else rnd.uniform(0.7, 0.86), y - line, y, along=False)
            y -= line * 1.6
        c.rect(0.14, y - 0.01, 0.86, y)
        c.words(rnd, *((0.27, 0.73) if real else (0.34, 0.66)), 0.2, y - 0.06 if real else y - 0.08, 0.8)
        c.dot(0.5, 0.09, 0.2, 0.9)
    return c.a, scheme


def draw_cover(rnd, w, h, real=None):
    c = Cell(w, h)
    if real:
        c.real = list(real[0]) + [real[1]]
    y, line = rnd.uniform(0.78, 0.88), 0.075
    for _ in range(len(real[0]) if real else rnd.randint(1, 3)):
        c.words(rnd, 0.12, 0.88 if real else rnd.uniform(0.6, 0.88), y - line, y, along=False)
        y -= line * 1.45
    c.words(rnd, 0.12, 0.5, y - 0.04, y - 0.005, 0.7, along=False)
    if rnd.random() < 0.6:
        c.dot(0.5, 0.32, rnd.uniform(0.14, 0.22), 0.7, ring=rnd.choice((0.0, 0.7)))
    else:
        c.rect(0.12, 0.16, 0.88, 0.17, 0.8)
    c.words(rnd, 0.12, 0.42, 0.07, 0.1, 0.7, along=False)
    return c.a


def draw_magazine(rnd, w, h):
    c = Cell(w, h)
    c.words(rnd, 0.08, 0.92, 0.84, 0.94, along=False)           # название во всю ширину
    c.rect(0.08, 0.81, 0.92, 0.815)
    c.rect(0.08, 0.3, 0.92, 0.76, 0.45)                         # картинка
    c.dot(rnd.uniform(0.35, 0.65), 0.55, rnd.uniform(0.16, 0.24), 0.85)
    c.rect(0.08, 0.3, 0.92, rnd.uniform(0.36, 0.44), 0.8)
    for y in (0.22, 0.16, 0.1):
        c.words(rnd, 0.08, rnd.uniform(0.45, 0.85), y, y + 0.032, 0.9, along=False)
    return c.a


# ---------- узлы и материалы ---------------------------------------------------------

def _ink_group():
    ng = bpy.data.node_groups.get(GROUP)
    if ng is None:
        ng = bpy.data.node_groups.new(GROUP, "ShaderNodeTree")
        ng.interface.new_socket("Tone", in_out="INPUT", socket_type="NodeSocketColor")
        ng.interface.new_socket("Tone", in_out="OUTPUT", socket_type="NodeSocketColor")
    ng.nodes.clear()
    N, K = ng.nodes.new, ng.links.new
    gi, go = N("NodeGroupInput"), N("NodeGroupOutput")
    uv = N("ShaderNodeUVMap")
    uv.uv_map = UV
    tex = N("ShaderNodeTexImage")
    tex.image = bpy.data.images[IMAGE]
    tex.extension = "CLIP"
    K(uv.outputs[0], tex.inputs["Vector"])
    sep = N("ShaderNodeSeparateColor")
    K(tex.outputs["Color"], sep.inputs[0])
    lite = N("ShaderNodeGamma")                     # корень: светлее, оттенок тот же
    lite.inputs[1].default_value = 0.5
    K(gi.outputs[0], lite.inputs[0])
    dark = N("ShaderNodeVectorMath")
    dark.operation = "SCALE"
    dark.inputs["Scale"].default_value = 0.3
    K(gi.outputs[0], dark.inputs[0])
    src = gi.outputs[0]
    for fac, col in ((sep.outputs[0], lite.outputs[0]), (sep.outputs[1], dark.outputs[0])):
        mix = N("ShaderNodeMix")
        mix.data_type = "RGBA"
        K(fac, mix.inputs[0])
        K(src, mix.inputs[6])
        K(col, mix.inputs[7])
        src = mix.outputs[2]
    K(src, go.inputs[0])
    for i, n in enumerate(ng.nodes):
        n.location = (i * 190, 0)
    return ng


def _book_material(src, ng):
    name = PREFIX + src.name
    old = bpy.data.materials.get(name)
    src.use_fake_user = True                        # иначе исходный цвет пропадёт из файла при сохранении
    m = src.copy()
    m.use_fake_user = False
    if old is not None:
        old.user_remap(m)
        bpy.data.materials.remove(old)
    m.name = name
    m["book_src"] = src.name
    m.asset_clear()
    nt = m.node_tree
    lg = next(n for n in nt.nodes if n.type == "GROUP" and "Tone" in n.inputs)
    link = lg.inputs["Tone"].links[0]
    ink = nt.nodes.new("ShaderNodeGroup")
    ink.node_tree = ng
    ink.location = (lg.location.x - 180, lg.location.y - 160)
    nt.links.new(link.from_socket, ink.inputs[0])
    nt.links.new(ink.outputs[0], lg.inputs["Tone"])
    return m


# ---------- сборка -------------------------------------------------------------------

def clear():
    """Вернуть палитровые материалы, убрать слой UV, картинку и копии."""
    for m in [m for m in bpy.data.materials if m.get("book_src")]:
        src = bpy.data.materials.get(m["book_src"])
        if src is not None:
            m.user_remap(src)
            bpy.data.materials.remove(m)
        else:                                       # палитровый без пользователей Blender при сохранении выбросил
            nt = m.node_tree
            ink = next(n for n in nt.nodes if n.type == "GROUP" and n.node_tree and n.node_tree.name == GROUP)
            nt.links.new(ink.inputs[0].links[0].from_socket, ink.outputs[0].links[0].to_socket)
            nt.nodes.remove(ink)
            m.name = m["book_src"]
            del m["book_src"]
    for me in bpy.data.meshes:
        if UV in me.uv_layers:
            me.uv_layers.remove(me.uv_layers[UV])
    for coll, name in ((bpy.data.node_groups, GROUP), (bpy.data.images, IMAGE)):
        if name in coll:
            coll.remove(coll[name])


def build(objects=None, real=True):
    clear()
    objects = living_books() + other_books() if objects is None else objects
    books, skipped, seen = [], [], set()
    for ob in objects:
        if ob.data.name in seen:
            continue
        seen.add(ob.data.name)
        fr = frame_of(ob)
        if fr is None:
            skipped.append(ob.name)
        else:
            books.append((ob, fr))

    atlas = np.zeros((SIZE, SIZE, 4), np.float32)
    atlas[..., 3] = 1.0
    cur = {"x": 8, "y": 8, "row": 0}                # левый нижний угол пустой: туда смотрят грани без рисунка

    def place(a, ch):
        h, w = a.shape
        if cur["x"] + w + 4 > SIZE:
            cur["x"], cur["y"], cur["row"] = 8, cur["y"] + cur["row"] + 4, 0
        x, y = cur["x"], cur["y"]
        if y + h > SIZE:
            raise RuntimeError("атлас полон: уменьшить SPINE_PX / COVER_PX")
        atlas[y:y + h, x:x + w, ch] = a
        cur["x"] += w + 4
        cur["row"] = max(cur["row"], h)
        return x, y, w, h

    plan, schemes = [], {}
    for ob, fr in books:
        rnd = random.Random(zlib.crc32(ob.data.name.encode()))
        t, w, h = (fr["dim"][k] for k in "twh")
        cov = ob.data.materials[_cover(ob.data)[0]]
        magazine = "magazine" in ob.name.lower()
        r, g, b = cov.diffuse_color[:3]
        ch = 0 if 0.2126 * r + 0.7152 * g + 0.0722 * b < 0.24 else 1       # тёмной книге светлая краска и наоборот
        k = STRENGTH * rnd.uniform(0.7, 1.0)
        words = REAL.get(ob.data.name) if real else None
        if rnd.random() < BLANK and not magazine:
            sp = np.zeros((max(int(h * SPINE_PX), 8), max(int(t * SPINE_PX), 8)), np.float32)
            cv, name = np.zeros((8, 8), np.float32), "blank"
        else:
            sp, name = draw_spine(rnd, max(int(t * SPINE_PX), 8), int(h * SPINE_PX), t, words)
            cv = draw_magazine(rnd, int(w * COVER_PX), int(h * COVER_PX)) if magazine else draw_cover(rnd, int(w * COVER_PX), int(h * COVER_PX), words)
        schemes[name] = schemes.get(name, 0) + 1
        plan.append((ob, fr, sp * k, cv * k, ch))
    cells = [None] * len(plan)
    for i, (ob, fr, sp, cv, ch) in enumerate(plan):
        cells[i] = [place(sp, ch), None]
    cur.update(x=8, y=cur["y"] + cur["row"] + 4, row=0)
    for i, (ob, fr, sp, cv, ch) in enumerate(plan):
        cells[i][1] = place(cv, ch)

    img = bpy.data.images.new(IMAGE, SIZE, SIZE, alpha=False, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(atlas.ravel())
    img.update()
    img.pack()
    ng = _ink_group()
    mats = {}
    for (ob, fr, *_), (spc, cvc) in zip(plan, cells):
        me = ob.data
        act = me.uv_layers.active
        act = act.name if act else None
        uv = me.uv_layers.new(name=UV, do_init=False)
        if act:
            me.uv_layers.active = me.uv_layers[act]
            uv = me.uv_layers[UV]
        slot = _cover(me)[0]
        for p in me.polygons:
            n, at = p.normal, {k: (p.center.dot(fr[k]) - fr["lo"][k]) / (fr["hi"][k] - fr["lo"][k]) for k in "tw"}
            cover = p.material_index == slot
            spine = cover and n.dot(fr["w"]) > SPINE_DOT and at["w"] > 0.85
            front = cover and n.dot(fr["t"]) > 0.9 and at["t"] > 0.5        # лицевая обложка — справа от корешка
            for li in p.loop_indices:
                v = me.vertices[me.loops[li].vertex_index].co
                f = {k: (v.dot(fr[k]) - fr["lo"][k]) / (fr["hi"][k] - fr["lo"][k]) for k in "twh"}
                if not (spine or front):
                    uv.data[li].uv = (0.0005, 0.0005)
                    continue
                u, c = (f["t"], spc) if spine else (1 - f["w"], cvc)        # на лицевой корешок слева
                uv.data[li].uv = ((c[0] + u * c[2]) / SIZE, (c[1] + f["h"] * c[3]) / SIZE)
        src = me.materials[slot]
        if src.name not in mats:
            mats[src.name] = _book_material(src, ng)
        me.materials[slot] = mats[src.name]
    return {"books": len(plan), "schemes": schemes, "skipped": skipped, "materials": len(mats),
            "atlas_used": round((cur["y"] + cur["row"]) / SIZE, 2)}


if __name__ == "__main__":
    print("[book_titles] %s" % build())
