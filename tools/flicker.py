"""Frame-to-frame noise in renders/flicker/<tag>_<dist>_<i>.png: mean |f0 - 2 f1 + f2| (smooth motion cancels,
shimmer / z-fighting does not) over the middle of the screen. Usage: python tools/flicker.py [tag-prefix]"""
import glob, os, re, sys
import numpy as np
from PIL import Image
pre = sys.argv[1] if len(sys.argv) > 1 else ""
runs = {}
for f in sorted(glob.glob("renders/flicker/*.png")):
    m = re.match(r"(.+)_(\d+)_(\d)\.png", os.path.basename(f))
    if m and m.group(1).startswith(pre):
        runs.setdefault((m.group(1), int(m.group(2))), []).append(f)
for (tag, d), fs in sorted(runs.items(), key=lambda k: (k[0][0], -k[0][1])):
    a = [np.asarray(Image.open(x).convert("L"), np.float32) for x in fs]
    h, w = a[0].shape
    a = [x[int(h * 0.1):int(h * 0.6), int(w * 0.2):int(w * 0.8)] for x in a]
    acc = [np.abs(a[i] - 2 * a[i + 1] + a[i + 2]) for i in range(len(a) - 2)]
    s = np.mean(acc)
    hot = np.mean([np.mean(x > 40) for x in acc]) * 100
    print(f"{tag:18s} {d:5d} m  noise {s:6.2f}  flicker px {hot:5.2f}%")
