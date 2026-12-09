"""0.2.36: the planetary spaceport (concept/planet/spaceport_approach_terran.png, spaceport_buildings_sheet.png).

Run: blender -b --factory-startup -P blender/scripts/build_spaceport.py -- [--no-render] [--style concord]
Out: assets/architecture/spaceport.gltf, blender/spaceport.blend, renders/previews/spaceport_*.png
     0.2.51 --style concord: assets/architecture/spaceport_concord.gltf (concept/concord/concord_spaceport.png): the
     Azure Concord's port on the same layout - an arched shell hangar of pearl ribs, a needle tower with a disc,
     glass domes instead of fuel tanks, a round terminal, landing pads, teal runway lights.

Layout (1 unit = 1 m, Blender +Y = Godot -Z = along the runway toward the hangar, pivot = runway threshold centre):
  runway      70 m wide, threshold at y = 0, far end at y = 1200, surface top z = 0.25
  apron       concrete around the hangar, y 1195..1495
  hangar      front face y = 1240, door 84 m x 34 m, interior to y = 1345, turntable pad centre (0, 1300)
  approach    light masts on the centreline every 60 m out to y = -900 (APPR_00 nearest the threshold)
Nodes Godot looks for: DOCK_pad (ship rests here), DOCK_door (door centre on the floor), TURNTABLE (spins the
docked ship round to face the door), ANIM_radar (turns), APPR_nn (sequenced strobes), BEACON_* materials (blink),
*-colonly boxes (collision), LIGHT_* (hangar lamps).
Material names hull / livery come from lib_space like the stations (Godot keeps them as they are here).
"""
import bpy
import math
import os
import sys
from mathutils import Vector

sys.path.insert(0, os.path.dirname(__file__))
import lib_geo as G
import lib_space as S
import lib_render as R

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
NO_RENDER = "--no-render" in ARGV
STYLE = ARGV[ARGV.index("--style") + 1] if "--style" in ARGV else "standard"
CONCORD = STYLE == "concord"

RW = 70.0          # runway width
RL = 1200.0        # runway length
HF = RL + 40.0     # hangar front face
HD = 105.0         # hangar interior depth
DOOR_W, DOOR_H = 84.0, 34.0
PAD_Y = HF + 60.0


def mats():
    S.std_space_mats()
    S.pbr("concrete", "ground/concrete", "#ffffff", tile=20)
    S.pbr("concrete_dark", "ground/concrete", "#8a8c90", tile=20)
    G.mat("paint_white", "#e9e9e4", rough=0.7)
    G.mat("paint_yellow", "#e8b52a", rough=0.7)
    G.mat("rubber", "#1c1d20", rough=0.9)
    G.mat("railing", "#d9a92a", rough=0.5, metal=0.6)
    S.glow("EMIT_green", "#3bff7a", 10)
    S.glow("EMIT_red", "#ff3030", 10)
    S.glow("EMIT_warm", "#ffd08a", 7)
    S.glow("EMIT_lamp", "#fff2d0", 14)
    S.glow("EMITANIM_appr", "#ffffff", 16)
    S.glow("EMITANIM_beacon_red", "#ff2a2a", 20)
    S.glow("EMIT_teal", "#2ff0d8", 12)
    G.mat("dome_glass", "#a8dcea", rough=0.08, metal=0.3, emit="#ffd8a0", emit_strength=0.5)
    G.mat("pearl", "#eef0ec", rough=0.35)
    G.mat("gold_trim", "#c9a032", rough=0.35, metal=0.8)
    if CONCORD:
        S.set_tint("hull", "#eef0ec")
        S.set_tint("livery", "#1fb8a8")


def B(name, size, c, m, coll, rot=None):
    return S.ybox(name, size, c, m, coll=coll, rot=rot)


