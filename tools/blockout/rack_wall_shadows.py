"""Тени вещей стеллажа героя на стене за ним (04.12.2026).

Разработчик: тени книг и ящиков не ложатся на стену позади полок, вещи будто наклеены. Причина:
стену за стеллажом освещают только большие мягкие источники (окно, заполняющий свет с потолка,
небо), их тени размыты до нуля, а cel-материал держит всю стену на одной ступени яркости; проход AO
считается по экрану и щель между вещью и стеной не видит (сила AO 1 и дальность 0,5 м — без
разницы). Поэтому тень дорисовывается тем же приёмом, что пятна на полу (`room_props.blob`):
- на стене за каждой вещью (ряд книг, стопка, ящики, корзина) и под каждой полкой — мягкий
  прямоугольник, плотный в середине и гаснущий к краям, не отбрасывает тень, рисуется поверх;
- чем дальше вещь от стены, тем тень слабее и шире; сдвиг чуть вниз (свет сверху) и от окна.

Накладки — дети своей вещи: тени вещей лежат в «Стеллаж · вещи» и в пустой комнате пропадают вместе
с вещами, тени полок — в коллекции самой полки. Повторный запуск пересоздаёт, `clear()` убирает.

В открытом Blender: `import rack_wall_shadows as W; W.build()`, убрать — `W.clear()`.
"""

import bmesh
import bpy
import mathutils

COLL = "Стеллаж · вещи"
PREFIX = "decal_rack_wall_"
WALL_X = 3.338                    # чуть перед стеной за стеллажом (стена — x 3,34)
GROUPS = {
    "books": ["rack_book_0%d" % k for k in range(8)],
    "stack": ["rack_book_stack_%d" % k for k in range(3)],
    "bin_0": ["rack_item_00_bin"],
    "bin_1": ["rack_item_01_bin"],
    "basket": ["rack_item_02_basket", "rack_item_02_basket_band1", "rack_item_02_basket_band2",
               "rack_item_02_basket_band3"],
    "crate": ["rack_item_03_crate", "rack_item_03_crate_lid"],
}
SHELF_PREFIX = "rack_shelf_"
# плотность у стены, на каком зазоре тень пропадает, рост и сдвиг на метр зазора
SHADOW = {"alpha": 0.6, "fade": 0.3, "grow": 0.5, "down": 0.35, "away": 0.25, "edge": 0.025}
SHELF_SHADOW = {"alpha": 0.45, "height": 0.05}


def clear():
    for ob in [o for o in bpy.data.objects if o.name.startswith(PREFIX)]:
        mesh = ob.data
        mat = ob.material_slots[0].material if ob.material_slots else None
        bpy.data.objects.remove(ob)
        if mesh is not None and mesh.users == 0:
            bpy.data.meshes.remove(mesh)
        if mat is not None and mat.users == 0:
            bpy.data.materials.remove(mat)


def _box(obs):
    pts = [o.matrix_world @ mathutils.Vector(c) for o in obs for c in o.bound_box]
    return ([min(p[i] for p in pts) for i in range(3)], [max(p[i] for p in pts) for i in range(3)])


