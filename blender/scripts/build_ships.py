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
ALL = ["sparrow", "police", "pirate_hulk", "pirate_raider", "pirate_interceptor", "trader", "mule", "wanderer", "falcon", "corvette"]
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
    K.ship_mats(p, "hull_panels", "#ece6dc", "#ee7a26", "#6a6e75")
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
    K.ship_mats(p, "hull_panels", "#eef2f8", "#2f6fd0", "#4a5a78")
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
    K.ship_mats(p, "hull_dark", "#9aa0a8", "#b8262a", "#202124")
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
    K.ship_mats(p, "hull_dark", "#3a3b40", "#c0242c", "#18181b")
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
    K.ship_mats(p, "hull_panels", "#ece8de", "#e8b52a", "#3a3d42", tile=6)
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
                S.pbr(mn, "hull_dark", cols[int(mn.split('_')[-1])], tile=4)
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
    K.ship_mats(p, "hull_panels", "#d9dde2", "#efc23a", "#3a4048")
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
                S.pbr(mn, "hull_dark", cols[int(mn[-1])], tile=4)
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
    K.ship_mats(p, "hull_panels", "#eef1ec", "#3caa6a", "#3b4442")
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


# Falcon: a fighter - forward-swept wings, twin tail fins, two wing-root cannons, four missiles, graphite/teal.
def falcon(coll):
    p = "falcon"
    K.ship_mats(p, "hull_dark", "#4a5058", "#22c0cf", "#17191d")
    rng = G.rnd(91)
    secs = [(8.0, 0.25, 0.25, 0.0, 0.3, 0.6), (5.5, 1.8, 0.9, 0.0, 0.35, 0.5), (2.0, 2.8, 1.4, 0.1, 0.35, 0.45),
            (-2.5, 3.2, 1.6, 0.1, 0.32, 0.5), (-6.0, 2.8, 1.4, 0.05, 0.3, 0.6), (-6.8, 2.2, 1.2, 0.05, 0.3, 0.6)]
    parts = [K.loft("hull", secs, K.mfn_default(p), coll)]
    parts += [K.band("band1", secs, 6.6, 5.9, f"{p}_livery", coll), K.band("band2", secs, -3.2, -4.4, f"{p}_livery", coll, only=("top", "tch"))]
    parts += K.canopy("canopy", [(4.2, 0.3, 0.15, top_z(secs, 4.2) + 0.04, 0.3, 0.6), (3.0, 1.1, 0.45, top_z(secs, 3.0) + 0.18, 0.35, 0.5),
                                 (1.4, 1.2, 0.5, top_z(secs, 1.4) + 0.2, 0.35, 0.5), (0.2, 0.9, 0.3, top_z(secs, 0.2) + 0.1, 0.35, 0.6)], coll, bars=1)
    glows, empties, debris = [], [], {}
    for side, nm in ((-1, "l"), (1, "r")):
        objs, e = K.engine(f"fc_eng_{nm}", (side * 0.95, -4.0, 0.05), 0.8, 3.4, f"{p}_dark", coll=coll)
        debris[f"engine_{nm}"] = objs
        empties.append(e)
    # forward-swept wing: root aft, tip forward
    for ob, side in K.wing("wing", [(1.4, -5.4), (7.2, -1.4), (7.4, 0.2), (1.4, -2.4)], -0.05, 0.24, f"{p}_hull", coll,
                           tip_mat=f"{p}_livery", tip_frac=0.16, dihedral=-4):
        debris.setdefault(f"wing_{'r' if side > 0 else 'l'}", []).append(ob)
    for side, nm in ((-1, "l"), (1, "r")):
        fin = S.ybox(f"fin_{nm}", (0.18, 2.2, 1.7), (side * 1.3, -5.6, top_z(secs, -5.6) + 0.7), f"{p}_livery",
                     coll=coll, rot=(math.radians(-22), side * math.radians(-14), 0))
        parts.append(fin)
        g, hp = K.gun(f"fc_gun_{nm}", (side * 2.4, -0.6, -0.15), 3.0, 0.12, coll)
        parts += g
        empties.append(hp)
        for k in range(2):
            x = side * (3.6 + 1.2 * k)
            empties.append(G.empty(f"HARDPOINT_missile_{nm}{k}", (x, -2.2 + 0.6 * k, -0.45), coll=coll, size=0.3))
            debris[f"wing_{nm}"].append(S.ybox(f"msl_{nm}{k}", (0.3, 1.8, 0.3), (x, -3.0 + 0.6 * k, -0.45), "gun_metal", coll=coll))
        ln = S.beam(f"teal_{nm}", (side * 1.5, -2.6, 0.12), (side * 7.1, -0.6, 0.12 - 0.2), 0.06, "EMIT_engine_cyan", coll)
        debris[f"wing_{nm}"].append(ln)
    gl, le = K.nav_lights(p, (-7.3, -0.6, -0.1), (7.3, -0.6, -0.1), coll, r=0.1)
    glows += gl
    empties += le
    parts += K.surface_greebles("gr", secs, -6.0, 3.0, 30, rng, [f"{p}_hull", f"{p}_dark"], coll, (0.1, 0.4))
    empties.append(G.empty("COCKPIT_eye", (0, 2.0, top_z(secs, 2.0) + 0.3), coll=coll, size=0.3))
    return K.finish_ship("falcon", parts, debris, glows, empties, coll)


