"""Tileable ground textures for planet surfaces (0.2.36: landing on planets) and the spaceport concrete.

Run: python blender/scripts/make_ground.py [--only grass,dirt,rock,sand,snow,basalt,concrete]
     python blender/scripts/make_ground.py --photo [--only ...]   # 0.2.38: from the ChatGPT photos in concept/ground
Out: assets/textures/ground/<set>_{albedo,normal}.png, 512 x 512 (concrete 1024).
The terrain shader (shaders/terrain.gdshader) tints the sets per biome, so the albedos are kept fairly plain:
grass is green, sand is light buff, rock is mid grey, snow is white, basalt is near black.
"""
import os
import sys
import numpy as np
from lib_tex import fbm, ridged, value_noise, blur_wrap, normal_from_height, save, ramp, smoothstep, hexc

S = 512
ARGV = sys.argv[1:]
ONLY = ARGV[ARGV.index("--only") + 1].split(",") if "--only" in ARGV else None


def out(name, albedo, height, nstr=3.0):
    save(albedo, f"ground/{name}_albedo.png")
    save(normal_from_height(height, nstr), f"ground/{name}_normal.png")


def speckle(rng, size, density, r=1.5):
    """Wrapped random dots (pebbles, grains), blurred to soft blobs."""
    a = (rng.random((size, size)) < density).astype(np.float32)
    return np.clip(blur_wrap(a, r) * (r * r * 6.0), 0, 1)


def grass():
    rng = np.random.default_rng(11)
    big = fbm(S, 3, 4, rng)
    mid = fbm(S, 16, 4, rng)
    # blades: strongly stretched noise in two directions, summed
    b1 = value_noise(S, 128, rng)
    b2 = value_noise(S, 96, rng)
    blades = np.clip((b1 * 0.6 + b2 * 0.4 - 0.35) * 2.2, 0, 1)
    t = np.clip(0.35 * big + 0.35 * mid + 0.3 * blades, 0, 1)
    col = ramp(t, [(0.0, "#2f4a1c"), (0.35, "#4c6e2a"), (0.65, "#6c8f37"), (1.0, "#9bb052")])
    dry = smoothstep(0.62, 0.8, fbm(S, 6, 3, rng))
    col = col * (1 - dry[..., None] * 0.5) + hexc("#a89a5a") * dry[..., None] * 0.5
    flowers = speckle(rng, S, 0.0012, 1.0)
    col = col * (1 - flowers[..., None]) + hexc("#e8e0b0") * flowers[..., None]
    h = 0.5 * blades + 0.3 * mid + 0.2 * big
    out("grass", col, h, 2.0)


def dirt():
    rng = np.random.default_rng(12)
    big = fbm(S, 4, 5, rng)
    peb = speckle(rng, S, 0.004, 1.6)
    cr = 1 - np.abs(fbm(S, 8, 4, rng) - 0.5) * 2
    cracks = smoothstep(0.95, 0.99, cr)
    t = np.clip(0.7 * big + 0.3 * fbm(S, 32, 3, rng), 0, 1)
    col = ramp(t, [(0.0, "#4a3626"), (0.5, "#6e5238"), (1.0, "#8d7050")])
    col = col * (1 - 0.35 * cracks[..., None])
    col = col * (1 - peb[..., None] * 0.6) + hexc("#9c9284") * peb[..., None] * 0.6
    h = 0.6 * big + 0.35 * peb - 0.3 * cracks
    out("dirt", col, h, 3.0)


def rock():
    rng = np.random.default_rng(13)
    r = ridged(S, 4, 5, rng)
    big = fbm(S, 3, 5, rng)
    strata = 0.5 + 0.5 * np.sin(np.linspace(0, 2 * np.pi * 9, S, endpoint=False))[:, None] * np.ones((1, S))
    strata = strata * 0.15 + 0.85 * big
    cr = 1 - np.abs(fbm(S, 6, 5, rng) - 0.5) * 2
    cracks = smoothstep(0.955, 0.99, cr)
    t = np.clip(0.55 * r + 0.45 * strata, 0, 1)
    col = ramp(t, [(0.0, "#3e3f42"), (0.45, "#66676a"), (0.8, "#8c8b88"), (1.0, "#a9a7a1")])
    col = col * (1 - 0.5 * cracks[..., None])
    lich = smoothstep(0.66, 0.8, fbm(S, 10, 3, rng))
    col = col * (1 - lich[..., None] * 0.25) + hexc("#7f8a6a") * lich[..., None] * 0.25
    h = 0.6 * r + 0.3 * big - 0.4 * cracks
    out("rock", col, h, 5.0)


