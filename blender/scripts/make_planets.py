"""Planet surface maps (equirectangular 2048x1024) for the Godot planet shader.

Run: python blender/scripts/make_planets.py [--only terran,desert] [--size 2048] [--jobs 8]

Per planet (assets/textures/planets/<type>_<v>_*.png):
  _albedo.png  RGB surface colour (oceans included)
  _data.png    R = height (0 deep ocean .. 1 peaks), G = roughness (ocean glossy), B = emission (city lights / lava)
Shared: clouds_0..3.png (L, alpha of the cloud layer), ring_0..1.png (RGBA radial strip).
Sampling is done on 3D directions, so maps have no seam and no pole pinching.
"""
import os
import sys
import numpy as np
from multiprocessing import Pool
from lib_tex import Noise3, fbm3, equirect_dirs, ramp, hexc, smoothstep, save

OUT = "planets"


def warp(nz, p, amt, freq, octaves=4):
    w = np.stack([fbm3(nz[i], p, freq, octaves) - 0.5 for i in range(3)], -1)
    return p + w * amt


def coast_mask(h, sea):
    return smoothstep(sea - 0.01, sea + 0.01, h)


def terran(p, seed, v):
    nz = [Noise3(seed * 10 + i) for i in range(5)]
    q = warp(nz[:3], p, 0.55, 1.2)
    h = fbm3(nz[3], q, 1.3, 8)
    h = (h - h.min()) / np.ptp(h)
    sea = 0.52 if v == 0 else 0.56
    land = coast_mask(h, sea)
    lat = np.abs(p[..., 1])
    hl = np.clip((h - sea) / (1 - sea), 0, 1)
    moist = fbm3(nz[4], p, 2.0, 5)
    # biomes: green / ochre desert by moisture and latitude, brown/grey mountains, snow
    desert = smoothstep(0.45, 0.6, (1 - moist) * (1 - lat) + 0.1)
    green = ramp(hl, [(0, "#3f6b2e"), (0.4, "#5b7f3a"), (1, "#6e6a48")])
    ochre = ramp(hl, [(0, "#b99258"), (0.5, "#a8774a"), (1, "#7d5a3e")])
    if v == 1:
        green = ramp(hl, [(0, "#2f5f47"), (0.4, "#4f7a4c"), (1, "#5d6250")])
    col = green * (1 - desert[..., None]) + ochre * desert[..., None]
    mount = smoothstep(0.55, 0.85, hl)
    col = col * (1 - mount[..., None]) + hexc("#77706a") * mount[..., None]
    snow = np.clip(smoothstep(0.72, 0.85, lat + 0.15 * (moist - 0.5)) + smoothstep(0.82, 0.95, hl), 0, 1)
    col = col * (1 - snow[..., None]) + hexc("#f2f5f7") * snow[..., None]
    depth = np.clip((sea - h) / sea, 0, 1)
    ocean = ramp(depth, [(0, "#2f8fa6"), (0.08, "#1d5f8c"), (0.4, "#123c6b"), (1, "#0b2147")])
    ice_sea = smoothstep(0.8, 0.9, lat)
    ocean = ocean * (1 - ice_sea[..., None]) + hexc("#dfeaf2") * ice_sea[..., None]
    alb = ocean * (1 - land[..., None]) + col * land[..., None]
    city = smoothstep(0.62, 0.78, fbm3(nz[0], p * 1.0 + 3.1, 9.0, 3)) * land * (1 - snow) * (1 - mount) \
        * smoothstep(0.0, 0.06, hl) * (1 - smoothstep(0.1, 0.35, hl))
    rough = 0.25 * (1 - land) + 0.9 * land
    relief = np.maximum(h, sea)  # oceans are flat for the normal map; depth lives in the albedo
    return alb, np.stack([relief, rough, city], -1)


