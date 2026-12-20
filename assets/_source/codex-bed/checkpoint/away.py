"""Apply once from the unturned pose. Set hidden=False for stock look_away."""
def apply(objs,face,hidden=True):
    import bpy,character as ch,sprite_scene as sp
    a=face.find_armature()
    for bone,t in sp.pose_data('jane_sprite_cross').get('emotion_bones',{}).get('look_away',{}).items():
        a.pose.bones[bone].rotation_quaternion=t['q']
    bpy.context.view_layer.update()
    ch.apply_emotion(objs,'look_away')
    sp.look_camera(objs,ch.emotion_look('look_away'))
    if hidden:expression(face)

def expression(face):
    import numpy as np
    keys=face.data.shape_keys.key_blocks
    keys['Fcl_BRW_Sorrow'].value=.14
    keys['Fcl_EYE_Sorrow'].value=.04
    keys['Fcl_EYE_Surprised'].value=.13
    label='Act • Скрытое беспокойство'
    if label not in keys:
        p=np.array([v.co for v in keys[0].data])
        brow=list({i for poly in face.data.polygons if 'FaceBrow' in face.data.materials[poly.material_index].name for i in poly.vertices})
        x=p[brow,0]
        w=np.exp(-((abs(x)-.013)/.018)**2)
        p[brow,2]+=.0027*w
        p[brow,0]-=.0018*np.sign(x)*w
        p[brow,1]-=.00065
        k=face.shape_key_add(name=label,from_mix=False)
        k.data.foreach_set('co',p.astype('f').ravel())
    keys[label].value=1
