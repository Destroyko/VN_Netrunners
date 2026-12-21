"""Домашний наряд, смущённая поза (jane_sprite_hold): свобода у талии, натяжение переда.

Проба Codex (пакет Jane-Sprites, hold_patch.py), принята разработчиком 21.12.2026; числа — в миллиметрах и метрах
в пространстве поставленного скелета, подобраны под эту позу и текущий экспорт VRoid. Новая поза или новый экспорт —
подбирать заново. Исходная строка: Jane home, arms crossed. One pose, after the project's fit and seam weld.
"""
import bpy, numpy as np
from mathutils.kdtree import KDTree
def ramp(x,a,b):
    t=np.clip((x-a)/(b-a),0,1)
    return t*t*(3-2*t)
def bell(x,w):return np.exp(-(x/w)**2)
def fold(t,w):return bell(t,w)-.25*bell(t-w*1.5,w*.7)

def apply(objs,trim,tension=False):
    arm=next(o for o in objs if o.type=='ARMATURE')
    body=next(o for o in objs if o.name.startswith('Body') and not o.get('ch_outline_of'))
    hull=next(o for o in objs if o.get('ch_outline_of')==body.name)
    slots=[s.material for s in hull.material_slots]
    dg=bpy.context.evaluated_depsgraph_get()
    def freeze(o):
        return bpy.data.meshes.new_from_object(o.evaluated_get(dg),preserve_all_data_layers=True,depsgraph=dg)
    tmp=bpy.data.objects.new('refine',freeze(body))
    bpy.context.scene.collection.objects.link(tmp)
    sub=tmp.modifiers.new('refine','SUBSURF')
    sub.levels=1
    sub.use_custom_normals=True
    sub.uv_smooth="PRESERVE_CORNERS"
    bpy.context.view_layer.update()
    m=freeze(tmp)
    bpy.data.objects.remove(tmp,do_unlink=True)
    for o in (body,hull):
        for md in list(o.modifiers):
            if md.type!='SOLIDIFY':o.modifiers.remove(md)
        o.data=m
    assert len(slots)==len(m.materials)
    for slot,mat in zip(hull.material_slots,slots):
        slot.link='OBJECT';slot.material=mat
    M=np.array(arm.matrix_world.inverted()@body.matrix_world)
    co=np.empty(3*len(m.vertices),'f');m.vertices.foreach_get('co',co);co=co.reshape(-1,3)
    p=co@M[:3,:3].T+M[:3,3]
    idx=next(i for i,s in enumerate(m.materials) if s and 'Onepiece' in s.name)
    ids=np.array(list({v for f in m.polygons if f.material_index==idx for v in f.vertices}))
    # Preserve interpolated VRoid normals on skin. Zero tells Blender to derive
    # normals from the deformed surface on the top alone.
    normals=np.empty(len(m.loops)*3,'f')
    m.corner_normals.foreach_get('vector',normals)
    loops=np.empty(len(m.loops),'i')
    m.loops.foreach_get('vertex_index',loops)
    normals=normals.reshape(-1,3)
    normals[np.isin(loops,ids)]=0
    m.normals_split_custom_set(normals.tolist())
    x,y,z=p[ids].T
    X=x-.008
    # Keep wrist/arm contacts. Elbows and hands lie outside the fitted torso.
    parts=p[(p[:,2]>.96)&(p[:,2]<1.25)&((p[:,1]<-.127)|(abs(p[:,0])>.115))]
    tree=KDTree(len(parts))
    for i,v in enumerate(parts):tree.insert(v,i)
    tree.balance()
    clearance=np.array([tree.find(v)[2] for v in p[ids]])
    free=ramp(clearance,.004,.025)
    direction=np.stack([X/.10,(y+.044)/.073,z*0],1)
    direction/=np.maximum(1e-7,np.linalg.norm(direction,axis=1)[:,None])
    front=1-ramp(y,-.048,.024)
    lower=front*free*(1-ramp(z,1.09,1.167))
    ease=(.006+.005*bell(z-1.07,.047))*lower
    delta=direction*ease[:,None]
    delta[:,2]=-.004*bell(X-.014,.06)*lower*(1-ramp(z,1.025,1.085))
    # Bridge the narrow vertical groove, leaving the neckline untouched.
    delta[:,1]-=.011*bell(X,.029)*bell(z-1.218,.046)*(1-ramp(y,-.116,-.084))
    wrinkle=(.0068*fold(z-1.071+.26*X-1.1*X*X,.009)*bell(X-.051,.064)
        +.0045*fold(z-1.042-.11*X-1.35*X*X,.006)*bell(X-.066,.048)
        +.005*fold(z-1.113+.49*X,.0065)*bell(X-.081,.033)
        +.0045*fold(z-1.054-.27*X,.0075)*bell(X+.06,.045)
        +.0035*fold(z-1.089-.35*X,.006)*bell(X+.061,.033))
    body.shape_key_add(name='Basis')
    def key(name,d):
        k=body.shape_key_add(name=name,from_mix=False)
        a=co.copy();a[ids]+=d@np.linalg.inv(M[:3,:3]).T
        k.data.foreach_set('co',a.ravel());k.value=1.
    key('01 • Свобода у талии',delta)
    if tension:
        # Across the front, interpolate a gently sloping fabric panel between
        # the two supporting curves. The positions below are in armature space.
        h=np.array([1.15,1.16,1.175,1.19,1.205,1.22,1.235,1.25,1.265,1.28,1.30])
        depth=np.array([105,115,129,141,145,145,142,133,110,73,60])*.001
        surface=np.mean([np.interp(z+t,h,depth) for t in np.linspace(-.006,.006,9)],axis=0)
        panel=-surface-.108*X+.002*bell(X,.028)
        mask=(1-ramp(abs(X),.034,.067))*ramp(z,1.161,1.185)*(1-ramp(z,1.252,1.284))*(1-ramp(y,-.085,-.058))
        gap=y+delta[:,1]-panel
        corr=np.zeros_like(delta)
        corr[:,1]=-.5*(gap+np.sqrt(gap*gap+.003**2))*mask
        # Redistribute vertices left bunched inside the old crease.
        edge=np.empty(2*len(m.edges),'i');m.edges.foreach_get('vertices',edge)
        lut=np.full(len(p),-1);lut[ids]=np.arange(len(ids))
        i,j=lut[edge.reshape(-1,2)].T
        keep=(i>=0)&(j>=0)
        i,j=np.r_[i[keep],j[keep]],np.r_[j[keep],i[keep]]
        degree=np.bincount(i,minlength=len(ids)).clip(1)
        q=p[ids]+delta+corr
        for _ in range(18):
            for k in [0,2]:
                mid=np.bincount(i,q[j,k],minlength=len(ids))/degree
                q[:,k]+=.51*mask*(mid-q[:,k])
        dp=np.mean([np.interp(q[:,2]+t,h,depth) for t in np.linspace(-.006,.006,9)],axis=0)
        q[:,1]+=mask*(-dp-.08*(q[:,0]-.008)+.0015*bell(q[:,0]-.008,.031)-q[:,1])
        for _ in range(15):
            q[:,1]+=.4*mask*(np.bincount(i,q[j,1],minlength=len(ids))/degree-q[:,1])
        # Broader transition between the underbust and the free panel.
        if body.get('jane_pose') in ('jane_sprite_calm','jane_sprite_hold'):
            keep=ramp(z,1.075,1.147)*(1-ramp(z,1.183,1.215))*(1-ramp(abs(X),.056,.097))*(1-ramp(y,-.087,-.058))
            surface=np.interp(q[:,2],[1.08,1.11,1.14,1.165,1.18,1.2],[.119,.124,.128,.134,.140,.143])
            target=-surface-.08*X+1.4*X**2
            gap=q[:,1]-target
            q[:,1]-=.5*(gap+np.sqrt(gap**2+.003**2))*keep
            for _ in range(28):
                q[:,1]+=.42*keep*(np.bincount(i,q[j,1],minlength=len(ids))/degree-q[:,1])
                # Smooth depth without collapsing the ribbed UV layout.
        blend=ramp(z,1.15,1.19)*(1-ramp(z,1.24,1.27))*(1-ramp(abs(X),.045,.086))*(1-ramp(y,-.09,-.06))
        for _ in range(18):
            q[:,1]+=.47*blend*(np.bincount(i,q[j,1],minlength=len(ids))/degree-q[:,1])
        if body.get('jane_pose')=='jane_sprite_hold':
            # Raised far shoulder brings the left support line forward.
            k=ramp(z,1.146,1.187)*(1-ramp(z,1.237,1.269))*(1-ramp(y,-.09,-.065))
            q[:,1]-=.009*bell(X+.026,.043)*k
            for _ in range(35):
                for axis in (0,1,2):
                    q[:,axis]+=.42*blend*(np.bincount(i,q[j,axis],minlength=len(ids))/degree-q[:,axis])
            # A continuous curved patch over the original narrow cleft.
            u=q[:,0]-.005
            v=q[:,2]-1.207
            fill=(1-ramp(abs(u),.025,.058))*(1-ramp(abs(v),.031,.059))*(1-ramp(y,-.092,-.070))
            smooth=-.150-.038*u+1.38*u*u+4.8*v*v
            q[:,1]+=fill*(smooth-q[:,1])
        corr=q-p[ids]-delta
        key('03 • Натяжение переда',corr)
    key('02 • Натяжение под руками',direction*(wrinkle*.76*lower*(1-.45*ramp(abs(X),.067,.096)))[:,None])
    if trim:binding(m,m.materials[idx],ids,p)

