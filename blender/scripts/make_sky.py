"""Space sky panoramas (equirectangular) for the four system moods.

Run: python blender/scripts/make_sky.py [--only yellow,red] [--size 4096]
Out: assets/textures/sky/sky_<mood>.png  (RGB, 4096x2048 by default)

Nebula is computed at half resolution (smooth) and upsampled; stars are splatted at full resolution.
A milky-way band follows a tilted great circle; 2-3 bright nebula clouds are placed per mood;
dark dust lanes cut through them. The local star itself is NOT in the panorama (Godot draws it).
"""
import sys
import numpy as np
from multiprocessing import Pool
from PIL import Image
from scipy import ndimage
from lib_tex import Noise3, fbm3, equirect_dirs, ramp, hexc, smoothstep, save

MOODS = {
    # base gradient of the band, nebula colours (2 ramps), overall intensity, dust strength
    "yellow": dict(seed=1, band=[(0, "#05060f"), (0.5, "#17183a"), (1, "#3a3460")],
                   neb=[[(0, "#000000"), (0.4, "#3a1f6e"), (0.75, "#8a3d9e"), (1, "#f0a0d0")],
                        [(0, "#000000"), (0.4, "#0f3d5e"), (0.75, "#2f8fb0"), (1, "#bdf3ff")]],
                   gain=1.3, dust=0.75, clouds=4),
    "red": dict(seed=2, band=[(0, "#08040a"), (0.5, "#241018"), (1, "#4a2028")],
                neb=[[(0, "#000000"), (0.4, "#5e1410"), (0.75, "#b8441e"), (1, "#ffc07a")],
                     [(0, "#000000"), (0.4, "#3a1240"), (0.75, "#7a2f6e"), (1, "#f09ab8")]],
                gain=1.2, dust=0.85, clouds=3),
    "blue": dict(seed=3, band=[(0, "#03060c"), (0.5, "#0d1a33"), (1, "#22365e")],
                 neb=[[(0, "#000000"), (0.4, "#0d2a6b"), (0.75, "#2f6fd0"), (1, "#c8e6ff")],
                      [(0, "#000000"), (0.4, "#0e4a52"), (0.75, "#2fb0a8"), (1, "#d8fff4")]],
                 gain=1.3, dust=0.7, clouds=4),
    "nebula": dict(seed=4, band=[(0, "#0b0614"), (0.5, "#2a1340"), (1, "#56287a")],
                   neb=[[(0, "#000000"), (0.35, "#4a1670"), (0.7, "#b03aa8"), (1, "#ffb0e8")],
                        [(0, "#000000"), (0.35, "#2a1a6b"), (0.7, "#6a4fd8"), (1, "#e0d0ff")]],
                   gain=1.6, dust=0.6, clouds=5),
    # 0.2.51: the Azure Concord (second core) - teal and violet aurora-like veils
    "aurora": dict(seed=5, band=[(0, "#030a10"), (0.5, "#0c2a3a"), (1, "#1f4a66")],
                   neb=[[(0, "#000000"), (0.4, "#0a4a52"), (0.75, "#1fb8a8"), (1, "#c8fff0")],
                        [(0, "#000000"), (0.4, "#3a1a6e"), (0.75, "#8a5ae0"), (1, "#f0d8ff")]],
                   gain=1.2, dust=0.65, clouds=5),
    # 0.2.51: the wild bridge between the two cores - a sickly green-gold nebula
    "emerald": dict(seed=6, band=[(0, "#040a06"), (0.5, "#12261a"), (1, "#2a4a30")],
                    neb=[[(0, "#000000"), (0.4, "#14501e"), (0.75, "#5ab83a"), (1, "#e8ffb0")],
                         [(0, "#000000"), (0.4, "#4a3a0e"), (0.75, "#b0902a"), (1, "#fff0b0")]],
                    gain=1.0, dust=0.8, clouds=4),
}


