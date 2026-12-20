"""Toggle only the two cheek masks from jane_approved. Reset before switching emotion."""
def set_blush(face,enabled=True):
    m=next(m for m in face.data.materials if m and m.name.startswith('ch_N00_') and '_Face_00_SKIN' in m.name)
    base=(1,.913,.895,1)
    tint=(1.018,.795,.817,1)
    nodes=[n for n in m.node_tree.nodes if n.type=='MIX_RGB' and n.blend_type=='MULTIPLY' and any(max(abs(a-b) for a,b in zip(n.inputs[2].default_value,c))<.0001 for c in (base,tint))]
    assert len(nodes)==2,len(nodes)
    for n in nodes:
        n.label='Jane 06 blush'
        n.inputs[2].default_value=tint if enabled else base