def binding(m,mat,ids,p):
    # Sample the actual alpha-cut edge on the posed surface, independent of UV scale.
    nt=mat.node_tree; tone=nt.nodes['ch_tone']
    lit=tone.inputs[7].links[0].from_node
    im=lit.image;w,h=im.size
    px=np.empty(w*h*4,'f');im.pixels.foreach_get(px)
    alpha=px.reshape(h,w,4)[:,:,3]
    loops=np.empty(len(m.loops),'i');m.loops.foreach_get('vertex_index',loops)
    uv=np.empty(len(loops)*2,'f');m.uv_layers.active.data.foreach_get('uv',uv)
    st=np.zeros((len(p),2));st[loops]=uv.reshape(-1,2)
    uv=st[ids]
    edge=np.zeros(len(ids),bool)
    def inside(s):
        return alpha[(s[:,1]*h).astype(int)%h,(s[:,0]*w).astype(int)%w]>.35
    adj=np.empty(len(m.edges)*2,'i');m.edges.foreach_get('vertices',adj)
    keep=np.zeros(len(p),bool);keep[ids]=True
    a,b=adj.reshape(-1,2).T;sel=keep[a]&keep[b]
    a,b=a[sel],b[sel]
    sel=inside(st[a])!=inside(st[b]);a,b=a[sel],b[sel]
    lo=np.zeros(len(a));hi=lo+1
    for _ in range(6):
        mid=(lo+hi)*.5
        same=inside(st[a]+mid[:,None]*(st[b]-st[a]))==inside(st[a])
        lo=np.where(same,mid,lo);hi=np.where(same,hi,mid)
    border=p[a]+mid[:,None]*(p[b]-p[a])
    print('Binding samples',len(a),flush=True)
    assert len(a)>10
    kd=KDTree(len(a))
    for i,v in enumerate(border):kd.insert(v,i)
    kd.balance()
    dist=np.array([kd.find(v)[2] for v in p[ids]])
    high=ramp(p[ids,2],1.12,1.23)
    band=(1-ramp(dist,.006,.010))*high
    hem=bell(dist-.009,.0019)*(1-high)
    shade=np.ones((len(p),4),'f')
    shade[ids,:3]-=(.40*band+.20*hem)[:,None]*np.array([.82,1.,1.08])
    attr=m.color_attributes.new('Binding','FLOAT_COLOR','POINT')
    attr.data.foreach_set('color',shade.ravel())
    rgb=nt.nodes.new('ShaderNodeVertexColor');rgb.layer_name=attr.name
    for slot in (6,7):
        old=tone.inputs[slot].links[0].from_socket
        mul=nt.nodes.new('ShaderNodeMixRGB');mul.blend_type='MULTIPLY';mul.inputs[0].default_value=1.
        nt.links.new(old,mul.inputs[1]);nt.links.new(rgb.outputs[0],mul.inputs[2])
        nt.links.new(mul.outputs[0],tone.inputs[slot])