# Corvette: the heavy all-rounder - a broad arrowhead hull, three cannons, a dorsal bridge, three engines, ivory/gold.
def corvette(coll):
    p = "corvette"
    K.ship_mats(p, "hull_panels", "#e6e1d6", "#d6a431", "#2b2733")
    rng = G.rnd(101)
    secs = [(14.0, 0.5, 0.4, 0.0, 0.3, 0.7), (10.5, 4.0, 1.8, 0.1, 0.3, 0.6), (5.0, 7.6, 2.8, 0.2, 0.3, 0.55),
            (-2.0, 10.0, 3.2, 0.2, 0.28, 0.55), (-9.0, 10.6, 3.2, 0.2, 0.26, 0.6), (-12.0, 9.4, 2.8, 0.15, 0.26, 0.65),
            (-12.8, 8.2, 2.4, 0.1, 0.26, 0.68)]
    parts = [K.loft("hull", secs, K.mfn_default(p), coll)]
    parts += [K.band("band1", secs, 8.0, 6.4, f"{p}_livery", coll), K.band("band2", secs, -5.0, -7.0, f"{p}_livery", coll),
              K.band("band3", secs, 12.8, 12.2, f"{p}_livery", coll, only=("top", "tch"))]
    spine = [(y, 2.0, 0.3, top_z(secs, y) + 0.1, 0.3, 0.8) for y in (9.0, 5.0, 0.0, -5.0, -10.0, -12.0)]
    parts.append(K.loft("spine", spine, lambda s, k: f"{p}_dark", coll))
    bz = top_z(secs, -1.0)
    bridge = [(2.4, 2.4, 0.8, bz + 0.6, 0.3, 0.6), (0.0, 3.6, 1.4, bz + 0.9, 0.3, 0.6), (-3.5, 3.8, 1.4, bz + 0.9, 0.3, 0.65),
              (-5.0, 3.2, 1.1, bz + 0.7, 0.3, 0.7)]
    parts.append(K.loft("bridge", bridge, lambda s, k: f"{p}_hull" if k != "top" else f"{p}_dark", coll))
    parts += K.canopy("canopy", [(9.0, 0.6, 0.25, top_z(secs, 9.0) + 0.08, 0.3, 0.6), (7.6, 2.2, 0.8, top_z(secs, 7.6) + 0.35, 0.3, 0.55),
                                 (6.0, 2.4, 0.9, top_z(secs, 6.0) + 0.4, 0.3, 0.55), (4.8, 1.9, 0.6, top_z(secs, 4.8) + 0.25, 0.3, 0.6)], coll)
    glows, empties, debris = [], [], {}
    objs, e = K.engine("cv_eng_c", (0, -11.6, 0.4), 1.6, 3.6, f"{p}_dark", coll=coll)
    parts += objs
    empties.append(e)
    for side, nm in ((-1, "l"), (1, "r")):
        objs, e = K.engine(f"cv_eng_{nm}", (side * 3.6, -10.6, 0.1), 1.3, 4.2, f"{p}_livery", coll=coll)
        debris[f"engine_{nm}"] = objs
        empties.append(e)
    for ob, side in K.wing("wing", [(4.8, -2.0), (10.5, -9.0), (10.5, -11.4), (4.8, -11.0)], -0.6, 0.45, f"{p}_hull", coll,
                           tip_mat=f"{p}_livery", tip_frac=0.22, dihedral=-5):
        debris.setdefault(f"wing_{'r' if side > 0 else 'l'}", []).append(ob)
    g, hp = K.gun("cv_ngun", (0, 11.2, -0.95), 3.4, 0.16, coll)
    parts += g
    empties.append(hp)
    for side, nm in ((-1, "l"), (1, "r")):
        g, hp = K.gun(f"cv_wgun_{nm}", (side * 6.2, -3.0, -0.7), 3.6, 0.15, coll)
        debris[f"wing_{nm}"] += g
        empties.append(hp)
        for k in range(3):
            empties.append(G.empty(f"HARDPOINT_missile_{nm}{k}", (side * (7.4 + 0.7 * k), -7.0, -0.9), coll=coll, size=0.3))
        debris[f"wing_{nm}"].append(S.ybox(f"mpod_{nm}", (2.4, 2.6, 0.6), (side * 8.1, -7.8, -0.95), f"{p}_dark", coll=coll))
    gl, le = K.nav_lights(p, (-10.5, -10.2, -0.6), (10.5, -10.2, -0.6), coll, r=0.16)
    glows += gl
    empties += le
    for k in range(6):
        glows.append(S.ybox(f"bwin{k}", (0.06, 0.6, 0.28), (1.85 * (1 if k % 2 else -1), 0.6 - (k // 2) * 1.4, bz + 1.0), "EMIT_amber", coll=coll))
    for k, (x, z) in enumerate(((-3.2, -0.3), (3.2, -0.3))):
        parts.append(S.ybox(f"haz{k}", (0.05, 2.0, 0.4), (x * 1.55, 2.0, z), "ship_hazard", coll=coll))
    parts.append(S.beam("antenna", (-1.4, -4.4, bz + 1.6), (-1.4, -4.4, bz + 3.2), 0.1, "gun_metal", coll))
    glows.append(G.sphere("ant_light", 0.12, (-1.4, -4.4, bz + 3.25), "EMIT_nav_red", seg=8, rings=6, coll=coll))
    parts += K.surface_greebles("gr", secs, -12.0, 9.0, 80, rng, [f"{p}_hull", f"{p}_dark", "gun_metal"], coll, (0.2, 0.8))
    empties.append(G.empty("COCKPIT_eye", (0, 6.6, top_z(secs, 6.6) + 0.6), coll=coll, size=0.3))
    return K.finish_ship("corvette", parts, debris, glows, empties, coll)


BUILDERS = {"sparrow": sparrow, "police": police, "pirate_hulk": pirate_hulk, "pirate_raider": pirate_raider,
            "pirate_interceptor": pirate_interceptor, "trader": trader, "mule": mule, "wanderer": wanderer,
            "falcon": falcon, "corvette": corvette}


# ------------------------------------------------------------------ previews
def studio():
    w = bpy.data.worlds.new("STUDIO")
    bpy.context.scene.world = w
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = G.hexrgb("#2b2d31") + (1,)
    bg.inputs["Strength"].default_value = 1.0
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
