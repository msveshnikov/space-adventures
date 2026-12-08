"""Task 2: ships. Each ship is built in a fresh scene (node names like DEBRIS_*, ENGINE_*, LIGHT_nav_* stay clean).

Run: blender -b --factory-startup -P blender/scripts/build_ships.py -- [--only sparrow,police,...] [--no-render]
Out: assets/ships/<id>.gltf, blender/ships/<id>.blend, renders/previews/ship_<id>_{top,side,front,hero}.png
     (contact sheets + lineup: python blender/scripts/ship_sheets.py)
Axes: nose = Blender +Y (Godot -Z), up = +Z, right = +X. See ships_list.md for stats.
"""
import bpy
import math
import os
import sys
from mathutils import Vector

sys.path.insert(0, os.path.dirname(__file__))
import lib_geo as G
import lib_space as S
import lib_ship as K
import lib_render as R

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ALL = ["sparrow", "police", "pirate_hulk", "pirate_raider", "pirate_interceptor", "trader", "mule", "wanderer",
       "cobra", "falcon", "barracuda", "corvette", "titan"]
ONLY = ARGV[ARGV.index("--only") + 1].split(",") if "--only" in ARGV else ALL
NO_RENDER = "--no-render" in ARGV
SHIPS = os.path.join(G.ASSETS, "ships")


def top_z(secs, y):
    s = K.interp(secs, y)
    return s[3] + s[2] / 2


def gear(p, coll, pts, leg=1.1):
    """Landing legs hinged at pts; retracted = rotated 90 deg back. Animation `gear_down`."""
    legs = []
    for i, (x, y, z) in enumerate(pts):
        leg_ob = S.ybox(f"GEAR_{i}", (0.18, 0.18, leg), (0, 0, 0), "gun_metal", coll=coll)
        for v in leg_ob.data.vertices:
            v.co.z -= leg / 2
        foot = S.ybox(f"GEAR_{i}_foot", (0.6, 0.8, 0.12), (0, 0, -leg), f"{p}_dark", coll=coll)
        foot.parent = leg_ob
        leg_ob.location = (x, y, z)
        legs.append(leg_ob)
    K.nla_anim([(l, [(1, "rotation_euler", (math.radians(90), 0, 0)), (20, "rotation_euler", (0, 0, 0))])
                for l in legs], "gear_down")
    for l in legs:
        l.rotation_euler = (math.radians(90), 0, 0)
    return legs


# ------------------------------------------------------------------ Sparrow (player starter)
def sparrow(coll):
    p = "sparrow"
    K.ship_mats(p, "ship_hull", "#ece6dc", "#ee7a26", "#6a6e75")
    rng = G.rnd(11)
    secs = [(7.2, 0.3, 0.25, -0.15, 0.3, 0.8), (5.5, 2.4, 1.0, -0.05, 0.3, 0.7), (3.0, 4.4, 1.8, 0.1, 0.3, 0.6),
            (0.5, 5.6, 2.2, 0.15, 0.28, 0.62), (-2.5, 6.4, 2.3, 0.15, 0.25, 0.65), (-4.8, 6.6, 2.2, 0.1, 0.25, 0.7),
            (-5.6, 6.0, 1.9, 0.1, 0.25, 0.7)]
    parts = [K.loft("hull", secs, K.mfn_default(p), coll)]
    parts += [K.band("band1", secs, 3.3, 2.1, f"{p}_livery", coll), K.band("band2", secs, -2.0, -3.3, f"{p}_livery", coll),
              K.band("band3", secs, 6.3, 5.9, f"{p}_livery", coll, only=("top", "tch"))]
    spine = [(y, 1.3, 0.22, top_z(secs, y) + 0.06, 0.3, 0.8) for y in (4.5, 3.0, 0.5, -2.5, -4.8, -5.5)]
    parts.append(K.loft("spine", spine, lambda s, k: f"{p}_dark", coll))
    parts += K.canopy("canopy", [(3.6, 0.5, 0.25, top_z(secs, 3.6) + 0.1, 0.3, 0.6), (2.4, 1.6, 0.8, top_z(secs, 2.4) + 0.35, 0.3, 0.55),
                                 (0.9, 1.8, 0.95, top_z(secs, 0.9) + 0.42, 0.3, 0.55), (-0.5, 1.5, 0.7, top_z(secs, -0.5) + 0.3, 0.3, 0.6)], coll)
    glows, empties = [], []
    debris = {}
    for side, nm in ((-1, "l"), (1, "r")):
        objs, e = K.engine(f"sp_eng_{nm}", (side * 1.55, -2.0, 0.05), 1.05, 3.8, f"{p}_dark", coll=coll)
        debris[f"engine_{nm}"] = objs
        empties.append(e)
    for ob, side in K.wing("wing", [(2.9, 0.5), (4.3, -2.4), (4.3, -5.0), (2.9, -5.3)], -0.35, 0.35, f"{p}_hull", coll,
                           tip_mat=f"{p}_livery", tip_frac=0.3):
        debris.setdefault(f"wing_{'r' if side > 0 else 'l'}", []).append(ob)
    g, hp = K.gun("sp_laser", (0, 3.2, -0.62), 3.8, 0.12, coll)
    parts += g
    empties.append(hp)
    for side, nm in ((-1, "l"), (1, "r")):
        empties.append(G.empty(f"HARDPOINT_missile_{nm}", (side * 3.4, -1.5, -0.75), coll=coll, size=0.4))
        parts.append(S.ybox(f"mrail_{nm}", (0.3, 2.4, 0.25), (side * 3.4, -2.0, -0.62), "gun_metal", coll=coll))
    parts.append(S.beam("antenna", (-0.9, -3.6, top_z(secs, -3.6)), (-0.9, -3.6, top_z(secs, -3.6) + 1.3), 0.08, "gun_metal", coll))
    glows.append(G.sphere("ant_light", 0.09, (-0.9, -3.6, top_z(secs, -3.6) + 1.35), "EMIT_nav_red", seg=8, rings=6, coll=coll))
    gl, le = K.nav_lights(p, (-4.3, -3.8, -0.35), (4.3, -3.8, -0.35), coll)
    glows += gl
    empties += le
    for k, (x, y, z) in enumerate(((-1.9, -5.65, 0.6), (1.9, -5.65, 0.6), (0, -5.65, -0.4))):
        glows.append(S.ybox(f"rear_l{k}", (0.5, 0.06, 0.12), (x, y, z), "EMIT_amber", coll=coll))
    parts.append(S.ybox("haz", (0.04, 1.6, 0.35), (3.25, -1.0, -0.2), "ship_hazard", coll=coll))
    parts.append(S.ybox("haz2", (0.04, 1.6, 0.35), (-3.25, -1.0, -0.2), "ship_hazard", coll=coll))
    parts += K.surface_greebles("gr", secs, -5.2, 3.5, 46, rng, [f"{p}_hull", f"{p}_hull", f"{p}_dark"], coll, (0.15, 0.55))
    empties.append(G.empty("COCKPIT_eye", (0, 1.35, top_z(secs, 1.35) + 0.55), coll=coll, size=0.3))
    legs = gear(p, coll, [(0, 3.2, -0.7), (-2.0, -3.2, -0.75), (2.0, -3.2, -0.75)])
    root, stats = K.finish_ship("sparrow", parts, debris, glows, empties, coll)
    for l in legs:
        l.parent = root
    return root, stats


# ------------------------------------------------------------------ Police patrol
def police(coll):
    p = "police"
    K.ship_mats(p, "ship_hull", "#eef2f8", "#2f6fd0", "#4a5a78")
    rng = G.rnd(21)
    secs = [(10.0, 0.4, 0.3, -0.1, 0.3, 0.8), (7.5, 3.0, 1.3, 0.0, 0.3, 0.65), (4.0, 5.0, 2.2, 0.15, 0.3, 0.6),
            (0.0, 6.2, 2.6, 0.2, 0.28, 0.62), (-4.5, 6.6, 2.6, 0.2, 0.25, 0.66), (-7.5, 6.2, 2.3, 0.1, 0.25, 0.7),
            (-8.4, 5.4, 2.0, 0.1, 0.25, 0.72)]
    parts = [K.loft("hull", secs, K.mfn_default(p), coll)]
    parts += [K.band("band1", secs, 5.0, 3.4, f"{p}_livery", coll), K.band("band2", secs, -3.0, -5.0, f"{p}_livery", coll)]
    spine = [(y, 1.0, 0.2, top_z(secs, y) + 0.05, 0.3, 0.8) for y in (6.5, 4.0, 0.0, -4.5, -7.5)]
    parts.append(K.loft("spine", spine, lambda s, k: f"{p}_livery", coll))
    parts += K.canopy("canopy", [(5.4, 0.6, 0.3, top_z(secs, 5.4) + 0.1, 0.3, 0.6), (3.8, 1.9, 0.9, top_z(secs, 3.8) + 0.4, 0.3, 0.55),
                                 (2.0, 2.0, 1.0, top_z(secs, 2.0) + 0.45, 0.3, 0.55), (0.6, 1.7, 0.7, top_z(secs, 0.6) + 0.3, 0.3, 0.6)], coll)
    glows, empties, debris = [], [], {}
    for side, nm in ((-1, "l"), (1, "r")):
        objs, e = K.engine(f"po_eng_{nm}", (side * 1.7, -4.0, 0.1), 1.15, 4.2, f"{p}_dark", coll=coll)
        debris[f"engine_{nm}"] = objs
        empties.append(e)
    for ob, side in K.wing("wing", [(3.1, 1.5), (8.6, -4.6), (8.6, -6.4), (3.1, -6.6)], -0.3, 0.4, f"{p}_hull", coll,
                           tip_mat=f"{p}_livery", tip_frac=0.25, dihedral=-6):
        debris.setdefault(f"wing_{'r' if side > 0 else 'l'}", []).append(ob)
    for side, nm in ((-1, "l"), (1, "r")):
        g, hp = K.gun(f"po_gun_{nm}", (side * 3.6, 1.0, -0.35), 3.2, 0.14, coll)
        parts += g
        empties.append(hp)
        empties.append(G.empty(f"HARDPOINT_missile_{nm}", (side * 5.5, -3.0, -0.75), coll=coll, size=0.4))
    # light bar
    lz = top_z(secs, -1.2) + 0.25
    parts.append(S.ybox("lbar", (2.2, 0.5, 0.3), (0, -1.2, lz), "gun_metal", coll=coll))
    glows.append(S.ybox("lbar_r", (0.9, 0.45, 0.25), (-0.55, -1.2, lz + 0.15), "EMITANIM_police_red", coll=coll))
    glows.append(S.ybox("lbar_b", (0.9, 0.45, 0.25), (0.55, -1.2, lz + 0.15), "EMITANIM_police_blue", coll=coll))
    gl, le = K.nav_lights(p, (-8.6, -5.5, -0.3), (8.6, -5.5, -0.3), coll)
    glows += gl
    empties += le
    parts += K.surface_greebles("gr", secs, -7.8, 5.0, 50, rng, [f"{p}_hull", f"{p}_dark", "gun_metal"], coll, (0.2, 0.6))
    empties.append(G.empty("COCKPIT_eye", (0, 2.6, top_z(secs, 2.6) + 0.55), coll=coll, size=0.3))
    legs = gear(p, coll, [(0, 5.0, -0.9), (-2.4, -4.0, -0.95), (2.4, -4.0, -0.95)], leg=1.3)
    root, stats = K.finish_ship("police", parts, debris, glows, empties, coll)
    for l in legs:
        l.parent = root
    return root, stats


