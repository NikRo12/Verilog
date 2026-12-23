import math, random
from PIL import Image, ImageDraw
N, S, W = 24, 8, 64
random.seed(3)
stars = [(random.randint(1, 62), random.randint(1, 30), random.random()) for _ in range(14)]
def frame(t):
    im = Image.new("RGB", (W*S, W*S), (6, 8, 30)); d = ImageDraw.Draw(im)
    sc = lambda *v: [x*S for x in v]
    d.rectangle(sc(0, 34, 64, 50), fill=(14, 18, 52))
    for x, y, ph in stars:
        b = 0.5 + 0.5*math.sin(2*math.pi*(t/N*2 + ph))
        c = int(90 + 150*b); d.rectangle(sc(x, y, x+1, y+1), fill=(c, c, int(c*.9)))
    d.ellipse(sc(48, 6, 58, 16), fill=(215, 200, 120)); d.ellipse(sc(51, 4.5, 61, 14.5), fill=(6, 8, 30))
    d.rectangle(sc(0, 50, 64, 64), fill=(8, 50, 26)); d.rectangle(sc(0, 50, 64, 51), fill=(24, 110, 50))
    for k in range(4):
        x = (k*16 + 8 - 64*t/N) % 64
        d.polygon(sc(x-2, 56, x, 53, x+2, 56), fill=(24, 110, 50))
    u = t/N; hgt = 14*4*u*(1-u); s = max(0, 1-hgt/3)
    r = 8; rx, ry = r*(1+.3*s), r*(1-.3*s); cx, cy = 28, 50-ry-hgt
    sw = 8 - hgt*.25; d.ellipse(sc(cx-sw, 52.5, cx+sw, 55.5), fill=(4, 28, 14))
    d.ellipse(sc(cx-rx, cy-ry, cx+rx, cy+ry), fill=(255, 140, 20))
    d.ellipse(sc(cx-rx*.55, cy-ry*.8, cx-rx*.15, cy-ry*.45), fill=(255, 210, 120))
    for ex in (cx+1.5, cx+6):
        d.ellipse(sc(ex-2, cy-3-1.5, ex+2, cy-3+2.5), fill=(255, 255, 255))
        d.ellipse(sc(ex-.2, cy-3-.5, ex+1.8, cy-3+1.5), fill=(0, 0, 0))
    return im.resize((W, W), Image.LANCZOS)
fr = [frame(t) for t in range(N)]
fr[0].save("demo.gif", save_all=True, append_images=fr[1:], duration=83, loop=0)
