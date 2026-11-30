"""Contact sheets for ships: 4 views per ship next to its concept, and a same-scale lineup.
Run: python blender/scripts/ship_sheets.py [ids...]"""
import os, sys
from PIL import Image
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
P = os.path.join(ROOT, "renders", "previews")
CONCEPT = {"sparrow": "ship_sparrow", "police": "police_patrol", "pirate_hulk": "pirate_class3_hulk",
           "pirate_raider": "pirate_class4_raider", "pirate_interceptor": "pirate_class5_interceptor", "trader": "trader_freighter"}
ids = sys.argv[1:] or list(CONCEPT)
for sid in ids:
    if not os.path.exists(os.path.join(P, f"ship_{sid}_hero.png")):
        continue
    sheet = Image.new("RGB", (960 * 3, 540 * 2), (30, 30, 34))
    for i, v in enumerate(("top", "side", "front", "hero")):
        sheet.paste(Image.open(os.path.join(P, f"ship_{sid}_{v}.png")).convert("RGB"), ((i % 2) * 960, (i // 2) * 540))
    c = Image.open(os.path.join(ROOT, "concept", "characters", CONCEPT[sid] + ".png")).convert("RGB")
    c.thumbnail((960, 1080))
    sheet.paste(c, (1920, (1080 - c.size[1]) // 2))
    sheet.save(os.path.join(P, f"ship_{sid}_sheet.jpg"), quality=86)
    print("sheet", sid)
have = [s for s in CONCEPT if os.path.exists(os.path.join(P, f"ship_{s}_lineup.png"))]
if have:
    W = 480
    line = Image.new("RGB", (W * len(have), 270))
    for i, s in enumerate(have):
        line.paste(Image.open(os.path.join(P, f"ship_{s}_lineup.png")).convert("RGB").resize((W, 270)), (i * W, 0))
    line.save(os.path.join(P, "ships_lineup.jpg"), quality=86)
