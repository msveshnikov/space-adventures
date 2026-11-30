"""Task 4: effect textures for Godot particles and shaders (numpy). Greyscale/white where the colour is a shader tint.

Run: python blender/scripts/make_fx.py  -> assets/textures/fx/*.png, renders/previews/fx_sheet.jpg
Parameters for using them in Godot: fx.md
"""
import os
import numpy as np
from PIL import Image
from lib_tex import Noise3, fbm3, save, smoothstep, ramp, hexc, ROOT


def grid(n):
    yy, xx = (np.mgrid[0:n, 0:n].astype(np.float32) + 0.5 - n / 2) / (n / 2)
    return xx, yy


def laser():
    w, h = 256, 32
    y = (np.arange(h, dtype=np.float32) + 0.5 - h / 2) / (h / 2)
    x = np.linspace(0, 1, w, dtype=np.float32)
    core = np.exp(-(y / 0.12) ** 2)
    glow = np.exp(-(y / 0.5) ** 2) * 0.55
    prof = np.clip(core + glow, 0, 1)[:, None] * np.ones((1, w), np.float32)
    ends = np.clip(np.minimum(x, 1 - x) * 12, 0, 1)[None, :]
    a = prof * ends
    white = np.clip(core * 1.2, 0, 1)[:, None] * ends
    rgb = np.stack([np.maximum(white, a * 0.9)] * 3, -1)
    save(np.concatenate([rgb, a[..., None]], -1), "fx/laser_beam.png", "RGBA")


def explosion(n=128, frames=64, cols=8):
    nz = Noise3(777, 40)
    atlas = np.zeros((n * cols, n * cols, 4), np.float32)
    xx, yy = grid(n)
    r = np.sqrt(xx * xx + yy * yy)
    for f in range(frames):
        t = f / (frames - 1)
        rad = 0.35 + 0.55 * t ** 0.4
        p = np.stack([xx * 1.6, yy * 1.6, np.full_like(xx, t * 1.4)], -1)
        turb = fbm3(nz, p, 2.2, 5)
        tn = (turb - turb.mean()) / (turb.std() + 1e-6)
        d = r / rad + tn * 0.12
        dens = np.clip((1 - d) * 2.2, 0, 1)
        heat = np.clip((1.05 - t * 1.15) * (1.7 - r / rad) + tn * 0.12, 0, 1)
        col = ramp(heat, [(0, "#2a2422"), (0.25, "#6a1d08"), (0.5, "#e2541b"), (0.75, "#ffb34a"), (1, "#fff3d0")])
        smoke = np.clip(t * 1.4 - 0.2, 0, 1)
        col = col * (1 - smoke * (1 - heat))[..., None] + hexc("#3a3634") * (smoke * (1 - heat))[..., None] * 0.6
        alpha = dens * np.clip(1.2 - t ** 1.6, 0, 1)
        fy, fx = divmod(f, cols)
        atlas[fy * n:(fy + 1) * n, fx * n:(fx + 1) * n] = np.concatenate([col, alpha[..., None]], -1)
    save(atlas, "fx/explosion_8x8.png", "RGBA")


def shield_hit(n=512):
    xx, yy = grid(n)
    r = np.sqrt(xx * xx + yy * yy)
    a = np.arctan2(yy, xx)
    # hexagon cells
    s = 14.0
    q = (xx * s * 2 / 3)
    rr = (-xx * s / 3 + yy * s * np.sqrt(3) / 3)
    cell_d = np.abs(((q * 1.0) % 1) - 0.5) + np.abs(((rr * 1.0) % 1) - 0.5)
    hexl = smoothstep(0.42, 0.5, cell_d)
    ring = np.exp(-((r - 0.7) / 0.08) ** 2)
    fill = np.clip(1 - r, 0, 1) ** 2
    v = np.clip(hexl * (fill * 0.8 + ring) + ring * 0.6 + fill * 0.25, 0, 1) * (r < 1)
    save(np.dstack([v, v, v, v]), "fx/shield_hit.png", "RGBA")


def smoke_puff(n=256):
    nz = Noise3(31, 32)
    xx, yy = grid(n)
    r = np.sqrt(xx * xx + yy * yy)
    p = np.stack([xx, yy, np.zeros_like(xx)], -1)
    t = fbm3(nz, p, 2.5, 5)
    a = np.clip((1 - r) * 1.4 + (t - 0.5) * 1.2, 0, 1) ** 1.5 * (r < 1)
    v = 0.6 + 0.4 * t
    save(np.dstack([v, v, v, a]), "fx/smoke_puff.png", "RGBA")


