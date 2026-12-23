"""Шаг 2: свобода майки, складки у талии, заломы денима, вес тела на кровати — ключами формы в pose.blend.

Сохранено из пробы Codex 19.12.2026 (папка assets/_source/codex-bed), подход — docs/art/cloth-approach.md.
Рабочая папка для pose.blend и результатов — переменная CLOTH_WORK, вне репозитория.
"""
import os
from pathlib import Path
import bpy, bmesh, numpy as np
D=Path(os.environ['CLOTH_WORK']).resolve()
LIB=Path(__file__).resolve().parents[2]/'blockout'
assert Path(bpy.data.filepath).resolve()==D/'pose.blend'
O=bpy.data.objects
arm=next(o for o in O if o.get('study_jane') and o.type=='ARMATURE')
arm.location.z-=.039
for ob in O:
    if ob.name.endswith('_face_centre') and not ob.parent:ob.location.z-=.039
bpy.context.view_layer.update()
dg=bpy.context.evaluated_depsgraph_get()
def gauss(v,r):return np.exp(-np.square(v/r))
def ramp(v,l,h):
    t=np.clip((v-l)/(h-l),0.,1.)
    return t*t*(3-2*t)
def ridge(v,w):
    return gauss(v,w)-.29*gauss(v-w*1.58,w*.73)
def world(o):
    q=np.empty(len(o.data.vertices)*3,'f')
    o.data.vertices.foreach_get('co',q)
    m=np.array(o.matrix_world)
    return q.reshape(-1,3)@m[:3,:3].T+m[:3,3]
def key(o,name,displacement):
    if not o.data.shape_keys:o.shape_key_add(name='Basis')
    k=o.shape_key_add(name=name,from_mix=False)
    m=np.array(o.matrix_world.inverted())
    co=(world(o)+displacement)@m[:3,:3].T+m[:3,3]
    assert np.isfinite(co).all()
    k.data.foreach_set('co',co.astype('f').ravel())
    k.value=1.0
    print('STUDY',o.name,name,len(co),np.round(displacement.min(0),4),np.round(displacement.max(0),4),flush=True)
def frozen(o):
    # All operations affect only this shot, after armature, weld and the original cloth fit.
    return bpy.data.meshes.new_from_object(o.evaluated_get(dg),preserve_all_data_layers=True,depsgraph=dg)
def subdiv(mesh, n, fabric=False):
    bm=bmesh.new();bm.from_mesh(mesh)
    edges=[e for e in bm.edges if not fabric or any(f.material_index in (2,3) for f in e.link_faces)]
    bmesh.ops.subdivide_edges(bm,edges=edges,cuts=n,use_grid_fill=True)
    bm.normal_update()
    bm.to_mesh(mesh);bm.free()
    mesh.update()
