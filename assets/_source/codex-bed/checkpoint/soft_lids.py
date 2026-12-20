"""Apply after away.expression(face), only for concealed concern."""
import numpy as np
def apply(face,strength=1.0):
    keys=face.data.shape_keys.key_blocks
    name='Act • Мягкий наклон век'
    if name not in keys:
        p=np.array([v.co for v in keys[0].data])
        x,y,z=p.T*1000
        lid=np.zeros(len(x))
        for poly in face.data.polygons:
            mat=face.data.materials[poly.material_index].name
            if any(n in mat for n in ('Eyeline','EyeWhite','Face_00_SKIN')):
                lid[list(poly.vertices)]=1
        def ramp(a):
            t=np.clip(a,0,1)
            return t*t*(3-2*t)
        lid*=ramp((-y-23)/16)*ramp((z-1452)/10)*ramp((1485-z)/10)*ramp((abs(x)-4)/8)*ramp((65-abs(x))/12)
        p[:,2]+=.001*lid*(1.08-2.55*ramp((abs(x)-14)/37))
        k=face.shape_key_add(name=name,from_mix=False)
        k.data.foreach_set('co',p.astype('f').ravel())
    keys[name].value=strength