def desert(p, seed, v):
    nz = [Noise3(seed * 10 + i) for i in range(5)]
    q = warp(nz[:3], p, 0.35, 1.5)
    h = fbm3(nz[3], q, 1.6, 8)
    h = (h - h.min()) / np.ptp(h)
    canyon = 1 - np.abs(fbm3(nz[4], q, 2.2, 6) * 2 - 1)
    canyon = smoothstep(0.88, 0.98, canyon)
    h = np.clip(h - 0.25 * canyon, 0, 1)
    dunes = 0.5 + 0.5 * np.sin((p[..., 1] * 60 + fbm3(nz[0], p, 4.0, 3) * 18))
    stops = [(0, "#6e3b1f"), (0.35, "#b4673a"), (0.65, "#d89a5b"), (1, "#f0cf91")] if v == 0 else \
        [(0, "#5a3a3a"), (0.35, "#9a5b4a"), (0.65, "#c98d6b"), (1, "#e8c3a0")]
    alb = ramp(0.8 * h + 0.08 * dunes + 0.12 * fbm3(nz[1], p, 6.0, 4), stops)
    alb *= (1 - 0.45 * canyon)[..., None]
    lat = np.abs(p[..., 1])
    cap = smoothstep(0.9, 0.95, lat + 0.03 * (h - 0.5))
    alb = alb * (1 - cap[..., None]) + hexc("#f3efe8") * cap[..., None]
    return alb, np.stack([h, np.full_like(h, 0.85), np.zeros_like(h)], -1)


def ice(p, seed, v):
    nz = [Noise3(seed * 10 + i) for i in range(5)]
    q = warp(nz[:3], p, 0.4, 1.4)
    h = fbm3(nz[3], q, 1.5, 7)
    h = (h - h.min()) / np.ptp(h)
    cr = 1 - np.abs(fbm3(nz[4], q, 3.0, 5) * 2 - 1)
    crack = smoothstep(0.9, 0.97, cr)
    stops = [(0, "#7c9ab8"), (0.4, "#b9d2e6"), (1, "#f5fbff")] if v == 0 else [(0, "#8a95b5"), (0.4, "#c9cde6"), (1, "#fbf8ff")]
    alb = ramp(h, stops) * (1 - 0.55 * crack[..., None]) + hexc("#2c5f9a") * 0.55 * crack[..., None]
    return alb, np.stack([h - 0.1 * crack, 0.35 + 0.3 * h, np.zeros_like(h)], -1)


def volcanic(p, seed, v):
    nz = [Noise3(seed * 10 + i) for i in range(5)]
    q = warp(nz[:3], p, 0.6, 1.3)
    h = fbm3(nz[3], q, 1.4, 8)
    h = (h - h.min()) / np.ptp(h)
    rv = 1 - np.abs(fbm3(nz[4], q, 2.4, 6) * 2 - 1)
    lo = 0.86 if v == 0 else 0.91
    lava = np.clip(smoothstep(lo, 0.98, rv) * (1 - smoothstep(0.45, 0.7, h)) + smoothstep(0.2, 0.08, h), 0, 1)
    rock = ramp(h, [(0, "#141010"), (0.5, "#2e2522"), (1, "#5a4a44")])
    glow = ramp(lava, [(0, "#6a1a05"), (0.5, "#e2541b"), (1, "#ffd27a")])
    alb = rock * (1 - lava[..., None]) + glow * lava[..., None]
    return alb, np.stack([h, 0.9 - 0.4 * lava, lava], -1)


def oceanic(p, seed, v):
    nz = [Noise3(seed * 10 + i) for i in range(5)]
    q = warp(nz[:3], p, 0.5, 1.6)
    h = fbm3(nz[3], q, 2.2, 8)
    h = (h - h.min()) / np.ptp(h)
    sea = 0.68
    land = coast_mask(h, sea)
    depth = np.clip((sea - h) / sea, 0, 1)
    ocean = ramp(depth, [(0, "#3fc7c0"), (0.06, "#1c8fb0"), (0.35, "#0f5a92"), (1, "#0a2c5c")]) if v == 0 else \
        ramp(depth, [(0, "#5fd1a8"), (0.06, "#239a96"), (0.35, "#11607a"), (1, "#082f4a")])
    hl = np.clip((h - sea) / (1 - sea), 0, 1)
    landc = ramp(hl, [(0, "#d9c48f"), (0.15, "#4f8a3c"), (1, "#3b5f2c")])
    alb = ocean * (1 - land[..., None]) + landc * land[..., None]
    city = smoothstep(0.66, 0.8, fbm3(nz[0], p + 2.0, 9.0, 3)) * land * (1 - smoothstep(0.05, 0.3, hl))
    return alb, np.stack([np.maximum(h, sea), 0.2 + 0.7 * land, city], -1)