# ------------------------------------------------------------------ runway, apron, lights
def runway(coll):
    geo, glows = [], []
    geo.append(B("runway", (RW, RL + 40, 0.5), (0, RL / 2, 0.0), "concrete", coll))
    for sx in (-1, 1):
        geo.append(B(f"shoulder{sx}", (12, RL + 40, 0.4), (sx * (RW / 2 + 6), RL / 2, -0.05), "concrete_dark", coll))
    z = 0.27
    # threshold piano keys: 6 stripes each side of the centreline
    for sx in (-1, 1):
        for i in range(6):
            x = sx * (5 + i * 4.6)
            geo.append(B(f"key{sx}_{i}", (2.6, 40, 0.04), (x, 30, z), "paint_white", coll))
    geo.append(B("thr_bar", (RW - 4, 2.5, 0.04), (0, 4, z), "paint_white", coll))
    # aiming point blocks and touchdown zone bars
    for sx in (-1, 1):
        geo.append(B(f"aim{sx}", (8, 50, 0.04), (sx * 13, 320, z), "paint_white", coll))
        for y in (160, 470, 620):
            for k in range(3 if y < 300 else 2):
                geo.append(B(f"tdz{sx}_{y}_{k}", (1.8, 22, 0.04), (sx * (10 + k * 3.2), y, z), "paint_white", coll))
    # centreline dashes and side stripes
    y = 80.0
    while y < RL - 60:
        geo.append(B(f"cl{int(y)}", (1.2, 30, 0.04), (0, y, z), "paint_white", coll))
        y += 60
    for sx in (-1, 1):
        geo.append(B(f"edge{sx}", (1.0, RL, 0.04), (sx * (RW / 2 - 2), RL / 2, z), "paint_white", coll))
        # yellow lead-in line to the hangar door
    geo.append(B("lead_in", (1.0, HF - RL + 10, 0.04), (0, (RL + HF) / 2, z), "paint_yellow", coll))
    # edge lights every 60 m, green threshold row, red end row
    y = 0.0
    while y <= RL:
        for sx in (-1, 1):
            geo.append(S.ycyl(f"elp{int(y)}{sx}", 0.25, 0.6, (sx * (RW / 2 + 2), y, 0.3), "metal_dark", n=6, axis="Z"))
            glows.append(B(f"el{int(y)}{sx}", (0.7, 0.7, 0.45), (sx * (RW / 2 + 2), y, 0.75), "EMIT_teal" if CONCORD else "EMIT_orange", coll))
        y += 60
    for i in range(12):
        x = -RW / 2 + 3 + i * (RW - 6) / 11
        glows.append(B(f"thr_l{i}", (1.0, 0.8, 0.4), (x, -3, 0.45), "EMIT_green", coll))
        glows.append(B(f"end_l{i}", (1.0, 0.8, 0.4), (x, RL + 15, 0.45), "EMIT_red", coll))
    # glide-slope lights (PAPI-like boxes) on the left of the touchdown zone
    for i in range(4):
        glows.append(B(f"papi{i}", (2.0, 1.2, 1.0), (-RW / 2 - 14 - i * 4, 320, 0.8), "EMIT_white", coll))
        geo.append(B(f"papib{i}", (2.4, 1.6, 0.6), (-RW / 2 - 14 - i * 4, 320, 0.3), "metal_dark", coll))
    return geo, glows


def apron(coll):
    geo = [B("apron", (380, 300, 0.4), (0, HF + 105, -0.02), "concrete", coll)]
    # taxi marking box in front of the hangar
    for sx in (-1, 1):
        geo.append(B(f"apr_line{sx}", (1.0, 50, 0.04), (sx * (DOOR_W / 2 - 4), HF - 25, 0.2), "paint_yellow", coll))
    geo.append(B("apr_hold", (DOOR_W - 8, 1.2, 0.04), (0, HF - 50, 0.2), "paint_yellow", coll))
    return geo


def approach_masts(coll, root):
    """Light masts on the extended centreline; each mast's lamps are one node APPR_nn (Godot runs a strobe
    sequence toward the threshold)."""
    geo = []
    for i in range(15):
        y = -60.0 - i * 60.0
        h = 5.0
        geo.append(S.ycyl(f"mast{i}", 0.35, h, (0, y, h / 2), "hull", n=8, axis="Z"))
        geo.append(B(f"mbase{i}", (2.2, 2.2, 0.8), (0, y, 0.4), "hazard", coll))
        geo.append(B(f"bar{i}", (9.0, 0.5, 0.5), (0, y, h), "metal_dark", coll))
        lamps = []
        for k in range(-2, 3):
            lamps.append(B(f"lamp{i}_{k}", (0.9, 0.9, 0.9), (k * 2.0, y, h + 0.6), "EMITANIM_appr", coll))
        j = S.join_named(lamps, "APPR_%02d" % i, root)
    return geo