def clothes():
    body=next(o for o in O if o.get('study_jane') and o.name.startswith('Body') and not o.get('ch_outline_of'))
    hull=next(o for o in O if o.get('ch_outline_of')==body.name)
    mesh=frozen(body)
    slots=[s.material for s in hull.material_slots]
    # Subdivide the posed base with continuous curvature and UV interpolation.
    temp=bpy.data.objects.new('Ткань • промежуточная сетка',mesh)
    bpy.context.scene.collection.objects.link(temp)
    mod=temp.modifiers.new('Кривизна','SUBSURF')
    mod.levels=1
    bpy.context.view_layer.update()
    mesh=frozen(temp)
    bpy.data.objects.remove(temp,do_unlink=True)
    for obj in (body,hull):
        for mod in list(obj.modifiers):
            if mod.type!='SOLIDIFY':obj.modifiers.remove(mod)
        obj.data=mesh
    assert len(slots)==len(mesh.materials)
    for slot,mat in zip(hull.material_slots,slots):slot.link='OBJECT';slot.material=mat
    p=world(body)
    x,y,z=(p-[6.3,6.86,.741]).T
    u=.68*y+.733*z
    v=.733*y-.68*z
    normal=np.empty(p.size,'f')
    mesh.vertices.foreach_get("normal",normal)
    normal=normal.reshape(-1,3)@np.array(body.matrix_world.inverted())[:3,:3]
    normal/=np.maximum(np.linalg.norm(normal,axis=1,keepdims=True),1e-9)
    def mask(idx):
        a=np.zeros(len(p))
        for f in mesh.polygons:
            if f.material_index==idx:a[list(f.vertices)]=1.
        return a
    shirt=mask(3);denim=mask(2)
    # Slight ease, spanning the tight central groove. Upper opening and straps stay put.
    front=1-ramp(v,.012,.084)
    ease=(.003+.008*gauss(u-.045,.064)+.006*gauss(x,.026)*gauss(u-.16,.045))*front
    ease*=1-ramp(u,.147,.227)
    # A stretched panel spans the space between the two sides. Its direction is tied
    # to the torso instead of noisy per-vertex normals at a compressed fold.
    across=x+.013-.136*u
    radial=np.stack([across/.113,np.full_like(x,-.55),np.full_like(x,.51)],1)
    radial/=np.linalg.norm(radial,axis=1)[:,None]
    arch=-.051-.029*gauss(u-.135,.077)+.021*(across/.1)**4-.071*across
    amount=.5*(np.sqrt((v-arch)**2+.000033)+(v-arch))
    amount*=front*(1-ramp(abs(across),.067,.104))*(1-ramp(u,.14,.216))*ramp(u,-.025,.037)
    stretch=radial*(ease*.7)[:,None]+np.array([0.,-.733,.68])*amount[:,None]
    # Relax the panel over the underlying surface. Preserve the hem and neck opening.
    idx=np.empty(len(mesh.edges)*2,'i')
    mesh.edges.foreach_get('vertices',idx)
    a,b=idx.reshape(-1,2).T
    use=(shirt[a]+denim[a]>0)&(shirt[b]+denim[b]>0)
    a,b=np.r_[a[use],b[use]],np.r_[b[use],a[use]]
    degree=np.maximum(1,np.bincount(a,minlength=len(p)))[:,None]
    def relax(pos,factor,steps):
        q=pos.copy()
        for _ in range(steps):
            mean=np.stack([np.bincount(a,q[b,k],minlength=len(p)) for k in range(3)],1)/degree
            q+=(mean-q)*factor[:,None]
        return q
    strength=.51*shirt*front*ramp(u,-.014,.037)*(1-ramp(u,.157,.215))+.15*denim*ramp(p[:,2],.535,.57)*(1-ramp(p[:,2],.68,.72))
    raw=p+stretch*shirt[:,None]
    base=relax(raw,strength,12)
    key(body,'01 • Свобода майки', (base-p)*shirt[:,None])
    # Asymmetric tension from the side seam to the waist. Vary length, amplitude and arc.
    pleats=(.0068*ridge(u-.013-.24*x+1.55*x*x,.009)*gauss(x+.043,.063)
            +.0054*ridge(u-.045+.28*x+1.4*x*x,.007)*gauss(x+.068,.047)
            +.0038*ridge(u-.084-.40*x,.006)*gauss(x+.08,.031)
            +.0048*ridge(u-.015+.34*x,.007)*gauss(x-.066,.039)
            +.0038*ridge(u-.083+.28*x,.009)*gauss(x-.061,.041))
    pleats*=front*(1-ramp(u,.13,.16))
    key(body,'02 • Складки у талии',radial*(pleats*shirt)[:,None])
    X,Y,Z=(p-[6.29,6.68,.641]).T
    folds=(.0048*ridge(Y+.034-.38*X-.51*Z,.010)*gauss(X+.101,.068)
           +.0038*ridge(Y-.011+.32*X-.35*Z,.009)*gauss(X+.11,.048)
           +.0055*ridge(Y-.29*Z-.22*X,.010)*gauss(X-.086,.074)
           +.0036*ridge(Y-.039+.32*Z-.21*X,.009)*gauss(X-.11,.058))
    N=relax(normal,.55*denim,14)
    key(body,'03 • Заломы денима',(base-p)*denim[:,None]+N*((.0017+.76*folds)*denim*ramp(Z,-.068,-.012))[:,None])
    return p[(denim+mask(0)+shirt)>0]
def surface(name):
    o=O[name]
    for m in list(o.modifiers):
        if m.type=='DECIMATE':o.modifiers.remove(m)
    o.data=o.data.copy()
    subdiv(o.data,31 if name=='Bed_low' else 9)
    for f in o.data.polygons:f.use_smooth=True
    return o