# ------------------------------------------------------------------ Pirate class 3 "hulk"
def pirate_hulk(coll):
    p = "hulk"
    K.ship_mats(p, "hull_rusty", "#d6cab8", "#a8281f", "#3a332e")
    rng = G.rnd(31)
    secs = [(11.0, 3.0, 2.4, 0.0, 0.25, 0.85), (9.6, 4.2, 3.2, 0.1, 0.2, 0.85), (6.5, 4.8, 3.6, 0.1, 0.15, 0.9),
            (-6.5, 4.8, 3.6, 0.1, 0.15, 0.9), (-8.8, 4.4, 3.2, 0.1, 0.2, 0.85)]
    parts = [K.loft("hull", secs, lambda s, k: f"{p}_hull" if k not in ("bottom", "bch") else f"{p}_dark", coll)]
    parts.append(K.band("windshield", secs, 10.6, 9.9, "canopy", coll, only=("tch", "top")))
    parts.append(K.band("redband", secs, 5.5, 2.5, f"{p}_livery", coll))
    parts.append(K.band("redband2", secs, -4.0, -5.2, f"{p}_livery", coll, only=("top", "tch")))
    cols = ["#c9a032", "#7d8288", "#a8281f", "#5f6b3a"]
    for k, (x, y, z) in enumerate(((-3.0, 1.5, -0.2), (3.0, 0.5, 0.1), (-3.0, -4.0, 0.3), (3.0, -4.6, -0.3))):
        mn = f"hulk_box{k}"
        S.pbr(mn, "hull_rusty", cols[k], tile=4)
        parts.append(S.ybox(f"cargo{k}", (1.6, 4.6 + rng.random(), 2.4), (x, y, z), mn, coll=coll, rot=(0, rng.random() * 0.1, 0)))
    for k in range(7):
        y = -6 + rng.random() * 14
        side = rng.choice((-1, 1))
        parts.append(S.ybox(f"patch{k}", (0.08, 0.8 + rng.random() * 1.2, 0.6 + rng.random()),
                            (side * 2.43, y, (rng.random() - 0.5) * 1.6), f"{p}_livery" if k % 2 else f"{p}_dark", coll=coll))
    glows, empties, debris = [], [], {}
    objs, e = K.engine("hk_eng_c", (0, -8.0, 0.3), 1.3, 3.2, f"{p}_dark", glow="EMIT_engine_red", coll=coll)
    parts += objs
    empties.append(e)
    for side, nm in ((-1, "l"), (1, "r")):
        objs, e = K.engine(f"hk_eng_{nm}", (side * 3.4, -4.0, -0.2), 1.0, 4.6, f"{p}_livery", glow="EMIT_engine_red", coll=coll)
        objs.append(S.beam(f"pylon_{nm}", (side * 2.3, -5.0, -0.2), (side * 3.0, -5.0, -0.2), 0.5, f"{p}_dark", coll))
        debris[f"engine_{nm}"] = objs
        empties.append(e)
    empties.append(G.empty("FX_smoke", (3.4, -9.2, 0.6), coll=coll, size=0.5))
    # twin-gun turret on the roof
    tz = top_z(secs, 2.5)
    turret = [S.ycyl("tur_base", 1.0, 0.5, (0, 2.5, tz + 0.25), f"{p}_dark", n=12, coll=coll, axis="Z"),
              S.ybox("tur_head", (1.6, 1.6, 0.7), (0, 2.6, tz + 0.8), f"{p}_hull", coll=coll)]
    for side, nm in ((-1, "l"), (1, "r")):
        g, hp = K.gun(f"hk_gun_{nm}", (side * 0.35, 3.2, tz + 0.85), 3.2, 0.13, coll, base=False)
        turret += g
        empties.append(hp)
    debris["turret"] = turret
    parts.append(S.ycyl("dish", 0.9, 0.25, (-1.4, -4.5, top_z(secs, -4.5) + 0.6), "gun_metal", n=12, r2=0.2, coll=coll, axis="Z"))
    parts.append(S.beam("mast", (1.2, -6.0, top_z(secs, -6)), (1.2, -6.0, top_z(secs, -6) + 2.2), 0.1, "gun_metal", coll))
    gl, le = K.nav_lights(p, (-2.45, 8.0, 0.8), (2.45, 8.0, 0.8), coll)
    glows += gl
    empties += le
    for k in range(4):
        glows.append(S.ybox(f"win{k}", (0.06, 0.6, 0.3), (2.42 * (1 if k % 2 else -1), 6.5 - k * 0.9, 0.9), "EMIT_amber", coll=coll))
    parts += K.surface_greebles("gr", secs, -8.0, 8.0, 60, rng, [f"{p}_hull", f"{p}_dark", "gun_metal", f"{p}_livery"], coll, (0.2, 0.8))
    empties.append(G.empty("COCKPIT_eye", (0, 9.4, 1.0), coll=coll, size=0.3))
    return K.finish_ship("pirate_hulk", parts, debris, glows, empties, coll)


# ------------------------------------------------------------------ Pirate class 4 "raider"
def pirate_raider(coll):
    p = "raider"
    K.ship_mats(p, "ship_dark", "#9aa0a8", "#b8262a", "#202124")
    rng = G.rnd(41)
    secs = [(9.0, 0.3, 0.3, 0.0, 0.2, 0.6), (6.5, 2.0, 1.2, 0.0, 0.35, 0.5), (3.0, 3.6, 2.0, 0.1, 0.35, 0.45),
            (-1.0, 4.2, 2.4, 0.1, 0.3, 0.5), (-5.5, 4.4, 2.2, 0.1, 0.3, 0.6), (-7.2, 3.6, 1.8, 0.05, 0.3, 0.6)]
    parts = [K.loft("hull", secs, K.mfn_default(p), coll)]
    parts += [K.band("band1", secs, 7.0, 6.2, f"{p}_livery", coll), K.band("band2", secs, -2.0, -3.6, f"{p}_livery", coll, only=("top", "tch"))]
    parts += K.canopy("canopy", [(5.5, 0.4, 0.2, top_z(secs, 5.5) + 0.05, 0.3, 0.6), (4.0, 1.2, 0.55, top_z(secs, 4.0) + 0.22, 0.35, 0.5),
                                 (2.0, 1.3, 0.6, top_z(secs, 2.0) + 0.25, 0.35, 0.5), (0.8, 1.0, 0.4, top_z(secs, 0.8) + 0.15, 0.35, 0.6)], coll, bars=1)
    glows, empties, debris = [], [], {}
    for side, nm in ((-1, "l"), (1, "r")):
        objs, e = K.engine(f"rd_eng_{nm}", (side * 1.35, -4.0, 0.1), 0.95, 3.6, f"{p}_dark", glow="EMIT_engine_red", coll=coll)
        debris[f"engine_{nm}"] = objs
        empties.append(e)
    for side in (-1, 1):
        fin = S.ybox(f"fin_{side}", (0.22, 2.6, 1.9), (side * 1.55, -5.4, top_z(secs, -5.4) + 0.75), f"{p}_livery",
                     coll=coll, rot=(math.radians(-18), side * math.radians(12), 0))
        parts.append(fin)
    for ob, side in K.wing("wing", [(1.9, -5.6), (9.0, -1.6), (9.4, 0.6), (1.9, -1.8)], -0.1, 0.4, f"{p}_livery", coll,
                           tip_mat=f"{p}_dark", tip_frac=0.18, dihedral=4):
        debris.setdefault(f"wing_{'r' if side > 0 else 'l'}", []).append(ob)
    for side, nm in ((-1, "l"), (1, "r")):
        g, hp = K.gun(f"rd_wgun_{nm}", (side * 9.1, -0.4, -0.1 + 0.6 * math.sin(math.radians(4))), 2.4, 0.11, coll)
        debris[f"wing_{nm}"] += g
        empties.append(hp)
        g, hp = K.gun(f"rd_ngun_{nm}", (side * 0.7, 3.4, -0.85), 2.6, 0.11, coll)
        parts += g
        empties.append(hp)
        pod = S.ybox(f"pod_{nm}", (0.9, 3.0, 0.7), (side * 5.0, -3.0, -0.65), f"{p}_dark", coll=coll)
        door = S.ybox(f"pod_door_{nm}", (0.95, 0.12, 0.75), (side * 5.0, -1.45, -0.65), f"{p}_livery", coll=coll)
        debris[f"wing_{nm}"] += [pod, door]
        for k in range(2):
            empties.append(G.empty(f"HARDPOINT_missile_{nm}{k}", (side * (4.8 + 0.4 * k), -1.4, -0.65), coll=coll, size=0.3))
    gl, le = K.nav_lights(p, (-9.2, 0.0, -0.1), (9.2, 0.0, -0.1), coll)
    glows += gl
    empties += le
    for side in (-1, 1):
        glows.append(K.loft(f"eye_{side}", [(6.0, 0.5, 0.08, 0.15, 0.3, 1.0), (4.8, 0.4, 0.08, 0.35, 0.3, 1.0)],
                            lambda s, k: "EMIT_red_line", coll))
        glows[-1].location.x = side * 0.75
    parts += K.surface_greebles("gr", secs, -6.8, 5.0, 50, rng, [f"{p}_hull", f"{p}_dark", "gun_metal"], coll, (0.15, 0.6))
    empties.append(G.empty("COCKPIT_eye", (0, 2.4, top_z(secs, 2.4) + 0.3), coll=coll, size=0.3))
    return K.finish_ship("pirate_raider", parts, debris, glows, empties, coll)


