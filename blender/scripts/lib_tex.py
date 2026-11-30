"""numpy texture toolkit for Space Adventures (plain Python 3 + numpy/scipy/Pillow, no bpy).

- tileable 2D fbm (value noise on a wrapped lattice, cubic upsampling)
- 3D fbm sampled on directions (planets / sky panoramas without seams or pole pinching)
- normal maps from height, save helpers
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEX = os.path.join(ROOT, "assets", "textures")


# ------------------------------------------------------------------ colour
def hexc(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)


def lerp(a, b, t):
    t = np.asarray(t, np.float32)
    if np.ndim(a) and t.ndim and t.shape[-1] != 3:
        t = t[..., None]
    return a + (b - a) * t


def ramp(t, stops):
    """Colour ramp: stops = [(pos, '#hex'), ...] sorted by pos; t any shape -> (...,3)."""
    t = np.clip(np.asarray(t, np.float32), 0, 1)
    pos = np.array([p for p, _ in stops], np.float32)
    cols = np.stack([hexc(c) for _, c in stops])
    out = np.empty(t.shape + (3,), np.float32)
    for ch in range(3):
        out[..., ch] = np.interp(t, pos, cols[:, ch])
    return out


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ 2D tileable noise
def value_noise(size, cells, rng, order=3):
    """Tileable value noise, size x size, `cells` lattice cells per side."""
    lat = rng.random((cells, cells)).astype(np.float32)
    z = ndimage.zoom(lat, size / cells, order=order, mode="grid-wrap", grid_mode=True)
    return z[:size, :size]


def fbm(size, base_cells=4, octaves=6, rng=None, gain=0.5, lac=2):
    rng = rng or np.random.default_rng(0)
    out = np.zeros((size, size), np.float32)
    amp, tot, cells = 1.0, 0.0, base_cells
    for _ in range(octaves):
        if cells > size:
            break
        out += amp * value_noise(size, cells, rng)
        tot += amp
        amp *= gain
        cells *= lac
    return out / tot


def ridged(size, base_cells=4, octaves=5, rng=None):
    n = fbm(size, base_cells, octaves, rng)
    return 1 - np.abs(n * 2 - 1)


def blur_wrap(a, sigma):
    return ndimage.gaussian_filter(a, sigma, mode="wrap")


# ------------------------------------------------------------------ 3D noise on directions
class Noise3:
    """Value noise on a periodic 3D lattice sampled at arbitrary points (cubic)."""

    def __init__(self, seed, res=48):
        self.res = res
        self.lat = np.random.default_rng(seed).random((res, res, res)).astype(np.float32)
        # prefilter once for cubic spline sampling
        self.coef = ndimage.spline_filter(self.lat, order=3, mode="grid-wrap")

    def __call__(self, p, freq):
        """p: (...,3) points (roughly unit sphere), freq: lattice cells per unit."""
        sh = p.shape[:-1]
        c = (p.reshape(-1, 3) * freq + self.res * 0.37).T % self.res
        v = ndimage.map_coordinates(self.coef, c, order=3, mode="grid-wrap", prefilter=False)
        return v.reshape(sh)


def fbm3(noise, p, freq=1.5, octaves=6, gain=0.5, lac=2.03, warp=None):
    out = np.zeros(p.shape[:-1], np.float32)
    amp, tot, f = 1.0, 0.0, freq
    for o in range(octaves):
        q = p if warp is None else p
        out += amp * noise(q + o * 1.731, f)
        tot += amp
        amp *= gain
        f *= lac
    return out / tot


def equirect_dirs(w, h):
    """Unit direction for every pixel of a w x h equirect map (u = longitude, v = latitude)."""
    lon = (np.arange(w, dtype=np.float32) + 0.5) / w * 2 * np.pi - np.pi
    lat = np.pi / 2 - (np.arange(h, dtype=np.float32) + 0.5) / h * np.pi
    lon, lat = np.meshgrid(lon, lat)
    cl = np.cos(lat)
    return np.stack([cl * np.cos(lon), np.sin(lat), cl * np.sin(lon)], -1).astype(np.float32)


# ------------------------------------------------------------------ maps
def normal_from_height(hm, strength=4.0, wrap=True):
    mode = "wrap" if wrap else "nearest"
    dx = ndimage.sobel(hm, axis=1, mode=mode)
    dy = ndimage.sobel(hm, axis=0, mode=mode)
    n = np.stack([-dx * strength, dy * strength, np.ones_like(hm)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def to8(a):
    return (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)


def save(arr, path, mode=None):
    path = path if os.path.isabs(path) else os.path.join(TEX, path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    a = to8(arr)
    Image.fromarray(a, mode).save(path, optimize=True)
    print("saved", os.path.relpath(path, ROOT), a.shape)
    return path


def save_set(name, albedo, height=None, rough=None, metal=None, ao=None, emit=None, nstrength=4.0, normal=None):
    save(albedo, f"{name}_albedo.png")
    if normal is None and height is not None:
        normal = normal_from_height(height, nstrength)
    if normal is not None:
        save(normal, f"{name}_normal.png")
    if rough is not None:
        sh = rough.shape
        orm = np.stack([ao if ao is not None else np.ones(sh, np.float32), rough,
                        metal if metal is not None else np.zeros(sh, np.float32)], -1)
        save(orm, f"{name}_orm.png")
    if emit is not None:
        save(emit, f"{name}_emit.png")
