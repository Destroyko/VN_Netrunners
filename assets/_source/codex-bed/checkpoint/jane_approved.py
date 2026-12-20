"""Jane v2 face only. Call apply(objs) once after character.place_pose or sprite_scene.build."""
import bpy
import numpy as np

def _base(objs):
    meshes=[o for o in objs if o.type=='MESH' and not o.get('ch_outline_of')]
    ob=next(o for o in meshes if any('Face_00_SKIN' in s.name for s in o.material_slots))
    if ob.data.get('jane_refine_v1'):
        return ob
    if len(ob.data.vertices)!=4041 or not ob.data.shape_keys:
        raise ValueError('Recheck face mesh and UVs before applying Jane v2 corrections')
    if not any(o.get('ch_outline_of')==ob.name and o.data==ob.data for o in objs):
        raise ValueError('Expected shared face and outline mesh')
    materials=[s.material for s in ob.material_slots]
    nt=link=create=uv=port=None
    def material(part):
        nonlocal nt,link,create,uv,port
        mat=next(m for m in materials if m and m.name.startswith('ch_N00_') and part in m.name)
        nt=mat.node_tree;link=nt.links.new;create=nt.nodes.new
        group=next(n for n in nt.nodes if n.type=='GROUP' and n.inputs.get('Tone'))
        port=group.inputs['Tone']
        uv=create('ShaderNodeTexCoord').outputs['UV']
        return port.links[0].from_socket
    def gradient(s,stops):
        r=create('ShaderNodeValToRGB');g=r.color_ramp
        g.elements.remove(g.elements[1])
        for i,(t,col) in enumerate(stops):
            el=g.elements.new(t) if i else g.elements[0]
            el.position=t
            el.color=(*[(x/255)**2.2 for x in col],1)
        link(s,r.inputs[0]);return r.outputs[0]
    def color(a,b,t,mode='MIX'):
        r=create('ShaderNodeMixRGB');r.blend_type=mode
        for idx,v in enumerate((t,a,b)):
            if hasattr(v,'node'):link(v,r.inputs[idx])
            else:r.inputs[idx].default_value=v
        return r.outputs[0]
    def spot(cx,cy,w,h,soft=.6):
        cut=create('ShaderNodeVectorMath');cut.operation='SUBTRACT';link(uv,cut.inputs[0]);cut.inputs[1].default_value=(cx,cy,0)
        scale=create('ShaderNodeVectorMath');scale.operation='MULTIPLY';link(cut.outputs[0],scale.inputs[0]);scale.inputs[1].default_value=(1/w,1/h,0)
        length=create('ShaderNodeVectorMath');length.operation='LENGTH';link(scale.outputs[0],length.inputs[0])
        r=create('ShaderNodeMapRange');r.interpolation_type='SMOOTHSTEP'
        link(length.outputs['Value'],r.inputs[0]);r.inputs[1].default_value=soft;r.inputs[2].default_value=1;r.inputs[3].default_value=1;r.inputs[4].default_value=0
        return r.outputs[0]
    src=material('_EyeIris_')
    iris=gradient(src,[(0,(14,14,24)),(.024,(25,23,36)),(.044,(48,46,66)),(.073,(61,71,95)),(.16,(89,112,140)),(.285,(121,156,181)),(.48,(178,205,214)),(.85,(223,234,239))])
    iris=color(src,iris,.78)
    for x in (262,761):
        iris=color(iris,(.85,.91,1,1),spot((x-59)/1024,1-232/512,14/1024,13/512,.41))
    link(iris,port)
    face=material('_Face_00_SKIN')
    # Muted peach just below the eyes. Lip tint follows the existing UV mouth line.
    for x in (.335,.665):face=color(face,(1,.913,.895,1),spot(x,.391,.115,.065,0),'MULTIPLY')
    face=color(face,(.99,.78,.78,1),spot(.5,.239,.076,.009,0),'MULTIPLY')
    face=color(face,(1,.916,.92,1),spot(.5,.231,.055,.014,0),'MULTIPLY')
    # Gentle alar shadows and a small lower-lip reflection in Jane's UVs.
    for side in (-1,1):
        face=color(face,(.89,.82,.80,1),spot(.5+.020*side,.338,.013,.010,0),'MULTIPLY')
        face=color(face,(.72,.61,.61,1),spot(.5+.017*side,.337,.008,.0034,.03),'MULTIPLY')
        face=color(face,(.68,.56,.58,1),spot(.5+.048*side,.243,.017,.0034,0),'MULTIPLY')
    face=color(face,(.74,.60,.61,1),spot(.5,.242,.061,.004,0),'MULTIPLY')
    face=color(face,(1.15,1.24,1.22,1),spot(.5,.230,.018,.003,0),'MULTIPLY')
    link(face,port)
    basis=ob.data.shape_keys.key_blocks[0]
    co=np.array([v.co for v in basis.data])
    x,y,z=co.T*1000
    def ramp(t,a,b):
        u=np.clip((t-a)/(b-a),0.,1.)
        return u*u*(3-2*u)
    def key(label,dx,dz):
        k=ob.shape_key_add(name=label,from_mix=False)
        pos=co+np.stack((dx,dx*0,dz),1)*.001
        k.data.foreach_set('co',pos.astype('f').ravel());k.value=1
    # Exclude all separate eye parts, including their rest-pose geometry.
    safe=np.ones(len(x))
    for f in ob.data.polygons:
        name=ob.data.materials[f.material_index].name
        if 'Eye' in name or 'Brow' in name:safe[list(f.vertices)]=0
    weight=ramp(abs(x),10,40)*(1-ramp(abs(x),65,90))*(1-ramp(y,24,59))
    profile=np.exp(-((z-1421)/31)**2)*(1-ramp(z,1440,1462))
    key('Jane • Скулы и челюсть',-4.9*np.sign(x)*weight*profile*safe,x*0)
    # Mouth opening, skin and mouth interior move together
    w=safe*(1-ramp(abs(x),10,25))*(1-ramp(y,-42,-25))*(1-ramp(abs(z-1410),6,18))
    key('Jane • Пропорции рта',.21*x*w,3.0*w)
    ear=ramp(abs(x),50,68)*ramp(y,10,23)*(1-ramp(z,1481,1499))*safe
    key('Jane • Уши',-.215*np.sign(x)*(abs(x)-61)*ear,-.245*(z-1457)*ear)
    # Raise the outer corners together with the lash strip. Leave iris and pupil untouched.
    lid=np.zeros(len(x))
    for f in ob.data.polygons:
        mat=ob.data.materials[f.material_index].name
        if any(n in mat for n in ('Eyeline','EyeWhite','Face_00_SKIN')):lid[list(f.vertices)]=1
    lid*=ramp(-y,23,39)*ramp(z,1449,1457)*(1-ramp(z,1474,1485))
    key('Jane • Внешние уголки глаз',x*0,lid*(1.65*ramp(abs(x),34,52)-.45*(1-ramp(abs(x),15,28))))
    nose=safe*np.exp(-((z-1434)/5.2)**2-(x/6.3)**2)*ramp(-y,54,66)
    key('Jane • Крылья носа',.29*x*nose,-.65*nose)
    bpy.context.view_layer.update()
    ob.data['jane_refine_v1']=True
    return ob