# ------------------------------------------------------------------ Pirate class 5 "interceptor"
def pirate_interceptor(coll):
    p = "intc"
    K.ship_mats(p, "ship_dark", "#3a3b40", "#c0242c", "#18181b")
    rng = G.rnd(51)
    secs = [(8.5, 0.2, 0.15, 0.0, 0.3, 0.5), (5.0, 1.8, 0.7, 0.0, 0.35, 0.5), (1.0, 3.0, 1.1, 0.05, 0.35, 0.45),
            (-3.0, 3.4, 1.3, 0.05, 0.35, 0.5), (-6.5, 3.0, 1.1, 0.05, 0.3, 0.6)]
    parts = [K.loft("hull", secs, K.mfn_default(p), coll)]
    parts += K.canopy("canopy", [(3.4, 0.3, 0.15, top_z(secs, 3.4) + 0.04, 0.3, 0.6), (2.2, 0.9, 0.38, top_z(secs, 2.2) + 0.15, 0.35, 0.5),
                                 (0.6, 0.9, 0.38, top_z(secs, 0.6) + 0.15, 0.35, 0.5), (-0.4, 0.6, 0.2, top_z(secs, -0.4) + 0.06, 0.35, 0.6)], coll, bars=1)
    glows, empties, debris = [], [], {}
    for side, nm in ((-1, "l"), (1, "r")):
        objs, e = K.engine(f"ic_eng_{nm}", (side * 1.0, -3.0, 0.05), 0.85, 3.9, f"{p}_dark", glow="EMIT_engine_red", coll=coll)
        debris[f"engine_{nm}"] = objs
        empties.append(e)
    for ob, side in K.wing("wing", [(1.4, 1.2), (7.6, -5.4), (7.6, -6.8), (1.4, -5.2)], 0.0, 0.22, f"{p}_hull", coll,
                           tip_mat=f"{p}_livery", tip_frac=0.12, dihedral=-3):
        debris.setdefault(f"wing_{'r' if side > 0 else 'l'}", []).append(ob)
    for side, nm in ((-1, "l"), (1, "r")):
        ln = S.beam(f"redline_{nm}", (side * 1.5, 1.1, 0.14), (side * 7.5, -5.4, 0.14 - 0.3 * 0.05), 0.07, "EMIT_red_line", coll)
        debris[f"wing_{nm}"].append(ln)
        ln2 = S.beam(f"redline2_{nm}", (side * 1.0, 5.0, 0.2), (side * 1.6, -5.5, 0.62), 0.05, "EMIT_red_line", coll)
        glows.append(ln2)
        g, hp = K.gun(f"ic_gun_{nm}", (side * 2.0, 1.6, -0.2), 2.8, 0.12, coll)
        parts += g
        empties.append(hp)
        empties.append(G.empty(f"HARDPOINT_missile_{nm}", (side * 3.2, -2.5, -0.3), coll=coll, size=0.3))
    gl, le = K.nav_lights(p, (-7.6, -6.0, 0.0), (7.6, -6.0, 0.0), coll, r=0.1)
    glows += gl
    empties += le
    parts += K.surface_greebles("gr", secs, -6.0, 3.0, 28, rng, [f"{p}_hull", f"{p}_dark"], coll, (0.1, 0.4))
    empties.append(G.empty("COCKPIT_eye", (0, 1.4, top_z(secs, 1.4) + 0.2), coll=coll, size=0.3))
    return K.finish_ship("pirate_interceptor", parts, debris, glows, empties, coll)