def sand():
    rng = np.random.default_rng(14)
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32) / S
    warp = fbm(S, 4, 3, rng)
    ripples = 0.5 + 0.5 * np.sin(2 * np.pi * (14 * yy + 3 * xx + 1.6 * warp))
    big = fbm(S, 3, 4, rng)
    grain = value_noise(S, 256, rng)
    t = np.clip(0.4 * big + 0.25 * ripples + 0.35 * grain * 0.6, 0, 1)
    col = ramp(t, [(0.0, "#b59a72"), (0.5, "#cdb48a"), (1.0, "#e3d0a6")])
    peb = speckle(rng, S, 0.0015, 1.0)
    col = col * (1 - peb[..., None] * 0.5) + hexc("#7a6650") * peb[..., None] * 0.5
    h = 0.55 * ripples + 0.25 * big + 0.2 * grain
    out("sand", col, h, 2.5)


def snow():
    rng = np.random.default_rng(15)
    big = fbm(S, 3, 5, rng)
    drift = fbm(S, 8, 4, rng)
    t = np.clip(0.6 * big + 0.4 * drift, 0, 1)
    col = ramp(t, [(0.0, "#b9c8d8"), (0.5, "#dfe8f0"), (1.0, "#ffffff")])
    sparkle = speckle(rng, S, 0.002, 0.6)
    col = np.clip(col + sparkle[..., None] * 0.15, 0, 1)
    h = 0.7 * big + 0.3 * drift
    out("snow", col, h, 1.5)


def basalt():
    rng = np.random.default_rng(16)
    # polygonal cooling cracks: distance to nearest of random points (wrapped Voronoi edges)
    n = 70
    pts = rng.random((n, 2)) * S
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    d1 = np.full((S, S), 1e9, np.float32)
    d2 = np.full((S, S), 1e9, np.float32)
    for px, py in pts:
        for ox in (-S, 0, S):
            for oy in (-S, 0, S):
                d = np.hypot(xx - px - ox, yy - py - oy)
                m = d < d1
                d2 = np.where(m, d1, np.minimum(d2, d))
                d1 = np.where(m, d, d1)
    edge = 1 - smoothstep(0, 4, d2 - d1)
    big = fbm(S, 4, 5, rng)
    col = ramp(np.clip(0.8 * big + 0.2 * value_noise(S, 128, rng), 0, 1),
               [(0.0, "#141416"), (0.5, "#25252a"), (1.0, "#3c3b3f")])
    col = col * (1 - 0.6 * edge[..., None])
    h = 0.7 * big - 0.6 * edge
    out("basalt", col, h, 5.0)


def concrete():
    s = 1024
    rng = np.random.default_rng(17)
    big = fbm(s, 4, 6, rng)
    fine = value_noise(s, 384, rng)
    yy, xx = np.mgrid[0:s, 0:s]
    slab = s // 4                       # the texture tiles every 20 m: 5 m slabs
    joint = ((xx % slab) < 3) | ((yy % slab) < 3)
    pid = (xx // slab) * 7 + (yy // slab) * 13
    pv = (np.sin(pid * 12.9898) * 43758.5453) % 1.0
    t = np.clip(0.45 * big + 0.25 * fine + 0.3 * pv, 0, 1)
    col = ramp(t, [(0.0, "#55575b"), (0.5, "#6b6d70"), (1.0, "#808184")])
    col = col * (1 - 0.45 * joint[..., None])
    stains = smoothstep(0.6, 0.9, fbm(s, 3, 6, rng))
    col = col * (1 - stains[..., None] * 0.15)
    skid = smoothstep(0.7, 0.95, value_noise(s, 24, rng)) * (np.abs((xx % s) / s - 0.5) < 0.18)
    col = col * (1 - skid[..., None] * 0.3)
    h = 0.4 * big + 0.2 * fine - 0.5 * joint
    save(col, "ground/concrete_albedo.png")
    save(normal_from_height(h, 2.5), "ground/concrete_normal.png")


# ------------------------------------------------------------------ 0.2.38: photo sets from ChatGPT references
# concept/ground/<name>.png (painted by ChatGPT as "seamless top-down photo") -> 1024 px tiles. The pictures are never
# quite seamless and have soft light gradients, so: square crop, light flattened (divided by a wide blur), then
# made seamless in two passes (a half-width roll blended in near the left/right edges, a half-height roll near the
# top/bottom: each roll's own seam lies in the middle, where it is not used), and a normal map from the luminance.
PHOTO = {   # name: (normal strength, light flattening 0..1, colour saturation)
    "grass": (2.5, 0.85, 1.0), "dirt": (3.0, 0.8, 1.0), "rock": (4.0, 0.7, 0.9), "sand": (2.0, 0.85, 1.0),
    "snow": (2.0, 0.6, 0.8), "basalt": (4.0, 0.7, 1.0), "concrete": (2.0, 0.9, 0.6),
    "canopy": (3.0, 0.5, 1.0),   # forest seen from above: the ground of the woods beyond the drawn trees
}
CONCEPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "concept", "ground")