# ------------------------------------------------------------------ hangar
def hangar(coll, root):
    geo, glows = [], []
    base_w, top_w, H = 150.0, 122.0, 48.0
    y0, y1 = HF, HF + HD + 10
    body = G.prism("hangar_body", [(-base_w / 2, 0), (base_w / 2, 0), (top_w / 2, H), (-top_w / 2, H)], y1 - y0,
                   (0, (y0 + y1) / 2, 0), "hull", coll, axis="Y")
    # the bay: chamfered door opening through the front, a slightly bigger box room behind it
    ch = 8.0
    door = G.prism("door_cut", [(-DOOR_W / 2, -1), (DOOR_W / 2, -1), (DOOR_W / 2, DOOR_H - ch), (DOOR_W / 2 - ch, DOOR_H),
                                (-DOOR_W / 2 + ch, DOOR_H), (-DOOR_W / 2, DOOR_H - ch)], 30, (0, y0, 0), None, coll, axis="Y")
    S.boolean_diff(body, door)
    room = B("room_cut", (DOOR_W + 10, HD, DOOR_H + 6), (0, y0 + 6 + HD / 2, (DOOR_H + 6) / 2 - 1), None, coll)
    S.boolean_diff(body, room)
    geo.append(body)
    # roof step, vents, antennas
    geo.append(B("roof_block", (90, 70, 9), (0, y0 + 55, H + 4.5), "hull", coll))
    geo.append(B("roof_cap", (70, 40, 3), (0, y0 + 55, H + 10.5), "hull_dark", coll))
    for i, (x, y) in enumerate(((-30, y0 + 30), (28, y0 + 40), (-12, y0 + 80), (32, y0 + 85))):
        geo.append(B(f"vent{i}", (10, 8, 4), (x, y, H + 11), "metal_dark", coll))
    for i, (x, hh) in enumerate(((-6, 22), (0, 30), (7, 18))):
        geo.append(S.ycyl(f"ant{i}", 0.4, hh, (x, y0 + 60, H + 12 + hh / 2), "metal_bright", n=6, axis="Z"))
        glows.append(B(f"antl{i}", (1.0, 1.0, 1.0), (x, y0 + 60, H + 12 + hh), "EMITANIM_beacon_red", coll))
    # side annexes
    for sx in (-1, 1):
        geo.append(B(f"annex{sx}", (22, 70, 18), (sx * (base_w / 2 + 8), y0 + 50, 9), "hull", coll))
        geo.append(B(f"annex_roof{sx}", (18, 60, 2), (sx * (base_w / 2 + 8), y0 + 50, 19), "hull_dark", coll))
        glows.append(B(f"annex_win{sx}", (0.4, 40, 3), (sx * (base_w / 2 + 19.1), y0 + 50, 12), "windows", coll))
        geo.append(B(f"pier_door{sx}", (8, 1, 6), (sx * (DOOR_W / 2 + 14), y0 - 0.6, 3), "hull_dark", coll))
        glows.append(B(f"pier_lamp{sx}", (6, 0.4, 0.8), (sx * (DOOR_W / 2 + 14), y0 - 1.2, 7), "EMIT_warm", coll))
    # orange diagonal stripes on the facade (as in the concept)
    for sx in (-1, 1):
        x_in = sx * (DOOR_W / 2 + 6)
        pts = [(x_in, 2), (x_in + sx * 10, 2), (x_in + sx * 32, H - 4), (x_in + sx * 22, H - 4)]
        if sx < 0:
            pts = pts[::-1]
        geo.append(G.prism(f"stripe{sx}", pts, 0.6, (0, y0 - 0.35, 0), "livery", coll, axis="Y"))
    # hazard frame round the opening and the lifted door panel in the header
    t = 2.0
    for (x, z, w, h) in ((-DOOR_W / 2 - t / 2, (DOOR_H - ch) / 2, t, DOOR_H - ch), (DOOR_W / 2 + t / 2, (DOOR_H - ch) / 2, t, DOOR_H - ch),
                         (0, DOOR_H + t / 2, DOOR_W - 2 * ch, t)):
        geo.append(B(f"hz_{x}_{z}", (w, 1.2, h), (x, y0 - 0.5, z), "hazard", coll))
    geo.append(B("door_panel", (DOOR_W - 4, 3, 5), (0, y0 + 3, DOOR_H + 1.5), "hull_dark", coll))
    for sx in (-1, 1):
        glows.append(B(f"door_gl{sx}", (2.4, 1.2, 2.4), (sx * (DOOR_W / 2 + 3), y0 - 1.0, DOOR_H - 4),
                       "EMITANIM_dock_green" if sx < 0 else "EMITANIM_dock_red", coll))
    # interior: floor, wall ribs, ceiling light strips, control windows on the back wall, side machinery
    yi0, yi1 = y0 + 6, y0 + 6 + HD
    geo.append(B("bay_floor", (DOOR_W + 10, HD + 6, 0.4), (0, (y0 + yi1) / 2, 0.0), "tunnel_floor", coll))
    for i in range(7):
        y = yi0 + 6 + i * (HD - 12) / 6
        for sx in (-1, 1):
            geo.append(B(f"rib{i}{sx}", (2.0, 2.5, DOOR_H + 4), (sx * (DOOR_W / 2 + 4), y, (DOOR_H + 4) / 2), "metal_dark", coll))
        geo.append(B(f"crib{i}", (DOOR_W + 10, 2.5, 2.0), (0, y, DOOR_H + 3.6), "metal_dark", coll))
        glows.append(B(f"clight{i}", (30, 1.2, 0.4), (0, y + 4, DOOR_H + 2.4), "EMIT_lamp", coll))
    glows.append(B("ctrl_win", (40, 0.4, 5), (0, yi1 - 0.4, 14), "EMIT_cyan", coll))
    geo.append(B("ctrl_sill", (44, 2, 1), (0, yi1 - 1.5, 11), "hull_dark", coll))
    for i, (x, y, w, d, h) in enumerate(((-38, y0 + 30, 8, 14, 6), (-38, y0 + 60, 8, 10, 9), (38, y0 + 40, 8, 18, 5),
                                         (37, y0 + 80, 10, 10, 7), (-36, y0 + 92, 10, 8, 4))):
        geo.append(B(f"mach{i}", (w, d, h), (x, y, h / 2), "hull_dark" if i % 2 else "metal_dark", coll))
        glows.append(B(f"machl{i}", (w * 0.6, 0.3, 0.6), (x, y - d / 2 - 0.2, h * 0.7), "EMIT_cyan" if i % 2 else "EMIT_orange", coll))
    for sx in (-1, 1):
        for k in range(6):
            glows.append(B(f"floor_gl{sx}{k}", (0.8, 4, 0.12), (sx * 30, yi0 + 8 + k * 15, 0.26), "EMITANIM_dock_green" if sx < 0 else "EMITANIM_dock_red", coll))
    # turntable: disc + orange chevrons + ring; its own node
    tt = [S.ycyl("tt_disc", 24, 0.5, (0, 0, 0.3), "tunnel_floor", n=48, axis="Z"),
          S.ycyl("tt_ring", 25, 0.3, (0, 0, 0.2), "hazard", n=48, axis="Z")]
    for k in (-1, 1):
        for j in range(3):
            pts = [(-6, 0), (0, 6), (6, 0), (6, -3), (0, 3), (-6, -3)]
            pr = G.prism(f"chev{k}_{j}", [(px, k * py + k * j * 7 - k * 4) for px, py in (pts if k > 0 else pts[::-1])],
                         0.06, (0, 0, 0.56), "livery", coll)
            tt.append(pr)
    turntable = S.join_named(tt, "TURNTABLE", root)
    turntable.location = (0, PAD_Y, 0)
    # hangar lamps
    for i, y in enumerate((y0 + 20, y0 + 55, y0 + 90)):
        L = G.point_light(f"LIGHT_bay_{i}", (0, y, DOOR_H - 2), energy_w=30000, color="#ffe9c8", radius=2, coll=coll)
        L.parent = root
    cols = [G.colbox("hangar_l", ((base_w - DOOR_W) / 2 - 2, HD + 16, H), (-(DOOR_W / 2 + (base_w - DOOR_W) / 4 + 1), y0 + (HD + 10) / 2, 0), coll),
            G.colbox("hangar_r", ((base_w - DOOR_W) / 2 - 2, HD + 16, H), ((DOOR_W / 2 + (base_w - DOOR_W) / 4 + 1), y0 + (HD + 10) / 2, 0), coll),
            G.colbox("hangar_top", (base_w, HD + 16, H - DOOR_H - 2), (0, y0 + (HD + 10) / 2, DOOR_H + 2), coll),
            G.colbox("hangar_back", (base_w, 8, H), (0, yi1 + 6, 0), coll)]
    for sx in (-1, 1):
        cols.append(G.colbox(f"annex{sx}", (22, 70, 18), (sx * (base_w / 2 + 8), y0 + 50, 0), coll))
    return geo, glows, cols


