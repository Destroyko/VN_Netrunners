"""Проверка формы одежды: одна вещь без тела и комнаты, простой материал, студийный свет, ортокамера.

Сохранено из пробы Codex 19.12.2026 (папка assets/_source/codex-bed), подход — docs/art/cloth-approach.md.
Рабочая папка для pose.blend и результатов — переменная CLOTH_WORK, вне репозитория.
"""
import bpy,os,sys
from pathlib import Path
from mathutils import Vector
D=Path(os.environ['CLOTH_WORK']).resolve()
name=Path(bpy.data.filepath).stem
name={'study':'after','pose':'before'}.get(name,name)
s=bpy.data.scenes.new('Проверка силуэта')
s.render.engine='CYCLES'
cp=bpy.context.preferences.addons['cycles'].preferences
cp.compute_device_type='OPTIX'
cp.get_devices()
for d in cp.devices:d.use=d.type=='OPTIX'
assert any(d.use and d.type=='OPTIX' for d in cp.devices)
print([d.name for d in cp.devices if d.use],flush=True)
s.cycles.device='GPU'
s.cycles.samples=48
s.cycles.max_bounces=3
s.cycles.denoiser='OPTIX'
s.cycles.use_denoising=True
s.render.resolution_percentage=100
s.render.resolution_x=800
s.render.resolution_y=720
s.render.image_settings.file_format="PNG"
s.world=bpy.data.worlds.new("Studio")
s.world.color=(.098,.115,.15)
s.view_settings.view_transform='AgX'
s.view_settings.look='AgX - Medium High Contrast'
bpy.context.view_layer.update()
dg=bpy.context.evaluated_depsgraph_get()
ob=next(o for o in bpy.data.objects if o.get("study_jane") and o.name.startswith("Body") and not o.get("ch_outline_of"))
mesh=bpy.data.meshes.new_from_object(ob.evaluated_get(dg),preserve_all_data_layers=True,depsgraph=dg)
sample=bpy.data.objects.new("Одежда",mesh)
s.collection.objects.link(sample)
sample.matrix_world=ob.matrix_world
if name!='before':sample.location.z+=.039
# Keep VRoid's alpha cutouts and fabric maps, but use diffuse for this inspection.
for i,m in enumerate(list(mesh.materials)):
    if not m:continue
    mat=bpy.data.materials.new("Preview")
    mat.use_nodes=True
    tree=mat.node_tree;tree.nodes.clear()
    out=tree.nodes.new("ShaderNodeOutputMaterial")
    tr=tree.nodes.new("ShaderNodeBsdfTransparent")
    if "CLOTH" in m.name:
        src=next(n for n in m.node_tree.nodes if n.type=='TEX_IMAGE' and n.image and n.outputs['Alpha'].is_linked)
        tex=tree.nodes.new('ShaderNodeTexImage');tex.image=src.image
        dif=tree.nodes.new('ShaderNodeBsdfDiffuse')
        mix=tree.nodes.new('ShaderNodeMixShader')
        tree.links.new(tex.outputs[0],dif.inputs[0])
        tree.links.new(tex.outputs[1],mix.inputs[0])
        tree.links.new(tr.outputs[0],mix.inputs[1])
        tree.links.new(dif.outputs[0],mix.inputs[2])
        tree.links.new(mix.outputs[0],out.inputs[0])
    else:tree.links.new(tr.outputs[0],out.inputs[0])
    mesh.materials[i]=mat
def item(label,data,loc,aim):
    ob=bpy.data.objects.new(label,data);s.collection.objects.link(ob)
    ob.location=loc
    ob.rotation_euler=(Vector(aim)-ob.location).to_track_quat('-Z','Y').to_euler()
    return ob
aim=(6.29,6.85,.769)
for loc,color,pow,size in [((5.61,7.12,1.54),(1,.86,.73),23,.43),((6.75,6.94,1.4),(.76,.87,1),13,.35),((6.14,6.16,1.14),(.88,.90,1),6,.70)]:
    la=bpy.data.lights.new("Софтбокс","AREA");la.energy=pow;la.color=color;la.size=size
    item('Свет',la,loc,aim)
s.camera=item('Камера',bpy.data.cameras.new('Деталь'),(5.42,5.92,1.73),aim)
s.camera.data.type='ORTHO';s.camera.data.ortho_scale=.74
s.render.filepath=str(D/(name+'-cloth.png'))
bpy.ops.render.render(write_still=True,scene=s.name)
