"""Task 3: 2D galaxy map render (reference for the in-game map screen in task5).

Run: python blender/scripts/galaxy_map.py  -> renders/galaxy_map.png (+ galaxy_map_vs_concept.jpg)
Draws jump lanes (<= 10 ly solid = reachable by the starter Sparrow, 10-12 ly dashed), security zones,
economy icons (colour), star colour, names (ru), the 10 ly jump circle around Helios.
"""
import json
import math
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
G = json.load(open(os.path.join(ROOT, "assets", "levels", "galaxy.json"), encoding="utf8"))
W, H = 1920, 1152
_xs = [s["map_pos"][0] for s in G["systems"]]
_ys = [s["map_pos"][1] for s in G["systems"]]
SC = min((W - 420) / (max(_xs) - min(_xs)), (H - 260) / (max(_ys) - min(_ys)))
OX = (W - (max(_xs) - min(_xs)) * SC) / 2 - min(_xs) * SC - 60
OY = (H - (max(_ys) - min(_ys)) * SC) / 2 - min(_ys) * SC - 30
ECON_COL = {"mining": (232, 140, 50), "industrial": (90, 170, 255), "agricultural": (110, 220, 110), "hightech": (200, 120, 255)}
STAR_COL = {"yellow": (255, 230, 170), "red": (255, 140, 100), "blue": (170, 200, 255), "white": (240, 245, 255)}
SEC_COL = {0: (60, 200, 255), 1: (255, 190, 60), 2: (255, 70, 60)}


def P(p):
    return OX + p[0] * SC, OY + p[1] * SC


def font(sz, bold=False):
    for f in (("segoeuib.ttf" if bold else "segoeui.ttf"), "arial.ttf"):
        try:
            return ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", f), sz)
        except OSError:
            continue
    return ImageFont.load_default()


def main():
    sky = os.path.join(ROOT, "assets", "textures", "sky", "sky_nebula.png")
    bg = Image.open(sky).convert("RGB").resize((W * 2, H)).crop((W // 2, 0, W // 2 + W, H))
    bg = Image.blend(bg, Image.new("RGB", (W, H), (4, 6, 16)), 0.55)
    img = bg.convert("RGBA")
    over = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(over)
    sysd = {s["id"]: s for s in G["systems"]}
    # security zones: soft discs
    zone = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    zd = ImageDraw.Draw(zone)
    for s in G["systems"]:
        x, y = P(s["map_pos"])
        c = SEC_COL[s["security"]]
        r = 7 * SC
        zd.ellipse((x - r, y - r, x + r, y + r), fill=c + (28,))
    zone = zone.filter(ImageFilter.GaussianBlur(28))
    img = Image.alpha_composite(img, zone)
    # lanes
    for a, b, dist in G["lanes"]:
        pa, pb = P(sysd[a]["map_pos"]), P(sysd[b]["map_pos"])
        if dist <= 10:
            d.line((pa, pb), fill=(80, 220, 255, 150), width=3)
        else:
            n = 14
            for k in range(0, n, 2):
                t0, t1 = k / n, (k + 1) / n
                d.line(((pa[0] + (pb[0] - pa[0]) * t0, pa[1] + (pb[1] - pa[1]) * t0),
                        (pa[0] + (pb[0] - pa[0]) * t1, pa[1] + (pb[1] - pa[1]) * t1)), fill=(80, 220, 255, 90), width=2)
    # jump range around the start
    hx, hy = P(sysd[0]["map_pos"])
    r = 10 * SC
    d.ellipse((hx - r, hy - r, hx + r, hy + r), outline=(255, 160, 60, 200), width=3)
    img = Image.alpha_composite(img, over)
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for s in G["systems"]:
        x, y = P(s["map_pos"])
        c = STAR_COL[s["star"]]
        gd.ellipse((x - 22, y - 22, x + 22, y + 22), fill=c + (150,))
    img = Image.alpha_composite(img, glow.filter(ImageFilter.GaussianBlur(10)))
    d = ImageDraw.Draw(img)
    f1, f2 = font(26, True), font(18)
    for s in G["systems"]:
        x, y = P(s["map_pos"])
        c = STAR_COL[s["star"]]
        d.ellipse((x - 8, y - 8, x + 8, y + 8), fill=c + (255,))
        ec = ECON_COL[s["economy"]]
        d.rectangle((x + 12, y - 16, x + 24, y - 4), fill=ec + (255,))
        d.text((x + 30, y - 22), s["name_ru"], font=f1, fill=(235, 245, 255, 255))
        d.text((x + 30, y + 6), s["economy_ru"], font=f2, fill=ec + (230,))
    # legend
    lx, ly = 30, H - 170
    d.rectangle((lx - 12, ly - 12, lx + 470, ly + 150), fill=(5, 10, 20, 190), outline=(60, 200, 255, 160))
    for i, (k, c) in enumerate(ECON_COL.items()):
        ru = {"mining": "добывающая", "industrial": "промышленная", "agricultural": "аграрная", "hightech": "высокотехн."}[k]
        d.rectangle((lx, ly + i * 32, lx + 18, ly + 18 + i * 32), fill=c + (255,))
        d.text((lx + 28, ly - 4 + i * 32), ru, font=f2, fill=(230, 240, 255, 255))
    for i, (k, c) in enumerate(SEC_COL.items()):
        ru = ["центр (мирно)", "окраина", "дикий космос"][k]
        d.ellipse((lx + 240, ly + i * 32, lx + 258, ly + 18 + i * 32), fill=c + (200,))
        d.text((lx + 268, ly - 4 + i * 32), ru, font=f2, fill=(230, 240, 255, 255))
    d.line((lx + 240, ly + 108, lx + 290, ly + 108), fill=(80, 220, 255, 200), width=3)
    d.text((lx + 298, ly + 96), "прыжок ≤ 10 св. лет", font=f2, fill=(230, 240, 255, 255))
    out = os.path.join(ROOT, "renders", "galaxy_map.png")
    img.convert("RGB").save(out)
    c = Image.open(os.path.join(ROOT, "concept", "ui", "galaxy_map.png")).convert("RGB").resize((960, 540))
    a = img.convert("RGB").resize((960, 576))
    s = Image.new("RGB", (1920, 576))
    s.paste(a, (0, 0))
    s.paste(c, (960, 18))
    s.save(os.path.join(ROOT, "renders", "galaxy_map_vs_concept.jpg"), quality=88)
    print(out)


if __name__ == "__main__":
    main()