def _material(name, alpha, soft):
    """Прямоугольная мягкая тень: по каждой оси плотная до края soft (доля), к краю гаснет."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.surface_render_method = "BLENDED"
    nt = mat.node_tree
    nt.nodes.clear()
    L = nt.links
    coord = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    L.new(coord.outputs["UV"], sep.inputs[0])
    falls = []
    for axis, s in zip(("X", "Y"), soft):
        d = nt.nodes.new("ShaderNodeMath")            # расстояние от середины: 0 .. 0,5
        d.operation = "SUBTRACT"
        d.inputs[1].default_value = 0.5
        L.new(sep.outputs[axis], d.inputs[0])
        a = nt.nodes.new("ShaderNodeMath")
        a.operation = "ABSOLUTE"
        L.new(d.outputs[0], a.inputs[0])
        f = nt.nodes.new("ShaderNodeMapRange")
        f.interpolation_type = "SMOOTHSTEP"
        f.clamp = True
        f.inputs["From Min"].default_value = 0.5 - s
        f.inputs["From Max"].default_value = 0.5
        f.inputs["To Min"].default_value = 1.0
        f.inputs["To Max"].default_value = 0.0
        L.new(a.outputs[0], f.inputs["Value"])
        falls.append(f)
    both = nt.nodes.new("ShaderNodeMath")
    both.operation = "MULTIPLY"
    L.new(falls[0].outputs[0], both.inputs[0])
    L.new(falls[1].outputs[0], both.inputs[1])
    k = nt.nodes.new("ShaderNodeMath")
    k.operation = "MULTIPLY"
    k.inputs[1].default_value = alpha
    L.new(both.outputs[0], k.inputs[0])
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    dark = nt.nodes.new("ShaderNodeEmission")
    dark.inputs["Color"].default_value = (0.0, 0.0, 0.0, 1.0)
    mix = nt.nodes.new("ShaderNodeMixShader")
    L.new(k.outputs[0], mix.inputs[0])
    L.new(tr.outputs[0], mix.inputs[1])
    L.new(dark.outputs[0], mix.inputs[2])
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    L.new(mix.outputs[0], out.inputs["Surface"])
    return mat


def _decal(name, y, z, alpha, soft, parent, coll=None):
    """Накладка на стене: прямоугольник y0..y1 × z0..z1 в плоскости x = WALL_X."""
    bm = bmesh.new()
    vs = [bm.verts.new((WALL_X, yy, zz)) for yy, zz in ((y[0], z[0]), (y[1], z[0]), (y[1], z[1]), (y[0], z[1]))]
    face = bm.faces.new(vs)
    uv = bm.loops.layers.uv.new("UV")
    for loop, co in zip(face.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
        loop[uv].uv = co
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(_material(name, alpha, soft))
    ob = bpy.data.objects.new(name, me)
    (coll or bpy.data.collections[COLL]).objects.link(ob)
    ob.visible_shadow = False
    ob.parent = parent
    ob.matrix_parent_inverse = parent.matrix_world.inverted()
    return ob


def _soft(size, edge):
    """Доля края по оси: ширина мягкого края edge, но не больше половины."""
    return tuple(min(0.5, edge / max(s, 1e-4)) for s in size)


def build():
    clear()
    made = []
    s = SHADOW
    for key, names in GROUPS.items():
        obs = [bpy.data.objects[n] for n in names if n in bpy.data.objects and not bpy.data.objects[n].hide_render]
        if not obs:
            continue
        lo, hi = _box(obs)
        gap = max(0.0, WALL_X - hi[0])
        alpha = s["alpha"] * max(0.0, 1.0 - gap / s["fade"])
        if alpha <= 0.0:
            continue
        grow = s["edge"] + gap * s["grow"]
        down, away = gap * s["down"], gap * s["away"]      # окно в +y: тень уходит к -y
        y = (lo[1] - grow - away, hi[1] + grow - away)
        z = (lo[2] - down, hi[2] + grow * 0.5 - down)     # снизу полка, тень не ниже неё
        z = (max(z[0], lo[2]), z[1])
        soft = _soft((y[1] - y[0], z[1] - z[0]), s["edge"] + gap * s["grow"])
        made.append(_decal(PREFIX + key, y, z, alpha, soft, obs[0]).name)
    # тонкая тень под каждой полкой: доска стоит вплотную к стене
    for ob in [o for o in bpy.data.objects if o.name.startswith(SHELF_PREFIX) and o.type == "MESH" and not o.hide_render]:
        lo, hi = _box([ob])
        h = SHELF_SHADOW["height"]
        y = (lo[1], hi[1])
        z = (lo[2] - h, lo[2] + h)                     # верхняя половина за доской, видна нижняя
        soft = (_soft((y[1] - y[0], 1.0), 0.02)[0], 0.5)
        made.append(_decal(PREFIX + ob.name, y, z, SHELF_SHADOW["alpha"], soft, ob,
                           coll=ob.users_collection[0]).name)
    return made


if __name__ == "__main__":
    print("[rack_wall_shadows] %s" % build())
