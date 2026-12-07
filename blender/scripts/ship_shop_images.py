"""Shipyard pictures of the player ships: a front three-quarter studio shot of each, for the ship shop.

Run: blender -b --factory-startup -P blender/scripts/ship_shop_images.py [-- id id ...]
Out: assets/ui/ships/<id>.png (640x360), transparent background (0.2.40: the shipyard puts the ship on a holo pad).
0.2.43: the pirates too, for the wanted cards on the Bounties tab.
"""
import bpy
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import lib_geo as G
import lib_space as S
import lib_render as R
import build_ships as B

PLAYER_SHIPS = ["sparrow", "cobra", "falcon", "barracuda", "corvette", "titan", "mule", "wanderer",
                "pirate_hulk", "pirate_raider", "pirate_interceptor"]
MARGIN = {"barracuda": 1.08, "corvette": 1.12, "titan": 1.12}   # long ships need more room at this angle
OUT = os.path.join(G.ASSETS, "ui", "ships")

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for sid in only or PLAYER_SHIPS:
        G.reset()
        S.std_space_mats()
        coll = G.collection(sid)
        root, _ = B.BUILDERS[sid](coll)
        R.setup_render((640, 360))
        bpy.context.scene.render.film_transparent = True
        bpy.context.scene.render.image_settings.color_mode = "RGBA"
        try:
            bpy.context.scene.eevee.taa_render_samples = 32
        except Exception:
            pass
        B.studio()
        lod0 = [o for o in root.children_recursive if o.type == "MESH" and not any(t in o.name for t in ("_LOD1", "_LOD2", "colonly"))]
        for o in root.children_recursive:
            if o.type == "MESH" and o not in lod0:
                o.hide_render = True
        cam = R.frame_objects(lod0, yaw=142, pitch=20, lens=50, margin=MARGIN.get(sid, 0.86))
        cam.data.clip_end = 1000
        R.render(os.path.join(OUT, f"{sid}.png"))
    print("DONE")