# ------------------------------------------------------------------ other buildings
def tower(coll, x, y):
    geo, glows = [], []
    geo.append(B("tw_base", (16, 16, 4), (x, y, 2), "hull_dark", coll))
    geo.append(S.ycyl("tw_shaft", 6, 40, (x, y, 22), "hull", n=16, axis="Z"))
    geo.append(S.ycyl("tw_band", 6.15, 6, (x, y, 26), "livery", n=16, axis="Z"))
    for k in range(5):
        glows.append(B(f"tw_win{k}", (0.4, 1.2, 2.0), (x - 6.1, y, 8 + k * 7), "EMIT_cyan", coll))
    geo.append(S.ycyl("tw_floor", 10, 2, (x, y, 43), "hull_dark", n=8, axis="Z"))
    glows.append(S.ycyl("tw_cab", 11, 6, (x, y, 47), "windows", n=8, axis="Z", r2=12))
    geo.append(S.ycyl("tw_roof", 12.5, 1.5, (x, y, 50.8), "hull", n=8, axis="Z"))
    geo.append(S.ycyl("tw_mast", 0.6, 10, (x, y, 56), "metal_bright", n=6, axis="Z"))
    glows.append(S.ycyl("tw_beacon", 1.4, 2.0, (x, y, 62), "EMITANIM_beacon_red", n=8, axis="Z"))
    cols = [G.colbox("tower", (14, 14, 52), (x, y, 0), coll)]
    return geo, glows, cols