def toxic(p, seed, v):
    nz = [Noise3(seed * 10 + i) for i in range(5)]
    q = warp(nz[:3], p * np.array([1, 2.2, 1], np.float32), 0.9, 1.3, 5)
    t = fbm3(nz[3], q, 1.6, 7)
    t = (t - t.min()) / np.ptp(t)
    stops = [(0, "#3c4a12"), (0.4, "#8ea52a"), (0.7, "#cfd25a"), (1, "#f2efb0")] if v == 0 else \
        [(0, "#4a2a52"), (0.4, "#8a4d8f"), (0.7, "#c88fb8"), (1, "#f0d8e8")]
    alb = ramp(t, stops)
    return alb, np.stack([t * 0.3, np.full_like(t, 0.6), np.zeros_like(t)], -1)


def gas(p, seed, v, palette):
    nz = [Noise3(seed * 10 + i) for i in range(5)]
    y = p[..., 1]
    stretch = p * np.array([1.0, 7.0, 1.0], np.float32)
    turb = fbm3(nz[0], warp(nz[1:4], p, 0.25, 2.5, 4) * np.array([1, 5, 1], np.float32), 1.2, 6)
    bands = np.sin(y * (14 + 6 * v) + 4.0 * (turb - 0.5) + 2.0 * fbm3(nz[4], stretch, 0.6, 4)) * 0.5 + 0.5
    fine = fbm3(nz[2], stretch * 1.5, 2.0, 5)
    t = np.clip(0.65 * bands + 0.35 * fine, 0, 1)
    alb = ramp(t, palette)
    # great storm: oval vortex at a chosen lat/lon
    rng = np.random.default_rng(seed)
    lat0 = (rng.random() - 0.5) * 0.9
    lon0 = rng.random() * 2 * np.pi
    c = np.array([np.cos(lat0) * np.cos(lon0), np.sin(lat0), np.cos(lat0) * np.sin(lon0)], np.float32)
    d = p - c
    dd = np.sqrt((d[..., 0] ** 2 + d[..., 2] ** 2) / 4.0 + d[..., 1] ** 2 * 9)
    storm = smoothstep(0.22, 0.05, dd)
    swirl = 0.5 + 0.5 * np.sin(dd * 60 + np.arctan2(d[..., 1] * 3, d[..., 0] + d[..., 2]) * 2)
    scol = ramp(swirl, [(0, palette[-1][1]), (1, palette[1][1])])
    alb = alb * (1 - storm[..., None]) + scol * storm[..., None]
    return alb, np.stack([t * 0.2, np.full_like(t, 0.5), np.zeros_like(t)], -1)


def gas_orange(p, seed, v):
    pal = [(0, "#5e2f1a"), (0.3, "#b0643a"), (0.55, "#e0a56a"), (0.8, "#f1d6a8"), (1, "#fff3de")] if v == 0 else \
        [(0, "#4f3a2a"), (0.3, "#9a7650"), (0.55, "#cfb383"), (0.8, "#efe0bf"), (1, "#fffaf0")]
    return gas(p, seed, v, pal)


def gas_blue(p, seed, v):
    pal = [(0, "#0f2c4a"), (0.3, "#1f6a8a"), (0.55, "#3fa8b8"), (0.8, "#9fe0e0"), (1, "#e8fbff")] if v == 0 else \
        [(0, "#1d1f4f"), (0.3, "#3a4fa0"), (0.55, "#6f8fd8"), (0.8, "#b8c8f2"), (1, "#f2f4ff")]
    return gas(p, seed, v, pal)


