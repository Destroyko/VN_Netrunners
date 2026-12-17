import bpy, sys, numpy as np
a = sys.argv[sys.argv.index("--") + 1:]
im = bpy.data.images.load(a[0]); w, h = im.size
px = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
k = float(a[2]) if len(a) > 2 else 1.0
rgb = np.clip(px[..., :3] * k, 0, 1) ** (1 / 2.2)
out = bpy.data.images.new("o", w, h); out.pixels[:] = np.concatenate([rgb, np.ones((h, w, 1))], axis=2).ravel()
out.filepath_raw = a[1]; out.file_format = "PNG"; out.save()
