"""Линии Line Art без линий на персонаже: внутри его силуэта (с запасом в 4 px) альфа линий обнуляется.
Line Art считает линии по несглаженной сетке персонажа, а кадр — по сглаженной: такие линии гуляют по телу и
выходят за силуэт. Персонажу хватает своей обводки-оболочки (ch_outline_*).
    blender -b --factory-startup --python strip_char_lines.py -- линии.png janemask_h.exr выход.png"""
import sys
import numpy as np
import OpenImageIO as oiio
lnp, maskp, outp = sys.argv[sys.argv.index("--") + 1:][:3]
i = oiio.ImageInput.open(lnp); la = i.read_image(oiio.FLOAT); i.close()
i = oiio.ImageInput.open(maskp); m = i.read_image(oiio.FLOAT); i.close()
H, W = la.shape[:2]; f = H // m.shape[0]
jm = np.repeat(np.repeat(m[..., 3] > 0.24, f, axis=0), f, axis=1)[:H, :W]
d = jm.copy()
for _ in range(4):   # расширение на 4 px: край силуэта у линий кадра вдвое крупнее
    d = d | np.roll(d, 1, 0) | np.roll(d, -1, 0) | np.roll(d, 1, 1) | np.roll(d, -1, 1)
la = la.copy(); la[..., 3] *= ~d
o = oiio.ImageOutput.create(outp); o.open(outp, oiio.ImageSpec(W, H, la.shape[2], "uint8"))
o.write_image(np.ascontiguousarray(la)); o.close()
print("STRIP", int(d.sum()))