# ------------------------------------------------------------------ 0.2.51: the Azure Concord's worlds
def crystal(p, seed, v):
    """Violet-grey stone and lilac moss, indigo seas, crystal fields along ridged veins (they glow: data B)."""
    nz = [Noise3(seed * 10 + i) for i in range(6)]
    q = warp(nz[:3], p, 0.5, 1.3)
    h = fbm3(nz[3], q, 1.5, 8)
    h = (h - h.min()) / np.ptp(h)
    sea = 0.44 if v == 0 else 0.4
    land = coast_mask(h, sea)
    hl = np.clip((h - sea) / (1 - sea), 0, 1)
    moss = fbm3(nz[4], p, 2.6, 5)
    stone = ramp(hl, [(0, "#6a5a86"), (0.4, "#80709e"), (0.8, "#a898c0"), (1, "#d8d0ea")]) if v == 0 else         ramp(hl, [(0, "#4f5f80"), (0.4, "#687aa0"), (0.8, "#98a8c8"), (1, "#dce4f2")])
    mossc = hexc("#9a6ab8") if v == 0 else hexc("#5a8ab0")
    m = smoothstep(0.5, 0.68, moss) * (1 - smoothstep(0.3, 0.6, hl))
    col = stone * (1 - m[..., None]) + mossc * m[..., None]
    vein = 1 - np.abs(fbm3(nz[5], q * 1.3, 2.4, 6) * 2 - 1)
    cry = smoothstep(0.87, 0.96, vein) * land * smoothstep(0.02, 0.1, hl)
    cc = ramp(fbm3(nz[0], p, 5.0, 3), [(0, "#7fe8ff"), (1, "#d0a0ff")]) if v == 0 else         ramp(fbm3(nz[0], p, 5.0, 3), [(0, "#80ffe0"), (1, "#ffa0e0")])
    col = col * (1 - cry[..., None]) + cc * cry[..., None]
    depth = np.clip((sea - h) / sea, 0, 1)
    ocean = ramp(depth, [(0, "#6a58c8"), (0.08, "#3a2a90"), (0.4, "#20146a"), (1, "#0c0638")])
    alb = ocean * (1 - land[..., None]) + col * land[..., None]
    rough = 0.22 * (1 - land) + land * (0.85 - 0.5 * cry)
    return alb, np.stack([np.maximum(h, sea), rough, cry * 0.9], -1)


def jungle(p, seed, v):
    """Alien jungle: magenta / crimson canopy, orange-red scrub, white cliffs, turquoise seas, a few colony lights."""
    nz = [Noise3(seed * 10 + i) for i in range(5)]
    q = warp(nz[:3], p, 0.55, 1.25)
    h = fbm3(nz[3], q, 1.4, 8)
    h = (h - h.min()) / np.ptp(h)
    sea = 0.5 if v == 0 else 0.55
    land = coast_mask(h, sea)
    hl = np.clip((h - sea) / (1 - sea), 0, 1)
    moist = fbm3(nz[4], p, 2.2, 5)
    canopy = ramp(hl, [(0, "#b02a62"), (0.35, "#8a1f52"), (0.7, "#5e2050"), (1, "#7a5a6a")]) if v == 0 else         ramp(hl, [(0, "#c0402a"), (0.35, "#962a26"), (0.7, "#6a1f3a"), (1, "#7a5a5a")])
    scrub = hexc("#d0602a") if v == 0 else hexc("#d08a2a")
    dry = smoothstep(0.55, 0.7, 1 - moist) * (1 - smoothstep(0.5, 0.8, hl))
    col = canopy * (1 - dry[..., None]) + scrub * dry[..., None]
    cliff = smoothstep(0.62, 0.85, hl)
    col = col * (1 - cliff[..., None]) + hexc("#ded6cc") * cliff[..., None]
    lat = np.abs(p[..., 1])
    pole = smoothstep(0.86, 0.95, lat + 0.05 * (moist - 0.5))
    col = col * (1 - pole[..., None]) + hexc("#f2e8f0") * pole[..., None]
    depth = np.clip((sea - h) / sea, 0, 1)
    ocean = ramp(depth, [(0, "#6ff0dc"), (0.06, "#22b8bc"), (0.35, "#0c7090"), (1, "#063a58")])
    alb = ocean * (1 - land[..., None]) + col * land[..., None]
    city = smoothstep(0.7, 0.82, fbm3(nz[0], p * 1.0 + 5.3, 9.0, 3)) * land * (1 - pole)         * smoothstep(0.0, 0.05, hl) * (1 - smoothstep(0.08, 0.25, hl))
    return alb, np.stack([np.maximum(h, sea), 0.2 + 0.7 * land, city], -1)


