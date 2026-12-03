"""Google Play store graphics -> store/play/.

Sources (1920x1080):
  renders/trailer/raw.avi            Movie Maker footage of `--trailer` (frames picked by number below)
  renders/play/raw_{en,ru}/at_*.png  autotest shots in each language, recorded with a temporary 1920x1080 override.cfg:
      printf '[display]\\nwindow/size/window_width_override=1920\\nwindow/size/window_height_override=1080\\n' > override.cfg
      godot --path . -- --autotest --fresh --lang=en   (then copy renders/game/at_*.png; same for ru; rm override.cfg)
python tools/play_store.py ->
  {en,ru}_N.png                 8 landscape phone screenshots 1920x1080 with a caption band
  feature_{en,ru}_1024x500.png  feature graphic (game render + logo cut from the title art)
  icon_512.png
  tv_banner_1280x720.png        Android TV banner for the Play listing
  ../android_tv/tv_banner.png   320x180 launcher banner built into the APK / AAB (tools/prepare_android_tv.ps1)
"""
import os
import subprocess

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "store", "play")
RAW = os.path.join(ROOT, "renders", "play")
AVI = os.path.join(ROOT, "renders", "trailer", "raw.avi")
FONT = "C:/Windows/Fonts/bahnschrift.ttf"
ORANGE = (255, 170, 60)
CYAN = (110, 235, 255)
W, H = 1920, 1080

# name -> trailer frame number, or "at:<autotest shot>" (language specific)
SHOTS = [
    ("opening", 200),
    ("cockpit", "at:at_10_combat"),
    ("together", 1080),
    ("belt", 330),
    ("market", "at:at_13_kordit_market"),
    ("police", 791),
    ("docking", "at:at_12_docking_approach"),
    ("map", "at:at_06_galaxy_map"),
]
CAPTIONS = {
    "en": {"opening": "Your own ship. 20 star systems", "cockpit": "Dogfight pirates from a real cockpit",
           "together": "Fly and fight together online", "belt": "Thread the asteroid belts",
           "market": "Buy low, sell high", "police": "Attack the innocent and the police come",
           "docking": "Dock inside rotating stations", "map": "Hyperjump between worlds"},
    "ru": {"opening": "Свой корабль и 20 звёздных систем", "cockpit": "Бои с пиратами из кабины пилота",
           "together": "Летайте и сражайтесь вместе онлайн", "belt": "Лавируйте в поясах астероидов",
           "market": "Покупайте дёшево, продавайте дорого", "police": "Напали на мирного — ждите полицию",
           "docking": "Стыковка во вращающийся шлюз", "map": "Гиперпрыжки между мирами"},
}
TAGLINE = {"en": "Cockpit space sim: trade, fight, explore", "ru": "Космосим из кабины: торговля, бои, открытия"}


def frame(n):
    path = os.path.join(RAW, "frames", f"f{n}.png")
    if not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", AVI, "-vf", f"select=eq(n\\,{n})", "-frames:v", "1",
                        "-fps_mode", "passthrough", path], check=True)
    return Image.open(path).convert("RGBA")


def source(src, lang):
    if isinstance(src, int):
        return frame(src)
    return Image.open(os.path.join(RAW, f"raw_{lang}", src[3:] + ".png")).convert("RGBA")


