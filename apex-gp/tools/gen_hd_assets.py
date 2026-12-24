#!/usr/bin/env python3
"""Generator tekstur HD prosedural untuk Apex GP (dijalankan CI sebelum import Godot).

Semua tekstur tileable (disambung mulus), dibuat dari fractal noise FFT periodik.
Ukuran default 4096 px; ubah dengan env APEX_SCALE (mis. 0.06 untuk tes cepat),
APEX_OUT untuk folder tujuan, APEX_ONLY untuk menjalankan subset nama file.

Deps: pillow, numpy  (pip install pillow numpy)
"""
import os
import time

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.environ.get("APEX_OUT", os.path.join(HERE, "..", "textures"))
SCALE = float(os.environ.get("APEX_SCALE", "1"))
ONLY = os.environ.get("APEX_ONLY", "").split(",") if os.environ.get("APEX_ONLY") else None


def S(px):
    return max(64, int(px * SCALE))


def fractal(size, seed, alpha=2.0):
    """Noise fraktal periodik (tileable sempurna) via shaping spektrum FFT."""
    rng = np.random.default_rng(seed)
    white = rng.standard_normal((size, size))
    F = np.fft.rfft2(white)
    fy = np.fft.fftfreq(size)[:, None]
    fx = np.fft.rfftfreq(size)[None, :]
    f2 = fx * fx + fy * fy
    f2[0, 0] = 1.0
    F *= f2 ** (-alpha / 4.0)
    img = np.fft.irfft2(F, s=(size, size))
    lo, hi = np.percentile(img, [0.5, 99.5])
    img = np.clip((img - lo) / max(hi - lo, 1e-9), 0.0, 1.0)
    return img.astype(np.float32)


def grain(size, seed):
    return np.random.default_rng(seed).random((size, size), dtype=np.float32)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def to_img(arr):
    return Image.fromarray((np.clip(arr, 0.0, 1.0) * 255).astype(np.uint8))


def save(arr, name):
    path = os.path.join(OUT, name)
    to_img(arr).save(path, compress_level=3)
    return path


def normal_from_height(h, strength=2.0):
    dx = np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)
    dy = np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)
    nx, ny, nz = -dx * strength, dy * strength, np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    n = np.dstack([-nx / ln, -ny / ln, nz / ln]) * 0.5 + 0.5
    return n.astype(np.float32)


def cracks(img, seed, count=70, dark=0.45):
    """Gambar retakan random-walk di atas gambar PIL (RGB)."""
    size = img.size[0]
    rng = np.random.default_rng(seed)
    dr = ImageDraw.Draw(img)
    arr = np.asarray(img).astype(np.float32) / 255.0
    mean = float(arr.mean())
    col = tuple(int(c * 255) for c in (mean * dark,) * 3)
    for _ in range(count):
        x, y = rng.random(2)
        ang = rng.random() * 2 * np.pi
        w = max(1, int(size / 1400))
        pts = [(x * size, y * size)]
        for _ in range(int(rng.integers(30, 130))):
            ang += rng.normal(0, 0.35)
            step = size / 300
            x = (x + np.cos(ang) * step / size) % 1.0
            y = (y + np.sin(ang) * step / size) % 1.0
            pts.append((x * size, y * size))
        dr.line(pts, fill=col, width=w)
    return img


