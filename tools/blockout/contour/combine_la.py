"""Кадр + линии Line Art. Линии и проход геометрии — вдвое крупнее кадра.
    blender -b --python tools/blockout/contour/combine_la.py -- кадр.png линии.png geo.exr выход.png [ключ=значение]
Цвет линии — цвет кадра с более тёмной стороны края (near px), темнее (dark) и насыщеннее; полупрозрачная (alpha).
Лишний стык (два куска модели в одной плоскости): вокруг линии тот же материал, та же нормаль и
ровная глубина — такая линия выбрасывается. Настоящий край меняет глубину (силуэт) или нормаль (сгиб).
Аргументы: кадр.png линии.png geo.exr выход.png [dark= alpha= near= r= ndot= flat= seam= debug=]"""
import sys
import numpy as np
import OpenImageIO as oiio
a = sys.argv[sys.argv.index("--")+1:]
frame, lnp, geop, result = a[:4]
P = dict(win=15, dens0=0.4, dens1=0.6, dark=0.65, alpha=0.75, near=2, r=5, ndot=0.995, flat=0.004, seam=1, debug=0)
for kv in a[4:]:
    k, v = kv.split("="); P[k] = float(v)

def rd(p):
    i = oiio.ImageInput.open(p); x = i.read_image(oiio.FLOAT); i.close(); return x
img = rd(frame)[..., :3]; h, w = img.shape[:2]
L = rd(lnp)[..., 3]; H, W = L.shape; f = H // h
inp = oiio.ImageInput.open(geop); layers = {}; k = 0
while inp.seek_subimage(k, 0):
    sp = inp.spec(); layers[sp.channelnames[0].split(".")[0]] = inp.read_image(oiio.FLOAT).reshape(sp.height, sp.width, -1); k += 1
inp.close()
D = layers["Depth"][..., 0]; N = layers["Normal"][..., :3]
M = np.ascontiguousarray(layers["CryptoMaterial00"][..., 0]).view(np.uint32)

seam = np.zeros((H, W), bool)
if P["seam"]:
    r = int(P["r"]); seam[:] = True
    for dy, dx in ((r, 0), (0, r), (r, r), (r, -r)):
        Dp = np.roll(D, (dy, dx), (0, 1)); Dm = np.roll(D, (-dy, -dx), (0, 1))
        for s in (1, -1):
            Ms = np.roll(M, (s * dy, s * dx), (0, 1)); Ns = np.roll(N, (s * dy, s * dx), (0, 1))
            seam &= (Ms == M) & ((Ns * N).sum(axis=2) > P["ndot"])
        seam &= np.abs(Dp + Dm - 2 * D) < P["flat"] * D   # глубина по обе стороны — одна плоскость
L2 = np.where(seam, 0.0, L)
# слишком густые линии (решётки, клавиши, мятая ткань) сливаются в заливку — гасим их по плотности
r = int(P["win"]) // 2
if r:
    c = np.pad(L2, r + 1).cumsum(0).cumsum(1)
    dens = (c[2*r+1:, 2*r+1:] - c[:-2*r-1, 2*r+1:] - c[2*r+1:, :-2*r-1] + c[:-2*r-1, :-2*r-1])[:H, :W] / (2*r+1) ** 2
    keep = np.clip((P["dens1"] - dens) / (P["dens1"] - P["dens0"]), 0, 1)
    L3 = L2 * keep
else:
    L3 = L2
def down(x): return x.reshape(h, f, w, f).mean(axis=(1, 3))
m = (down(L3) * P["alpha"])[..., None]

src = img; rr = int(P["near"])
if rr:
    best = img.copy(); bl = img.mean(axis=2)
    for dy in range(-rr, rr + 1):
        for dx in range(-rr, rr + 1):
            s_ = np.roll(img, (dy, dx), axis=(0, 1)); l_ = s_.mean(axis=2); kk = l_ < bl
            best[kk] = s_[kk]; bl = np.where(kk, l_, bl)
    src = best
lum = np.maximum(src.mean(axis=2, keepdims=True), 0.05)
line = np.clip(0.5 * src * src * P["dark"] / lum + 0.5 * src * P["dark"], 0, 1)
res = img * (1 - m) + line * m
if P["debug"]:   # маска: чёрное — оставленные линии, красное — выброшенные стыки, синее — погашенные густые
    kept = down(L3); cut = down(L) - down(L2); thick = down(L2) - kept
    res = np.ones_like(img) - kept[..., None] - cut[..., None] * np.array([0, 1, 1]) - thick[..., None] * np.array([1, 1, 0])
o = oiio.ImageOutput.create(result); o.open(result, oiio.ImageSpec(w, h, 3, oiio.UINT8)); o.write_image(np.clip(res, 0, 1)); o.close()
print("[combla]", result, P)
