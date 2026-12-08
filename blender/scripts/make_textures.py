"""Tileable material textures for stations, props and asteroids + sun FX sprites.

Run: python blender/scripts/make_textures.py [--only hull,hazard,...]
Outputs assets/textures/<set>_{albedo,normal,orm,emit}.png (+ fx/*.png).
Albedo of hull sets is near-neutral: the colour of a variant comes from the material's
baseColorFactor, so one texture serves every livery.
"""
import sys
import numpy as np
from scipy import ndimage
from lib_tex import (fbm, ridged, value_noise, blur_wrap, normal_from_height, save, save_set,
                     ramp, hexc, smoothstep, TEX)

S = 1024


def panel_layout(size, grid, rng, merge=0.55):
    """Tileable rectangular panel layout on a grid x grid lattice.
    Returns (panel_id map, edge distance map in px, per-panel random value)."""
    owner = -np.ones((grid, grid), np.int32)
    rects = []
    for y in range(grid):
        for x in range(grid):
            if owner[y, x] >= 0:
                continue
            w = 1
            while w < 4 and rng.random() < merge and owner[y, (x + w) % grid] < 0 and x + w < grid:
                w += 1
            h = 1
            while h < 3 and rng.random() < merge * 0.8 and y + h < grid and \
                    all(owner[(y + h) % grid, (x + i) % grid] < 0 for i in range(w)):
                h += 1
            pid = len(rects)
            rects.append((x, y, w, h))
            for j in range(h):
                for i in range(w):
                    owner[(y + j) % grid, (x + i) % grid] = pid
    cell = size // grid
    pid = np.kron(owner, np.ones((cell, cell), np.int32))
    # distance to panel border (wrap-aware): pad by tiling
    big = np.tile(pid, (3, 3))
    edge = np.zeros_like(big, bool)
    edge[:, 1:] |= big[:, 1:] != big[:, :-1]
    edge[1:, :] |= big[1:, :] != big[:-1, :]
    dist = ndimage.distance_transform_edt(~edge)[size:2 * size, size:2 * size]
    vals = rng.random(len(rects)).astype(np.float32)
    return pid, dist.astype(np.float32), vals, rects, cell


