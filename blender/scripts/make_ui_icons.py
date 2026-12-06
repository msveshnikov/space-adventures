"""Commodity icons for the market and the galaxy map (0.2.39), upgrade icons for the shipyard (0.2.40).

    python blender/scripts/make_ui_icons.py

Cuts concept/ui/goods_icons.png (ChatGPT, a 3x3 sheet on a flat dark navy background, the style of
concept/ui/market.png) into assets/ui/goods/<good>.png, and concept/ui/upgrade_icons.png (4x3, the style of
concept/ui/shipyard.png) into assets/ui/upgrades/<upgrade>.png: the background keyed out to alpha, cropped to the
object, centred in a square (128 px goods, 160 px upgrades).
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
SHEETS = [
    ("goods_icons.png", "goods", 3, 3, 128,
     ["iron", "copper", "titanium", "uranium", "rare_metals", "machinery", "electronics", "medicine", "weapons"]),
    ("upgrade_icons.png", "upgrades", 4, 3, 160,
     ["engine", "thrusters", "hyperdrive", "shields", "hull", "energy", "laser", "cooling", "missiles", "cargo",
      "docking_computer", "scanner"]),
]


def main():
    for sheet, folder, cols, rows, size, order in SHEETS:
        cut(os.path.join(ROOT, "concept", "ui", sheet), os.path.join(ROOT, "assets", "ui", folder), cols, rows, size, order)


def cut(sheet, out, cols, rows, size, order):
    os.makedirs(out, exist_ok=True)
    im = np.asarray(Image.open(sheet).convert("RGB"), np.float32) / 255.0
    h, w = im.shape[:2]
    bg = np.median(np.concatenate([im[:8].reshape(-1, 3), im[-8:].reshape(-1, 3)]), axis=0)
    for k, name in enumerate(order):
        r, c = divmod(k, cols)
        cell = im[r * h // rows:(r + 1) * h // rows, c * w // cols:(c + 1) * w // cols]
        d = np.sqrt(((cell - bg) ** 2).sum(-1))
        a = np.clip((d - 0.035) / 0.09, 0.0, 1.0)
        # un-mix the background from the soft edge so no dark fringe stays round the object
        rgb = np.clip((cell - bg * (1.0 - a[..., None])) / np.maximum(a[..., None], 1e-3), 0.0, 1.0)
        ys, xs = np.nonzero(a > 0.3)
        y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
        rgba = np.dstack([rgb, a])[y0:y1, x0:x1]
        side = int(max(y1 - y0, x1 - x0) * 1.08)
        sq = np.zeros((side, side, 4), np.float32)
        oy, ox = (side - (y1 - y0)) // 2, (side - (x1 - x0)) // 2
        sq[oy:oy + y1 - y0, ox:ox + x1 - x0] = rgba
        img = Image.fromarray((sq * 255).astype(np.uint8), "RGBA").resize((size, size), Image.LANCZOS)
        img.save(os.path.join(out, name + ".png"))
        print("saved", name, img.size)


if __name__ == "__main__":
    main()
