"""Jane 04. Layer on the neutral expression, after resetting other Act keys."""
import numpy as np
def apply(face,strength=1.0):
    keys=face.data.shape_keys.key_blocks
    name='Act • Недоверие 04b'
    if name not in keys:
        if abs(keys['Fcl_MTH_Down'].value-.25)>.001 or keys['Fcl_MTH_Close'].value<.999:
            raise ValueError('Start from neutral')
        def coords(k): return np.array([v.co for v in k.data])
        base=coords(keys[0])
        def delta(tag):return coords(keys['Fcl_'+tag])-base
        side=.5+.5*np.tanh(base[:,0:1]/.005)
        d=base+delta('BRW_Angry')*(.33-.25*side)+delta('BRW_Surprised')*(.80*side)
        d+=delta('MTH_Down')*.09
        k=face.shape_key_add(name=name,from_mix=False)
        k.data.foreach_set('co',d.astype('f').ravel())
    keys[name].value=strength
