"""Jane, expression 02. Call on the corrected neutral face."""
import numpy as np
def smile(face,strength=1.0):
    keys=face.data.shape_keys.key_blocks
    label='Act • Тихая улыбка'
    if label not in keys:
        def coords(k):return np.array([v.co for v in k.data])
        basis=coords(keys[0])
        neutral=basis+sum(k.value*(coords(k)-basis) for k in list(keys)[1:] if k.value)
        x,y,z=neutral.T*1000
        def smooth(v,a,b):
            t=np.clip((v-a)/(b-a),0,1)
            return t*t*(3-2*t)
        w=(1-smooth(abs(x),11,24))*(1-smooth(y,-47,-37))*(1-smooth(abs(z-1414),3,12))
        d=basis.copy()
        d[:,2]+=.0018*w*(1-np.exp(-((x/9.8)**2)))/.715
        d[:,0]+=.00105*w*np.tanh(x/8)
        key=face.shape_key_add(name=label,from_mix=False)
        key.data.foreach_set('co',d.astype('f').ravel())
    keys[label].value=strength
