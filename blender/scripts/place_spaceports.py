"""Put every spaceport on dry land of its planet's map (0.2.38).

galaxy_gen.py picks spaceport_latlon at random, so a spaceport (and the beacon over it) could sit in an ocean. This
moves each one to the nearest spot whose surroundings (a 2.5 degree disc) are land: no sea, no lava, no snow or ice
sheet on earth-like worlds. Run after galaxy_gen.py and make_planets.py:

    python blender/scripts/place_spaceports.py

The lookup matches shaders/planet.gdshader and Spaceport.local_dir(): u = 0.75 - (lon + 180) / 360 (wrapped),
v = 0.5 - lat / 180.
"""
import glob
import json
import math
import os

import numpy as np
from PIL import Image

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEX = os.path.join(ROOT, "assets", "textures")
DISC = 2.5          # degrees round the spaceport that must be dry land
LAT_MAX = 50.0

_maps = {}


def maps(tex):
    if tex not in _maps:
        a = np.asarray(Image.open(os.path.join(TEX, tex + "_albedo.png")).convert("RGB"), np.float32) / 255.0
        d = np.asarray(Image.open(os.path.join(TEX, tex + "_data.png")).convert("RGB"), np.float32) / 255.0
        _maps[tex] = (a, d)
    return _maps[tex]


def pixel(img, lat, lon):
    h, w = img.shape[:2]
    u = (0.75 - (lon + 180.0) / 360.0) % 1.0
    v = 0.5 - lat / 180.0
    return img[min(h - 1, max(0, int(v * h))), min(w - 1, int(u * w))]


def dry(kind, alb, dat):
    if kind in ("crystal", "jungle"):
        # 0.2.51: land (sea 0.22, crystal fields ~0.4), not the white polar caps
        return dat[1] > 0.6 and alb.mean() < 0.85
    if kind in ("terran", "ocean"):
        # roughness: sea 0.2-0.25, land 0.9; and not white (snow, ice sea)
        return dat[1] > 0.6 and alb.mean() < 0.78
    if kind == "volcanic":
        return dat[2] < 0.04          # no lava glow
    if kind == "desert":
        return alb.mean() < 0.85      # not the polar cap
    return True                       # ice: anywhere


def ok(kind, tex, lat, lon):
    a, d = maps(tex)
    for r in (0.0, DISC * 0.5, DISC):
        for k in range(1 if r == 0 else 10):
            ang = k / 10.0 * 2 * math.pi
            la = lat + r * math.sin(ang)
            lo = lon + r * math.cos(ang) / max(0.2, math.cos(math.radians(la)))
            lo = (lo + 180.0) % 360.0 - 180.0
            if not dry(kind, pixel(a, la, lo), pixel(d, la, lo)):
                return False
    return True


def angle(a, b):
    p1, l1 = map(math.radians, a)
    p2, l2 = map(math.radians, b)
    c = math.sin(p1) * math.sin(p2) + math.cos(p1) * math.cos(p2) * math.cos(l1 - l2)
    return math.degrees(math.acos(max(-1.0, min(1.0, c))))


def place(p):
    kind, tex = p["type"], p["texture"]
    start = p.get("spaceport_latlon", [0.0, 0.0])
    if ok(kind, tex, start[0], start[1]):
        return start, 0.0
    best, bd = None, 1e9
    for lat in np.arange(-LAT_MAX, LAT_MAX + 0.1, 1.0):
        for lon in np.arange(-180.0, 180.0, 1.0):
            d = angle(start, (lat, lon))
            if d < bd and ok(kind, tex, float(lat), float(lon)):
                best, bd = [round(float(lat), 1), round(float(lon), 1)], d
    return best, bd


def main():
    moved = 0
    for f in sorted(glob.glob(os.path.join(ROOT, "assets", "levels", "system_*.json"))):
        with open(f, "rb") as fh:
            raw = fh.read()
        s = json.loads(raw.decode("utf-8"))
        eol = "\r\n" if b"\r\n" in raw else "\n"   # keep the file's own line endings
        changed = False
        for p in s["planets"]:
            if not (p.get("spaceport") and p.get("solid", True)):
                continue
            ll, d = place(p)
            if ll is None:
                print(f"{os.path.basename(f)} {p['name_en']}: no dry land found, left as it is")
                continue
            if d > 0.0:
                print(f"{os.path.basename(f)} {p['name_en']} ({p['type']}): {p['spaceport_latlon']} -> {ll} ({d:.1f} deg)")
                p["spaceport_latlon"] = ll
                changed = True
                moved += 1
        if changed:
            with open(f, "w", encoding="utf-8", newline=eol) as fh:
                fh.write(json.dumps(s, indent=1, ensure_ascii=False))
    print(f"moved {moved} spaceports")


if __name__ == "__main__":
    main()
