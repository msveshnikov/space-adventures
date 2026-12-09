"""App icons from the ChatGPT art concept/ui/app_icon.png (1254x1254, the whole Sparrow with margins; 0.2.51).

    python tools/make_icons.py

- icon.png (512), assets/icons/icon_192.png, pwa_*.png, icon.ico: a square crop round the ship (it fills ~75 % of the width)
- Android adaptive icon: the foreground is the whole picture (opaque), the background dark navy. The launcher shows the
  middle 2/3 of the layer and masks it to a circle / squircle, so the ship (inside the central 61 % circle of the art)
  is never cut.
"""
import os
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src = Image.open(os.path.join(ROOT, "concept", "ui", "app_icon.png")).convert("RGB")
W = src.width
# the ship's middle in the art and the square round it
cx, cy, side = 0.504 * W, 0.47 * W, 0.64 * W
crop = src.crop((int(cx - side / 2), int(cy - side / 2), int(cx + side / 2), int(cy + side / 2)))


def put(img, rel, size):
    img.resize((size, size), Image.LANCZOS).save(os.path.join(ROOT, rel), optimize=True)


put(crop, "icon.png", 512)
put(crop, "assets/icons/icon_192.png", 192)
for s in (144, 180, 512):
    put(crop, f"assets/icons/pwa_{s}.png", s)
crop.resize((256, 256), Image.LANCZOS).save(os.path.join(ROOT, "assets/icons/icon.ico"),
                                            sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
put(src.convert("RGBA"), "assets/icons/adaptive_fg_432.png", 432)
Image.new("RGBA", (432, 432), (8, 10, 30, 255)).save(os.path.join(ROOT, "assets/icons/adaptive_bg_432.png"))

# Android 13+ themed (monochrome) icon: the Sparrow's silhouette rendered from the 3D model in the same view as the art
# (blender -b --factory-startup -P tools/icon_silhouette.py -- concept/ui/app_icon_silhouette.png), the nozzles as
# two round holes. Without it the launcher shows Godot's logo for themed icons.
import numpy as np
from scipy import ndimage
sil = np.asarray(Image.open(os.path.join(ROOT, "concept", "ui", "app_icon_silhouette.png")).convert("RGBA")).astype(np.float32) / 255.0
mask = sil[..., 3] * sil[..., :3].mean(-1)
ys, xs = np.nonzero(mask > 0.5)
n = mask.shape[0]
cy0, cx0 = (ys.min() + ys.max()) / 2, (xs.min() + xs.max()) / 2
k = 0.44 * n / max(xs.max() - xs.min(), ys.max() - ys.min())   # ~48 of 108 dp, the themed-icon glyph area
glyph = ndimage.affine_transform(mask, np.diag([1 / k, 1 / k]), offset=[cy0 - n / 2 / k, cx0 - n / 2 / k], order=1)
mono = np.zeros((n, n, 4), np.uint8)
mono[..., :3] = 255
mono[..., 3] = (np.clip(glyph, 0, 1) * 255).astype(np.uint8)
Image.fromarray(mono, "RGBA").resize((432, 432), Image.LANCZOS).save(os.path.join(ROOT, "assets/icons/adaptive_mono_432.png"))
print("icons done")
