"""Promo trailer: cut the Movie Maker footage into a ~40 s video with music, captions and the logo.

1. Record the shots (scripts/trailer.gd), 1080p, deterministic 30 fps:
   (a temporary override.cfg with window/size/window_{width,height}_override=1920/1080 - the project's 1280x720
   window override beats --resolution)
   godot --path . --write-movie renders/trailer/raw.avi --fixed-fps 30 -- --trailer --fresh
2. python blender/scripts/make_trailer.py        -> renders/trailer/space_adventures_trailer_{ru,en}.mp4

Cuts land on the beat of the combat track (123 BPM). Captions are drawn with Pillow (Bahnschrift) and faded in
with ffmpeg; the logo is cut out of the title art (assets/ui/title.jpg) with a brightness key.
"""
import json
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TR = os.path.join(ROOT, "renders", "trailer")
RAW = os.path.join(TR, "raw.avi")
MUSIC = os.path.join(ROOT, "concept", "music", "combat_space_adventures.mp3")
FONT = "C:/Windows/Fonts/bahnschrift.ttf"
W, H, FPS = 1920, 1080, 30
BEAT = 60.0 / 123.0
ORANGE = (255, 170, 60)
CYAN = (110, 235, 255)

# (shot, start offset after its mark in s, length in beats, caption key)
EDIT = [
    ("opening", 0.6, 11, "worlds"),
    ("belt_chase", 1.0, 8, "belt"),
    ("belt_cockpit", 0.8, 6, None),
    ("dogfight", 0.8, 10, "fight"),
    ("cockpit_combat", 0.5, 7, None),
    ("police", 1.0, 6, "law"),
    ("station", 0.5, 6, "trade"),
    ("docking", 3.2, 6, None),
    ("planet", 1.0, 5, "planets"),
    ("jump", 1.4, 10, "jump"),
    ("finale", 0.3, 12, "end"),
]

TEXT = {
    "ru": {
        "worlds": ("20 звёздных систем", "открытый космос в кабине пилота"),
        "belt": ("Пояса астероидов", "лавируйте между скалами"),
        "fight": ("Бои с пиратами", "вместе с друзьями — онлайн"),
        "law": ("Закон суров", "напали на мирного — ждите полицию"),
        "trade": ("Станции и торговля", "покупайте дёшево, продавайте дорого"),
        "planets": ("Планеты и кольца", "каждая система не похожа на другую"),
        "jump": ("Гиперпрыжки", "к новым мирам"),
        "end": ("Играйте бесплатно", "maxims.top/space  ·  Браузер  ·  Windows  ·  Android"),
    },
    "en": {
        "worlds": ("20 star systems", "open space from the pilot's seat"),
        "belt": ("Asteroid belts", "thread the needle between the rocks"),
        "fight": ("Pirate dogfights", "together with friends, online"),
        "law": ("The law bites back", "attack the innocent and the police come"),
        "trade": ("Stations and trade", "buy low, sell high"),
        "planets": ("Planets and rings", "every system looks different"),
        "jump": ("Hyperspace jumps", "to new worlds"),
        "end": ("Play free", "maxims.top/space  ·  Browser  ·  Windows  ·  Android"),
    },
}


def run(cmd):
    subprocess.run(cmd, check=True)


def caption_png(title, sub, path):
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    # soft dark pad behind the text so it reads over bright planets and clouds
    pad = Image.new("L", (W, H), 0)
    ImageDraw.Draw(pad).rounded_rectangle((20, H - 300, 1200, H - 60), radius=120, fill=150)
    pad = pad.filter(ImageFilter.GaussianBlur(70))
    img.alpha_composite(Image.merge("RGBA", (pad.point(lambda v: 0),) * 3 + (pad,)))
    f1 = ImageFont.truetype(FONT, 76)
    f2 = ImageFont.truetype(FONT, 38)
    x, y = 110, H - 250
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.text((x + 3, y + 4), title.upper(), font=f1, fill=(0, 0, 0, 200))
    sd.text((x + 3, y + 104), sub, font=f2, fill=(0, 0, 0, 200))
    shadow = shadow.filter(ImageFilter.GaussianBlur(6))
    img.alpha_composite(shadow)
    d = ImageDraw.Draw(img)
    d.rectangle((x - 34, y + 12, x - 24, y + 146), fill=ORANGE + (255,))
    d.text((x, y), title.upper(), font=f1, fill=(255, 255, 255, 255))
    d.text((x, y + 100), sub, font=f2, fill=CYAN + (255,))
    img.save(path)