def band(im, text):
    # dark gradient band at the top with a centred caption
    g = Image.new("L", (1, 220))
    for y in range(220):
        g.putpixel((0, y), int(215 * (1 - y / 220) ** 1.4))
    shade = Image.new("RGBA", (W, 220), (4, 8, 18, 255))
    shade.putalpha(g.resize((W, 220)))
    im.alpha_composite(shade, (0, 0))
    size = 84
    f = ImageFont.truetype(FONT, size)
    while f.getlength(text) > W - 200:
        size -= 4
        f = ImageFont.truetype(FONT, size)
    sh = Image.new("RGBA", im.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).text((W // 2, 92), text, font=f, fill=(0, 0, 0, 230), anchor="mm")
    im.alpha_composite(sh.filter(ImageFilter.GaussianBlur(8)))
    d = ImageDraw.Draw(im)
    d.text((W // 2, 92), text, font=f, fill=(255, 255, 255, 255), anchor="mm")
    w = f.getlength(text)
    d.rectangle((W // 2 - w / 2, 150, W // 2 - w / 2 + 120, 156), fill=ORANGE + (255,))


def framed(shot, text):
    """Game UI shots: the caption gets its own band on top and the shot is scaled into the rest, so no UI is covered."""
    top = 150
    h = H - top
    w = int(shot.width * h / shot.height)
    bg = shot.resize((W, H), Image.LANCZOS).filter(ImageFilter.GaussianBlur(30))
    bg = Image.blend(bg, Image.new("RGBA", (W, H), (4, 8, 18, 255)), 0.6)
    bg.alpha_composite(shot.resize((w, h), Image.LANCZOS), ((W - w) // 2, top))
    d = ImageDraw.Draw(bg)
    size = 76
    f = ImageFont.truetype(FONT, size)
    while f.getlength(text) > W - 200:
        size -= 4
        f = ImageFont.truetype(FONT, size)
    d.text((W // 2, 70), text, font=f, fill=(255, 255, 255, 255), anchor="mm")
    tw = f.getlength(text)
    d.rectangle((W // 2 - tw / 2, 122, W // 2 - tw / 2 + 120, 128), fill=ORANGE + (255,))
    return bg


def logo():
    src = Image.open(os.path.join(ROOT, "assets", "ui", "title.jpg")).convert("RGB")
    sx = src.width / 1672.0
    crop = src.crop((int(105 * sx), int(30 * sx), int(870 * sx), int(372 * sx)))
    lum = crop.convert("L").point(lambda v: max(0, min(255, int((v - 70) * 2.4))))
    lg = crop.convert("RGBA")
    lg.putalpha(lum)
    return lg


def feature(lang):
    base = frame(160).convert("RGB")
    bw = base.width
    bh = int(bw * 500 / 1024)
    y0 = (base.height - bh) // 2 + 40
    im = base.crop((0, y0, bw, y0 + bh)).resize((1024, 500), Image.LANCZOS).convert("RGBA")
    pad = Image.new("L", (1024, 500), 0)
    ImageDraw.Draw(pad).ellipse((-140, -120, 560, 260), fill=150)
    pad = pad.filter(ImageFilter.GaussianBlur(50))
    im.alpha_composite(Image.merge("RGBA", (pad.point(lambda v: 0),) * 3 + (pad,)))
    lg = logo()
    lg = lg.resize((380, int(380 * lg.height / lg.width)), Image.LANCZOS)
    im.alpha_composite(lg, (22, 14))
    f = ImageFont.truetype(FONT, 22)
    sh = Image.new("RGBA", im.size, (0, 0, 0, 0))
    ty = 14 + lg.height + 6
    ImageDraw.Draw(sh).text((40, ty), TAGLINE[lang], font=f, fill=(0, 0, 0, 255))
    im.alpha_composite(sh.filter(ImageFilter.GaussianBlur(4)))
    ImageDraw.Draw(im).text((40, ty), TAGLINE[lang], font=f, fill=CYAN + (255,))
    return im.convert("RGB")


def tv_banner(w, h):
    """Android TV: the logo big and centred on the ringed giant (no small text - it is read from the sofa)."""
    base = frame(160).convert("RGB")
    bh = int(base.width * h / w)
    y0 = max(0, min(base.height - bh, (base.height - bh) // 2 + 40))
    im = base.crop((0, y0, base.width, y0 + bh)).resize((w, h), Image.LANCZOS).convert("RGBA")
    shade = Image.new("L", (w, h), 0)
    ImageDraw.Draw(shade).ellipse((int(-0.12 * w), int(-0.25 * h), int(0.78 * w), int(1.05 * h)), fill=170)
    shade = shade.filter(ImageFilter.GaussianBlur(w // 18))
    im.alpha_composite(Image.merge("RGBA", (shade.point(lambda v: 0),) * 3 + (shade,)))
    lg = logo()
    lw = int(w * 0.62)
    lg = lg.resize((lw, int(lw * lg.height / lg.width)), Image.LANCZOS)
    im.alpha_composite(lg, (int(w * 0.04), (h - lg.height) // 2))
    return im.convert("RGB")


def main():
    os.makedirs(OUT, exist_ok=True)
    for lang in ("en", "ru"):
        for i, (name, src) in enumerate(SHOTS, 1):
            im = source(src, lang)
            if isinstance(src, int):
                band(im, CAPTIONS[lang][name])
            else:
                im = framed(im, CAPTIONS[lang][name])
            im.convert("RGB").save(os.path.join(OUT, f"{lang}_{i}.png"), optimize=True)
        feature(lang).save(os.path.join(OUT, f"feature_{lang}_1024x500.png"), optimize=True)
    tv_banner(1280, 720).save(os.path.join(OUT, "tv_banner_1280x720.png"), optimize=True)
    tv = os.path.join(ROOT, "store", "android_tv")
    os.makedirs(tv, exist_ok=True)
    tv_banner(1280, 720).resize((320, 180), Image.LANCZOS).save(os.path.join(tv, "tv_banner.png"), optimize=True)
    Image.open(os.path.join(ROOT, "icon.png")).convert("RGBA").resize((512, 512), Image.LANCZOS).save(
        os.path.join(OUT, "icon_512.png"), optimize=True)
    print("store graphics ->", OUT)


if __name__ == "__main__":
    main()
