from pathlib import Path
import bpy,sys,numpy as np
D=Path(__file__).parent
sys.path[:0]=[str(D),str(D.parents[3]/'tools'/'blockout')]
import gpu,jane_approved,character as ch,cardigan5,sprite_scene as sp,cloth_shadow
gpu.init();print(gpu.platform.renderer_get(),flush=True)
assert 'NVIDIA' in gpu.platform.renderer_get()
if not bpy.app.background:
    raise RuntimeError('Use a dedicated background Blender process')
D=Path(sys.argv[sys.argv.index('--')+1]).resolve()
D.mkdir(parents=True,exist_ok=True)
sp.RES_H=840
pose='jane_sprite_calm_outdoor'
objs=sp.build('jane','outdoor',pose)
for obj in objs: obj['jane_pose']=pose
ch.apply_emotion(objs,'neutral')
sc=bpy.context.scene
jane_approved.apply(objs)
cardigan5.apply(objs)
sc.eevee.taa_render_samples=10
assert max(sc.render.resolution_y,sc.render.resolution_x)<2000
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(D/'cardigan5.blend'),copy=True,compress=True)
sp.OUTLINE_PX*=.6
shadow=cloth_shadow.apply
cloth_shadow.apply=lambda objs,path:shadow(objs,path,shift=(1,4))
sp.render(objs,str(D/'cardigan5.png'))
sc.camera.location.z=1.156
sc.camera.data.ortho_scale=.67
sc.render.resolution_x=960;sc.render.resolution_y=835
sc.render.filepath=str(D/'cardigan5-detail.png')
bpy.ops.render.render(write_still=True)
