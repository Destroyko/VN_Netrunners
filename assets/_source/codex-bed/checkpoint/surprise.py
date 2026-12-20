"""Use on Jane with the approved face in the original, unturned pose."""
def apply(face,strong=False):
    weights=({'BRW_Surprised':.82,'EYE_Surprised':.65,'MTH_O':.44,'MTH_Surprised':.14} if strong else
             {'BRW_Surprised':.57,'EYE_Surprised':.46,'MTH_O':.205,'MTH_Down':.16,'MTH_Close':.12})
    for k in face.data.shape_keys.key_blocks:
        if k.name.startswith('Fcl_'):k.value=weights.get(k.name[4:],0.)
        if k.name.startswith('Act • '):k.value=0.
