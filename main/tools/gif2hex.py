#!/usr/bin/env python3
import sys
from PIL import Image, ImageSequence
src = sys.argv[1]; maxf = int(sys.argv[2]) if len(sys.argv) > 2 else 24
frames = []
for f in ImageSequence.Iterator(Image.open(src)):
    im = f.convert("RGB"); w, h = im.size; m = min(w, h)
    im = im.crop(((w-m)//2, (h-m)//2, (w-m)//2+m, (h-m)//2+m)).resize((64, 64), Image.LANCZOS)
    frames.append(im)
if len(frames) > maxf:
    frames = [frames[int(i*len(frames)/maxf)] for i in range(maxf)]
n = len(frames)
mont = Image.new("RGB", (64, 64*n))
for i, f in enumerate(frames): mont.paste(f, (0, 64*i))
import numpy as np
from collections import Counter
cnt = Counter(map(tuple, np.asarray(mont).reshape(-1, 3).tolist()))
cols = np.array([c for c, k in cnt.items() if k >= 3] or list(cnt), float)
wts = np.array([cnt[tuple(int(v) for v in c)] for c in cols], float)

cen = [cols[int(np.argmax(wts))]]
while len(cen) < 16 and len(cen) < len(cols):
    dist = np.min([((cols-c)**2).sum(1) for c in cen], axis=0); cen.append(cols[int(np.argmax(dist))])
cen = np.array(cen)
for _ in range(4):
    lab = np.argmin(((cols[:, None]-cen[None])**2).sum(2), axis=1)
    for k in range(len(cen)):
        m = lab == k
        if m.any(): cen[k] = (cols[m]*wts[m, None]).sum(0)/wts[m].sum()
pp = [int(round(v)) for c in cen for v in c]; pp += [0]*(48-len(pp))
pimg = Image.new("P", (1, 1)); pimg.putpalette(pp)
with open("cartoon_top.hex", "w") as ft, open("cartoon_bot.hex", "w") as fb:
    prev = []
    for f in frames:
        q = f.quantize(palette=pimg, dither=Image.Dither.NONE); px = list(q.tobytes()); prev.append(q.convert("RGB"))
        for y in range(32):
            for x in range(64): ft.write("%X\n" % px[y*64+x]); fb.write("%X\n" % px[(y+32)*64+x])
with open("cartoon_pal.hex", "w") as fp:
    for i in range(16):
        r, g, b = pp[3*i:3*i+3]; fp.write("%05X\n" % (((r >> 2) << 12) | ((g >> 2) << 6) | (b >> 2)))
strip = Image.new("RGB", (64*min(n, 12), 64*((n+11)//12)))
for i, q in enumerate(prev): strip.paste(q, (64*(i % 12), 64*(i//12)))
strip.resize((strip.width*2, strip.height*2), Image.NEAREST).save("preview.png")
print("frames:", n, " -> NFRAMES parameter in cam_top.v must be", n)
