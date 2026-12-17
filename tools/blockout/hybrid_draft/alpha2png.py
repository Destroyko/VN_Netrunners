import bpy, sys, numpy as np
a = sys.argv[sys.argv.index("--") + 1:]
im = bpy.data.images.load(a[0]); w, h = im.size
px = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
al = np.clip(px[..., 3:4], 0, 1)
out = bpy.data.images.new("o", w, h, float_buffer=True); out.colorspace_settings.name = "Non-Color"
out.pixels[:] = np.concatenate([al, al, al, np.ones_like(al)], axis=2).ravel()
out.filepath_raw = a[1]; out.file_format = "PNG"; out.save()
print("ALPHA", float(al.mean()), w, h)