def fuel_tanks(coll, x, y):
    geo, glows = [], []
    for i in range(3):
        cy = y + i * 21
        geo.append(G.sphere(f"tank{i}", 9.0, (x, cy, 12), "hull", seg=20, rings=12))
        geo.append(S.ycyl(f"tank_band{i}", 9.05, 2.6, (x, cy, 12), "livery", n=20, axis="Z"))
        for lx in (-5, 5):
            for ly in (-5, 5):
                geo.append(S.ycyl(f"tleg{i}{lx}{ly}", 0.6, 6, (x + lx, cy + ly, 3), "metal_dark", n=6, axis="Z"))
    geo.append(S.ycyl("pipe_a", 1.0, 64, (x - 11, y + 21, 3), "metal_bright", n=8, axis="Y"))
    geo.append(S.ycyl("pipe_b", 0.8, 64, (x + 11, y + 21, 5), "metal_bright", n=8, axis="Y"))
    geo.append(B("catwalk", (3, 64, 0.4), (x, y + 21, 21.5), "railing", coll))
    geo.append(B("tank_pad", (30, 72, 0.6), (x, y + 21, 0.3), "concrete_dark", coll))
    glows.append(B("tank_lamp", (0.8, 0.8, 0.8), (x, y + 21, 22.5), "EMITANIM_beacon_red", coll))
    cols = [G.colbox("tanks", (20, 64, 22), (x, y + 21, 0), coll)]
    return geo, glows, cols


def radar(coll, root, x, y):
    geo = []
    geo.append(B("rd_base", (14, 14, 6), (x, y, 3), "hull", coll))
    geo.append(B("rd_stripe", (14.2, 3, 2), (x, y, 4), "livery", coll))
    geo += S.truss("rd_truss", (x, y, 6), (x, y, 20), 6, "metal_dark", coll=coll)
    head = [S.ycyl("rd_hub", 1.6, 4, (0, 0, 2), "hull_dark", n=10, axis="Z"),
            G.cyl("rd_dish", 11, 4.5, (0, 0, 0), "hull", n=24, r2=2.0, cap=False, rot=(math.radians(70), 0, 0)),
            S.ycyl("rd_feed", 0.35, 8, (0, -3.5, 7), "metal_bright", n=6, axis="Y")]
    head[1].location = (0, 2.5, 5)
    h = S.join_named(head, "ANIM_radar", root)
    h.location = (x, y, 20)
    cols = [G.colbox("radar", (14, 14, 20), (x, y, 0), coll)]
    return geo, cols


def terminal(coll, x, y):
    geo, glows = [], []
    geo.append(B("term", (46, 30, 13), (x, y, 6.5), "hull", coll))
    geo.append(B("term_lower", (46.4, 30.4, 4), (x, y, 2), "hull_dark", coll))
    glows.append(B("term_win1", (40, 0.4, 3), (x, y - 15.1, 9), "windows", coll))
    glows.append(B("term_win2", (0.4, 24, 3), (x - 23.1, y, 9), "windows", coll))
    geo.append(B("term_stripe", (8, 0.5, 13), (x + 16, y - 15.2, 6.5), "livery", coll, rot=(0, math.radians(-25), 0)))
    geo.append(B("term_roofunit", (14, 10, 3), (x + 8, y + 4, 14.5), "metal_dark", coll))
    geo.append(S.ycyl("term_ant", 0.3, 12, (x - 14, y + 8, 19), "metal_bright", n=6, axis="Z"))
    glows.append(B("term_door", (6, 0.4, 3.5), (x - 6, y - 15.3, 1.9), "EMIT_cyan", coll))
    cols = [G.colbox("terminal", (46, 30, 15), (x, y, 0), coll)]
    return geo, glows, cols


def containers(coll, x, y):
    geo = []
    rng = G.rnd(7)
    cols_m = ["livery", "hull", "hull_dark", "hull_rusty"]
    for row in range(3):
        for k in range(4):
            stack = rng.randint(1, 3)
            for s in range(stack):
                geo.append(B(f"ct{row}{k}{s}", (2.6, 12, 2.6), (x + k * 3.2, y + row * 13.5, 1.3 + s * 2.65),
                             cols_m[rng.randint(0, 3)], coll))
    cols = [G.colbox("containers", (14, 40, 8), (x + 4.8, y + 13.5, 0), coll)]
    return geo, cols