def gas_violet(p, seed, v):
    pal = [(0, "#240c44"), (0.3, "#62268f"), (0.55, "#a858cc"), (0.8, "#e6a8ee"), (1, "#fff0ff")] if v == 0 else         [(0, "#360c28"), (0.3, "#842864"), (0.55, "#cc5e96"), (0.8, "#f0b0d0"), (1, "#fff0f8")]
    return gas(p, seed, v, pal)


def gas_teal(p, seed, v):
    pal = [(0, "#062c28"), (0.3, "#0e6658"), (0.55, "#2cac88"), (0.8, "#a0eec8"), (1, "#f0fff8")] if v == 0 else         [(0, "#16340f"), (0.3, "#46762a"), (0.55, "#96bc58"), (0.8, "#e0f0a8"), (1, "#fffff0")]
    return gas(p, seed, v, pal)


TYPES = {"terran": terran, "desert": desert, "ice": ice, "volcanic": volcanic, "ocean": oceanic,
         "toxic": toxic, "gas_orange": gas_orange, "gas_blue": gas_blue,
         "crystal": crystal, "jungle": jungle, "gas_violet": gas_violet, "gas_teal": gas_teal}   # new kinds last: seeds stay


def job(args):
    kind, v, size = args
    p = equirect_dirs(size, size // 2)
    seed = 1000 + list(TYPES).index(kind) * 37 + v * 11
    alb, data = TYPES[kind](p, seed, v)
    save(alb, f"{OUT}/{kind}_{v}_albedo.png")
    save(np.clip(data, 0, 1), f"{OUT}/{kind}_{v}_data.png")
    return kind, v


def clouds(args):
    i, size = args
    p = equirect_dirs(size, size // 2)
    nz = [Noise3(500 + i * 7 + k) for k in range(5)]
    # latitude-dependent flow: stretch along longitude, swirl with warp
    q = warp(nz[:3], p * np.array([1, 1.8, 1], np.float32), 0.7 + 0.15 * i, 1.6, 5)
    c = fbm3(nz[3], q, 2.0 + 0.5 * i, 8)
    c = (c - c.min()) / np.ptp(c)
    cov = [0.5, 0.56, 0.44, 0.6][i]
    a = smoothstep(cov, cov + 0.22, c) * (0.75 + 0.25 * fbm3(nz[4], p, 8.0, 3))
    save(a, f"{OUT}/clouds_{i}.png", "L")
    return "clouds", i


def rings():
    rng = np.random.default_rng(77)
    for i, stops in enumerate([[(0, "#6b5a48"), (0.5, "#c9b08a"), (1, "#efe2c8")],
                               [(0, "#4a5a6b"), (0.5, "#9fb4c8"), (1, "#e6f0fa")]]):
        x = np.linspace(0, 1, 1024, dtype=np.float32)
        a = np.zeros_like(x)
        for k in range(40):
            c, w = rng.random(), 0.002 + rng.random() ** 2 * 0.06
            a += np.exp(-((x - c) / w) ** 2) * rng.random()
        a = np.clip(a / a.max() * 1.3, 0, 1) * smoothstep(0.0, 0.05, x) * smoothstep(1.0, 0.92, x)
        gap = 1 - 0.95 * np.exp(-((x - 0.62) / 0.015) ** 2)
        a *= gap
        col = ramp(np.clip(x * 0.6 + rng.random(1024) * 0.1 + a * 0.3, 0, 1), stops)
        img = np.concatenate([col, a[:, None]], -1)[None].repeat(16, 0)
        save(img, f"{OUT}/ring_{i}.png", "RGBA")


if __name__ == "__main__":
    size = 2048
    if "--size" in sys.argv:
        size = int(sys.argv[sys.argv.index("--size") + 1])
    only = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else None
    jobs = int(sys.argv[sys.argv.index("--jobs") + 1]) if "--jobs" in sys.argv else 6
    work = [(k, v, size) for k in TYPES for v in (0, 1) if not only or k in only]
    with Pool(jobs) as pool:
        for r in pool.imap_unordered(job, work):
            print("done", r, flush=True)
        if not only or "clouds" in only:
            for r in pool.imap_unordered(clouds, [(i, size) for i in range(4)]):
                print("done", r, flush=True)
    if not only or "rings" in only:
        rings()
    print("DONE")