def _gauss_wrap(a, sigma):
    from scipy import ndimage
    return ndimage.gaussian_filter(a, sigma=(sigma, sigma) + (0,) * (a.ndim - 2), mode="wrap")


def _seam_pass(img, axis):
    n = img.shape[axis]
    rolled = np.roll(img, n // 2, axis=axis)
    t = np.abs(np.arange(n, dtype=np.float32) / (n - 1) * 2.0 - 1.0)       # 0 in the middle, 1 at the edges
    w = smoothstep(0.55, 0.92, t)
    shape = [1, 1, 1]
    shape[axis] = n
    w = w.reshape(shape[:img.ndim])
    return img * (1 - w) + rolled * w


def photo(name, size=1024):
    from PIL import Image
    src = os.path.join(CONCEPT, name + ".png")
    if not os.path.exists(src):
        print("no reference for", name, "- keeping the procedural set")
        return False
    im = Image.open(src).convert("RGB")
    w, h = im.size
    m = min(w, h)
    im = im.crop(((w - m) // 2, (h - m) // 2, (w - m) // 2 + m, (h - m) // 2 + m)).resize((size, size), Image.LANCZOS)
    col = np.asarray(im, np.float32) / 255.0
    nstr, flat, sat = PHOTO[name]
    # flatten the light: divide by a wide blur of the luminance (keeps local detail, removes big bright/dark areas
    # that would show as a grid when tiled)
    lum = col @ np.array([0.299, 0.587, 0.114], np.float32)
    low = _gauss_wrap(lum, size / 10.0)
    gain = (lum.mean() / np.maximum(low, 1e-3)) ** flat
    col = np.clip(col * gain[..., None], 0, 1)
    grey = (col @ np.array([0.299, 0.587, 0.114], np.float32))[..., None]
    col = np.clip(grey + (col - grey) * sat, 0, 1)
    col = _seam_pass(_seam_pass(col, 1), 0)
    if name == "concrete":
        # 5 m slabs (the texture tiles every 20 m): dark joints and a slight tone per slab
        yy, xx = np.mgrid[0:size, 0:size]
        slab = size // 4
        joint = (((xx % slab) < 3) | ((yy % slab) < 3)).astype(np.float32)
        pid = (xx // slab) * 7 + (yy // slab) * 13
        pv = ((np.sin(pid * 12.9898) * 43758.5453) % 1.0).astype(np.float32)
        col = col * (0.92 + 0.12 * pv)[..., None] * (1 - 0.5 * joint[..., None])
    lum = col @ np.array([0.299, 0.587, 0.114], np.float32)
    height = lum - _gauss_wrap(lum, 6.0)
    if name == "concrete":
        height = height * 0.5 - 0.3 * joint
    save(col, f"ground/{name}_albedo.png")
    if name != "canopy":   # the canopy is seen from afar only: no normal map
        save(normal_from_height(height * 4.0, nstr), f"ground/{name}_normal.png")
    if name == "concrete":   # the spaceport model reads its own copies (written by the glTF export)
        save(col, "concrete_albedo.png")
        save(normal_from_height(height * 4.0, nstr), "concrete_normal.png")
    if name == "rock":       # the boulders of the planet props too
        save(col, "rock_albedo.png")
        save(normal_from_height(height * 4.0, nstr), "rock_normal.png")
    return True


if "--photo" in ARGV:
    for name in PHOTO:
        if (ONLY is None or name in ONLY) and os.path.exists(os.path.join(CONCEPT, name + ".png")):
            photo(name)
    sys.exit(0)


for name, fn in [("grass", grass), ("dirt", dirt), ("rock", rock), ("sand", sand), ("snow", snow), ("basalt", basalt),
                 ("concrete", concrete)]:
    if ONLY is None or name in ONLY:
        fn()