# ------------------------------------------------------------------ 0.2.51: the Concord's buildings
def hangar_concord(coll, root):
    """An arched shell hangar: a half cylinder along the runway with pearl ribs and a glowing teal door frame.
    Same door, bay, turntable and nodes as the standard hangar, so Godot drives it the same way."""
    geo, glows = [], []
    Rh, H = 66.0, 66.0
    y0, y1 = HF, HF + HD + 10
    body = S.ycyl("hangar_body", Rh, y1 - y0, (0, (y0 + y1) / 2, 0), "hull", n=40)
    S.boolean_diff(body, B("under_cut", (Rh * 2 + 10, y1 - y0 + 10, Rh + 5), (0, (y0 + y1) / 2, -(Rh + 5) / 2), None, coll))
    ch = 8.0
    door = G.prism("door_cut", [(-DOOR_W / 2, -1), (DOOR_W / 2, -1), (DOOR_W / 2, DOOR_H - ch), (DOOR_W / 2 - ch, DOOR_H),
                                (-DOOR_W / 2 + ch, DOOR_H), (-DOOR_W / 2, DOOR_H - ch)], 30, (0, y0, 0), None, coll, axis="Y")
    S.boolean_diff(body, door)
    room = B("room_cut", (DOOR_W + 10, HD, DOOR_H + 6), (0, y0 + 6 + HD / 2, (DOOR_H + 6) / 2 - 1), None, coll)
    S.boolean_diff(body, room)
    geo.append(body)
    # ribs: arches across the shell every 16 m, the first one a gold-trimmed portal
    for i in range(8):
        y = y0 + 1.5 + i * (y1 - y0 - 3) / 7
        rib = G.torus(f"arch{i}", Rh + 1.2, 1.6 if i else 2.4, (0, y, 0), "pearl" if i else "gold_trim", n=40, nr=6,
                      rot=(math.pi / 2, 0, 0))
        S.boolean_diff(rib, B(f"arch_cut{i}", (Rh * 2 + 10, 10, Rh + 5), (0, y, -(Rh + 5) / 2), None, coll))
        geo.append(rib)
    # a teal light band along the crown and the long sides
    glows.append(B("crown_light", (3.0, y1 - y0 - 6, 0.6), (0, (y0 + y1) / 2, Rh + 1.1), "EMIT_teal", coll))
    for sx in (-1, 1):
        a = math.radians(35)
        glows.append(B(f"side_light{sx}", (0.6, y1 - y0 - 6, 2.0), (sx * Rh * math.cos(a), (y0 + y1) / 2, Rh * math.sin(a)),
                       "EMIT_teal", coll, rot=(0, sx * (math.pi / 2 - a), 0)))
    # front face round the door: teal frame, the lifted door panel, guide lights
    t = 2.0
    for (x, z, w, h) in ((-DOOR_W / 2 - t / 2, (DOOR_H - ch) / 2, t, DOOR_H - ch), (DOOR_W / 2 + t / 2, (DOOR_H - ch) / 2, t, DOOR_H - ch),
                         (0, DOOR_H + t / 2, DOOR_W - 2 * ch, t)):
        glows.append(B(f"tf_{x}_{z}", (w, 1.2, h), (x, y0 - 0.5, z), "EMIT_teal", coll))
    geo.append(B("door_panel", (DOOR_W - 4, 3, 5), (0, y0 + 3, DOOR_H + 1.5), "hull_dark", coll))
    for sx in (-1, 1):
        glows.append(B(f"door_gl{sx}", (2.4, 1.2, 2.4), (sx * (DOOR_W / 2 + 3), y0 - 1.0, DOOR_H - 4),
                       "EMITANIM_dock_green" if sx < 0 else "EMITANIM_dock_red", coll))
        geo.append(B(f"pier_door{sx}", (8, 1, 6), (sx * (DOOR_W / 2 + 14), y0 - 0.6, 3), "hull_dark", coll))
        glows.append(B(f"pier_lamp{sx}", (6, 0.4, 0.8), (sx * (DOOR_W / 2 + 14), y0 - 1.2, 7), "EMIT_warm", coll))
    # interior as in the standard hangar
    yi0, yi1 = y0 + 6, y0 + 6 + HD
    geo.append(B("bay_floor", (DOOR_W + 10, HD + 6, 0.4), (0, (y0 + yi1) / 2, 0.0), "tunnel_floor", coll))
    for i in range(7):
        y = yi0 + 6 + i * (HD - 12) / 6
        for sx in (-1, 1):
            geo.append(B(f"rib{i}{sx}", (2.0, 2.5, DOOR_H + 4), (sx * (DOOR_W / 2 + 4), y, (DOOR_H + 4) / 2), "metal_dark", coll))
        geo.append(B(f"crib{i}", (DOOR_W + 10, 2.5, 2.0), (0, y, DOOR_H + 3.6), "metal_dark", coll))
        glows.append(B(f"clight{i}", (30, 1.2, 0.4), (0, y + 4, DOOR_H + 2.4), "EMIT_lamp", coll))
    glows.append(B("ctrl_win", (40, 0.4, 5), (0, yi1 - 0.4, 14), "EMIT_teal", coll))
    for sx in (-1, 1):
        for k in range(6):
            glows.append(B(f"floor_gl{sx}{k}", (0.8, 4, 0.12), (sx * 30, yi0 + 8 + k * 15, 0.26), "EMITANIM_dock_green" if sx < 0 else "EMITANIM_dock_red", coll))
    tt = [S.ycyl("tt_disc", 24, 0.5, (0, 0, 0.3), "tunnel_floor", n=48, axis="Z"),
          S.ycyl("tt_ring", 25, 0.3, (0, 0, 0.2), "EMIT_teal", n=48, axis="Z")]
    for k in (-1, 1):
        for j in range(3):
            pts = [(-6, 0), (0, 6), (6, 0), (6, -3), (0, 3), (-6, -3)]
            tt.append(G.prism(f"chev{k}_{j}", [(px, k * py + k * j * 7 - k * 4) for px, py in (pts if k > 0 else pts[::-1])],
                              0.06, (0, 0, 0.56), "livery", coll))
    turntable = S.join_named(tt, "TURNTABLE", root)
    turntable.location = (0, PAD_Y, 0)
    for i, y in enumerate((y0 + 20, y0 + 55, y0 + 90)):
        L = G.point_light(f"LIGHT_bay_{i}", (0, y, DOOR_H - 2), energy_w=30000, color="#e8fff8", radius=2, coll=coll)
        L.parent = root
    side = Rh - DOOR_W / 2
    cols = [G.colbox("hangar_l", (side - 2, HD + 16, 50), (-(DOOR_W / 2 + side / 2 + 1), y0 + (HD + 10) / 2, 0), coll),
            G.colbox("hangar_r", (side - 2, HD + 16, 50), ((DOOR_W / 2 + side / 2 + 1), y0 + (HD + 10) / 2, 0), coll),
            G.colbox("hangar_top", (Rh * 1.6, HD + 16, Rh - DOOR_H - 2), (0, y0 + (HD + 10) / 2, DOOR_H + 2), coll),
            G.colbox("hangar_back", (Rh * 2, 8, Rh * 0.9), (0, yi1 + 6, 0), coll)]
    return geo, glows, cols