import numpy as np
def adjust(q,t):
 x,y,z=q.T
 x=abs(x)
 e=np.vstack([t[:,[0,1]],t[:,[1,2]],t[:,[2,0]]])
 e=e[(y[e].max(1)<18)&(z[e].min(1)<1450)]
 i,j=e.T
 grid=np.arange(0,61,.25)
 def lower(u):
  a=(u-x[i])/(x[j]-x[i]+1e-10)
  return np.min(np.where((a>=0)&(a<=1),z[i]+a*(z[j]-z[i]),1e5))
 old=np.array([lower(u) for u in grid])
 target=1386.37+.39*(np.sqrt(grid**2+5)-np.sqrt(5))+.0064*grid**2+.00000054*grid**4

 old[0]=z[np.unique(t)].min()
 target+=.00000000011*grid**6
 def fade(v):
  u=np.clip(v,0,1)
  return 1-u*u*(3-2*u)
 w=fade((z-np.interp(x,grid,old)-1)/10)*fade((x-53)/7)*fade((y-8)/12)
 mask=np.zeros(len(x));mask[np.unique(t)]=1
 return np.interp(x,grid,np.clip(target-old,-1.25,1.25))*w*mask

def _jaw(f):
 keys=f.data.shape_keys.key_blocks
 name='Jane jaw contour v2'
 if name in keys:
  keys[name].value=1
  return
 p=np.array([v.co for v in keys[0].data],dtype=float)*1000
 q=p+sum((np.array([v.co for v in k.data])*1000-p)*k.value for k in list(keys)[1:] if k.name.startswith('Jane • '))
 t=np.array([list(tr.vertices) for tr in f.data.loop_triangles if 'Face_00_SKIN' in f.data.materials[tr.material_index].name])
 dz=adjust(q,t)
 print('jaw',np.count_nonzero(dz),dz.min(),dz.max(),flush=True)
 p[:,2]+=dz
 k=f.shape_key_add(name=name,from_mix=False)
 k.data.foreach_set('co',(p*.001).astype('f').ravel())
 k.value=1

def apply(objs):
    face=_base(objs)
    _jaw(face)
    return face
