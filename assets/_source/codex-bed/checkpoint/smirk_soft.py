"""Use on the approved Jane face with neutral expression. Set strength=0 to clear."""
import numpy as np
def apply(face,strength=1.0):
    keys=face.data.shape_keys.key_blocks
    # Keep the project's neutral mouth. Do not layer this onto smile or another Act key.
    if abs(keys['Fcl_MTH_Down'].value-.25)>.001 or keys['Fcl_MTH_Close'].value<.999:
        raise ValueError('Apply neutral from emotions.json before smirk')
    label='Act • Усмешка 03b'
    if label not in keys:
        def coords(k):return np.array([v.co for v in k.data])
        base=coords(keys[0])
        q=base+sum((coords(k)-base)*k.value for k in list(keys)[1:] if k.name.startswith('Jane'))
        x,y,z=q.T*1000
        def ramp(a):
            t=np.clip(a,0,1)
            return t*t*(3-2*t)
        w=ramp((24-abs(x))/13)*ramp((-37-y)/10)*ramp((12-abs(z-1414))/9)
        d=base.copy()
        d[:,2]+=.001*w*(.42+1.48*ramp((x+10)/21))*(1-np.exp(-((x/10.8)**2)))/.68
        d[:,0]+=.001*w*(.87+.77*np.tanh(x/8))*np.tanh(x/8)
        d+=(coords(keys['Fcl_BRW_Surprised'])-base)*(.39*ramp((x+5)/12))[:,None]
        k=face.shape_key_add(name=label,from_mix=False)
        k.data.foreach_set('co',d.astype('f').ravel())
    keys[label].value=strength


