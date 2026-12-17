"""Clean the MaxSoft boot-splash logo (assets/ui/maxsoft_logo.png).

The original had a dark grey disc (31,26,23) with a 1-bit alpha edge and light grey fringe pixels left over from
a white background: on the black boot splash it showed as a jagged circle ringed with white dots.
This drops the disc: its colour becomes transparent, and the pixels where the coloured M or the white MAXSOFT
text meets the disc are un-mixed from the disc colour (alpha = how much of the foreground colour they hold),
so the edges stay smooth on any background. The splash background is black (project.godot boot_splash/bg_color).

    python tools/fix_splash_logo.py [src] [dst]      (default: the logo in place; the original is in git)
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

src = sys.argv[1] if len(sys.argv) > 1 else "assets/ui/maxsoft_logo.png"
dst = sys.argv[2] if len(sys.argv) > 2 else src

im = np.asarray(Image.open(src).convert("RGBA")).astype(np.float32)
rgb, a0 = im[..., :3], im[..., 3]
h, w = a0.shape
yy, xx = np.mgrid[0:h, 0:w]
r = np.hypot(xx - (w - 1) / 2, yy - (h - 1) / 2)

bg = np.array([31, 26, 23], np.float32)            # the disc colour
dist = np.linalg.norm(rgb - bg, axis=-1)
inside = (r < w / 2 - 12) & (a0 > 0)                 # well inside the disc: no rim pixels
is_bg = (dist < 14) | ~inside
# Foreground "core": clearly not disc and not touching it; edge pixels are fg pixels next to the disc.
core = ~ndimage.binary_dilation(is_bg, np.ones((3, 3), bool)) & ~is_bg
edge = ~is_bg & ~core

# For every edge pixel, the pure foreground colour = the nearest core pixel's colour.
_, (iy, ix) = ndimage.distance_transform_edt(~core, return_indices=True)
fg = rgb[iy, ix]

out_rgb = rgb.copy()
alpha = np.where(is_bg, 0.0, 1.0).astype(np.float32)
d = fg - bg
t = np.sum((rgb - bg) * d, axis=-1) / np.maximum(np.sum(d * d, axis=-1), 1.0)
t = np.clip(t, 0.0, 1.0)
alpha[edge] = t[edge]
out_rgb[edge] = fg[edge]
# Faint disc-coloured specks that still made it in become fully transparent too.
alpha[alpha < 0.04] = 0.0
out_rgb[alpha == 0] = 0.0

out = np.dstack([out_rgb, alpha * 255]).round().clip(0, 255).astype(np.uint8)
# Crop to the content with a margin, so the splash centres the visible logo, not the old disc.
ys, xs = np.nonzero(out[..., 3])
m = 24
crop = out[max(ys.min() - m, 0):ys.max() + m + 1, max(xs.min() - m, 0):xs.max() + m + 1]
Image.fromarray(crop, "RGBA").save(dst, optimize=True)
print("saved", dst, crop.shape[1], "x", crop.shape[0])
