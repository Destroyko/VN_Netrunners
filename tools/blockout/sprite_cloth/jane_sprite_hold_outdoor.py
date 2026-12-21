"""Уличный наряд, смущённая поза (jane_sprite_hold_outdoor): объём рукавов кардигана, манжета, натяжение топа.

Проба Codex (пакет Jane-Sprites, held_coat.py), принята разработчиком 21.12.2026; числа — в миллиметрах и метрах
в пространстве поставленного скелета, подобраны под эту позу и текущий экспорт VRoid. Новая поза или новый экспорт —
подбирать заново. Исходная строка: Jane outdoor hold, millimetres in posed armature space. Use only on a disposable pose copy.
"""
import bpy,numpy as np
def ramp(x,a,b):
 t=np.clip((x-a)/(b-a),0,1)
 return t*t*(3-2*t)
def bell(x,w):return np.exp(-(x/w)**2)
def fold(x,w):return bell(x,w)-.33*bell(x-1.48*w,.82*w)
def apply(objs):
 arm=next(o for o in objs if o.type=='ARMATURE')
 body=next(o for o in objs if o.name=='Body')
 hull=next(o for o in objs if o.get('ch_outline_of')==body.name)
 assert body.get('jane_pose')=='jane_sprite_hold_outdoor' and body.modifiers.get('cloth_fit')
 assert np.allclose(np.array(body.matrix_world),np.array(arm.matrix_world))
 slots=[s.material for s in hull.material_slots]
 group_names=[v.name for v in body.vertex_groups]
 dg=bpy.context.evaluated_depsgraph_get()
 def freeze(o):return bpy.data.meshes.new_from_object(o.evaluated_get(dg),preserve_all_data_layers=True,depsgraph=dg)
 tmp=bpy.data.objects.new('drape',freeze(body))
 bpy.context.scene.collection.objects.link(tmp)
 sub=tmp.modifiers.new('drape','SUBSURF')
 sub.levels=1;sub.use_custom_normals=True;sub.uv_smooth='PRESERVE_CORNERS'
 bpy.context.view_layer.update()
 m=freeze(tmp)
 bpy.data.objects.remove(tmp,do_unlink=True)
 for o in (body,hull):
  for md in list(o.modifiers):
   if md.type!='SOLIDIFY':o.modifiers.remove(md)
  o.data=m
 for slot,mat in zip(hull.material_slots,slots):
  slot.link='OBJECT';slot.material=mat
 co=np.empty(len(m.vertices)*3,'f');m.vertices.foreach_get('co',co);co=co.reshape(-1,3)
 p=co.astype(float)*1000
 ix=np.full(len(p),-1)
 for i,mat in enumerate(m.materials):
  if mat and 'Onepiece' in mat.name:
   ids=list({v for poly in m.polygons if poly.material_index==i for v in poly.vertices})
   ix[ids]=int(mat.name.split('CLOTH_')[1][:2])
 assert (ix==1).any() and (ix==3).any()
 normals=np.empty(len(m.loops)*3,'f');m.corner_normals.foreach_get('vector',normals)
 loops=np.empty(len(m.loops),'i');m.loops.foreach_get('vertex_index',loops)
 normals=normals.reshape(-1,3);normals[np.isin(ix[loops],[1,3])]=0
 m.normals_split_custom_set(normals.tolist())
 body.shape_key_add(name='Basis')
 def key(name,ids,delta):
  k=body.shape_key_add(name=name,from_mix=False)
  a=co.copy();a[ids]+=delta*.001
  k.data.foreach_set('co',a.ravel());k.value=1
 ids=np.where(ix==3)[0];part=p[ids]
 delta=np.zeros_like(part);band=np.zeros(len(p))
 weights={}
 for hand in ('L','R'):
  groups={i for i,g in enumerate(group_names) if g=='J_Sleeve_'+hand or '_'+hand+'_' in g and ('Arm' in g or 'Hand' in g)}
  wt=np.zeros(len(p))
  for v in m.vertices:
   if ix[v.index]==3:wt[v.index]=sum(g.weight for g in v.groups if g.group in groups)
  weights[hand]=ramp(wt,.12,.78)
  print('Arm',hand,wt.max(),int((wt>.5).sum()),flush=True)
  assert wt.max()>.5
 torso=1-np.maximum(weights['L'],weights['R'])
 for side in ('L','R'):
  bent=side=='L'
  bones=arm.pose.bones
  elbow=np.array(bones['J_Bip_'+side+'_LowerArm'].head)*1000
  u=np.array(bones['J_Bip_'+side+'_UpperArm'].head)*1000-elbow
  v=np.array(bones['J_Bip_'+side+'_LowerArm'].tail)*1000-elbow
  u/=np.linalg.norm(u);v/=np.linalg.norm(v)
  rel=part-elbow
  seam=rel@(v-u)
  front=np.array([.47,-.883,0.])
  for lower,axis,other in [(True,v,u),(False,u,v)]:
   t=rel@axis
   radial=rel-t[:,None]*axis
   r=np.linalg.norm(radial,axis=1)
   normal=radial/np.maximum(1,r[:,None])
   inward=other-axis*(other@axis);inward/=np.linalg.norm(inward)
   c=normal@inward
   f=normal@front
   mask=weights[side][ids]*ramp(r,10,26)*ramp(r,65,51)*ramp(seam*(1 if lower else -1),-14,14)*ramp(t,-28,12)
   tight=ramp(c,-.8,.55)
   if lower:
    cuff=ramp(t,96,145)
    mask=weights[side][ids]*ramp(r,10,26)*ramp(r,68,57)*ramp(seam,-14,14)*ramp(t,-28,12)
    band[ids]+=mask*(.26*ramp(t,140,145)+.18*bell(t-142,3.5))
    band[ids]+=mask*.55*ramp(f,-.35,.48)*(.21*bell(t-133+12*c,5)*bell(c-.24,.62)+.20*bell(t-62-18*c,5)*bell(c-.42,.54)+.13*bell(t-99-18*c,6)*bell(c+.1,.6))
    drape=(34-r)*cuff*.97-6.3*ramp(t,44,95)*(1-cuff)+1.8*bell(t-149,5)-1.25*bell(t-143,4)
    drape+=2.8*fold(t-117+13*c+4*f,13)*(.6+.4*f)
    drape+=1.25*fold(t-87-19*c-6*f,14)*ramp(f,-.5,.7)
    drape+=(.60 if bent else .24)*(4.6*fold(t-54-17*c+7*f,10)*(.45+.55*tight)+3.9*fold(t-77+17*c,10)*bell(c-.38,.62)+3.1*fold(t-39-6*c,8)*ramp(f,-.25,.7))
   else:
    mask*=ramp(t,191,150)
    drape=1.0*bell(t-112,69)
    drape+=(.56 if bent else .22)*(4.15*fold(t-41-12*c-5*f,10)*(.32+.68*tight)+3.0*fold(t-72-3*c+7*f,12)*bell(c-.35,.9)+0.65*fold(t-121-21*c,17)*ramp(f,-.15,.8))
   delta+=normal*(mask*drape)[:,None]
 # Keep the posed arm clear of the fabric beneath it.
 delta[:,1]-=weights['L'][ids]*ramp(part[:,0],115,54)*ramp(part[:,1],-70,-130)*ramp(part[:,2],1060,1100)*ramp(part[:,2],1200,1160)*8
 # Smooth the pinched elbow around the original skinning crease.
 edge=np.empty(2*len(m.edges),'i');m.edges.foreach_get('vertices',edge)
 lut=np.full(len(p),-1);lut[ids]=np.arange(len(ids))
 i,j=lut[edge.reshape(-1,2)].T;keep=(i>=0)&(j>=0)
 i,j=np.r_[i[keep],j[keep]],np.r_[j[keep],i[keep]]
 degree=np.bincount(i,minlength=len(ids)).clip(1)
 elbow=np.array(arm.pose.bones['J_Bip_L_LowerArm'].head)*1000
 rel=part-elbow
 region=weights["L"][ids]*ramp(np.linalg.norm(rel,axis=1),70,44)*bell(rel[:,2],26)
 for _ in range(12):
  for axis in range(3):
   q=part[:,axis]+delta[:,axis]
   delta[:,axis]+=.62*region*(np.bincount(i,q[j],minlength=len(ids))/degree-q)
 # Ease through the waist and a broad pull where the hand meets the hem.
 x,y,z=part.T;X=x-6
 right=ramp(X,-8,8)
 a=abs(X)
 gate=torso[ids]*ramp(a,151,123)*ramp(y,30,-24)*ramp(z,979,1023)*ramp(z,1250,1180)
 s=.74*(a-82)+.48*(y+95)
 room=(7.8*bell(z-1097,79)+4.6*bell(z-1148,45))*(.38+.62*right)
 high=z-1115-.52*s
 mid=z-1066+.46*s-.0028*s*s
 low=z-1028-.29*s
 near=right*(1.3*fold(high,22)*bell(s-24,30)+4.6*fold(mid,15)*bell(s-16,42)+3.2*fold(low,11)*bell(s-2,25))
 far=(1-right)*(2.4*fold(z-1076+.35*s,15)+2.4*fold(z-1041-.4*s,11))
 fall=(room*.65+near*.55+far)*gate
 direction=np.stack((X*.0067,(y+20)*.009,np.zeros(len(x))),1)
 direction/=np.maximum(1,np.linalg.norm(direction,axis=1)[:,None])
 panel=direction*fall[:,None]
 panel[:,2]+=gate*right*5*bell(z-1024,50)*bell(s,38)
 key('03 • Свобода кардигана',ids,panel)
 band[ids]+=gate*(right*(.14*bell(mid+13,7)*bell(s-8,36)+.10*bell(low+10,6)*bell(s,34)+.02*bell(high+15,9)*bell(s-16,33))+(1-right)*.07*bell(z-1062+.35*s,8))
 # Narrow knit band on each sleeve
 attr=m.attributes.new('cuff_shade','FLOAT','POINT')
 attr.data.foreach_set('value',band.astype('f'))
 mat=next(mtl for mtl in m.materials if mtl and 'CLOTH_03' in mtl.name)
 nt=mat.node_tree
 port=next(n for n in nt.nodes if n.type=='GROUP' and n.inputs.get('Tone')).inputs['Tone']
 src=port.links[0].from_socket
 att=nt.nodes.new('ShaderNodeAttribute');att.attribute_name='cuff_shade'
 mix=nt.nodes.new('ShaderNodeMixRGB');mix.blend_type='MULTIPLY';mix.inputs[2].default_value=(.18,.13,.20,1)
 nt.links.new(att.outputs['Fac'],mix.inputs[0]);nt.links.new(src,mix.inputs[1]);nt.links.new(mix.outputs[0],port)
 key('01 • Рукава и манжеты',ids,delta)
 ids=np.where((ix==1)|(ix==3))[0]
 x,y,z=part=p[ids].T
 X=x-5
 h=[1125,1140,1152,1166,1180,1195,1210,1225,1240,1250,1265,1280]
 depths=[117,121,126,134,140,142,142,139,134,126,107,85]
 surface=np.mean([np.interp(z+t,h,depths) for t in np.linspace(-6,6,9)],0)
 mask=ramp(abs(X),69,31)*ramp(z,1155,1184)*ramp(z,1247,1214)*ramp(y,-58,-91)
 gap=y+surface+.119*X-1.3*bell(X,30)+5.8*(ix[ids]==3)
 corr=np.zeros((len(x),3))
 corr[:,1]=-.5*(gap+np.sqrt(gap**2+5))*mask
 # Smooth the transition across the chest into the ribbing
 edge=np.empty(2*len(m.edges),'i');m.edges.foreach_get('vertices',edge)
 lut=np.full(len(p),-1);lut[ids]=np.arange(len(ids))
 i,j=lut[edge.reshape(-1,2)].T;keep=(i>=0)&(j>=0)
 i,j=np.r_[i[keep],j[keep]],np.r_[j[keep],i[keep]]
 degree=np.bincount(i,minlength=len(ids)).clip(1)
 relax=ramp(abs(X),79,45)*ramp(z,1155,1184)*ramp(z,1240,1218)*ramp(y,-64,-93)
 for _ in range(26):
  yy=y+corr[:,1]
  corr[:,1]+=.45*relax*(np.bincount(i,yy[j],minlength=len(ids))/degree-yy)
 # Relax each layer below the support line, retaining the opening.
 corr[:,1]-=4.8*bell(z-1137,37)*bell(abs(X)-61,30)*ramp(y,-68,-106)
 key('02 • Натяжение топа и бортов',ids,corr*torso[ids,None])
 bpy.context.view_layer.update()