def asphalt(track, base, tint, seed):
    size = S(4096)
    h1 = fractal(size, seed + 1, 2.3)      # tambalan makro
    h2 = fractal(size, seed + 2, 3.4)      # tekstur halus
    g = grain(size, seed + 3)
    lum = base + (h1 - 0.5) * 0.30 + (h2 - 0.5) * 0.24 + (g - 0.5) * 0.20
    patch = smoothstep(0.58, 0.78, fractal(size, seed + 4, 1.4))
    lum *= (1.0 - patch * 0.22)            # tambalan aspal lebih gelap
    wear = smoothstep(0.68, 0.92, h2)
    lum *= (1.0 + wear * 0.10)             # bekas ban lebih terang
    sp = np.random.default_rng(seed + 5).random((size, size))
    lum += np.where(sp > 0.9985, 0.22, 0.0) - np.where(sp < 0.0015, 0.18, 0.0)
    rgb = np.dstack([lum * tint[0], lum * tint[1], lum * tint[2]]).astype(np.float32)
    img = cracks(to_img(rgb), seed + 6)
    heights = h1 * 0.55 + h2 * 0.45
    rough = np.clip(0.74 + (fractal(size, seed + 7, 2.0) - 0.5) * 0.35 - patch * 0.12, 0, 1)
    return [
        ("asphalt_%s_albedo.png" % track, img),
        ("asphalt_%s_normal.png" % track, to_img(normal_from_height(heights, 2.2))),
        ("asphalt_%s_rough.png" % track, to_img(np.dstack([rough] * 3).astype(np.float32))),
    ]