def needle_tower(coll, x, y):
    geo, glows = [], []
    geo.append(S.ycyl("nt_base", 9, 6, (x, y, 3), "hull", n=16, axis="Z", r2=6))
    geo.append(S.ycyl("nt_shaft", 3.2, 66, (x, y, 37), "hull", n=16, axis="Z", r2=2.4))
    for k in range(3):
        geo.append(S.ycyl(f"nt_band{k}", 3.3 - k * 0.3, 1.5, (x, y, 18 + k * 18), "livery", n=16, axis="Z"))
    geo.append(S.ycyl("nt_disc_lo", 15, 2.0, (x, y, 70), "hull", n=24, axis="Z", r2=8))
    glows.append(S.ycyl("nt_cab", 15.2, 4.5, (x, y, 73.2), "windows", n=24, axis="Z", r2=13))
    geo.append(S.ycyl("nt_disc_hi", 13.5, 2.0, (x, y, 76.4), "hull", n=24, axis="Z", r2=4))
    glows.append(S.ycyl("nt_ring", 15.4, 0.6, (x, y, 71.2), "EMIT_teal", n=24, axis="Z"))
    geo.append(S.ycyl("nt_spire", 1.2, 22, (x, y, 88), "pearl", n=8, axis="Z", r2=0.2))
    glows.append(S.ycyl("nt_beacon", 1.2, 2.0, (x, y, 100), "EMITANIM_beacon_red", n=8, axis="Z"))
    cols = [G.colbox("tower", (10, 10, 70), (x, y, 0), coll), G.colbox("tower_disc", (28, 28, 9), (x, y, 69), coll)]
    return geo, glows, cols


def domes(coll, x, y):
    geo, glows = [], []
    for i, (dx, dy, r) in enumerate(((0, 0, 16.0), (-6, 34, 11.0), (8, 60, 9.0))):
        d = G.sphere(f"dome{i}", r, (x + dx, y + dy, 0), "dome_glass", seg=28, rings=16)
        S.boolean_diff(d, B(f"dome_cut{i}", (r * 2 + 4, r * 2 + 4, r + 2), (x + dx, y + dy, -(r + 2) / 2), None, coll))
        glows.append(d)
        geo.append(S.ycyl(f"dome_ring{i}", r + 1.2, 1.6, (x + dx, y + dy, 0.8), "hull", n=28, axis="Z"))
        glows.append(S.ycyl(f"dome_glow{i}", r + 1.3, 0.4, (x + dx, y + dy, 1.7), "EMIT_teal", n=28, axis="Z"))
        for k in range(6):
            a = 2 * math.pi * k / 6
            rib = G.torus(f"dome_rib{i}_{k}", r + 0.15, 0.25, (x + dx, y + dy, 0), "pearl", n=24, nr=4,
                          rot=(math.pi / 2, 0, a))
            S.boolean_diff(rib, B(f"dome_rcut{i}_{k}", (r * 2 + 4, r * 2 + 4, r + 2), (x + dx, y + dy, -(r + 2) / 2), None, coll))
            geo.append(rib)
    geo.append(S.ycyl("dome_walk", 2.0, 60, (x, y + 30, 1.5), "pearl", n=10, axis="Y"))
    cols = [G.colbox("domes", (30, 80, 16), (x, y + 30, 0), coll)]
    return geo, glows, cols