def logo_png(path):
    src = Image.open(os.path.join(ROOT, "assets", "ui", "title.jpg")).convert("RGB")
    sx = src.width / 1672.0
    crop = src.crop((int(105 * sx), int(30 * sx), int(870 * sx), int(372 * sx)))
    crop = crop.resize((int(crop.width * 1100 / crop.width), int(crop.height * 1100 / crop.width)), Image.LANCZOS)
    # brightness key: the dark starfield becomes transparent, the glowing letters stay
    lum = crop.convert("L").point(lambda v: max(0, min(255, int((v - 70) * 2.4))))
    logo = crop.convert("RGBA")
    logo.putalpha(lum)
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    x0, y0 = (W - logo.width) // 2, 150
    pad = Image.new("L", (W, H), 0)
    ImageDraw.Draw(pad).ellipse((x0 - 60, y0 - 40, x0 + logo.width + 60, y0 + logo.height + 40), fill=190)
    pad = pad.filter(ImageFilter.GaussianBlur(80))
    img.alpha_composite(Image.merge("RGBA", (pad.point(lambda v: 0),) * 3 + (pad,)))
    img.alpha_composite(logo, (x0, y0))
    img.save(path)


def main():
    marks = {m["name"]: m for m in json.load(open(os.path.join(TR, "marks.json"), encoding="utf8"))}
    langs = sys.argv[1:] or ["ru", "en"]
    # 1. cut the picture + game sound into one clip (frame-exact trims on the 30 fps footage)
    segs = []
    t = 0.0
    parts = []
    for i, (shot, off, beats, cap) in enumerate(EDIT):
        f0 = marks[shot]["frame"] + int(round(off * FPS))
        n = int(round(beats * BEAT * FPS))
        assert f0 + n <= marks[shot]["end"], (shot, f0 + n, marks[shot]["end"])
        parts.append(f"[0:v]trim=start_frame={f0}:end_frame={f0 + n},setpts=PTS-STARTPTS[v{i}];"
                     f"[0:a]atrim=start={f0 / FPS:.4f}:end={(f0 + n) / FPS:.4f},asetpts=PTS-STARTPTS[a{i}];")
        segs.append((t, n / FPS, cap))
        t += n / FPS
    total = t
    concat = "".join(f"[v{i}][a{i}]" for i in range(len(EDIT))) + f"concat=n={len(EDIT)}:v=1:a=1[v][a]"
    cut = os.path.join(TR, "cut.mkv")
    run(["ffmpeg", "-v", "error", "-y", "-i", RAW, "-filter_complex", "".join(parts) + concat, "-map", "[v]", "-map", "[a]",
         "-c:v", "libx264", "-crf", "12", "-preset", "fast", "-pix_fmt", "yuv420p", "-c:a", "pcm_s16le", cut])
    print(f"cut {total:.2f} s")
    logo = os.path.join(TR, "logo.png")
    logo_png(logo)
    for lang in langs:
        inputs = ["-i", cut, "-i", MUSIC, "-loop", "1", "-t", f"{total:.3f}", "-i", logo]
        chain = ["[0:v]fade=t=in:st=0:d=0.8"]
        k = 3
        filters = []
        last = "base"
        for j, (st, du, cap) in enumerate(segs):
            if not cap:
                continue
            png = os.path.join(TR, f"cap_{lang}_{cap}.png")
            caption_png(*TEXT[lang][cap], png)
            inputs += ["-loop", "1", "-t", f"{total:.3f}", "-i", png]
            a0 = st + (1.6 if cap == "end" else 0.35)
            a1 = st + du - 0.35 if cap != "end" else total
            filters.append(f"[{k}:v]format=rgba,fade=t=in:st={a0:.2f}:d=0.35:alpha=1"
                           + (f",fade=t=out:st={a1 - 0.35:.2f}:d=0.35:alpha=1" if cap != "end" else "")
                           + f"[c{k}];[{last}][c{k}]overlay=enable='between(t,{a0:.2f},{a1:.2f})'[o{k}];")
            last = f"o{k}"
            k += 1
        fin = segs[-1][0]
        fc = (f"[0:v]fade=t=in:st=0:d=0.8,fade=t=out:st={total - 0.9:.2f}:d=0.9[base];"
              + "".join(filters)
              + f"[2:v]format=rgba,fade=t=in:st={fin + 0.6:.2f}:d=0.9:alpha=1[lg];"
              + f"[{last}][lg]overlay=enable='gte(t,{fin + 0.6:.2f})',fade=t=out:st={total - 0.9:.2f}:d=0.9[vout];"
              + f"[1:a]atrim=0:{total:.3f},afade=t=in:d=0.3,afade=t=out:st={total - 2.5:.2f}:d=2.5,volume=1.0[m];"
              + "[0:a]volume=0.55,highpass=f=60[s];"
              + "[m][s]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.95[aout]")
        out = os.path.join(TR, f"space_adventures_trailer_{lang}.mp4")
        run(["ffmpeg", "-v", "error", "-y", *inputs, "-filter_complex", fc, "-map", "[vout]", "-map", "[aout]",
             "-c:v", "libx264", "-crf", "21", "-preset", "slow", "-pix_fmt", "yuv420p", "-r", str(FPS),
             "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", out])
        print(out, f"{os.path.getsize(out) / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
