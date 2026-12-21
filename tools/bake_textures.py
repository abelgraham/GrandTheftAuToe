#!/usr/bin/env python3
"""Bake small seamless GTA-III-style tile textures into assets/textures/. Run: python3 -I tools/bake_textures.py"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(1977)


def noise(n, cells, octaves=1):
    """Seamless value noise in [0,1] (n x n), periodic via FFT-free tiled interpolation."""
    out = np.zeros((n, n))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        c = cells * (2 ** o)
        g = rng.random((c, c))
        xs = np.arange(n) * c / n
        i0 = np.floor(xs).astype(int) % c
        i1 = (i0 + 1) % c
        f = xs - np.floor(xs)
        f = f * f * (3 - 2 * f)
        row = g[:, i0] * (1 - f) + g[:, i1] * f          # c x n
        col = row[i0, :] * (1 - f)[:, None] + row[i1, :] * f[:, None]
        out += col * amp
        tot += amp
        amp *= 0.5
    return out / tot


def white(n):
    return rng.random((n, n))


def save(name, arr, size=None):
    a = np.clip(arr, 0, 1)
    if a.ndim == 2:
        a = np.stack([a] * 3, -1)
    img = Image.fromarray((a * 255).astype(np.uint8), "RGB")
    path = os.path.join(OUT, name + ".png")
    img.save(path, optimize=True)
    print(name, img.size, os.path.getsize(path))


def rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def tint(gray, col):
    return gray[..., None] * col[None, None, :]


def lerpc(t, a, b):
    return a[None, None, :] * (1 - t[..., None]) + b[None, None, :] * t[..., None]


def tile_img(n, drawfn, size=None):
    img = Image.new("RGB", (n, n))
    drawfn(ImageDraw.Draw(img))
    return np.asarray(img).astype(float) / 255


# ---------------- vehicle
n = 128
v = 0.86 + 0.08 * noise(n, 16) + 0.04 * white(n)
y = np.linspace(0, 1, n)[:, None]
v = v + 0.06 * np.sin(y * 2 * np.pi)            # clearcoat band (periodic)
spk = (white(n) > 0.992) * 0.25                  # wear speckle
v = v - spk * noise(n, 8)
save("car_paint", v)

d = 1 - noise(n, 4, 3) * 0.7
d = d * (0.75 + 0.25 * noise(n, 16, 2))
d = np.where(white(n) > 0.97, d * 0.6, d)
save("car_dirt", 0.35 + 0.65 * d)

g = np.zeros((n, n))
yy, xx = np.mgrid[0:n, 0:n] / n
u = (xx + yy) % 1.0
streak = np.exp(-((u - 0.45) / 0.07) ** 2) * 0.6 + np.exp(-((u - 0.7) / 0.03) ** 2) * 0.3
g = 0.28 + 0.12 * noise(n, 4, 2) + streak * 0.55
save("glass", tint(g, np.array([0.55, 0.72, 0.85])))

# tyre: sidewall noise + tread blocks
t = 0.16 + 0.08 * noise(n, 32, 2) + 0.06 * white(n)
bx = (np.arange(n)[None, :] % 16) < 3
by = (np.arange(n)[:, None] % 32) < 3
t = np.where(bx | by, t * 0.45, t)
save("tire", t)

# chrome: brushed horizontal gradient
yy = np.linspace(0, 1, n)[:, None] * np.ones((1, n))
c = 0.55 + 0.35 * np.sin(yy * 2 * np.pi * 2 + 0.6) * np.sin(yy * 2 * np.pi)
c = c + 0.05 * noise(n, 2) + 0.08 * (white(n) * 0.5 + 0.5 * np.repeat(noise(n, 64)[:, :1], n, 1))
save("chrome", tint(c, np.array([0.92, 0.95, 1.0])))

# plate: 256x68 to match the 0.46 x 0.12 m plate quads on the cars
img = Image.new("RGB", (256, 68), (232, 232, 224))
dr = ImageDraw.Draw(img)
dr.rectangle([0, 0, 255, 67], outline=(40, 50, 120), width=3)
dr.rectangle([4, 4, 251, 14], fill=(30, 55, 130))
try:
    f1 = ImageFont.load_default(size=34)
    f2 = ImageFont.load_default(size=9)
except TypeError:
    f1 = f2 = ImageFont.load_default()
dr.text((128, 9), "MINNESOTA", font=f2, fill=(240, 240, 240), anchor="mm")
dr.text((128, 40), "AUT 0123", font=f1, fill=(25, 45, 120), anchor="mm")
dr.text((128, 61), "10,000 LAKES", font=f2, fill=(30, 55, 130), anchor="mm")
pa = np.asarray(img).astype(float) / 255
pa = pa * (0.95 + 0.05 * rng.random((68, 256, 1)))
Image.fromarray((np.clip(pa, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "plate.png"), optimize=True)
print("plate (256,68)", os.path.getsize(os.path.join(OUT, "plate.png")))

# ---------------- buildings
n = 128
# brick
def brick():
    img = np.zeros((n, n, 3))
    bh, bw = 16, 32
    mortar = np.array([0.62, 0.6, 0.56])
    img[:] = mortar
    for r in range(n // bh):
        off = (bw // 2) * (r % 2)
        for cidx in range(n // bw + 1):
            x0 = cidx * bw - off
            base = np.array([0.55, 0.22, 0.17]) * (0.8 + 0.4 * rng.random())
            for yy_ in range(r * bh + 2, r * bh + bh):
                for xx_ in range(x0 + 2, x0 + bw):
                    img[yy_ % n, xx_ % n] = base
    img *= (0.88 + 0.12 * white(n))[..., None]
    return img
save("brick", brick())

# clapboard
cb = np.zeros((n, n))
for r in range(0, n, 16):
    for k in range(16):
        cb[r + k, :] = 0.62 + 0.38 * (k / 15) ** 0.7
cb[::16, :] = 0.35
cb = cb * (0.93 + 0.07 * noise(n, 32, 2)) * (0.95 + 0.05 * white(n))
save("clapboard", cb)

st = 0.78 + 0.14 * noise(n, 24, 3) + 0.08 * white(n)
save("stucco", st)

co = 0.66 + 0.16 * noise(n, 8, 3) + 0.05 * white(n)
co = np.where(noise(n, 40) > 0.88, co * 0.85, co)
save("concrete", co)

# asphalt
a = 0.32 + 0.12 * white(n) + 0.1 * noise(n, 16, 3)
a = np.where(white(n) > 0.985, 0.7, a)       # aggregate
patch = noise(n, 3, 2) > 0.7
a = np.where(patch, a * 0.82, a)
# cracks: random walks wrapping
for _ in range(3):
    x, yv = rng.integers(0, n), rng.integers(0, n)
    for _s in range(rng.integers(40, 90)):
        a[yv % n, x % n] *= 0.35
        x += rng.integers(-1, 2) + 1
        yv += rng.integers(0, 2) * (1 if rng.random() > .3 else -1) + 1 if rng.random() > 0.5 else 0
save("asphalt", tint(a, np.array([0.95, 0.97, 1.0])))

# lane paint overlay: white-ish worn paint on mid grey (multiply onto road colour); dashed centre line
lp = np.full((n, n), 0.0)
lp[:, 56:72] = 1.0
lp[64:, :] *= 0.0
lp = lp * (0.55 + 0.35 * noise(n, 24, 2)) * (0.8 + 0.2 * white(n))
lp[white(n) > 0.9] *= 0.5
lpv = 0.12 + lp * 0.85
save("lane_paint", lpv)

# sidewalk slabs
sw = 0.7 + 0.1 * noise(n, 8, 2) + 0.04 * white(n)
sw[::64, :] *= 0.55
sw[:, ::64] *= 0.55
sw[1::64, :] *= 0.8
sw[:, 1::64] *= 0.8
save("sidewalk", sw)

# snow with sparkle
sn = 0.88 + 0.07 * noise(n, 8, 3)
sn = sn + (white(n) > 0.985) * 0.12 - (noise(n, 16, 2) > 0.8) * 0.03
save("snow", tint(sn, np.array([0.97, 0.99, 1.0])))

# roof shingles
sh = np.zeros((n, n))
for r in range(0, n, 16):
    off = 0
    for cidx in range(0, n, 16):
        sh[r:r + 16, cidx:cidx + 16] = 0.45 + 0.4 * rng.random()
    sh[r + 14:r + 16, :] *= 0.4
sh = np.roll(sh, 0, 0)
for r in range(16, n, 32):
    sh[r:r + 16, :] = np.roll(sh[r:r + 16, :], 8, 1)
sh = sh * (0.88 + 0.12 * white(n))
save("shingle", sh)

# wood planks
wp = np.zeros((n, n))
for cidx in range(0, n, 32):
    base = 0.55 + 0.25 * rng.random()
    grain = 0.9 + 0.1 * np.sin(np.arange(n)[:, None] * 2 * np.pi * (3 + rng.integers(0, 4)) / n * 2 + rng.random() * 6)
    wp[:, cidx:cidx + 32] = base * grain
    wp[:, cidx:cidx + 1] *= 0.35
wp = wp * (0.92 + 0.08 * noise(n, 48, 1)) * (0.95 + 0.05 * white(n))
save("wood", wp)

# bark: vertical streaks
bk = 0.35 + 0.3 * noise(n, 4, 1)[:, :1] * 0 + 0.3 * np.repeat(noise(n, 16, 2)[:8, :], 16, 0)
bk = bk * (0.8 + 0.2 * noise(n, 24, 2))
save("bark", bk)

# metal rust
ru = noise(n, 6, 4)
rust = ru > 0.55
base = 0.55 + 0.08 * white(n)
col = np.where(rust[..., None], rgb("#8a4a22")[None, None, :] * (0.7 + 0.5 * white(n))[..., None],
               (base[..., None] * np.array([0.78, 0.8, 0.82])))
save("rust", col)

# winter grass
gr = 0.55 + 0.2 * noise(n, 16, 3) + 0.1 * white(n)
col = lerpc(np.clip(gr, 0, 1), rgb("#5a5638"), rgb("#9a9a78"))
col = np.where((noise(n, 6, 2) > 0.68)[..., None], np.array([0.92, 0.94, 0.97])[None, None, :] * 0.95, col)
save("winter_grass", col)
