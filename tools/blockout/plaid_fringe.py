"""Бахрома пледа: вместо прямоугольных хвостиков (через клетку) — тонкие нити, по две на клетку края.

Хвостик-прямоугольник шириной в клетку сетки читался как зубцы (разработчик 17.12.2026). Нить начинается на всю
ширину корня (соседние делят вершины, ткань не рвётся), у края сразу сужается — узелок, дальше тонкая; длина
чуть разная, чтобы край не выглядел гребёнкой.

В clothes.blend: выделить плед (режим объекта, кадр 1 — до падения), Текстовый редактор → Открыть этот файл →
Запустить скрипт (Alt+P). Меняется исходная сетка, симуляцию затем запустить заново.
Настройки — константы ниже. Повторный запуск снимает прежние кисточки и ставит новые; со SPLIT = 2 — только на
исходном пледе (иначе корни делятся ещё раз): вернуть исходный — Ctrl+Z."""

import bmesh
import bpy

TIP = 0.4         # ширина нити — доля ширины корня
KNOT = 0.2        # доля длины, на которой корень сужается до нити (узелок у края)
LEN = 1.0         # длина кисточки — доля длины прежней бахромы
JITTER = 0.15     # разброс длины ± доля
SEGMENTS = 5      # отрезков вдоль кисточки (ткани нужно, чтобы гнуться)
SPLIT = 2         # кисточек на клетку: 1 или 2 (вдвое мельче, корень делится средней вершиной)
SEED = 7


def rows_by_y(bm):
    rows = {}
    for f in bm.faces:
        rows.setdefault(round(f.calc_center_median().y, 4), []).append(f)
    return rows


def main():
    ob = bpy.context.active_object
    if ob is None or ob.type != "MESH":
        raise RuntimeError("выделите плед")
    me = ob.data
    bm = bmesh.new(); bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    rows = rows_by_y(bm)
    full = max(len(v) for v in rows.values())
    body = sorted(k for k, v in rows.items() if len(v) == full)
    dy = (body[-1] - body[0]) / (len(body) - 1)
    ylo, yhi = body[0] - dy / 2, body[-1] + dy / 2
    fringe = [f for k, v in rows.items() if len(v) != full for f in v]
    mat = max(set(f.material_index for f in fringe), key=[f.material_index for f in fringe].count) if fringe else 0
    smooth = any(f.smooth for f in bm.faces)
    # длина прежней бахромы — от края полотна; запоминается в объекте, чтобы повторный запуск её не наращивал
    if "fringe_len" not in ob:
        ob["fringe_len"] = max((ylo - v.co.y if v.co.y < ylo else v.co.y - yhi) for f in fringe for v in f.verts) \
            if fringe else 3 * dy
    old_len = ob["fringe_len"]
    # старая бахрома и вершины, которые остались без граней
    bmesh.ops.delete(bm, geom=fringe, context="FACES")
    import random
    rnd = random.Random(SEED)
    eps = dy * 0.25
    for y0, sgn in ((ylo, -1.0), (yhi, 1.0)):
        edge = sorted((v for v in bm.verts if abs(v.co.y - y0) < eps and v.link_faces), key=lambda v: v.co.x)
        roots = []
        for a, b in zip(edge, edge[1:]):
            if SPLIT == 2:
                # средняя вершина корня: грань края становится пятиугольником, ткань это выдерживает
                _, mid = bmesh.utils.edge_split(bm.edges.get((a, b)), a, 0.5)
                roots += [(a, mid), (mid, b)]
            else:
                roots.append((a, b))
        for a, b in roots:
            w = (b.co - a.co).length
            cx = (a.co.x + b.co.x) / 2; z = (a.co.z + b.co.z) / 2
            L = old_len * LEN * (1 + JITTER * (2 * rnd.random() - 1))
            prev = (a, b)
            for k in range(1, SEGMENTS + 1):
                t = k / SEGMENTS
                hw = w / 2 * (TIP + (1 - TIP) * max(0.0, 1 - t / KNOT))
                y = y0 + sgn * L * t
                l = bm.verts.new((cx - hw, y, z)); r = bm.verts.new((cx + hw, y, z))
                f = bm.faces.new((prev[0], prev[1], r, l) if sgn < 0 else (prev[1], prev[0], l, r))
                f.material_index = mat; f.smooth = smooth
                prev = (l, r)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free(); me.update()
    print("бахрома:", "клетка", round(dy, 4), "длина", round(old_len, 3), "граней", len(me.polygons))


main()