def nebula(mood, w, h):
    m = MOODS[mood]
    rng = np.random.default_rng(m["seed"])
    p = equirect_dirs(w, h)
    nz = [Noise3(m["seed"] * 31 + i) for i in range(6)]
    # tilted galactic plane
    axis = rng.normal(size=3).astype(np.float32)
    axis /= np.linalg.norm(axis)
    dplane = np.abs((p * axis).sum(-1))
    warpv = np.stack([fbm3(nz[i], p, 1.5, 4) - 0.5 for i in range(3)], -1)
    q = p + warpv * 0.6
    band = np.exp(-(dplane + 0.2 * (fbm3(nz[3], q, 2.0, 5) - 0.5)) ** 2 / 0.07)
    fine = fbm3(nz[4], q, 3.0, 7)
    col = ramp(np.clip(band * (0.45 + 0.9 * fine), 0, 1), m["band"]) * 1.25
    haze = fbm3(nz[2], q, 1.2, 5)
    col += ramp(smoothstep(0.45, 0.85, haze), m["neb"][1])[..., :] * 0.18
    # bright nebula clouds
    for k in range(m["clouds"]):
        c = rng.normal(size=3).astype(np.float32)
        c /= np.linalg.norm(c)
        c = c * 0.6 + axis * 0.0
        c /= np.linalg.norm(c)
        size = 0.4 + rng.random() * 0.5
        d = np.arccos(np.clip((p * c).sum(-1), -1, 1))
        blob = np.exp(-(d / size) ** 2 * 2.2)
        shape = fbm3(nz[(k + 1) % 6], q * (1 + k * 0.3), 2.5, 7)
        dens = np.clip(blob * (shape * 2.0 - 0.3), 0, 1)
        dens = dens ** 1.3 * m["gain"]
        col += ramp(np.clip(dens * 1.1, 0, 1), m["neb"][k % 2]) * np.clip(dens * 1.8, 0, 1)[..., None] * 0.8
    # dust lanes
    lanes = 1 - np.abs(fbm3(nz[5], q * 1.3, 2.2, 6) * 2 - 1)
    dust = smoothstep(0.7, 0.95, lanes) * m["dust"] * np.clip(band * 1.5, 0, 1)
    col *= (1 - dust)[..., None]
    return col


def stars(w, h, seed, n=70000):
    rng = np.random.default_rng(seed + 100)
    v = rng.normal(size=(n, 3)).astype(np.float32)
    v /= np.linalg.norm(v, axis=1, keepdims=True)
    lon = np.arctan2(v[:, 2], v[:, 0])
    lat = np.arcsin(v[:, 1])
    x = ((lon + np.pi) / (2 * np.pi) * w).astype(int) % w
    y = np.clip(((np.pi / 2 - lat) / np.pi * h).astype(int), 0, h - 1)
    mag = rng.pareto(2.2, n).astype(np.float32) * 0.08 + 0.02
    temp = rng.random(n)
    tint = np.where(temp[:, None] < 0.15, hexc("#ffb48a"), np.where(temp[:, None] < 0.35, hexc("#fff1d8"),
                    np.where(temp[:, None] < 0.85, hexc("#f2f6ff"), hexc("#a8c8ff"))))
    img = np.zeros((h, w, 3), np.float32)
    np.add.at(img, (y, x), tint * mag[:, None])
    # glow for bright stars
    big = mag > 0.35
    glow = np.zeros((h, w, 3), np.float32)
    np.add.at(glow, (y[big], x[big]), tint[big] * mag[big, None])
    glow = ndimage.gaussian_filter(glow, (1.6, 1.6, 0), mode="wrap") * 6
    return img + glow


def job(args):
    mood, size = args
    w, h = size, size // 2
    neb = nebula(mood, w // 2, h // 2)
    neb = np.stack([ndimage.zoom(neb[..., c], 2, order=3, mode="grid-wrap", grid_mode=True) for c in range(3)], -1)
    neb = 1 - np.exp(-np.clip(neb, 0, None) * 1.15)  # soft tonemap: no blown-out cores
    st = stars(w, h, MOODS[mood]["seed"])
    # stars are dimmed behind dense dust and slightly more numerous inside the band
    out = 1 - (1 - np.clip(neb, 0, 1)) * (1 - np.clip(st, 0, 1))
    save(out, f"sky/sky_{mood}.png")
    small = Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).resize((1024, 512))
    return mood, small


if __name__ == "__main__":
    size = int(sys.argv[sys.argv.index("--size") + 1]) if "--size" in sys.argv else 4096
    only = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else list(MOODS)
    with Pool(4) as pool:
        res = pool.map(job, [(m, size) for m in only])
    from lib_tex import ROOT
    import os
    # the sheet shows every sky, also the ones not rebuilt this time (--only)
    done = dict(res)
    names = list(MOODS)
    sheet = Image.new("RGB", (1024, 512 * len(names)))
    for i, m in enumerate(names):
        im = done.get(m) or Image.open(os.path.join(ROOT, "assets", "textures", "sky", f"sky_{m}.png")).convert("RGB").resize((1024, 512))
        sheet.paste(im, (0, i * 512))
    os.makedirs(os.path.join(ROOT, "renders", "previews"), exist_ok=True)
    sheet.save(os.path.join(ROOT, "renders", "previews", "sky_sheet.jpg"), quality=90)
    print("DONE")