def grass(track, c_dark, c_light, c_dry, seed):
    size = S(4096)
    h1 = fractal(size, seed + 1, 2.0)
    h2 = fractal(size, seed + 2, 1.5)
    dry = smoothstep(0.55, 0.8, h2)
    base = np.dstack([c_dark[i] + (c_light[i] - c_dark[i]) * h1 for i in range(3)])
    dryc = np.array(c_dry, dtype=np.float32)
    base = base * (1 - dry[..., None] * 0.8) + dryc * (dry[..., None] * 0.8)
    # gugus bilah: noise kecil di-upscale NEAREST -> tuft kasar
    small = Image.fromarray((grain(max(32, size // 4), seed + 3) * 255).astype(np.uint8)).resize((size, size), Image.NEAREST)
    tuft = (np.asarray(small).astype(np.float32) / 255.0 - 0.5) * 0.35
    g = (grain(size, seed + 4) - 0.5) * 0.16
    rgb = np.clip(base + (tuft + g)[..., None], 0, 1).astype(np.float32)
    return [("grass_%s.png" % track, to_img(rgb))]


def gravel(seed):
    size = S(4096)
    h = fractal(size, seed + 1, 2.6)
    base = np.array([0.56, 0.51, 0.43], dtype=np.float32)
    rgb = base * (0.8 + h[..., None] * 0.45)
    rgb += (grain(size, seed + 2) - 0.5)[..., None] * 0.22
    img = to_img(rgb.astype(np.float32))
    rng = np.random.default_rng(seed + 3)
    dr = ImageDraw.Draw(img)
    shades = [(150, 142, 128), (120, 112, 98), (178, 168, 148), (96, 90, 80), (160, 140, 112)]
    for _ in range(5500):
        x, y = rng.random(2) * size
        r = rng.uniform(size / 900, size / 260)
        c = shades[rng.integers(len(shades))]
        dr.ellipse([x - r, y - r * 0.8, x + r, y + r * 0.8], fill=c)
    heights = fractal(size, seed + 4, 3.6)
    return [
        ("gravel_albedo.png", img),
        ("gravel_normal.png", to_img(normal_from_height(heights, 3.0))),
    ]


def sand(seed):
    size = S(4096)
    h = fractal(size, seed + 1, 2.2)
    yy, xx = np.mgrid[0:size, 0:size]
    ripple = 0.5 + 0.5 * np.sin(2 * np.pi * (yy / max(8.0, size / 34.0) + h * 2.2))
    base = np.array([0.86, 0.77, 0.56], dtype=np.float32)
    rgb = base * (0.88 + h[..., None] * 0.2 + (ripple[..., None] - 0.5) * 0.10)
    rgb += (grain(size, seed + 2) - 0.5)[..., None] * 0.15
    heights = h * 0.6 + ripple.astype(np.float32) * 0.4
    return [
        ("sand_albedo.png", to_img(rgb.astype(np.float32))),
        ("sand_normal.png", to_img(normal_from_height(heights, 1.6))),
    ]


def concrete(seed):
    size = S(4096)
    h = fractal(size, seed + 1, 2.2)
    stain = smoothstep(0.6, 0.85, fractal(size, seed + 2, 1.3))
    lum = 0.62 + (h - 0.5) * 0.22 - stain * 0.18 + (grain(size, seed + 3) - 0.5) * 0.10
    rgb = np.dstack([lum * 0.99, lum, lum * 1.03]).astype(np.float32)
    img = to_img(rgb)
    dr = ImageDraw.Draw(img)
    line_c = (int(0.62 * 0.72 * 255),) * 3
    for k in range(1, 4):  # garis bekisting horizontal
        y = size * k // 4
        dr.line([(0, y), (size, y)], fill=line_c, width=max(1, size // 900))
    for k in range(1, 2):  # sambungan panel vertikal
        x = size * k // 2
        dr.line([(x, 0), (x, size)], fill=line_c, width=max(1, size // 900))
    return [
        ("concrete_albedo.png", img),
        ("concrete_normal.png", to_img(normal_from_height(h, 1.8))),
    ]


def kerb(seed):
    w, hpx = S(1024), S(4096)
    band = max(8, hpx // 16)
    red = np.array([0.78, 0.13, 0.10], dtype=np.float32)
    white = np.array([0.92, 0.91, 0.88], dtype=np.float32)
    rows = (np.arange(hpx) // band) % 2
    rgb = np.where(rows[:, None, None] == 0, red, white) * np.ones((hpx, w, 1), dtype=np.float32)
    grime = 0.82 + fractal(w, seed + 1, 2.4) * 0.3
    # fractal() persegi utk grime lalu crop/repeat ke (hpx, w)
    tile = grime
    reps = int(np.ceil(hpx / w))
    grime = np.tile(tile, (reps, 1))[:hpx]
    rgb = rgb * grime[..., None]
    g1 = np.tile(grain(w, seed + 2), (reps, 1))[:hpx]
    g2 = np.tile(grain(w, seed + 3), (reps, 1))[:hpx]
    rgb += ((g1 - 0.5) * g2)[..., None] * 0.1
    return [("kerb_albedo.png", to_img(rgb.astype(np.float32)))]


JOBS = [
    ("asphalt_lemans", lambda: asphalt("lemans", 0.34, (1.0, 1.0, 1.0), 101)),
    ("asphalt_mandalika", lambda: asphalt("mandalika", 0.37, (1.05, 1.0, 0.93), 211)),
    ("asphalt_portimao", lambda: asphalt("portimao", 0.32, (0.94, 0.97, 1.03), 311)),
    ("grass_lemans", lambda: grass("lemans", (0.16, 0.34, 0.12), (0.36, 0.55, 0.18), (0.5, 0.46, 0.2), 401)),
    ("grass_mandalika", lambda: grass("mandalika", (0.14, 0.36, 0.13), (0.34, 0.58, 0.2), (0.52, 0.47, 0.22), 501)),
    ("grass_portimao", lambda: grass("portimao", (0.4, 0.38, 0.15), (0.6, 0.53, 0.24), (0.3, 0.44, 0.15), 601)),
    ("gravel", lambda: gravel(701)),
    ("sand", lambda: sand(801)),
    ("concrete", lambda: concrete(901)),
    ("kerb", lambda: kerb(1001)),
]


def main():
    os.makedirs(OUT, exist_ok=True)
    total = 0
    t0 = time.time()
    for name, fn in JOBS:
        if ONLY and not any(o and o in name for o in ONLY):
            continue
        print("generate %s ..." % name, flush=True)
        for fname, img in fn():
            path = os.path.join(OUT, fname)
            img.save(path, compress_level=3)
            sz = os.path.getsize(path)
            total += sz
            print("  %-28s %8.2f MB" % (fname, sz / 1e6), flush=True)
    print("TOTAL %.1f MB dalam %.0f detik -> %s" % (total / 1e6, time.time() - t0, OUT))


if __name__ == "__main__":
    main()