# ------------------------------------------------------------------ Trader freighter
def trader(coll):
    p = "trader"
    K.ship_mats(p, "ship_hull", "#ece8de", "#e8b52a", "#3a3d42", tile=6)
    rng = G.rnd(61)
    cab = [(30.0, 3.0, 2.5, 1.0, 0.3, 0.8), (27.5, 7.0, 6.0, 1.0, 0.25, 0.8), (23.0, 9.0, 7.0, 1.0, 0.2, 0.85),
           (18.5, 9.0, 7.0, 1.0, 0.2, 0.85), (17.5, 7.0, 5.0, 1.0, 0.2, 0.85)]
    parts = [K.loft("cabin", cab, K.mfn_default(p), coll)]
    parts.append(K.band("cab_win", cab, 28.6, 27.6, "canopy", coll, only=("tch", "top")))
    parts.append(K.band("cab_band", cab, 22.5, 20.5, f"{p}_livery", coll))
    parts.append(S.ybox("spine", (3.0, 40.0, 3.0), (0, -2.0, 1.0), f"{p}_dark", coll=coll))
    eng = [(-18.0, 7.0, 5.0, 1.0, 0.2, 0.9), (-20.0, 10.5, 8.5, 1.0, 0.2, 0.9), (-27.0, 10.5, 8.5, 1.0, 0.2, 0.9),
           (-28.0, 9.5, 7.5, 1.0, 0.2, 0.9)]
    parts.append(K.loft("engblock", eng, K.mfn_default(p), coll))
    parts.append(K.band("eng_band", eng, -21.0, -23.0, f"{p}_livery", coll))
    cols = ["#c2452d", "#e8a23a", "#3f7fc9", "#5fae4e", "#d9d6cf", "#7a4b8f", "#2f8f8a"]
    debris = {}
    for k in range(6):
        y = 14.0 - k * 6.4
        for (x, z) in ((-2.3, -1.3), (2.3, -1.3), (-2.3, 3.3), (2.3, 3.3)):
            if rng.random() < 0.12:
                continue
            mn = f"tr_cont_{(k * 4 + int(x > 0) * 2 + int(z > 0)) % len(cols)}"
            if mn not in G.MATS:
                S.pbr(mn, "ship_dark", cols[int(mn.split('_')[-1])], tile=4)
            c = S.ybox(f"cont_{k}_{x}_{z}", (4.0, 6.0, 4.0), (x, y, z), mn, bevel=0.1, coll=coll)
            if k in (2, 3) and x > 0:
                debris.setdefault(f"containers_{k}", []).append(c)
            else:
                parts.append(c)
    glows, empties = [], []
    for k, (x, z) in enumerate(((-2.4, -1.0), (2.4, -1.0), (-2.4, 3.0), (2.4, 3.0))):
        objs, e = K.engine(f"tr_eng_{k}", (x, -28.0, z), 1.8, 4.5, f"{p}_dark", coll=coll)
        parts += objs
        empties.append(e)
    gl, le = K.nav_lights(p, (-5.3, -24.0, 1.0), (5.3, -24.0, 1.0), coll, r=0.3)
    glows += gl
    empties += le
    for k in range(6):
        glows.append(S.ybox(f"cabwin{k}", (0.08, 0.8, 0.5), (4.52 * (1 if k % 2 else -1), 24.5 - (k // 2) * 1.6, 2.2), "EMIT_amber", coll=coll))
    parts += K.surface_greebles("gr", eng, -27.5, -18.5, 30, rng, [f"{p}_hull", f"{p}_dark", "gun_metal"], coll, (0.3, 1.2))
    parts += K.surface_greebles("gr2", cab, 17.8, 27.0, 30, rng, [f"{p}_hull", f"{p}_dark", "gun_metal"], coll, (0.3, 1.0))
    empties.append(G.empty("COCKPIT_eye", (0, 27.0, 3.6), coll=coll, size=0.3))
    return K.finish_ship("trader", parts, debris, glows, empties, coll)


# ------------------------------------------------------------------ Player ships for sale (0.2.23)
# Mule: a stubby hauler - a fat boxy hull, two container pods on the flanks, three engines, yellow/steel.
def mule(coll):
    p = "mule"
    K.ship_mats(p, "ship_hull", "#d9dde2", "#efc23a", "#3a4048")
    rng = G.rnd(71)
    secs = [(10.0, 1.6, 1.2, 0.2, 0.3, 0.8), (8.6, 4.2, 2.6, 0.3, 0.25, 0.75), (6.0, 5.6, 3.4, 0.4, 0.2, 0.8),
            (-5.0, 5.8, 3.6, 0.4, 0.2, 0.85), (-8.2, 5.2, 3.2, 0.4, 0.22, 0.85), (-9.0, 4.4, 2.8, 0.4, 0.25, 0.85)]
    parts = [K.loft("hull", secs, K.mfn_default(p), coll)]
    parts += [K.band("band1", secs, 6.4, 4.8, f"{p}_livery", coll), K.band("band2", secs, -6.0, -7.4, f"{p}_livery", coll)]
    parts += K.canopy("canopy", [(9.4, 0.8, 0.3, top_z(secs, 9.4) + 0.05, 0.3, 0.6), (8.4, 2.4, 0.8, top_z(secs, 8.4) + 0.3, 0.3, 0.6),
                                 (7.2, 2.6, 0.9, top_z(secs, 7.2) + 0.35, 0.3, 0.6), (6.4, 2.2, 0.6, top_z(secs, 6.4) + 0.2, 0.3, 0.65)], coll)
    glows, empties, debris = [], [], {}
    cols = ["#c2452d", "#3f7fc9", "#5fae4e", "#e8a23a"]
    for side, nm in ((-1, "l"), (1, "r")):
        pod = []
        pod.append(S.beam(f"pylon_{nm}", (side * 2.8, 0.0, 0.2), (side * 3.6, 0.0, 0.2), 0.7, f"{p}_dark", coll))
        for k in range(3):
            mn = f"mule_box{(k + (2 if side > 0 else 0)) % 4}"
            if mn not in G.MATS:
                S.pbr(mn, "ship_dark", cols[int(mn[-1])], tile=4)
            pod.append(S.ybox(f"cont_{nm}{k}", (2.2, 3.6, 2.2), (side * 4.7, 3.6 - k * 3.9, 0.2), mn, bevel=0.06, coll=coll))
        pod.append(S.ybox(f"rail_{nm}", (0.25, 11.6, 0.3), (side * 4.7, -0.3, 1.45), "gun_metal", coll=coll))
        debris[f"pod_{nm}"] = pod
    objs, e = K.engine("mu_eng_c", (0, -8.6, 0.6), 1.5, 3.0, f"{p}_dark", coll=coll)
    parts += objs
    empties.append(e)
    for side, nm in ((-1, "l"), (1, "r")):
        objs, e = K.engine(f"mu_eng_{nm}", (side * 2.2, -7.6, -0.4), 1.05, 3.4, f"{p}_livery", coll=coll)
        debris[f"engine_{nm}"] = objs
        empties.append(e)
    for ob, side in K.wing("wing", [(2.8, -3.0), (6.4, -6.6), (6.4, -8.2), (2.8, -8.0)], -0.9, 0.35, f"{p}_hull", coll,
                           tip_mat=f"{p}_livery", tip_frac=0.3):
        debris.setdefault(f"wing_{'r' if side > 0 else 'l'}", []).append(ob)
    g, hp = K.gun("mu_laser", (0, 8.4, -0.9), 2.6, 0.13, coll)
    parts += g
    empties.append(hp)
    for side, nm in ((-1, "l"), (1, "r")):
        empties.append(G.empty(f"HARDPOINT_missile_{nm}", (side * 5.6, -6.0, -1.1), coll=coll, size=0.4))
    for k, (x, z) in enumerate(((-2.95, 1.0), (2.95, 1.0))):
        parts.append(S.ybox(f"haz{k}", (0.04, 2.4, 0.4), (x, -2.0, z), "ship_hazard", coll=coll))
    gl, le = K.nav_lights(p, (-6.4, -7.4, -0.9), (6.4, -7.4, -0.9), coll)
    glows += gl
    empties += le
    for k in range(4):
        glows.append(S.ybox(f"win{k}", (0.06, 0.5, 0.25), (2.93 * (1 if k % 2 else -1), 4.6 - (k // 2) * 1.0, 1.2), "EMIT_amber", coll=coll))
    parts.append(S.beam("mast", (0.9, -5.0, top_z(secs, -5)), (0.9, -5.0, top_z(secs, -5) + 1.6), 0.09, "gun_metal", coll))
    glows.append(G.sphere("mast_light", 0.1, (0.9, -5.0, top_z(secs, -5) + 1.65), "EMIT_nav_red", seg=8, rings=6, coll=coll))
    parts += K.surface_greebles("gr", secs, -8.4, 5.6, 50, rng, [f"{p}_hull", f"{p}_dark", "gun_metal"], coll, (0.2, 0.7))
    empties.append(G.empty("COCKPIT_eye", (0, 7.8, top_z(secs, 7.8) + 0.55), coll=coll, size=0.3))
    return K.finish_ship("mule", parts, debris, glows, empties, coll)


# Wanderer: a long-range explorer - a slim hull with a sensor boom, a drive ring around the engines, a dish, white/green.
def wanderer(coll):
    p = "wanderer"
    K.ship_mats(p, "ship_hull", "#eef1ec", "#3caa6a", "#3b4442")
    rng = G.rnd(81)
    secs = [(8.0, 0.3, 0.3, 0.0, 0.3, 0.8), (6.0, 2.2, 1.4, 0.1, 0.3, 0.65), (2.5, 3.4, 2.0, 0.2, 0.3, 0.62),
            (-2.0, 3.6, 2.1, 0.2, 0.28, 0.65), (-6.5, 3.0, 1.9, 0.15, 0.28, 0.7), (-7.6, 2.4, 1.6, 0.1, 0.28, 0.72)]
    parts = [K.loft("hull", secs, K.mfn_default(p), coll)]
    parts += [K.band("band1", secs, 2.0, 0.6, f"{p}_livery", coll), K.band("band2", secs, -4.0, -4.8, f"{p}_livery", coll)]
    parts += K.canopy("canopy", [(5.2, 0.5, 0.2, top_z(secs, 5.2) + 0.05, 0.3, 0.6), (4.0, 1.5, 0.6, top_z(secs, 4.0) + 0.25, 0.3, 0.55),
                                 (2.6, 1.6, 0.7, top_z(secs, 2.6) + 0.3, 0.3, 0.55), (1.6, 1.2, 0.45, top_z(secs, 1.6) + 0.18, 0.3, 0.6)], coll)
    glows, empties, debris = [], [], {}
    # sensor boom ahead of the nose
    parts.append(S.ycyl("boom", 0.12, 3.2, (0, 9.4, 0.05), "gun_metal", n=10, coll=coll))
    glows.append(G.sphere("boom_tip", 0.16, (0, 11.0, 0.05), "EMIT_nav_green", seg=8, rings=6, coll=coll))
    for k in range(3):
        parts.append(S.ycyl(f"boom_ring{k}", 0.28, 0.12, (0, 8.4 + k * 0.9, 0.05), f"{p}_livery", n=12, coll=coll))
    for side, nm in ((-1, "l"), (1, "r")):
        objs, e = K.engine(f"wd_eng_{nm}", (side * 1.15, -5.6, 0.15), 0.85, 3.2, f"{p}_dark", glow="EMIT_engine_violet", coll=coll)
        debris[f"engine_{nm}"] = objs
        empties.append(e)
    ring = G.torus("drive_ring", 3.1, 0.22, (0, -8.0, 0.15), f"{p}_livery", n=32, nr=8, rot=(math.radians(90), 0, 0), coll=coll)
    struts = [S.beam(f"strut{k}", (math.cos(a) * 1.0, -7.4, 0.15 + math.sin(a) * 0.8), (math.cos(a) * 2.95, -8.0, 0.15 + math.sin(a) * 2.95),
                     0.14, "gun_metal", coll) for k, a in enumerate((0.6, 2.54, 3.7, 5.65))]
    debris["drive_ring"] = [ring] + struts
    for k in range(8):
        a = k * math.tau / 8
        glows.append(G.sphere(f"ring_l{k}", 0.1, (math.cos(a) * 3.1, -7.75, 0.15 + math.sin(a) * 3.1), "EMIT_engine_violet",
                              seg=6, rings=4, coll=coll))
    for ob, side in K.wing("wing", [(1.6, -1.0), (4.2, -3.6), (4.2, -5.0), (1.6, -4.6)], -0.2, 0.28, f"{p}_hull", coll,
                           tip_mat=f"{p}_livery", tip_frac=0.25, dihedral=8):
        debris.setdefault(f"wing_{'r' if side > 0 else 'l'}", []).append(ob)
    tz = top_z(secs, -2.5)
    dish = [S.beam("dish_mast", (0, -2.5, tz), (0, -2.5, tz + 0.9), 0.12, "gun_metal", coll),
            S.ycyl("dish", 1.0, 0.18, (0, -2.5, tz + 1.0), f"{p}_hull", n=16, r2=0.25, coll=coll, axis="Z")]
    debris["dish"] = dish
    g, hp = K.gun("wd_laser", (0, 4.6, -0.75), 2.6, 0.11, coll)
    parts += g
    empties.append(hp)
    for side, nm in ((-1, "l"), (1, "r")):
        empties.append(G.empty(f"HARDPOINT_missile_{nm}", (side * 2.6, -3.0, -0.5), coll=coll, size=0.3))
    gl, le = K.nav_lights(p, (-4.2, -4.4, -0.2), (4.2, -4.4, -0.2), coll)
    glows += gl
    empties += le
    parts += K.surface_greebles("gr", secs, -6.8, 4.0, 40, rng, [f"{p}_hull", f"{p}_dark", "gun_metal"], coll, (0.12, 0.45))
    empties.append(G.empty("COCKPIT_eye", (0, 3.0, top_z(secs, 3.0) + 0.5), coll=coll, size=0.3))
    return K.finish_ship("wanderer", parts, debris, glows, empties, coll)


# ------------------------------------------------------------------ the 0.2.24 ladder: Cobra, Falcon, Barracuda, Corvette, Titan
# (concept art: concept/characters/ship_<id>.png). Shared parts: front-facing missile racks and twin turrets.
def mrack(p, name, c, cols, rows, dx, dz, depth, coll, house=None, hps=4):
    """Missile rack facing forward: a housing with cols x rows tubes and red missile noses. Returns (objs, empties)."""
    G.mat("missile_tip", "#b8261c", rough=0.4, metal=0.3)
    x, y, z = c
    w, h = cols * dx + dx * 0.35, rows * dz + dz * 0.35
    objs = [S.ybox(f"{name}_box", (w, depth, h), (x, y, z), house or f"{p}_dark", coll=coll)]
    fy = y + depth / 2
    for i in range(cols):
        for j in range(rows):
            px, pz = x + (i - (cols - 1) / 2) * dx, z + (j - (rows - 1) / 2) * dz
            objs.append(S.ycyl(f"{name}_t{i}_{j}", dx * 0.4, 0.14, (px, fy + 0.05, pz), "gun_metal", n=10, coll=coll))
            objs.append(G.sphere(f"{name}_n{i}_{j}", dx * 0.27, (px, fy + 0.12, pz), "missile_tip", scale=(1, 1.5, 1),
                                 seg=10, rings=6, coll=coll))
    emp = [G.empty(f"HARDPOINT_missile_{name}{k}", (x + (k % cols - (cols - 1) / 2) * dx, fy + 0.6, z), coll=coll, size=0.3)
           for k in range(min(hps, cols * rows))]
    return objs, emp


def turret(p, name, c, barrels=2, blen=4.0, br=0.16, size=2.4, coll=None, mat=None):
    """Dorsal (or ventral, size < 0 flips it) gun turret facing forward: ring, armoured house, barrels with laser hardpoints."""
    x, y, z = c
    s = abs(size)
    up = 1 if size > 0 else -1
    objs = [S.ycyl(f"{name}_ring", s * 0.6, s * 0.18, (x, y, z + up * s * 0.09), "gun_metal", n=20, axis="Z", coll=coll)]
    hz = z + up * s * 0.36
    objs.append(K.loft(f"{name}_house", [(y + s * 0.6, s * 0.5, s * 0.3, hz, 0.3, 0.6 if up > 0 else 1.4),
                                          (y - s * 0.05, s * 0.95, s * 0.42, hz, 0.3, 0.7 if up > 0 else 1.3),
                                          (y - s * 0.6, s * 0.85, s * 0.38, hz, 0.3, 0.75 if up > 0 else 1.25)],
                       lambda sg, k: mat or f"{p}_hull", coll))
    emp = []
    for b in range(barrels):
        bx = x + (b - (barrels - 1) / 2) * s * 0.34
        g, hp = K.gun(f"{name}_b{b}", (bx, y + s * 0.35, hz), blen, br, coll, base=False)
        objs += g
        objs.append(S.ycyl(f"{name}_mantlet{b}", br * 2.2, s * 0.3, (bx, y + s * 0.5, hz), "gun_metal", n=10, coll=coll))
        emp.append(hp)
    return objs, emp


def lights_row(name, x0, x1, y, z, n, coll, mat="EMIT_amber", size=(0.28, 0.06, 0.14)):
    """A row of n small lit windows / lamps across X at (y, z)."""
    return [S.ybox(f"{name}{k}", size, (x0 + (x1 - x0) * k / max(1, n - 1), y, z), mat, coll=coll) for k in range(n)]


def side_lights(name, ys, x, z, coll, mat="EMIT_amber"):
    """Lamps on both sides of the hull at the given y's (x = half-width there, list or number)."""
    out = []
    for k, y in enumerate(ys):
        xx = x[k] if isinstance(x, (list, tuple)) else x
        for side in (-1, 1):
            out.append(S.ybox(f"{name}{k}{'r' if side > 0 else 'l'}", (0.06, 0.45, 0.16), (side * xx, y, z), mat, coll=coll))
    return out


def half_w(secs, y, z=None):
    s = K.interp(secs, y)
    return s[1] / 2


def mast(name, base, h, coll, dish=None):
    x, y, z = base
    objs = [S.beam(name, (x, y, z), (x, y, z + h), 0.1, "gun_metal", coll)]
    if dish:
        objs.append(S.ybox(f"{name}_bar", (dish, 0.12, 0.12), (x, y, z + h * 0.8), "gun_metal", coll=coll))
    glow = G.sphere(f"{name}_light", 0.12, (x, y, z + h + 0.05), "EMIT_nav_red", seg=8, rings=6, coll=coll)
    return objs, glow


# Cobra: tier 1 - a broad flattened arrowhead, off-white with teal stripes, two wing-root cannons, two 4-missile pods
# under the wings, three engines, a belly cargo pod.
def cobra(coll):
    p = "cobra"
    K.ship_mats(p, "ship_hull", "#e9e1d0", "#1f9e95", "#55595f")
    rng = G.rnd(121)
    secs = [(9.2, 0.5, 0.3, -0.1, 0.3, 0.7), (7.0, 3.2, 1.2, 0.0, 0.3, 0.6), (3.5, 5.8, 2.0, 0.1, 0.3, 0.55),
            (-0.5, 7.0, 2.5, 0.15, 0.28, 0.55), (-4.5, 7.2, 2.6, 0.15, 0.26, 0.6), (-6.2, 6.6, 2.4, 0.1, 0.26, 0.65)]
    parts = [K.loft("hull", secs, K.mfn_default(p), coll)]
    parts += [K.band("band1", secs, 5.4, 4.4, f"{p}_livery", coll), K.band("band2", secs, -2.6, -3.8, f"{p}_livery", coll),
              K.band("band3", secs, 8.8, 8.4, f"{p}_livery", coll, only=("top", "tch"))]
    spine = [(y, 1.8, 0.3, top_z(secs, y) + 0.08, 0.3, 0.8) for y in (1.6, 0.0, -2.5, -5.0, -6.1)]
    parts.append(K.loft("spine", spine, lambda s, k: f"{p}_dark", coll))
    parts += K.canopy("canopy", [(5.4, 0.5, 0.2, top_z(secs, 5.4) + 0.06, 0.3, 0.6), (4.2, 1.8, 0.8, top_z(secs, 4.2) + 0.35, 0.3, 0.55),
                                 (2.6, 2.0, 0.95, top_z(secs, 2.6) + 0.42, 0.3, 0.55), (1.2, 1.6, 0.6, top_z(secs, 1.2) + 0.25, 0.3, 0.6)], coll)
    glows, empties, debris = [], [], {}
    for k, x in enumerate((-2.25, 0.0, 2.25)):
        objs, e = K.engine(f"cb_eng_{k}", (x, -5.4, 0.15), 1.0, 3.0, f"{p}_dark", coll=coll)
        if k == 1:
            parts += objs
        else:
            debris[f"engine_{k}"] = objs
        empties.append(e)
    for ob, side in K.wing("wing", [(3.4, 1.5), (9.4, -4.8), (9.4, -6.6), (3.4, -6.4)], -0.15, 0.4, f"{p}_hull", coll,
                           tip_mat=f"{p}_livery", tip_frac=0.14):
        debris.setdefault(f"wing_{'r' if side > 0 else 'l'}", []).append(ob)
    for side, nm in ((-1, "l"), (1, "r")):
        w = debris[f"wing_{nm}"]
        w.append(S.ybox(f"wstripe_{nm}", (0.9, 4.6, 0.06), (side * 6.0, -2.4, 0.08), f"{p}_livery", coll=coll,
                        rot=(0, 0, side * 0.76)))
        g, hp = K.gun(f"cb_gun_{nm}", (side * 3.9, -0.9, 0.42), 3.8, 0.14, coll)
        w += g
        empties.append(hp)
        objs, emp = mrack(p, f"pod_{nm}", (side * 6.4, -3.4, -1.0), 2, 2, 0.55, 0.55, 2.6, coll, hps=2)
        w += objs
        w.append(S.ybox(f"pylon_{nm}", (0.25, 1.6, 0.4), (side * 6.4, -3.4, -0.45), "gun_metal", coll=coll))
        empties += emp
        w.append(S.ybox(f"haz_{nm}", (1.2, 0.5, 0.05), (side * 4.6, -5.6, 0.08), "ship_hazard", coll=coll))
    bz = K.interp(secs, -2.0)[3] - K.interp(secs, -2.0)[2] / 2
    parts.append(S.ybox("belly", (3.0, 4.4, 0.55), (0, -2.0, bz - 0.2), f"{p}_dark", coll=coll))
    parts.append(S.ybox("hatch", (2.2, 3.4, 0.05), (0, -2.0, bz - 0.49), "ship_hazard", coll=coll))
    o, gl = mast("antenna", (-0.6, -4.2, top_z(secs, -4.2) + 0.3), 1.8, coll)
    parts += o
    glows.append(gl)
    gl, le = K.nav_lights(p, (-9.45, -5.7, -0.15), (9.45, -5.7, -0.15), coll)
    glows += gl
    empties += le
    glows += side_lights("slamp", (4.0, 1.0, -2.0, -4.6), [half_w(secs, y) for y in (4.0, 1.0, -2.0, -4.6)], -0.35, coll)
    for k, (x, z) in enumerate(((-3.3, 0.7), (3.3, 0.7))):
        glows.append(S.ybox(f"rear_l{k}", (0.6, 0.06, 0.14), (x, -6.25, z), "EMIT_amber", coll=coll))
    parts += K.surface_greebles("gr", secs, -5.8, 4.0, 60, rng, [f"{p}_hull", f"{p}_dark", "gun_metal"], coll, (0.15, 0.55))
    empties.append(G.empty("COCKPIT_eye", (0, 3.2, top_z(secs, 3.2) + 0.55), coll=coll, size=0.3))
    return K.finish_ship("cobra", parts, debris, glows, empties, coll)


# Falcon: tier 2 - a heavy interceptor: needle nose, swept wings with navy panels, canted twin tail fins, long
# wingtip cannons and two nose cannons (four guns), two 6-missile pods, four engines.
def falcon(coll):
    p = "falcon"
    K.ship_mats(p, "ship_hull", "#e3dccd", "#2c3e63", "#3e434b")
    rng = G.rnd(131)
    secs = [(12.5, 0.2, 0.2, 0.0, 0.3, 0.6), (9.0, 1.6, 0.9, 0.0, 0.35, 0.5), (4.5, 3.2, 1.6, 0.1, 0.32, 0.5),
            (0.0, 4.4, 2.1, 0.15, 0.3, 0.55), (-4.5, 5.0, 2.4, 0.15, 0.28, 0.6), (-6.6, 4.6, 2.3, 0.1, 0.28, 0.62)]
    parts = [K.loft("hull", secs, K.mfn_default(p), coll)]
    parts += [K.band("band1", secs, 9.8, 8.4, f"{p}_livery", coll, only=("top", "tch")),
              K.band("band2", secs, -1.6, -3.0, f"{p}_livery", coll)]
    spine = [(y, 1.4, 0.28, top_z(secs, y) + 0.08, 0.3, 0.8) for y in (1.0, -2.0, -5.0, -6.5)]
    parts.append(K.loft("spine", spine, lambda s, k: f"{p}_dark", coll))
    parts += K.canopy("canopy", [(6.8, 0.3, 0.15, top_z(secs, 6.8) + 0.04, 0.3, 0.6), (5.3, 1.1, 0.5, top_z(secs, 5.3) + 0.22, 0.35, 0.5),
                                 (3.4, 1.3, 0.6, top_z(secs, 3.4) + 0.26, 0.35, 0.5), (1.8, 1.0, 0.35, top_z(secs, 1.8) + 0.12, 0.35, 0.6)], coll)
    glows, empties, debris = [], [], {}
    for k, (x, z) in enumerate(((-1.1, 0.7), (1.1, 0.7), (-1.1, -0.5), (1.1, -0.5))):
        objs, e = K.engine(f"fc_eng_{k}", (x, -6.0, z), 0.62, 3.2, f"{p}_dark", coll=coll)
        debris.setdefault(f"engines_{'l' if x < 0 else 'r'}", []).extend(objs)
        empties.append(e)
    for ob, side in K.wing("wing", [(2.0, 0.5), (8.8, -5.6), (8.8, -7.4), (2.0, -6.8)], -0.05, 0.32, f"{p}_hull", coll,
                           tip_mat=f"{p}_livery", tip_frac=0.12):
        debris.setdefault(f"wing_{'r' if side > 0 else 'l'}", []).append(ob)
    for side, nm in ((-1, "l"), (1, "r")):
        w = debris[f"wing_{nm}"]
        w.append(S.ybox(f"wpanel_{nm}", (1.6, 5.0, 0.05), (side * 5.0, -3.0, 0.13), f"{p}_livery", coll=coll, rot=(0, 0, side * 0.79)))
        w.append(S.ybox(f"whaz_{nm}", (1.0, 0.7, 0.05), (side * 3.0, -5.2, 0.13), "ship_hazard", coll=coll))
        fin = S.ybox(f"fin_{nm}", (0.18, 2.6, 2.5), (side * 2.0, -5.9, top_z(secs, -5.9) + 1.05), f"{p}_hull",
                     coll=coll, rot=(math.radians(-24), side * math.radians(-18), 0))
        parts.append(fin)
        parts.append(S.ybox(f"finhaz_{nm}", (0.2, 1.0, 0.5), (side * 2.25, -6.6, top_z(secs, -6.6) + 1.7), "ship_hazard",
                            coll=coll, rot=(math.radians(-24), side * math.radians(-18), 0)))
        w.append(S.ybox(f"tipbox_{nm}", (0.7, 2.6, 0.7), (side * 8.8, -6.4, -0.05), f"{p}_dark", coll=coll))
        g, hp = K.gun(f"fc_tgun_{nm}", (side * 8.8, -6.6, -0.05), 6.2, 0.13, coll, base=False)
        w += g
        empties.append(hp)
        g, hp = K.gun(f"fc_ngun_{nm}", (side * 0.75, 3.6, -0.78), 5.0, 0.11, coll)
        parts += g
        empties.append(hp)
        objs, emp = mrack(p, f"pod_{nm}", (side * 5.0, -3.4, -0.86), 3, 2, 0.48, 0.5, 2.4, coll, hps=3)
        w += objs
        empties += emp
    gl, le = K.nav_lights(p, (-9.2, -7.0, 0.0), (9.2, -7.0, 0.0), coll, r=0.1)
    glows += gl
    empties += le
    glows += side_lights("slamp", (6.0, 2.0, -2.0, -5.0), [half_w(secs, y) for y in (6.0, 2.0, -2.0, -5.0)], -0.3, coll)
    o, gl = mast("antenna", (0.0, -3.4, top_z(secs, -3.4) + 0.3), 1.2, coll)
    parts += o
    glows.append(gl)
    parts += K.surface_greebles("gr", secs, -6.2, 6.0, 56, rng, [f"{p}_hull", f"{p}_dark", "gun_metal"], coll, (0.1, 0.45))
    empties.append(G.empty("COCKPIT_eye", (0, 4.3, top_z(secs, 4.3) + 0.45), coll=coll, size=0.3))
    return K.finish_ship("falcon", parts, debris, glows, empties, coll)


# Barracuda: tier 3 - a heavy gunship: a long armoured shark hull in gunmetal and olive with red stripes, a dorsal
# twin turret and two chin cannons, side sponsons with 8-missile racks, armour skirts, stubby wings, a radar mast,
# five engines.
def barracuda(coll):
    p = "barracuda"
    K.ship_mats(p, "ship_dark", "#8f8f86", "#d2502a", "#2e302c")
    S.pbr("barracuda_olive", "ship_hull", "#7c8650", tile=4.5)
    rng = G.rnd(141)
    secs = [(16.5, 0.6, 0.5, -0.4, 0.3, 0.6), (12.5, 4.2, 2.0, -0.15, 0.3, 0.55), (6.0, 7.2, 3.2, 0.1, 0.3, 0.55),
            (-2.0, 8.8, 3.8, 0.2, 0.28, 0.6), (-8.5, 9.4, 4.0, 0.2, 0.26, 0.66), (-10.5, 9.0, 3.8, 0.2, 0.26, 0.7)]
    mfn = lambda s, k: "barracuda_olive" if (k in ("top", "tch") and s % 2 == 0) else (f"{p}_dark" if k in ("bottom", "bch") else f"{p}_hull")
    parts = [K.loft("hull", secs, mfn, coll)]
    parts += [K.band("band1", secs, 9.4, 8.2, f"{p}_livery", coll), K.band("band2", secs, -4.2, -5.6, f"{p}_livery", coll)]
    deck = [(y, w, 0.8, top_z(secs, y) + 0.3, 0.35, 0.7) for y, w in ((8.0, 2.6), (4.0, 4.0), (0.0, 4.8), (-4.0, 5.0), (-8.0, 5.0), (-10.3, 4.8))]
    parts.append(K.loft("deck", deck, lambda s, k: f"{p}_hull" if k != "top" else "barracuda_olive", coll))
    dz = lambda y: top_z(deck, y)
    parts += K.canopy("canopy", [(10.6, 0.8, 0.3, top_z(secs, 10.6) + 0.1, 0.3, 0.6), (9.4, 2.4, 0.8, top_z(secs, 9.4) + 0.45, 0.3, 0.55),
                                 (8.2, 2.8, 0.9, top_z(secs, 8.2) + 0.55, 0.3, 0.55), (7.2, 2.6, 0.7, top_z(secs, 7.2) + 0.5, 0.3, 0.6)], coll, bars=3)
    glows, empties, debris = [], [], {}
    for k, (x, z, r) in enumerate(((-2.6, 1.15, 1.05), (0.0, 1.15, 1.05), (2.6, 1.15, 1.05), (-1.35, -0.85, 1.0), (1.35, -0.85, 1.0))):
        objs, e = K.engine(f"bc_eng_{k}", (x, -9.0, z), r, 3.4, f"{p}_dark", coll=coll)
        if k in (0, 2):
            debris[f"engine_{k}"] = objs
        else:
            parts += objs
        empties.append(e)
    objs, emp = turret(p, "tur", (0, 0.2, dz(0.2)), 2, 6.0, 0.2, 3.2, coll, mat="barracuda_olive")
    parts += objs
    empties += emp
    parts.append(S.ybox("chin", (3.0, 3.2, 0.9), (0, 11.2, top_z(secs, 11.2) - 2.1), f"{p}_dark", coll=coll))
    for side, nm in ((-1, "l"), (1, "r")):
        g, hp = K.gun(f"bc_cgun_{nm}", (side * 0.9, 11.0, -1.55), 4.8, 0.2, coll)
        parts += g
        empties.append(hp)
        hw = half_w(secs, -3.6)
        spon = [S.ybox(f"spon_{nm}", (2.6, 6.6, 2.6), (side * (hw + 0.9), -3.8, -0.1), "barracuda_olive", coll=coll),
                S.ybox(f"sponband_{nm}", (2.66, 0.9, 2.66), (side * (hw + 0.9), -5.6, -0.1), f"{p}_livery", coll=coll)]
        objs, emp = mrack(p, f"rack_{nm}", (side * (hw + 0.9), -0.2, -0.1), 2, 4, 0.62, 0.56, 0.6, coll, hps=4)
        debris[f"sponson_{nm}"] = spon + objs
        empties += emp
        parts.append(S.ybox(f"skirt_{nm}", (0.3, 12.0, 1.3), (side * (half_w(secs, 3.0) + 0.1), 3.0, -1.0), f"{p}_dark", coll=coll))
        o, gl = mast(f"wmast_{nm}", (side * (hw + 4.3), -9.4, -0.8), 1.6, coll)
        debris[f"sponson_{nm}"] += o
        glows.append(gl)
        parts.append(S.ybox(f"chinhaz_{nm}", (0.05, 1.6, 0.4), (side * (half_w(secs, 12.0) - 0.05), 12.0, -0.6), "ship_hazard", coll=coll))
    hw = half_w(secs, -3.6)
    for ob, sd in K.wing("wing", [(hw + 1.8, -6.6), (hw + 4.6, -8.8), (hw + 4.6, -10.2), (hw + 1.8, -10.4)], -1.0, 0.4,
                         f"{p}_hull", coll, tip_mat=f"{p}_livery", tip_frac=0.25):
        debris[f"sponson_{'r' if sd > 0 else 'l'}"].append(ob)
    o, gl = mast("radar", (0, -6.8, dz(-6.8)), 3.2, coll, dish=2.4)
    parts += o
    glows.append(gl)
    parts.append(S.ybox("radar_dish", (2.0, 0.25, 0.7), (0, -6.8, dz(-6.8) + 3.4), "gun_metal", coll=coll))
    hwr = half_w(secs, -10.0)
    gl, le = K.nav_lights(p, (-(hwr + 4.6), -9.6, -1.0), (hwr + 4.6, -9.6, -1.0), coll, r=0.14)
    glows += gl
    empties += le
    ys = (10.0, 6.0, 2.0, -1.0, -7.0)
    glows += side_lights("slamp", ys, [half_w(secs, y) for y in ys], 0.7, coll)
    parts += K.surface_greebles("gr", secs, -10.0, 9.0, 90, rng, [f"{p}_hull", f"{p}_dark", "gun_metal", "barracuda_olive"], coll, (0.2, 0.7))
    parts += K.surface_greebles("grd", deck, -10.0, 6.0, 30, rng, [f"{p}_dark", "gun_metal"], coll, (0.2, 0.6), on=("top",))
    empties.append(G.empty("COCKPIT_eye", (0, 8.8, top_z(secs, 8.8) + 0.9), coll=coll, size=0.3))
    return K.finish_ship("barracuda", parts, debris, glows, empties, coll)


# Corvette: tier 4 - a small destroyer: a long layered wedge in white and navy with orange stripes, a spinal bow cannon
# and two twin turrets fore, a grid of twelve missile cells aft, a sensor dome, a bridge tower, seven engines.
def corvette(coll):
    p = "corvette"
    K.ship_mats(p, "ship_hull", "#e4ddcf", "#e0702a", "#262c3c")
    S.pbr("corvette_navy", "ship_dark", "#34426a", tile=4.5)
    rng = G.rnd(151)
    secs = [(20.0, 0.8, 0.6, 0.0, 0.3, 0.6), (15.0, 4.0, 2.6, 0.0, 0.3, 0.55), (6.0, 8.0, 4.4, 0.2, 0.3, 0.6),
            (-4.0, 10.0, 5.2, 0.3, 0.28, 0.62), (-12.0, 10.4, 5.4, 0.3, 0.26, 0.66), (-14.0, 10.0, 5.2, 0.3, 0.26, 0.7)]
    mfn = lambda s, k: "corvette_navy" if (k == "side" and s % 2 == 1) or k in ("bottom", "bch") else f"{p}_hull"
    parts = [K.loft("hull", secs, mfn, coll)]
    parts += [K.band("band1", secs, 14.2, 13.0, f"{p}_livery", coll), K.band("band2", secs, 1.8, 0.6, f"{p}_livery", coll),
              K.band("band3", secs, -9.0, -10.2, f"{p}_livery", coll)]
    deck = [(y, w, 1.2, top_z(secs, y) + 0.45, 0.3, 0.7) for y, w in ((14.0, 2.2), (8.0, 4.6), (0.0, 6.0), (-8.0, 6.6), (-13.8, 6.4))]
    parts.append(K.loft("deck", deck, lambda s, k: "corvette_navy" if k == "side" else f"{p}_hull", coll))
    dz = lambda y: top_z(deck, y)
    parts += K.canopy("canopy", [(15.6, 0.6, 0.25, top_z(secs, 15.6) + 0.1, 0.3, 0.6), (14.6, 2.0, 0.6, top_z(secs, 14.6) + 0.35, 0.3, 0.55),
                                 (13.4, 2.2, 0.6, top_z(secs, 13.4) + 0.38, 0.3, 0.55)], coll, bars=2)
    bridge = [(-8.6, 3.4, 1.6, dz(-8.6) + 0.7, 0.3, 0.6), (-9.6, 4.6, 2.4, dz(-9.6) + 1.1, 0.3, 0.65),
              (-12.6, 4.6, 2.4, dz(-12.6) + 1.1, 0.3, 0.7), (-13.6, 4.0, 2.0, dz(-13.6) + 1.0, 0.3, 0.75)]
    parts.append(K.loft("bridge", bridge, lambda s, k: "corvette_navy" if k == "side" else f"{p}_hull", coll))
    bt = top_z(bridge, -11.0)
    bridge2 = [(-9.8, 2.6, 1.2, bt + 0.55, 0.3, 0.6), (-10.6, 3.2, 1.4, bt + 0.65, 0.3, 0.65), (-12.8, 3.2, 1.4, bt + 0.65, 0.3, 0.7)]
    parts.append(K.loft("bridge2", bridge2, lambda s, k: f"{p}_hull" if k != "top" else "corvette_navy", coll))
    glows, empties, debris = [], [], {}
    glows += lights_row("bwin_a", -1.8, 1.8, -9.45, dz(-9.6) + 1.4, 7, coll)
    glows += lights_row("bwin_b", -1.2, 1.2, -9.65, top_z(bridge2, -10.0) - 0.4, 5, coll)
    for k, (x, z, r) in enumerate(((-3.9, 1.6, 1.15), (-1.3, 1.6, 1.15), (1.3, 1.6, 1.15), (3.9, 1.6, 1.15),
                                   (-2.6, -0.95, 1.1), (0.0, -0.95, 1.1), (2.6, -0.95, 1.1))):
        objs, e = K.engine(f"cv_eng_{k}", (x, -13.0, z), r, 3.6, f"{p}_dark", coll=coll)
        if k in (0, 3):
            debris[f"engine_{k}"] = objs
        else:
            parts += objs
        empties.append(e)
    g, hp = K.gun("cv_spinal", (0, 19.4, -0.05), 3.6, 0.3, coll)
    parts += g
    empties.append(hp)
    for k, y in enumerate((9.6, 4.2)):
        objs, emp = turret(p, f"tur{k}", (0, y, dz(y)), 2, 4.6, 0.17, 2.8, coll, mat="corvette_navy")
        parts += objs
        empties += emp
    # vertical launch cells: 3 x 4 hatches aft of the dome
    parts.append(S.ybox("vls", (4.4, 6.0, 0.4), (0, -4.6, dz(-4.6) + 0.15), f"{p}_dark", coll=coll))
    for i in range(3):
        for j in range(4):
            x, y = (i - 1) * 1.35, -2.4 - j * 1.45
            parts.append(S.ybox(f"cell{i}{j}", (1.1, 1.2, 0.1), (x, y, dz(-4.6) + 0.38), f"{p}_livery", coll=coll))
            if j % 2 == 0 and i != 1:
                empties.append(G.empty(f"HARDPOINT_missile_vls{i}{j}", (x, y + 0.8, dz(-4.6) + 0.9), coll=coll, size=0.3))
    parts.append(G.sphere("dome", 1.1, (0, -0.4, dz(-0.4) + 0.7), f"{p}_hull", seg=16, rings=10, coll=coll))
    for side, nm in ((-1, "l"), (1, "r")):
        hw = half_w(secs, -1.0)
        parts.append(S.ybox(f"hangar_{nm}", (0.1, 5.0, 2.2), (side * hw, -1.0, -0.3), f"{p}_dark", coll=coll))
        parts.append(S.ybox(f"hangar_haz_{nm}", (0.12, 5.0, 0.35), (side * hw, -1.0, -1.55), "ship_hazard", coll=coll))
        pd = []
        for k, y in enumerate((7.0, -6.0)):
            hwy = half_w(secs, y)
            pd.append(S.ybox(f"pd_{nm}{k}", (1.0, 1.2, 0.8), (side * (hwy + 0.3), y, 0.9), "corvette_navy", coll=coll))
            pd.append(S.ycyl(f"pd_{nm}{k}_b", 0.08, 1.4, (side * (hwy + 0.3), y + 1.2, 1.0), "gun_metal", n=8, coll=coll))
        debris[f"pd_{nm}"] = pd
        o, gl = mast(f"mast_{nm}", (side * 1.4, -11.6, top_z(bridge2, -11.6)), 2.6 if side < 0 else 1.8, coll)
        parts += o
        glows.append(gl)
    o, gl = mast("mast_c", (0, -10.6, top_z(bridge2, -10.6)), 3.2, coll, dish=2.2)
    parts += o
    glows.append(gl)
    parts.append(G.sphere("dome2", 0.6, (0, -12.4, top_z(bridge2, -12.4) + 0.4), f"{p}_hull", seg=12, rings=8, coll=coll))
    gl, le = K.nav_lights(p, (-5.25, -12.0, 0.0), (5.25, -12.0, 0.0), coll, r=0.16)
    glows += gl
    empties += le
    ys = (12.0, 8.0, 4.0, -4.0, -7.0, -10.0)
    glows += side_lights("slamp", ys, [half_w(secs, y) for y in ys], 1.6, coll)
    glows += side_lights("slamp2", ys[1:], [half_w(secs, y) for y in ys[1:]], -1.2, coll)
    parts += K.surface_greebles("gr", secs, -13.5, 14.0, 120, rng, [f"{p}_hull", "corvette_navy", "gun_metal"], coll, (0.2, 0.8))
    parts += K.surface_greebles("grd", deck, -13.0, 12.0, 40, rng, [f"{p}_dark", "gun_metal"], coll, (0.2, 0.6), on=("top",))
    empties.append(G.empty("COCKPIT_eye", (0, 14.0, top_z(secs, 14.0) + 0.75), coll=coll, size=0.3))
    return K.finish_ship("corvette", parts, debris, glows, empties, coll)


# Titan: tier 5 - the flagship cruiser: a massive arrowhead in white and charcoal with gold trim and teal light lines,
# a ventral bow turret and two dorsal turrets (six guns), sponsons with 9-tube missile launchers, a missile factory on
# the spine, a stepped bridge, gold-edged wing blades, eight engines in two rows.
def titan(coll):
    p = "titan"
    K.ship_mats(p, "ship_hull", "#e6dfcf", "#c99a2e", "#24262a")
    S.pbr("titan_char", "ship_dark", "#3a3c40", tile=4.5)
    rng = G.rnd(161)
    secs = [(24.0, 0.8, 0.6, -0.2, 0.3, 0.6), (18.0, 5.0, 2.8, 0.0, 0.3, 0.55), (8.0, 10.0, 4.8, 0.2, 0.3, 0.55),
            (-4.0, 12.6, 5.8, 0.3, 0.28, 0.6), (-14.0, 13.0, 6.0, 0.3, 0.26, 0.65), (-17.0, 12.4, 5.8, 0.3, 0.26, 0.68)]
    mfn = lambda s, k: "titan_char" if (k == "side" and s % 2 == 1) or k in ("bottom", "bch") else f"{p}_hull"
    parts = [K.loft("hull", secs, mfn, coll)]
    parts += [K.band("band1", secs, 17.4, 16.4, f"{p}_livery", coll, only=("top", "tch")),
              K.band("band2", secs, -6.0, -7.0, f"{p}_livery", coll, only=("top", "tch")),
              K.band("band3", secs, 4.0, 3.0, "titan_char", coll, only=("top", "tch"))]
    deck = [(y, w, 1.4, top_z(secs, y) + 0.55, 0.3, 0.7) for y, w in ((16.0, 3.0), (8.0, 6.0), (0.0, 7.6), (-8.0, 8.0), (-16.8, 7.8))]
    parts.append(K.loft("deck", deck, lambda s, k: "titan_char" if k == "side" else f"{p}_hull", coll))
    dz = lambda y: top_z(deck, y)
    parts += K.canopy("canopy", [(19.4, 0.8, 0.3, top_z(secs, 19.4) + 0.12, 0.3, 0.6), (18.0, 2.6, 0.7, top_z(secs, 18.0) + 0.4, 0.3, 0.55),
                                 (16.6, 2.8, 0.7, top_z(secs, 16.6) + 0.45, 0.3, 0.55)], coll, bars=2)
    bridge = [(-10.4, 4.0, 1.8, dz(-10.4) + 0.8, 0.3, 0.6), (-11.6, 5.4, 2.6, dz(-11.6) + 1.2, 0.3, 0.65),
              (-15.4, 5.6, 2.6, dz(-15.4) + 1.2, 0.3, 0.7), (-16.6, 5.0, 2.2, dz(-16.6) + 1.1, 0.3, 0.75)]
    parts.append(K.loft("bridge", bridge, lambda s, k: "titan_char" if k == "side" else f"{p}_hull", coll))
    bt = top_z(bridge, -13.4)
    bridge2 = [(-11.9, 3.2, 1.3, bt + 0.6, 0.3, 0.6), (-12.7, 4.0, 1.5, bt + 0.7, 0.3, 0.65), (-15.6, 4.0, 1.5, bt + 0.7, 0.3, 0.7)]
    parts.append(K.loft("bridge2", bridge2, lambda s, k: f"{p}_hull" if k != "top" else f"{p}_livery", coll))
    glows, empties, debris = [], [], {}
    glows += lights_row("bwin_a", -2.2, 2.2, -11.45, dz(-11.6) + 1.6, 9, coll)
    glows += lights_row("bwin_b", -1.5, 1.5, -11.85, top_z(bridge2, -12.2) - 0.45, 6, coll)
    for k, (x, z) in enumerate([(x, z) for z in (1.8, -1.0) for x in (-4.5, -1.5, 1.5, 4.5)]):
        objs, e = K.engine(f"tt_eng_{k}", (x, -16.5, z), 1.25, 4.0, f"{p}_dark", coll=coll, ring_mat=f"{p}_livery")
        if abs(x) > 4:
            debris.setdefault(f"engines_{'l' if x < 0 else 'r'}", []).extend(objs)
        else:
            parts += objs
        empties.append(e)
    for k, y in enumerate((8.0, 1.0)):
        objs, emp = turret(p, f"tur{k}", (0, y, dz(y)), 2, 5.6, 0.22, 3.4, coll, mat="titan_char")
        parts += objs
        empties += emp
    by = K.interp(secs, 15.0)
    objs, emp = turret(p, "tur_v", (0, 15.0, by[3] - by[2] / 2), 2, 5.0, 0.22, -3.0, coll, mat="titan_char")
    parts += objs
    empties += emp
    # missile factory on the spine: a block with glowing vents
    fy = -5.6
    parts.append(S.ybox("fab", (4.6, 4.4, 1.5), (0, fy, dz(fy) + 0.7), "titan_char", coll=coll))
    parts.append(S.ybox("fab_top", (3.6, 3.4, 0.3), (0, fy, dz(fy) + 1.6), f"{p}_hull", coll=coll))
    for k in range(5):
        glows.append(S.ybox(f"fab_vent{k}", (0.3, 2.4, 0.08), ((k - 2) * 0.65, fy, dz(fy) + 1.8), "EMIT_amber", coll=coll))
    for side in (-1, 1):
        glows.append(S.ybox(f"fab_side{side}", (0.06, 3.2, 0.5), (side * 2.33, fy, dz(fy) + 0.8), "EMIT_amber", coll=coll))
    hw = half_w(secs, -5.0)
    for side, nm in ((-1, "l"), (1, "r")):
        spon = [S.ybox(f"spon_{nm}", (3.4, 8.0, 3.8), (side * (hw + 1.3), -5.4, 0.0), "titan_char", coll=coll),
                S.ybox(f"spontrim_{nm}", (3.46, 0.6, 3.86), (side * (hw + 1.3), -8.6, 0.0), f"{p}_livery", coll=coll)]
        objs, emp = mrack(p, f"rack_{nm}", (side * (hw + 1.3), -1.1, 0.0), 3, 3, 0.85, 0.85, 0.6, coll, house=f"{p}_livery", hps=3)
        debris[f"sponson_{nm}"] = spon + objs
        empties += emp
        hwy = half_w(secs, 6.0)
        glows.append(S.beam(f"teal_{nm}", (side * (half_w(secs, 16.0) + 0.02), 16.0, -0.2), (side * (hwy + 0.02), 6.0, -0.2), 0.12,
                            "EMIT_engine_cyan", coll))
        glows.append(S.beam(f"teal2_{nm}", (side * (half_w(secs, 4.0) + 0.02), 4.0, 0.8), (side * (half_w(secs, -2.0) + 0.02), -2.0, 0.8), 0.12,
                            "EMIT_engine_cyan", coll))
        for k, y in enumerate((-12.0, -14.5)):
            glows.append(S.ybox(f"tealr_{nm}{k}", (0.08, 1.8, 0.14), (side * (half_w(secs, y) + 0.02), y, -1.3), "EMIT_engine_cyan", coll=coll))
        pd = []
        for k, y in enumerate((11.0, -12.0)):
            hwy = half_w(secs, y)
            pd.append(S.ybox(f"pd_{nm}{k}", (1.1, 1.3, 0.9), (side * (hwy + 0.3), y, 1.2), "titan_char", coll=coll))
            pd.append(S.ycyl(f"pd_{nm}{k}_b", 0.09, 1.6, (side * (hwy + 0.3), y + 1.4, 1.3), "gun_metal", n=8, coll=coll))
        debris[f"pd_{nm}"] = pd
        o, gl = mast(f"mast_{nm}", (side * 1.6, -14.4, top_z(bridge2, -14.4)), 2.8 if side < 0 else 2.0, coll)
        parts += o
        glows.append(gl)
    hwb = half_w(secs, -12.0)
    for ob, side in K.wing("blade", [(hwb - 0.5, -7.5), (hwb + 7.0, -15.8), (hwb + 7.0, -17.4), (hwb - 0.5, -13.6)], -0.6, 0.45,
                           f"{p}_hull", coll, tip_mat=f"{p}_livery", tip_frac=0.18):
        debris.setdefault(f"blade_{'r' if side > 0 else 'l'}", []).append(ob)
    for side, nm in ((-1, "l"), (1, "r")):
        debris[f"blade_{nm}"].append(S.beam(f"bladeedge_{nm}", (side * (hwb - 0.3), -7.4, -0.6), (side * (hwb + 7.0), -15.7, -0.6), 0.3,
                                            f"{p}_livery", coll))
    o, gl = mast("mast_c", (0, -13.0, top_z(bridge2, -13.0)), 3.4, coll, dish=2.6)
    parts += o
    glows.append(gl)
    parts.append(G.sphere("dome", 0.75, (0, -15.0, top_z(bridge2, -15.0) + 0.5), f"{p}_hull", seg=14, rings=8, coll=coll))
    parts.append(G.sphere("dome2", 1.0, (0, 4.6, dz(4.6) + 0.6), f"{p}_hull", seg=14, rings=8, coll=coll))
    gl, le = K.nav_lights(p, (-(hwb + 7.0), -16.6, -0.6), (hwb + 7.0, -16.6, -0.6), coll, r=0.18)
    glows += gl
    empties += le
    ys = (14.0, 10.0, 6.0, -10.0, -13.0, -15.5)
    glows += side_lights("slamp", ys, [half_w(secs, y) for y in ys], 2.0, coll)
    parts.append(S.ybox("hazb", (3.0, 0.6, 0.06), (0, 12.0, top_z(secs, 12.0) + 0.04), "ship_hazard", coll=coll))
    parts += K.surface_greebles("gr", secs, -16.5, 17.0, 150, rng, [f"{p}_hull", "titan_char", "gun_metal"], coll, (0.25, 0.9))
    parts += K.surface_greebles("grd", deck, -16.0, 14.0, 50, rng, [f"{p}_dark", "gun_metal", f"{p}_livery"], coll, (0.2, 0.7), on=("top",))
    empties.append(G.empty("COCKPIT_eye", (0, 17.4, top_z(secs, 17.4) + 0.75), coll=coll, size=0.3))
    return K.finish_ship("titan", parts, debris, glows, empties, coll)


BUILDERS = {"sparrow": sparrow, "police": police, "pirate_hulk": pirate_hulk, "pirate_raider": pirate_raider,
            "pirate_interceptor": pirate_interceptor, "trader": trader, "mule": mule, "wanderer": wanderer,
            "cobra": cobra, "falcon": falcon, "barracuda": barracuda, "corvette": corvette, "titan": titan}


# ------------------------------------------------------------------ previews
def studio():
    w = bpy.data.worlds.new("STUDIO")
    bpy.context.scene.world = w
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = G.hexrgb("#2b2d31") + (1,)
    bg.inputs["Strength"].default_value = 1.0
    # 0.2.48: reflections see a studio (bright softbox above, a light band at the horizon, dark floor) so the
    # steel reads as steel; the camera still sees the flat grey backdrop
    nt = w.node_tree
    out = next(n for n in nt.nodes if n.type == "OUTPUT_WORLD")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs["Vector"])
    cr = nt.nodes.new("ShaderNodeValToRGB")
    nt.links.new(sep.outputs["Z"], cr.inputs["Fac"])
    els = cr.color_ramp.elements
    els[0].position, els[0].color = 0.0, G.hexrgb("#15171a") + (1,)
    els[1].position, els[1].color = 1.0, G.hexrgb("#e8eef6") + (1,)
    for pos, col in ((0.42, "#2a2d32"), (0.5, "#8d949e"), (0.56, "#3a3e45"), (0.8, "#59606a"), (0.92, "#d6dde6")):
        e = els.new(pos)
        e.color = G.hexrgb(col) + (1,)
    studio_bg = nt.nodes.new("ShaderNodeBackground")
    studio_bg.inputs["Strength"].default_value = 1.6
    nt.links.new(cr.outputs["Color"], studio_bg.inputs["Color"])
    lp = nt.nodes.new("ShaderNodeLightPath")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(lp.outputs["Is Camera Ray"], mix.inputs["Fac"])
    nt.links.new(studio_bg.outputs["Background"], mix.inputs[1])
    nt.links.new(bg.outputs["Background"], mix.inputs[2])
    nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])
    S.star_light_dir((0.5, -0.6, -0.65), energy=4.0, color="#fff4e6")
    rim = bpy.data.lights.new("RIM", "SUN")
    rim.energy = 2.0
    rim.color = G.hexrgb("#9fc8ff")
    ro = bpy.data.objects.new("RIM", rim)
    bpy.context.scene.collection.objects.link(ro)
    ro.rotation_mode = "QUATERNION"
    ro.rotation_quaternion = Vector((-0.6, 0.7, -0.2)).normalized().to_track_quat("-Z", "Y")


def previews(sid, root):
    R.setup_render((960, 540))
    try:
        bpy.context.scene.eevee.taa_render_samples = 24
    except Exception:
        pass
    studio()
    lod0 = [o for o in root.children_recursive if o.type == "MESH" and not any(t in o.name for t in ("_LOD1", "_LOD2", "colonly"))]
    for o in root.children_recursive:
        if o.type == "MESH" and o not in lod0:
            o.hide_render = True
    mn, mx = R.bbox(lod0)
    c = (mn + mx) / 2
    size = max((mx - mn).x, (mx - mn).y, (mx - mn).z)
    views = {"top": ((c.x, c.y, c.z + 200), (0, 0, 0)), "side": ((c.x + 200, c.y, c.z), None), "front": ((c.x, c.y + 200, c.z), None)}
    for nm, (loc, _) in views.items():
        cam = R.camera(loc=loc, target=tuple(c), lens=50, ortho=size * 1.15)
        if nm == "top":
            cam.rotation_euler = (0, 0, math.radians(-90))
        cam.data.clip_end = 1000
        R.render(os.path.join(G.RENDERS, "previews", f"ship_{sid}_{nm}.png"))
    cam = R.frame_objects(lod0, yaw=-35, pitch=20, lens=45, margin=1.05)
    cam.data.clip_end = 1000
    R.render(os.path.join(G.RENDERS, "previews", f"ship_{sid}_hero.png"))
    # fixed-scale side view for the lineup (70 m frame)
    cam = R.camera(loc=(200, -2, 0), target=(0, -2, 0), lens=50, ortho=70)
    cam.data.clip_end = 1000
    R.render(os.path.join(G.RENDERS, "previews", f"ship_{sid}_lineup.png"))


if __name__ == "__main__":
    os.makedirs(os.path.join(G.BLEND, "ships"), exist_ok=True)
    summary = {}
    for sid in ONLY:
        G.reset()
        S.std_space_mats()
        coll = G.collection(sid)
        root, stats = BUILDERS[sid](coll)
        summary[sid] = stats
        K.export_ship(root, os.path.join(SHIPS, f"{sid}.gltf"))
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(G.BLEND, "ships", f"{sid}.blend"))
        if not NO_RENDER:
            previews(sid, root)
    print("SUMMARY", summary)
    print("DONE")