def round_terminal(coll, x, y):
    geo, glows = [], []
    geo.append(S.ycyl("rt_body", 24, 10, (x, y, 5), "hull", n=32, axis="Z", r2=22))
    glows.append(S.ycyl("rt_win", 22.3, 3.2, (x, y, 7.5), "windows", n=32, axis="Z"))
    geo.append(S.ycyl("rt_roof", 23, 2, (x, y, 11), "hull", n=32, axis="Z", r2=16))
    geo.append(S.ycyl("rt_band", 24.2, 1.2, (x, y, 2.5), "livery", n=32, axis="Z"))
    d = G.sphere("rt_dome", 12, (x, y, 11.5), "dome_glass", seg=24, rings=12)
    S.boolean_diff(d, B("rt_dcut", (30, 30, 14), (x, y, 11.5 - 7), None, coll))
    glows.append(d)
    glows.append(B("rt_door", (8, 0.4, 3.5), (x, y - 23.6, 1.9), "EMIT_teal", coll))
    cols = [G.colbox("terminal", (46, 46, 14), (x, y, 0), coll)]
    return geo, glows, cols


def pads(coll, x, y):
    geo, glows = [], []
    for i in range(2):
        cy = y + i * 46
        geo.append(S.ycyl(f"pad{i}", 18, 0.6, (x, cy, 0.3), "concrete_dark", n=32, axis="Z"))
        glows.append(G.torus(f"pad_ring{i}", 15, 0.5, (x, cy, 0.62), "EMIT_teal", n=32, nr=4))
        geo.append(B(f"pad_h{i}a", (2, 12, 0.08), (x - 4, cy, 0.64), "paint_white", coll))
        geo.append(B(f"pad_h{i}b", (2, 12, 0.08), (x + 4, cy, 0.64), "paint_white", coll))
        geo.append(B(f"pad_h{i}c", (8, 2, 0.08), (x, cy, 0.64), "paint_white", coll))
    return geo, glows


def assemble():
    coll = G.collection("spaceport")
    root = bpy.data.objects.new("spaceport", None)
    coll.objects.link(root)
    geo, glows, cols = [], [], []
    g, l = runway(coll)
    geo += g + apron(coll)
    glows += l
    geo += approach_masts(coll, root)
    g, l, c = (hangar_concord if CONCORD else hangar)(coll, root)
    geo += g
    glows += l
    cols += c
    builds = ((needle_tower, (150, HF - 150)), (domes, (-150, HF - 140)), (round_terminal, (150, HF + 60))) if CONCORD else \
        ((tower, (150, HF - 150)), (fuel_tanks, (-150, HF - 120)), (terminal, (150, HF + 60)))
    for fn, args in builds:
        g, l, c = fn(coll, *args)
        geo += g
        glows += l
        cols += c
    g, c = radar(coll, root, 205, HF - 50)
    geo += g
    cols += c
    if CONCORD:
        g, l = pads(coll, -160, HF + 30)
        geo += g
        glows += l
    else:
        g, c = containers(coll, -158, HF + 40)
        geo += g
        cols += c
    S.join_named(geo + glows, "spaceport_mesh", root)
    for c in cols:
        c.parent = root
    G.empty("DOCK_pad", (0, PAD_Y, 1.0), coll=coll, size=10, parent=root)
    G.empty("DOCK_door", (0, HF, 0.25), coll=coll, size=10, parent=root)
    return root


def preview(root):
    R.setup_render((1280, 720))
    sc = bpy.context.scene
    R.world("#9cc4ec", 0.8)
    R.sun(energy=4.0, rot=(52, 0, -35), color="#fff0d8")
    gp = R.ground_plane(6000, "#7a6a9a" if CONCORD else "#5d7a3a")
    gp.location = (0, 600, -0.1)
    mesh = bpy.data.objects["spaceport_mesh"]
    shots = {"approach": ((40, -650, 70), (0, 700, 0)), "hangar": ((-90, HF - 160, 40), (0, HF + 50, 15)),
             "bay": ((0, HF - 80, 9), (0, HF + 60, 6)), "top": None}
    for nm, v in shots.items():
        if v is None:
            cam = R.camera("CAMTOP", (0, 600, 3000), (0, 600, 0.01), lens=40, ortho=1800)
        else:
            cam = R.camera("CAM_" + nm, v[0], v[1], lens=35)
        cam.data.clip_end = 20000
        sc.camera = cam
        R.render(os.path.join(G.RENDERS, "previews", f"spaceport{'_concord' if CONCORD else ''}_{nm}.png"))
    bpy.data.objects.remove(gp, do_unlink=True)


if __name__ == "__main__":
    G.reset()
    mats()
    root = assemble()
    saved = G.scale_lights_for_export(root)
    G.export_gltf(root, os.path.join(G.ASSETS, "architecture", "spaceport_concord.gltf" if CONCORD else "spaceport.gltf"))
    G.restore_lights(saved)
    print("spaceport tris", S.tri_count(bpy.data.objects["spaceport_mesh"]))
    if not NO_RENDER:
        preview(root)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(G.BLEND, "spaceport_concord.blend" if CONCORD else "spaceport.blend"))
    print("DONE")
