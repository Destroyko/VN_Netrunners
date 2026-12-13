"""Открытая книга Джейн — вещь сцены `prop_book_jane` (поза `jane_bed_book`, на кисть ставит `wear`).

Книги на полке у неё закрытые, а в позе она читает — нужна раскрытая. Форма простая, в кадре книга мелкая:
две обложки под небольшим углом от корешка и на каждой блок страниц с выпуклым верхом.

Оси сетки: y — вдоль корешка (верх книги +y), x — поперёк разворота (корешок при x = 0), z — к читателю
(страницы смотрят в +z). В этих осях записана матрица `wear` в позе, поэтому центр и оси при пересборке
сохраняются. Объект скрыт: в кадре видна только копия на кисти.

В открытом Blender: `import book_prop as BK; BK.build()`.
"""

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

NAME = "prop_book_jane"
COLL = "Джейн · декор"
PAGE = (0.125, 0.19)                    # страница: ширина, высота
COVER_T = 0.003                         # толщина обложки
BLOCK_T = 0.011                         # толщина половины блока страниц у корешка
OPEN = 18.0                             # каждая половина поднята от плоскости на столько градусов
MAT = {"cover": "pal_paper_blue_deep", "pages": "pal_paper_cream"}


def _half(bm, side):
    """Половина разворота: обложка и блок страниц; side = +1 справа от корешка, −1 слева."""
    w, h = PAGE
    known = set(bm.faces)
    res = bmesh.ops.create_cube(bm, size=1.0)
    for v in res["verts"]:
        v.co = Vector((side * (v.co.x + 0.5) * (w + 0.004), v.co.y * (h + 0.006), (v.co.z - 0.5) * COVER_T))
    cover = set(bm.faces) - known
    known = set(bm.faces)
    # блок страниц: верх выпуклый — у корешка толще, к краю тоньше (страницы изгибаются)
    seg = 6
    grid = bmesh.ops.create_grid(bm, x_segments=seg, y_segments=1, size=0.5)
    for v in grid["verts"]:
        u = v.co.x + 0.5                                    # 0 у корешка, 1 у края
        z = BLOCK_T * (0.45 + 0.55 * math.cos(math.radians(90 * u)))
        v.co = Vector((side * u * w, v.co.y * h, z))
    top = list(set(bm.faces) - known)
    ext = bmesh.ops.extrude_face_region(bm, geom=top)
    for g in ext["geom"]:
        if isinstance(g, bmesh.types.BMVert):
            g.co.z = 0.0
    pages = set(bm.faces) - known
    rot = Matrix.Rotation(math.radians(side * -OPEN), 4, "Y")
    for v in set(v for f in cover | pages for v in f.verts):
        v.co = rot @ v.co
    return cover, pages


def _mesh():
    bm = bmesh.new()
    covers, pages = set(), set()
    for side in (1, -1):
        c, p = _half(bm, side)
        covers |= c
        pages |= p
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    for f in bm.faces:
        f.material_index = 1 if f in pages and f not in covers else 0
    me = bpy.data.meshes.new(NAME)
    bm.to_mesh(me)
    bm.free()
    for key in ("cover", "pages"):
        me.materials.append(bpy.data.materials.get(MAT[key]) or bpy.data.materials.get("pal_fabric_cream"))
    return me


def build():
    ob = bpy.data.objects.get(NAME)
    if ob is None:
        ob = bpy.data.objects.new(NAME, _mesh())
        bpy.data.collections[COLL].objects.link(ob)
        ob.matrix_world = Matrix.Translation((3.9, 7.2, 1.25))   # у её полки; в кадрах не виден
        ob.hide_viewport = ob.hide_render = True
    else:
        old = ob.data
        ob.data = _mesh()
        if old.users == 0:
            bpy.data.meshes.remove(old)
    ob.data.name = NAME
    return ob
