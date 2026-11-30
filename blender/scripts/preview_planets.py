"""Contact sheet of lit planet spheres from the equirect maps (numpy ray-cast, no Blender).

Run: python blender/scripts/preview_planets.py  -> renders/previews/planets_sheet.jpg
Approximates the Godot shader: albedo, normal from height, ocean gloss, night emission, clouds, rim atmosphere.
"""
import glob
import os
import numpy as np
from PIL import Image
from lib_tex import TEX, ROOT, hexc

ATMO = {"terran": "#7fb8ff", "ocean": "#7fd8ff", "desert": "#ffb27a", "ice": "#bfe3ff", "volcanic": "#ff7a3a",
        "toxic": "#c8e65a", "gas_orange": "#ffcf9a", "gas_blue": "#9fe8ff"}
CLOUDS = {"terran": 0, "ocean": 3, "desert": None, "ice": 2, "toxic": None, "volcanic": 1,
          "gas_orange": None, "gas_blue": None}


def load(path, mode="RGB"):
    return np.asarray(Image.open(path).convert(mode), np.float32) / 255


def sphere(alb, data, cl, atmo, n=320, light=(-0.75, 0.35, 0.55)):
    H, W = alb.shape[:2]
    yy, xx = (np.mgrid[0:n, 0:n].astype(np.float32) + 0.5 - n / 2) / (n / 2 * 0.86)
    r2 = xx * xx + yy * yy
    inside = r2 < 1
    z = np.sqrt(np.clip(1 - r2, 0, 1))
    nrm = np.stack([xx, -yy, z], -1)
    L = np.array(light, np.float32)
    L /= np.linalg.norm(L)
    # rotate view a little so the terminator crosses the disc
    lon = np.arctan2(nrm[..., 2], nrm[..., 0]) + 0.6
    lat = np.arcsin(np.clip(nrm[..., 1], -1, 1))
    u = ((lon / (2 * np.pi) + 0.5) % 1 * (W - 1)).astype(int)
    v = ((0.5 - lat / np.pi) * (H - 1)).astype(int)
    a = alb[v, u]
    d = data[v, u]
    hgt = data[..., 0]
    gx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1))[v, u]
    gy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0))[v, u]
    bump = nrm + np.stack([-gx, gy, np.zeros_like(gx)], -1) * 6
    bump /= np.linalg.norm(bump, axis=-1, keepdims=True)
    ndl = np.clip((bump * L).sum(-1), 0, 1)
    col = a * (0.03 + ndl[..., None] * 1.1)
    # specular on glossy (ocean) parts
    hv = L + np.array([0, 0, 1], np.float32)
    hv /= np.linalg.norm(hv)
    spec = np.clip((nrm * hv).sum(-1), 0, 1) ** 40 * (1 - d[..., 1]) * 0.8
    col += spec[..., None]
    night = np.clip(1 - ndl * 4, 0, 1)
    col += d[..., 2:3] * night[..., None] * np.array([1.0, 0.75, 0.4]) * 1.2
    if cl is not None:
        c = cl[v, (u + W // 7) % W][..., None]
        col = col * (1 - c) + c * (0.03 + np.clip((nrm * L).sum(-1), 0, 1)[..., None])
    rim = np.clip(1 - z, 0, 1) ** 3 * np.clip((nrm * L).sum(-1) + 0.3, 0, 1)
    col += hexc(atmo) * rim[..., None] * 1.2
    out = np.where(inside[..., None], col, 0)
    # outer halo
    rr = np.sqrt(r2)
    halo = np.clip(1 - (rr - 1) / 0.08, 0, 1) * (rr >= 1) * np.clip((np.stack([xx, -yy, np.zeros_like(xx)], -1) / np.maximum(rr, 1e-3)[..., None] * L).sum(-1) + 0.4, 0, 1)
    out += hexc(atmo) * halo[..., None] ** 2 * 0.6
    return np.clip(out, 0, 1)


if __name__ == "__main__":
    pdir = os.path.join(TEX, "planets")
    tiles = []
    for f in sorted(glob.glob(os.path.join(pdir, "*_albedo.png"))):
        name = os.path.basename(f)[:-11]
        kind = name.rsplit("_", 1)[0]
        ci = CLOUDS.get(kind)
        cl = load(os.path.join(pdir, f"clouds_{ci}.png"), "L") if ci is not None and os.path.exists(os.path.join(pdir, f"clouds_{ci}.png")) else None
        tiles.append(sphere(load(f), load(f.replace("_albedo", "_data")), cl, ATMO[kind]))
    n = tiles[0].shape[0]
    cols = 4
    sheet = np.zeros((n * ((len(tiles) + cols - 1) // cols), n * cols, 3), np.float32)
    for i, t in enumerate(tiles):
        sheet[(i // cols) * n:(i // cols + 1) * n, (i % cols) * n:(i % cols + 1) * n] = t
    os.makedirs(os.path.join(ROOT, "renders", "previews"), exist_ok=True)
    out = os.path.join(ROOT, "renders", "previews", "planets_sheet.jpg")
    Image.fromarray((sheet * 255).astype(np.uint8)).save(out, quality=90)
    print(out)