def hull(name="hull_panels", grid=8, seed=1, base="#d9d6cf", rust=0.0, metal_base=0.35):
    rng = np.random.default_rng(seed)
    pid, dist, vals, rects, cell = panel_layout(S, grid, rng)
    pv = vals[pid]
    groove = 1 - smoothstep(0.0, 2.2, dist)            # panel seam
    bevel = smoothstep(0, 6, dist)                      # slight rounding of panel edges
    height = 0.5 + 0.25 * bevel + 0.08 * (pv - 0.5) - 0.45 * groove
    # rivets along some panel edges
    yy, xx = np.mgrid[0:S, 0:S]
    rivet = np.zeros((S, S), np.float32)
    on_edge = (dist > 4) & (dist < 7)
    rv = (((xx // 10) + (yy // 10)) % 2 == 0) & on_edge & (vals[pid] > 0.5)
    rivet[rv] = 1
    rivet = ndimage.gaussian_filter(rivet, 1.0, mode="wrap")
    height += rivet * 0.15
    # greeble inserts: small recessed boxes in some panels
    gre = np.zeros((S, S), np.float32)
    for (x, y, w, h), v in zip(rects, vals):
        if v < 0.28 and w * h >= 2:
            x0, y0 = x * cell + cell // 4, y * cell + cell // 4
            for k in range(int(3 + v * 10)):
                gx = x0 + int(rng.random() * (w * cell - cell // 2))
                gy = y0 + int(rng.random() * (h * cell - cell // 2))
                gw, gh = int(6 + rng.random() * 24), int(6 + rng.random() * 18)
                ys, xs = np.arange(gy, gy + gh) % S, np.arange(gx, gx + gw) % S
                gre[np.ix_(ys, xs)] = rng.choice([-1, 1]) * (0.3 + rng.random() * 0.4)
    gre = ndimage.gaussian_filter(gre, 0.8, mode="wrap")
    height += gre * 0.12
    # grime: fbm + dirt in grooves + vertical streaks
    grime = fbm(S, 4, 6, rng)
    streak = ndimage.gaussian_filter(value_noise(S, 64, rng), (40, 0.7), mode="wrap")
    dirt = np.clip(0.55 * grime + 0.6 * groove + 0.5 * (streak - 0.5), 0, 1)
    tone = 0.92 + 0.12 * (pv - 0.5)
    alb = np.ones((S, S, 3), np.float32) * hexc(base) * tone[..., None]
    alb *= (1 - 0.35 * dirt[..., None] ** 1.5)
    alb *= (1 - 0.5 * groove[..., None])
    if rust > 0:
        rmask = smoothstep(0.55 - rust * 0.3, 0.75, fbm(S, 6, 6, rng) + 0.25 * groove)
        rc = ramp(fbm(S, 16, 4, rng), [(0, "#5a2a14"), (0.5, "#8c4a22"), (1, "#b7763a")])
        alb = alb * (1 - rmask[..., None]) + rc * rmask[..., None]
    else:
        rmask = np.zeros((S, S), np.float32)
    rough = np.clip(0.45 + 0.25 * dirt + 0.1 * (pv - 0.5) + 0.3 * rmask, 0, 1)
    metal = np.clip(metal_base + 0.15 * (pv - 0.5) - 0.3 * dirt - 0.4 * rmask, 0, 1)
    ao = np.clip(1 - 0.6 * groove - 0.2 * np.clip(-gre, 0, 1), 0, 1)
    save_set(name, alb, height=height, rough=rough, metal=metal, ao=ao, nstrength=6)


def hazard(name="hazard"):
    rng = np.random.default_rng(7)
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    stripe = ((xx + yy) / (S / 4)) % 1.0 < 0.5
    alb = np.where(stripe[..., None], hexc("#e8762a"), hexc("#1d1e22"))
    wear = smoothstep(0.62, 0.8, fbm(S, 8, 6, rng))
    alb = alb * (1 - wear[..., None]) + hexc("#8d8f93") * wear[..., None]
    alb *= (0.85 + 0.15 * fbm(S, 4, 5, rng))[..., None]
    h = 0.5 - 0.2 * wear
    save_set(name, alb, height=h, rough=0.55 + 0.25 * wear, metal=0.2 + 0.5 * wear, nstrength=3)


def windows(name="windows", seed=3):
    """Habitat strip: dark hull with rows of lit windows (emissive map)."""
    rng = np.random.default_rng(seed)
    alb = np.ones((S, S, 3), np.float32) * hexc("#55585e")
    alb *= (0.85 + 0.2 * fbm(S, 4, 5, rng))[..., None]
    emit = np.zeros((S, S, 3), np.float32)
    h = np.full((S, S), 0.5, np.float32)
    rows, cols = 8, 16
    ch, cw = S // rows, S // cols
    for r in range(rows):
        for c in range(cols):
            y0, x0 = r * ch + ch // 3, c * cw + cw // 5
            y1, x1 = y0 + ch // 3, x0 + cw * 3 // 5
            alb[y0:y1, x0:x1] = hexc("#1b2838")
            h[y0 - 2:y1 + 2, x0 - 2:x1 + 2] = 0.3
            if rng.random() < 0.72:
                col = hexc("#ffd58a") if rng.random() < 0.7 else hexc("#9fe6ff")
                emit[y0:y1, x0:x1] = col * (0.6 + 0.4 * rng.random())
    h = ndimage.gaussian_filter(h, 1, mode="wrap")
    save_set(name, alb, height=h, rough=np.full((S, S), 0.35, np.float32), metal=np.full((S, S), 0.4, np.float32),
             emit=emit, nstrength=4)


def solar(name="solar"):
    rng = np.random.default_rng(11)
    yy, xx = np.mgrid[0:S, 0:S]
    cell = S // 16
    line = ((xx % cell) < 3) | ((yy % cell) < 3)
    fine = ((xx % (cell // 4)) < 1)
    base = ramp(fbm(S, 4, 4, rng), [(0, "#14234a"), (1, "#2c4f8f")])
    alb = np.where(line[..., None], hexc("#b9c0c8"), base)
    alb = np.where((fine & ~line)[..., None], alb * 0.85, alb)
    h = np.where(line, 0.6, 0.45).astype(np.float32)
    save_set(name, alb, height=h, rough=np.where(line, 0.4, 0.15).astype(np.float32),
             metal=np.where(line, 0.8, 0.3).astype(np.float32), nstrength=2)


def rock(name, stops, seed, crack=0.0, veins=None, ice=False, rough_base=0.85, metal_base=0.0, scale=4):
    rng = np.random.default_rng(seed)
    n1 = fbm(S, scale, 7, rng)
    n2 = ridged(S, scale * 2, 5, rng)
    grain = value_noise(S, 256, rng)
    h = 0.55 * n1 + 0.35 * n2 + 0.1 * grain
    # small craters (tileable stamping)
    cr = np.zeros((S, S), np.float32)
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    for _ in range(70):
        cx, cy, r = rng.random() * S, rng.random() * S, 6 + rng.random() ** 3 * 70
        dx = (xx - cx + S / 2) % S - S / 2
        dy = (yy - cy + S / 2) % S - S / 2
        d = np.sqrt(dx * dx + dy * dy) / r
        cr += np.where(d < 1, -(1 - d * d) * 0.6, 0) + np.where((d >= 0.85) & (d < 1.25), (1 - abs(d - 1.0) / 0.25) * 0.25, 0)
    h = h + cr * 0.35
    t = np.clip((h - h.min()) / (np.ptp(h) + 1e-6), 0, 1)
    alb = ramp(0.7 * t + 0.3 * fbm(S, 8, 5, rng), stops)
    alb *= (0.8 + 0.25 * grain)[..., None]
    rough = np.full((S, S), rough_base, np.float32) - 0.1 * t
    metal = np.full((S, S), metal_base, np.float32)
    if veins:
        v = smoothstep(0.86, 0.96, ridged(S, 6, 5, rng))
        alb = alb * (1 - v[..., None]) + hexc(veins) * v[..., None]
        rough -= 0.45 * v
        metal += 0.9 * v
        h += 0.05 * v
    if crack > 0:
        c = smoothstep(0.93, 0.985, ridged(S, 5, 4, rng))
        h -= c * crack
        alb *= (1 - 0.4 * c)[..., None]
    if ice:
        frost = smoothstep(0.45, 0.75, fbm(S, 6, 6, rng))
        alb = alb * (1 - 0.6 * frost[..., None]) + hexc("#eef6ff") * 0.6 * frost[..., None]
        rough = rough - 0.35 * (1 - frost)
    ao = np.clip(0.6 + 0.6 * t, 0, 1)
    save_set(name, alb, height=h, rough=np.clip(rough, 0.05, 1), metal=np.clip(metal, 0, 1), ao=ao, nstrength=5)


def fx():
    """Sun sprites: soft glow, corona with rays, flare ghost ring, hex ghost."""
    n = 512
    yy, xx = (np.mgrid[0:n, 0:n].astype(np.float32) + 0.5 - n / 2) / (n / 2)
    r = np.sqrt(xx * xx + yy * yy)
    a = np.arctan2(yy, xx)
    glow = np.clip(np.exp(-r * r * 6) + 0.35 * np.exp(-r * 2.5) * (1 - r).clip(0, 1), 0, 1)
    save(np.dstack([glow] * 3 + [glow]), "fx/sun_glow.png", "RGBA")
    rng = np.random.default_rng(5)
    rays = np.zeros_like(r)
    for k in range(48):
        ang = rng.random() * 2 * np.pi
        w = 0.004 + rng.random() * 0.012
        L = 0.4 + rng.random() * 0.6
        d = np.abs(((a - ang + np.pi) % (2 * np.pi)) - np.pi)
        rays += np.exp(-(d / w) ** 2) * np.clip(1 - r / L, 0, 1) ** 2 * (0.4 + rng.random() * 0.6)
    cor = np.clip(rays * 0.8 + np.exp(-r * r * 30), 0, 1)
    save(np.dstack([cor] * 3 + [cor]), "fx/sun_rays.png", "RGBA")
    ring = np.exp(-((r - 0.75) / 0.04) ** 2) * 0.6 + np.exp(-((r - 0.6) / 0.15) ** 2) * 0.15
    save(np.dstack([ring] * 3 + [ring]), "fx/flare_ring.png", "RGBA")
    hexd = np.maximum(np.abs(xx), np.abs(xx) * 0.5 + np.abs(yy) * 0.866)
    hx = np.clip(1 - smoothstep(0.7, 0.75, hexd), 0, 1) * (0.3 + 0.7 * hexd)
    save(np.dstack([hx] * 3 + [hx * 0.5]), "fx/flare_hex.png", "RGBA")
    # soft round particle and spark streak
    dot = np.exp(-r * r * 8)
    save(np.dstack([dot] * 3 + [dot]), "fx/soft_dot.png", "RGBA")


def damage(name="damage_mask"):
    """Ship damage reveal mask (L, tileable): the Godot hull shader shows scorch where mask < damage level,
    so burns spread from a few hot spots as hull drops. Plus a scorch colour texture."""
    rng = np.random.default_rng(91)
    base = fbm(S, 3, 6, rng)
    spots = np.zeros((S, S), np.float32)
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    for _ in range(9):
        cx, cy, r = rng.random() * S, rng.random() * S, 60 + rng.random() * 160
        dx = (xx - cx + S / 2) % S - S / 2
        dy = (yy - cy + S / 2) % S - S / 2
        spots = np.maximum(spots, np.exp(-(dx * dx + dy * dy) / (2 * r * r)))
    m = np.clip(1 - (0.65 * spots + 0.35 * base), 0, 1)
    m = (m - m.min()) / np.ptp(m)
    save(m, f"{name}.png", "L")
    sc = ramp(fbm(S, 12, 5, rng), [(0, "#0b0908"), (0.6, "#2a211c"), (1, "#5a3a22")])
    save(sc, "scorch_albedo.png")


def worn(name, paint, seed, chip=0.5, grid=4, base_metal="#6e7176"):
    """Cockpit metal like the concept: painted panels with chipped edges showing bare metal, rivet rows,
    scratches and grime. paint=None -> bare worn gunmetal."""
    rng = np.random.default_rng(seed)
    pid, dist, vals, rects, cell = panel_layout(S, grid, rng, merge=0.45)
    pv = vals[pid]
    groove = 1 - smoothstep(0.0, 2.5, dist)
    edge = 1 - smoothstep(0.0, 26.0, dist)
    yy, xx = np.mgrid[0:S, 0:S]
    rivet = np.zeros((S, S), np.float32)
    on_edge = (dist > 7) & (dist < 11)
    rv = ((xx % 22) < 5) & ((yy % 22) < 5) & on_edge
    rivet[rv] = 1
    rivet = np.clip(ndimage.gaussian_filter(rivet, 1.6, mode="wrap") * 2.0, 0, 1)
    scratch = np.zeros((S, S), np.float32)
    for _ in range(110):
        x0, y0 = rng.integers(0, S, 2)
        ang = rng.random() * np.pi
        L = rng.integers(10, 90)
        t = np.arange(L)
        xs = (x0 + t * np.cos(ang)).astype(int) % S
        ys = (y0 + t * np.sin(ang)).astype(int) % S
        scratch[ys, xs] = rng.random() * 0.5 + 0.1
    scratch = ndimage.gaussian_filter(scratch, 0.6, mode="wrap")
    noise_ = fbm(S, 8, 6, rng)
    hi = fbm(S, 48, 3, rng)
    chips = smoothstep(0.62 - chip * 0.25, 0.72 - chip * 0.2, 0.75 * edge + 0.45 * noise_ + 0.35 * hi) if paint else np.ones((S, S), np.float32)
    speck = smoothstep(0.78, 0.86, value_noise(S, 160, rng)) * smoothstep(0.4, 0.7, fbm(S, 8, 3, rng))
    metal_col = ramp(fbm(S, 16, 4, rng), [(0, "#3d3f43"), (0.5, base_metal), (1, "#9a9ca0")])
    alb = metal_col.copy()
    if paint:
        pc = hexc(paint) * (0.85 + 0.15 * pv)[..., None] * (0.9 + 0.15 * fbm(S, 6, 5, rng))[..., None]
        alb = pc * (1 - chips[..., None]) + metal_col * chips[..., None]
    grime = np.clip(0.5 * fbm(S, 4, 6, rng) + 0.7 * groove + 0.3 * edge, 0, 1)
    alb *= (1 - 0.45 * grime[..., None] ** 1.3)
    alb = alb * (1 - 0.6 * groove[..., None]) + 0.12 * scratch[..., None]
    alb *= (1 - 0.65 * speck[..., None])
    alb = alb * (1 - 0.35 * ndimage.shift(rivet, (2, 2), mode='wrap')[..., None]) + 0.35 * rivet[..., None]
    height = 0.55 + 0.15 * smoothstep(0, 8, dist) - 0.45 * groove + 0.45 * rivet - 0.05 * scratch - 0.08 * speck
    if paint:
        height += 0.04 * (1 - chips)
    rough = np.clip(0.55 + 0.25 * grime - 0.25 * (chips if paint else 0) - 0.2 * scratch, 0.15, 1)
    metal = np.clip((chips if paint else np.ones((S, S))) * 0.75 + 0.1 * scratch - 0.3 * grime, 0, 1).astype(np.float32)
    ao = np.clip(1 - 0.6 * groove, 0, 1)
    save_set(name, alb, height=height, rough=rough, metal=metal, ao=ao, nstrength=7)


def ship_worn(name, base, seed, grid=8, chip=0.5, paint_metal=0.3, base_metal="#8d9096"):
    """Ship plating (0.2.48): painted steel that has flown for years, not clean plastic. Chipped paint on panel
    edges and corners shows bare steel, fine scratches through the paint, soot and grime running along the hull
    from seams and rivets, faded and re-painted panels, slightly dented plates. Albedo stays near-neutral (the
    paint colour is the material's baseColorFactor and Godot's paint schemes), so the bare steel takes a hint
    of the tint as well."""
    rng = np.random.default_rng(seed)
    pid, dist, vals, rects, cell = panel_layout(S, grid, rng)
    pv = vals[pid]
    pv2 = rng.random(len(rects)).astype(np.float32)[pid]
    groove = 1 - smoothstep(0.0, 2.4, dist)
    edge = 1 - smoothstep(0.0, 14.0, dist)
    yy, xx = np.mgrid[0:S, 0:S]
    # rivet rows along the panel borders
    rivet = np.zeros((S, S), np.float32)
    on_edge = (dist > 5) & (dist < 9)
    rv = ((xx % 16) < 4) & ((yy % 16) < 4) & on_edge & (pv > 0.35)
    rivet[rv] = 1
    rivet = np.clip(ndimage.gaussian_filter(rivet, 1.2, mode="wrap") * 2.2, 0, 1)
    # scratches: thin straight strokes, more of them near the edges
    scratch = np.zeros((S, S), np.float32)
    for _ in range(240):
        x0, y0 = rng.integers(0, S, 2)
        ang = rng.normal(0.15, 0.5) * np.pi if rng.random() < 0.6 else rng.random() * np.pi
        L = int(rng.integers(8, 110))
        t = np.arange(L)
        xs = (x0 + t * np.cos(ang)).astype(int) % S
        ys = (y0 + t * np.sin(ang)).astype(int) % S
        scratch[ys, xs] = np.maximum(scratch[ys, xs], rng.random() * 0.7 + 0.3)
    scratch = np.clip(ndimage.gaussian_filter(scratch, 0.55, mode="wrap") * 1.6, 0, 1)
    # chipped paint: edges, corners and random knocks
    big = fbm(S, 8, 6, rng)
    fine = fbm(S, 40, 3, rng)
    knock = smoothstep(0.88, 0.93, value_noise(S, 90, rng)) * smoothstep(0.55, 0.75, big)
    chips = smoothstep(0.80 - chip * 0.12, 0.84 - chip * 0.12, 0.75 * edge * smoothstep(0.35, 0.7, big) + 0.55 * big + 0.35 * fine)
    chips = np.clip(chips + knock + 0.7 * scratch, 0, 1)
    # grime and soot: low fbm, seams, streaks dragged along the hull (U axis) from seams and rivets
    src = np.clip(groove * 0.8 + rivet * 0.6 + smoothstep(0.6, 0.9, value_noise(S, 48, rng)) * 0.5, 0, 1)
    streak = ndimage.gaussian_filter(src, (0.9, 28), mode="wrap") * 2.2
    streak = np.clip(ndimage.shift(streak, (0, 22), mode="wrap") * (0.5 + fbm(S, 6, 4, rng)), 0, 1)
    grime = np.clip(0.45 * fbm(S, 4, 6, rng) + 0.4 * groove + 0.5 * streak + 0.08 * edge - 0.18, 0, 1)
    # paint: faded / re-painted panels (tone and slight warm-cool shift), mottled sun fade
    tone = 0.80 + 0.22 * pv + 0.08 * (fbm(S, 10, 5, rng) - 0.5)
    warm = (pv2 - 0.5) * 0.06
    paint = np.ones((S, S, 3), np.float32) * hexc(base) * tone[..., None]
    paint[..., 0] *= 1 + warm
    paint[..., 2] *= 1 - warm
    steel = ramp(fbm(S, 24, 4, rng), [(0, "#4a4d52"), (0.5, base_metal), (1, "#b4b7bb")])
    alb = paint * (1 - chips[..., None]) + steel * chips[..., None]
    alb *= (1 - 0.55 * grime[..., None] ** 1.4)
    alb *= (1 - 0.55 * groove[..., None])
    alb = alb * (1 - 0.3 * ndimage.shift(rivet, (2, 2), mode="wrap")[..., None]) + 0.18 * rivet[..., None]
    # height: dented plates, bevel, seams, rivets, the paint step at the chips
    dent = fbm(S, 6, 4, rng) - 0.5
    height = (0.5 + 0.18 * smoothstep(0, 7, dist) - 0.45 * groove + 0.35 * rivet + 0.10 * dent * (pv + 0.5)
              + 0.05 * (1 - chips) - 0.04 * scratch)
    rough = np.clip(0.52 + 0.14 * (pv2 - 0.5) + 0.3 * grime - 0.3 * chips - 0.12 * scratch, 0.18, 1)
    metal = np.clip(paint_metal + 0.1 * (pv2 - 0.5) + (0.92 - paint_metal) * chips - 0.35 * grime, 0, 1)
    ao = np.clip(1 - 0.6 * groove - 0.15 * grime, 0, 1)
    save_set(name, alb, height=height, rough=rough, metal=metal.astype(np.float32), ao=ao, nstrength=7)


JOBS = {
    "ship": lambda: (ship_worn("ship_hull", "#d8d5ce", 81, 8, chip=0.5, paint_metal=0.3),
                     ship_worn("ship_dark", "#a2a7ae", 82, 4, chip=0.7, paint_metal=0.22, base_metal="#8a8e94")),
    "cockpit": lambda: (worn("ck_metal_tex", None, 61), worn("ck_orange_tex", "#d8661e", 62, chip=0.55),
                        worn("ck_grey_tex", "#8a8d91", 63, chip=0.4)),
    "damage": damage,
    "hull":lambda: (hull("hull_panels", 8, 1, "#dedbd3"), hull("hull_dark", 4, 2, "#9aa0a8", metal_base=0.55)),
    "rusty": lambda: hull("hull_rusty", 8, 4, "#b8afa3", rust=0.6, metal_base=0.4),
    "hazard": hazard,
    "windows": windows,
    "solar": solar,
    "rocks": lambda: (
        rock("rock_stone", [(0, "#2c2926"), (0.5, "#5d5650"), (1, "#8f877d")], 21),
        rock("rock_metal", [(0, "#232427"), (0.5, "#4a4b4f"), (1, "#77787c")], 22, veins="#d9b25c",
             rough_base=0.6, metal_base=0.3),
        rock("rock_ice", [(0, "#4d6a85"), (0.5, "#9fbfd8"), (1, "#e4f0fa")], 23, crack=0.25, ice=True,
             rough_base=0.5),
        rock("rock_carbon", [(0, "#111113"), (0.5, "#28272a"), (1, "#454247")], 24, rough_base=0.95),
        rock("rock_iron", [(0, "#3a1a10"), (0.5, "#7a3a1f"), (1, "#b06a3a")], 25, rough_base=0.8, metal_base=0.15),
    ),
    "fx": fx,
}

if __name__ == "__main__":
    only = None
    if "--only" in sys.argv:
        only = sys.argv[sys.argv.index("--only") + 1].split(",")
    for k, f in JOBS.items():
        if only and k not in only:
            continue
        print("==", k)
        f()
    print("DONE")