def bedding(body):
    # Smooth pressure envelope built from the posed underside, in metres. No nearest-normal offsets.
    lo=np.array([5.68,5.22]);step=.005
    grid=np.zeros((250,324))
    # Smoothly spread the contact patch along the bed. Low-point depth sampled from actual vertices.
    for xc,yc,rx,ry in [(6.225,6.76,.145,.182),(6.365,6.775,.129,.16),(6.21,6.56,.083,.179),
                        (6.211,6.266,.072,.149),(6.222,5.99,.065,.102),(6.397,6.126,.062,.088)]:
        a=body[(abs(body[:,0]-xc)<rx*.57)&(abs(body[:,1]-yc)<ry*.5)]
        if len(a)==0:continue
        depth=np.clip(.552-np.percentile(a[:,2],1),0,.052)
        xx,yy=np.ogrid[:250,:324]
        g=depth*gauss(xx*step+lo[0]-xc,rx)*gauss(yy*step+lo[1]-yc,ry)
        grid=(grid**3+g**3)**(1/3)
    for n in ['Bed_low','Cover_low','Pillow2_low','Pillow1_low']:
        o=surface(n)
        x,y,z=world(o).T
        zeros=np.zeros_like(x)
        i,j=np.rint((np.array([x,y]).T-lo)/step).astype(int).T
        d=grid[i.clip(0,249),j.clip(0,323)]
        X=x-6.29
        if n.startswith('Pillow'):
            # Compress the entire cross-section against its backing, preserving a soft border.
            if n=='Pillow1_low':
                w=gauss(X-.01,.171)*ramp(z,.49,.78)
                dy=(7.176-y)*w*.68
                dz=-.043*w+.012*gauss(abs(X)-.197,.063)*ramp(z,.58,.81)
                dy+=.009*ridge(abs(X)-.168-.38*(z-.76),.018)*ramp(z,.59,.77)
            else:
                w=gauss(X,.179)*ramp(z,.485,.625)
                dy=.033*w*(1-ramp(y,6.885,7.12))
                dz=-.079*w+.014*gauss(abs(X)-.213,.062)*ramp(z,.49,.62)-(.015+d*.95)*(1-ramp(z,.49,.607))
            key(o,'Давление спины',np.stack((.018*w*np.tanh(X/.12),dy,dz),1))
        else:
            f=ramp(z,.306,.49)
            key(o,'Вес тела',np.stack((zeros,zeros,-d*f),1))
            if n=='Cover_low':
                # Tension rays fanning out from the hip, thigh and heel contacts.
                folds=zeros.copy()
                for cx,cy,slope,length,width,amp in [(6.069,6.58,.57,.124,.021,.012),(6.066,6.635,.26,.132,.015,.007),
                    (6.114,6.474,1.14,.084,.019,.010),(6.085,6.28,-.45,.127,.017,.007),
                    (6.477,6.576,-.84,.122,.022,.009),(6.49,6.63,-.51,.105,.014,.006),
                    (6.29,6.18,.41,.073,.016,.007),(6.128,5.97,.45,.104,.021,.008),
                    (6.492,6.05,-.62,.082,.015,.008),(6.32,6.009,-.94,.077,.021,.006)]:
                    t=x-cx
                    folds+=amp*gauss(t,length)*ridge(y-cy-slope*t-1.9*t*t,width)
                key(o,'Натяжение покрывала',np.stack((zeros,zeros,folds*f),1))
        m=o.modifiers.new('Мягкая ткань','SMOOTH');m.factor=.65;m.iterations=4
p=clothes()
# Числа постели — под старую гладкую кровать; у кровати с готовыми складками (21.12) шаг пропускается
if not O['Cover_low'].data.shape_keys:bedding(p)
import sys
sys.path.insert(0,str(LIB))
from room_frames import area
area('Study • Гирлянда', (5.72,7.005,1.67),(.35,.83),(1,.74,.50),1.4,(.52,-.16,-.69),108,0.)
area('Study • Отсвет страниц',(6.225,6.82,1.012),(.23,.15),(1,.885,.755),.031,(.11,.22,.055),118,0.)
for a in bpy.context.screen.areas:
    if a.type=='VIEW_3D':
        a.spaces.active.region_3d.view_perspective='CAMERA'
        a.spaces.active.overlay.show_overlays=False
bpy.context.view_layer.update()
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(D/'tailored.blend'),copy=True,relative_remap=True,compress=True)