def spark(w=128, h=16):
    x = np.linspace(0, 1, w, dtype=np.float32)
    y = (np.arange(h, dtype=np.float32) + 0.5 - h / 2) / (h / 2)
    a = np.exp(-(y / 0.35) ** 2)[:, None] * (x ** 1.5)[None, :]
    save(np.dstack([np.clip(a * 1.5, 0, 1)] * 3 + [a]), "fx/spark_streak.png", "RGBA")


def exhaust(w=128, h=512):
    """Engine plume along V (0 = nozzle), across U; tinted in the shader (cyan for the player, orange for pirates)."""
    u = (np.arange(w, dtype=np.float32) + 0.5 - w / 2) / (w / 2)
    v = np.linspace(0, 1, h, dtype=np.float32)
    nz = Noise3(5, 24)
    width = 0.9 - 0.75 * v
    core = np.exp(-(u[None, :] / (width[:, None] * 0.35)) ** 2) * (1 - v[:, None]) ** 1.6
    halo = np.exp(-(u[None, :] / width[:, None]) ** 2) * (1 - v[:, None]) ** 2.2 * 0.6
    p = np.stack(np.meshgrid(u * 0.5, v * 4), -1)
    flick = fbm3(nz, np.concatenate([p, np.zeros(p.shape[:2] + (1,), np.float32)], -1), 1.5, 3)
    a = np.clip((core + halo) * (0.8 + 0.4 * flick), 0, 1)
    save(np.dstack([np.clip(a * 1.3, 0, 1)] * 3 + [a]), "fx/engine_plume.png", "RGBA")


def hyper_streaks(w=1024, h=256):
    """Tunnel texture: streaks along U (the tunnel axis), tiled around V."""
    rng = np.random.default_rng(9)
    img = np.zeros((h, w), np.float32)
    for _ in range(900):
        y = rng.integers(0, h)
        x0 = rng.integers(0, w)
        L = int(rng.integers(40, 400))
        b = rng.random() ** 2
        xs = (np.arange(L) + x0) % w
        img[y, xs] += b * np.linspace(0, 1, L) ** 2
    from scipy import ndimage
    img = ndimage.gaussian_filter(img, (1.2, 0.5), mode="wrap")
    img = np.clip(img / np.percentile(img, 99.7), 0, 1)
    save(np.dstack([img, img, img, img]), "fx/hyper_streaks.png", "RGBA")


def target_bracket(n=256):
    """Lock bracket corners (HUD can also draw these as vector shapes)."""
    a = np.zeros((n, n), np.float32)
    t, L = 10, 70
    for cy, cx in ((0, 0), (0, n - L), (n - t, 0), (n - t, n - L)):
        a[cy:cy + t, cx:cx + L] = 1
    for cy, cx in ((0, 0), (0, n - t), (n - L, 0), (n - L, n - t)):
        a[cy:cy + L, cx:cx + t] = 1
    save(np.dstack([a, a, a, a]), "fx/lock_bracket.png", "RGBA")


if __name__ == "__main__":
    for f in (laser, explosion, shield_hit, smoke_puff, spark, exhaust, hyper_streaks, target_bracket):
        f()
    # preview sheet on dark background
    fx = os.path.join(ROOT, "assets", "textures", "fx")
    names = ["laser_beam", "explosion_8x8", "shield_hit", "smoke_puff", "spark_streak", "engine_plume", "hyper_streaks",
             "lock_bracket", "sun_glow", "sun_rays"]
    sheet = Image.new("RGB", (256 * 5, 256 * 2), (8, 10, 18))
    for i, nm in enumerate(names):
        im = Image.open(os.path.join(fx, nm + ".png")).convert("RGBA")
        im.thumbnail((250, 250))
        bg = Image.new("RGBA", im.size, (8, 10, 18, 255))
        tint = {"laser_beam": (255, 60, 50), "engine_plume": (60, 230, 255), "shield_hit": (90, 200, 255),
                "hyper_streaks": (170, 210, 255)}.get(nm)
        if tint:
            r, g, b, a = im.split()
            im = Image.merge("RGBA", (r.point(lambda v: v * tint[0] // 255), g.point(lambda v: v * tint[1] // 255),
                                      b.point(lambda v: v * tint[2] // 255), a))
        bg.alpha_composite(im)
        sheet.paste(bg.convert("RGB"), ((i % 5) * 256 + (256 - im.size[0]) // 2, (i // 5) * 256 + (256 - im.size[1]) // 2))
    sheet.save(os.path.join(ROOT, "renders", "previews", "fx_sheet.jpg"), quality=88)
    print("DONE")
