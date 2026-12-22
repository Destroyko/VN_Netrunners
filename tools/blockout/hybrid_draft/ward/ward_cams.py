"""Ракурсы палаты для вступления (позиция, цель, объектив) и мелкие правки сцены на время рендера."""
import bpy, math, mathutils
CAMS = {   # позиция, цель, объектив, состояние палаты
 "wake": ((0,0.02,1.08),(0,3.4,0.75),20,"bed"),
 "talk": ((0,0.02,1.05),(0.75,1.35,1.30),24,"bed"),
 "exit": ((-0.75,2.45,1.65),(1.5,2.57,1.19),19.5,"exit"),
}
def fix():
    """Правки сцены: грудь героя под одеялом видна (иначе под краем пустота), за дверью глухо (свет не течёт в щель)."""
    if bpy.data.objects.get("ward_door_block"): return
    b = bpy.data.objects["ward_body"]; b["state"] = "bed"
    b.data.materials.clear(); b.data.materials.append(bpy.data.materials["ward_chair"])
    for p in b.data.polygons: p.use_smooth = True
    w = bpy.data.objects["ward_wall_far"].data.materials[0]
    v = [(x,y,z) for x in (1.57,1.75) for y in (2.0,3.45) for z in (-0.12,2.4)]
    me = bpy.data.meshes.new("ward_door_block")
    me.from_pydata(v, [], [(0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)]); me.materials.append(w)
    o = bpy.data.objects.new("ward_door_block", me); bpy.context.scene.collection.objects.link(o)
    pulse(); door_wall(); tap()
    fl = bpy.data.objects["ward_floor"]                     # пол заходит под дверь
    for vv in fl.data.vertices:
        if vv.co.x > 1.0: vv.co.x += 0.10
def door_wall():
    """Стена с дверью одним куском: на стыках трёх коробок Line Art оставлял чёрточки у углов наличника. Плинтус — до
    наличника: он заходил под него и проступал серым углом."""
    for k in "abc": bpy.data.objects["ward_wall_right_" + k].hide_render = True
    y0, y1, d0, d1, dh, h = -0.6, 3.4, 2.25, 3.15, 2.1, 3.0
    def slab(name, p, xs, like):
        n = len(p); me = bpy.data.meshes.new(name)
        me.from_pydata([(x, y, z) for x in xs for y, z in p], [],
                       [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)])
        me.materials.append(bpy.data.objects[like].data.materials[0])
        bpy.context.scene.collection.objects.link(bpy.data.objects.new(name, me))
    slab("ward_wall_right", [(y0, 0), (d0, 0), (d0, dh), (d1, dh), (d1, 0), (y1, 0), (y1, h), (y0, h)], (1.5, 1.62), "ward_wall_far")
    c = 0.07                                        # наличник — тоже одной рамкой
    for k in "abt": bpy.data.objects["ward_door_casing_" + k].hide_render = True
    slab("ward_door_casing", [(d0 - c, 0), (d0, 0), (d0, dh), (d1, dh), (d1, 0), (d1 + c, 0), (d1 + c, dh + c), (d0 - c, dh + c)], (1.48, 1.5), "ward_door_casing_a")
    for name, lim, side in (("ward_skirting_right_a", d0 - 0.07, 1), ("ward_skirting_right_b", d1 + 0.07, -1)):
        for v in bpy.data.objects[name].data.vertices:
            if (v.co.y - lim) * side > 0: v.co.y = lim
def tap():
    """Кран ниже: излив проходил сквозь полку под зеркалом (низ полки — 1,06 м), разработчик 22.12.2026."""
    for sp in bpy.data.objects["ward_tap_spout"].data.splines:
        for q in sp.points: q.co.z = 0.92 + (q.co.z - 0.92) * 0.55
    bpy.data.objects["ward_tap_lever"].location.z -= 0.04
def glow(name, rgb):
    m = bpy.data.materials.new(name); m.use_nodes = True; t = m.node_tree; t.nodes.clear()
    e = t.nodes.new("ShaderNodeEmission"); e.inputs["Color"].default_value = (*rgb, 1)
    t.links.new(e.outputs[0], t.nodes.new("ShaderNodeOutputMaterial").inputs["Surface"]); m.diffuse_color = (*rgb, 1)
    return m
def pulse():
    """Экран монитора у койки: тёмный фон, зелёный пульс и голубая волна дыхания."""
    scr = bpy.data.objects["ward_monitor_screen"]
    scr.data.materials.clear(); scr.data.materials.append(glow("ward_screen_bg", (0.012, 0.05, 0.06)))
    x0, x1, y = 0.90, 1.20, 2.177                      # экран: x 0,89–1,21, z 0,96–1,18, лицом к койке
    beat = [(0, 0), (.30, 0), (.36, .12), (.42, 0), (.48, 0), (.51, -.12), (.56, 1), (.61, -.30), (.65, 0), (.74, 0), (.81, .22), (.88, 0)]
    ecg = [(x0 + (x1 - x0) * (k + u) / 3, y, 1.095 + 0.055 * v) for k in range(3) for u, v in beat] + [(x1, y, 1.095)]
    wave = [(x0 + (x1 - x0) * i / 60, y, 1.005 + 0.014 * math.sin(i / 60 * 4 * math.pi)) for i in range(61)]
    for name, pts, rgb, r in (("ward_screen_ecg", ecg, (0.10, 0.95, 0.35), 0.0022), ("ward_screen_wave", wave, (0.15, 0.60, 0.95), 0.0016)):
        cu = bpy.data.curves.new(name, "CURVE"); cu.dimensions = "3D"; cu.bevel_depth = r
        sp = cu.splines.new("POLY"); sp.points.add(len(pts) - 1)
        for p, c in zip(sp.points, pts): p.co = (*c, 1)
        ob = bpy.data.objects.new(name, cu); cu.materials.append(glow(name, rgb)); ob["state"] = "bed"
        bpy.context.scene.collection.objects.link(ob)
def use(n):
    fix()
    loc, tgt, lens, st = CAMS[n]
    for o in bpy.data.objects:
        if o.name.startswith("ward_nurse"): o.hide_render = True
        elif o.get("state") is not None: o.hide_render = o["state"] != st
    co = bpy.data.objects.get("cam_"+n)
    if co is None:
        cd = bpy.data.cameras.new("cam_"+n); cd.lens = lens; cd.clip_start = 0.03
        co = bpy.data.objects.new("cam_"+n, cd); bpy.context.scene.collection.objects.link(co)
        co.location = loc
        co.rotation_euler = (mathutils.Vector(tgt)-mathutils.Vector(loc)).to_track_quat("-Z","Y").to_euler()
    bpy.context.scene.camera = co
