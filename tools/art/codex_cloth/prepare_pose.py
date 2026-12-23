"""Шаг 1: из apartment_lit.blend поставить Джейн в позу и сохранить отдельный pose.blend.

Сохранено из пробы Codex 19.12.2026 (папка assets/_source/codex-bed), подход — docs/art/cloth-approach.md.
Рабочая папка для pose.blend и результатов — переменная CLOTH_WORK, вне репозитория.
"""
import bpy,os,sys,numpy as np
from pathlib import Path
D=Path(os.environ['CLOTH_WORK']).resolve()
LIB=Path(__file__).resolve().parents[2]/'blockout'
sys.path.insert(0,str(LIB))
import character as CH, sprite_scene as SP
objs=CH.place_pose("jane_bed_book")
SP.smooth(list(objs)+[o for o in bpy.data.objects if o.get("ch_outline_of") and o not in objs])
for o in objs:o["study_jane"]=True
for o in bpy.data.objects:
 if o.name.startswith(("jane_floor_shadow","jane_contact")):o.hide_render=True
bpy.context.view_layer.update()
dg=bpy.context.evaluated_depsgraph_get()
out={}
for ob in list(objs)+[bpy.data.objects[n] for n in ('Pillow1_low','Pillow2_low','Bed_low','Cover_low')]:
 if ob.type!='MESH' or ob.get('ch_outline_of'):continue
 e=ob.evaluated_get(dg)
 m=e.data
 co=np.array([e.matrix_world@v.co for v in m.vertices])
 for i,mat in enumerate(m.materials):
  ids=list({v for p in m.polygons if p.material_index==i for v in p.vertices})
  if not ids:continue
  a=co[ids];print("GEO",ob.name,mat.name,len(a),a.min(0).round(3),a.max(0).round(3),flush=True)
  out[ob.name+'_'+str(i)]=a
np.savez(D/'points.npz',**out)
bpy.context.scene.camera=bpy.data.objects['frame_jane']
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(D/'pose.blend'),copy=True,relative_remap=True,compress=True)
