"""Task 1: space stations with docking slots.

Run: blender -b --factory-startup -P blender/scripts/build_stations.py -- [--only ring,mining,spindle] [--no-render]
0.2.51: spindle = the Azure Concord's station (concept/concord/concord_station.png): a long needle spine with three
habitat discs threaded on it, a bulbous docking head with the slot at the front, radiator fins and a mast at the back.
Out: assets/architecture/station_<kind>.gltf (LOD0/1/2 meshes, -colonly boxes, DOCK_/LIGHT_/BEACON_ nodes),
     blender/stations.blend, renders/previews/station_*.png

Station axis = Blender Y (Godot Z). Docking slot mouth faces Blender +Y (Godot -Z).
Slot 90 m wide (X) x 40 m high (Z), 200 m deep. DOCK_slot = mouth centre, DOCK_pad = where a docked ship rests.
Material names `hull`, `livery` are recoloured per station by Godot (system JSON: hull_tint, livery).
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
ONLY = ARGV[ARGV.index("--only") + 1].split(",") if "--only" in ARGV else ["ring", "mining"]
NO_RENDER = "--no-render" in ARGV

SLOT_W, SLOT_H, SLOT_D = 90.0, 40.0, 200.0


# ------------------------------------------------------------------ shared: slot + tunnel
def slot_cutter(front_y):
    return S.ybox("cutter", (SLOT_W, SLOT_D + 2, SLOT_H), (0, front_y - SLOT_D / 2 + 1, 0))


def tunnel_details(front_y, coll, d):
    """Ribs, guide lights and the landing pad inside the slot. Returns (geo, lights, glow objs)."""
    geo, glows = [], []
    back_y = front_y - SLOT_D
    n_ribs = [3, 6, 10][d]
    for i in range(n_ribs):
        y = front_y - 12 - i * (SLOT_D - 30) / max(1, n_ribs - 1)
        for (sx, sz, w, h) in ((0, SLOT_H / 2 - 1.5, SLOT_W, 3), (0, -SLOT_H / 2 + 1.5, SLOT_W, 3),
                               (SLOT_W / 2 - 1.5, 0, 3, SLOT_H), (-SLOT_W / 2 + 1.5, 0, 3, SLOT_H)):
            geo.append(S.ybox(f"rib{i}_{sx}_{sz}", (w, 3, h), (sx, y, sz), "metal_dark", coll=coll))
    if d >= 1:
        # guide light strips: green on the left wall, red on the right (seen from outside), white on ceiling
        for k in range([0, 8, 16][d]):
            y = front_y - 6 - k * (SLOT_D - 20) / 16
            glows.append(S.ybox(f"gl_l{k}", (0.8, 4, 1.2), (-SLOT_W / 2 + 0.6, y, -SLOT_H / 2 + 6), "EMITANIM_dock_green", coll=coll))
            glows.append(S.ybox(f"gl_r{k}", (0.8, 4, 1.2), (SLOT_W / 2 - 0.6, y, -SLOT_H / 2 + 6), "EMITANIM_dock_red", coll=coll))
            glows.append(S.ybox(f"gl_c{k}", (20, 3, 0.6), (0, y, SLOT_H / 2 - 0.4), "EMIT_white", coll=coll))
    # landing pad with hazard border
    pad_y = back_y + 45
    geo.append(S.ybox("pad", (50, 50, 1.5), (0, pad_y, -SLOT_H / 2 + 0.75), "tunnel_floor", coll=coll))
    if d >= 1:
        for sx in (-26, 26):
            geo.append(S.ybox(f"padh{sx}", (2, 50, 1.6), (sx, pad_y, -SLOT_H / 2 + 0.8), "hazard", coll=coll))
        geo.append(S.ybox("hangar_back", (SLOT_W - 6, 4, SLOT_H - 6), (0, back_y + 2, 0), "hull_dark", coll=coll))
        glows.append(S.ybox("hangar_win", (40, 0.6, 6), (0, back_y + 4.3, 4), "EMIT_cyan", coll=coll))
    return geo, glows, Vector((0, pad_y, -SLOT_H / 2 + 6))


def slot_frame(front_y, coll, d, outer_w=SLOT_W + 16, outer_h=SLOT_H + 16):
    geo, glows = [], []
    t = 8
    for (x, z, w, h) in ((0, SLOT_H / 2 + t / 2, outer_w, t), (0, -SLOT_H / 2 - t / 2, outer_w, t),
                         (SLOT_W / 2 + t / 2, 0, t, SLOT_H), (-SLOT_W / 2 - t / 2, 0, t, SLOT_H)):
        geo.append(S.ybox(f"frame_{x}_{z}", (w, 4, h), (x, front_y + 1.5, z), "hazard", coll=coll))
    if d >= 1:
        for sx in (-1, 1):
            for sz in (-1, 1):
                m = "EMITANIM_dock_green" if sx < 0 else "EMITANIM_dock_red"
                glows.append(S.ybox(f"corner_{sx}_{sz}", (5, 3, 5),
                                    (sx * (SLOT_W / 2 + 4), front_y + 4, sz * (SLOT_H / 2 + 4)), m, coll=coll))
    return geo, glows


# ------------------------------------------------------------------ ring station
def ring_mesh(name, R_, w, h, n, coll):
    """Ring around the Y axis with a rectangular cross-section: outer face = windows, inner = hull_dark,
    front/back faces = hull."""
    import bmesh
    bm = bmesh.new()
    rings = []
    for i in range(n):
        a = 2 * math.pi * i / n
        c, s = math.cos(a), math.sin(a)
        pts = []
        for (r, y) in ((R_ - h / 2, -w / 2), (R_ + h / 2, -w / 2), (R_ + h / 2, w / 2), (R_ - h / 2, w / 2)):
            pts.append(bm.verts.new((r * c, y, r * s)))
        rings.append(pts)
    faces_mat = []
    for i in range(n):
        A, B = rings[i], rings[(i + 1) % n]
        for j, mi in zip(range(4), (0, 1, 0, 2)):  # back(windows) / outer(hull) / front(windows) / inner(dark)
            f = bm.faces.new((A[j], B[j], B[(j + 1) % 4], A[(j + 1) % 4]))
            faces_mat.append((f, mi))
    for f, mi in faces_mat:
        f.material_index = mi
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = G._obj(name, bm, None, coll)
    for mn in ("windows", "hull", "hull_dark"):
        ob.data.materials.append(G.MATS[mn])
    return ob


RR, RW, RH = 430.0, 110.0, 70.0      # ring radius, width along the axis, radial thickness
HUB_R, HUB_LEN = 110.0, 260.0


def build_ring(d, coll):
    """d = detail: 2 = LOD0, 1 = LOD1, 0 = LOD2."""
    rng = G.rnd(42)
    geo, glows = [], []
    nseg = [24, 48, 96][d]
    geo.append(ring_mesh("ring", RR, RW, RH, nseg, coll))
    # pressure modules alternating big (with livery band) and small radiator blocks
    nmod = [0, 12, 24][d]
    for i in range(nmod):
        a = 2 * math.pi * (i + 0.5) / nmod
        c, s = math.cos(a), math.sin(a)
        big = i % 2 == 0
        size = (46, RW + 18, RH + 18) if big else (22, RW + 6, RH + 34)
        r = RR + (0 if big else 10)
        geo.append(S.ybox(f"mod{i}", size, (r * c, 0, r * s), "hull", coll=coll, rot=(0, -a + math.pi / 2, 0)))
        if big:
            geo.append(S.ybox(f"band{i}", (12, RW + 19, RH + 19), (r * c, 0, r * s), "livery", coll=coll,
                              rot=(0, -a + math.pi / 2, 0)))
    # rails: pipes along both rims of the ring
    if d >= 1:
        for side in (-1, 1):
            for k, rr in enumerate((RR - RH / 2 + 6, RR + RH / 2 - 6)):
                geo.append(G.torus(f"rail{side}_{k}", rr, 3.5, (0, side * (RW / 2 + 4), 0), "metal_bright", n=nseg, nr=6,
                                   rot=(math.pi / 2, 0, 0), coll=coll))
    # spokes: dark box + livery collars + parallel trusses
    for i in range(4):
        a = math.radians(45 + 90 * i)
        c, s = math.cos(a), math.sin(a)
        r0, r1 = HUB_R - 5, RR - RH / 2
        geo.append(S.beam(f"spoke{i}", (r0 * c, 0, r0 * s), (r1 * c, 0, r1 * s), 34, "hull_dark", coll))
        if d >= 1:
            for k, (ra, rb) in enumerate(((HUB_R + 5, HUB_R + 30), (r1 - 30, r1 - 8),
                                          ((r0 + r1) / 2 - 10, (r0 + r1) / 2 + 10))):
                geo.append(S.beam(f"spokec{i}_{k}", (ra * c, 0, ra * s), (rb * c, 0, rb * s), 44,
                                  "livery" if k < 2 else "hull", coll))
        if d >= 2:
            for side in (-1, 1):
                off = Vector((0, side * 34, 0))
                geo += S.truss(f"strut{i}{side}", Vector(((HUB_R + 30) * c, 0, (HUB_R + 30) * s)) + off,
                               Vector(((r1 - 30) * c, 0, (r1 - 30) * s)) + off, 9, "metal_dark", coll, step=16)
    # hub: drum along Y, front at +Y
    front_y = HUB_LEN / 2
    nh = 8 if d < 2 else 24
    hub = S.ycyl("hub", HUB_R, HUB_LEN, (0, 0, 0), "hull", n=nh, coll=coll)
    S.boolean_diff(hub, slot_cutter(front_y))
    geo.append(hub)
    for k, (y, h, dr, m) in enumerate(((front_y - 12, 18, 8, "livery"), (front_y - 90, 10, 5, "hull_dark"),
                                        (-front_y + 60, 10, 5, "hull_dark"), (-front_y + 20, 18, 8, "livery"))):
        if d == 0 and k in (1, 2):
            continue
        r_ = S.ycyl(f"rim{k}", HUB_R + dr, h, (0, y, 0), m, n=nh, coll=coll)
        if k in (0, 1):   # rims are solid discs: cut the slot through the ones in front of the pad
            S.boolean_diff(r_, slot_cutter(front_y))
        geo.append(r_)
    geo.append(S.ycyl("hub_back", HUB_R * 0.8, 50, (0, -front_y - 25, 0), "hull_dark", n=nh, r2=HUB_R * 0.45, coll=coll))
    fg, fgl = slot_frame(front_y, coll, d)
    geo += fg
    glows += fgl
    tg, tgl, pad = tunnel_details(front_y, coll, d)
    geo += tg
    glows += tgl
    # front face: a raised plate ring and a ring of lights around the rim
    if d >= 1:
        for i in range(16):
            a = 2 * math.pi * i / 16
            glows.append(S.ybox(f"rimlight{i}", (5, 2, 5),
                                ((HUB_R - 4) * math.cos(a), front_y + 3.5, (HUB_R - 4) * math.sin(a)),
                                "EMIT_white" if i % 2 else "EMIT_cyan", coll=coll))
    # antenna mast + dish at the back
    geo.append(S.ycyl("mast", 3, 160, (0, -front_y - 120, 0), "metal_bright", n=8, coll=coll))
    if d >= 1:
        geo.append(S.ycyl("dish", 34, 14, (0, -front_y - 70, 0), "metal_bright", n=16, r2=4, coll=coll))
        glows.append(G.sphere("BEACON_mast_glow", 3, (0, -front_y - 202, 0), "EMITANIM_beacon_red", seg=8, rings=6,
                              coll=coll))
    # solar wings out of the ring between spokes
    if d >= 1:
        for i in range(4):
            a = math.radians(90 * i)
            c, s = math.cos(a), math.sin(a)
            base = Vector(((RR + RH / 2) * c, 0, (RR + RH / 2) * s))
            tip = Vector(((RR + RH / 2 + 270) * c, 0, (RR + RH / 2 + 270) * s))
            geo.append(S.beam(f"smast{i}", base, tip, 7, "metal_bright", coll))
            for k in range(3):
                pc = base + (tip - base) * (0.25 + 0.27 * k)
                for side in (-1, 1):
                    geo.append(S.ybox(f"panel{i}_{k}_{side}", (64, 110, 1.5), pc + Vector((0, side * 62, 0)), "solar",
                                      coll=coll, rot=(0, -a + math.pi / 2, 0)))
    # greebles: aligned blocks on the hub skin and the ring's outer/inner faces
    if d >= 1:
        pts = []
        for k in range([0, 70, 260][d]):
            a = rng.random() * 2 * math.pi
            y = -front_y + 30 + rng.random() * (HUB_LEN - 60)
            n = Vector((math.cos(a), 0, math.sin(a)))
            pts.append((n * HUB_R * 0.985 + Vector((0, y, 0)), n))
        for k in range([0, 90, 360][d]):
            a = rng.random() * 2 * math.pi
            r = RR + RH / 2 if rng.random() < 0.5 else RR - RH / 2
            n = Vector((math.cos(a), 0, math.sin(a))) * (1 if r > RR else -1)
            pts.append((Vector((r * math.cos(a), (rng.random() - 0.5) * RW * 0.8, r * math.sin(a))), n))
        geo += S.greebles("gr", pts, rng, ["hull", "hull_dark", "metal_dark", "livery"], (4, 14), coll)
        for i in range(8):
            a = 2 * math.pi * i / 8
            glows.append(G.sphere(f"nav{i}", 3, ((RR + RH / 2 + 3) * math.cos(a), 0, (RR + RH / 2 + 3) * math.sin(a)),
                                  "EMITANIM_beacon_white" if i % 2 else "EMITANIM_beacon_red", seg=8, rings=6, coll=coll))
    return geo, glows, front_y, pad


def ccol(name, size, loc, coll, rot=None):
    """Centred collision box -> <name>-colonly (Godot builds a StaticBody3D from it)."""
    ob = S.ybox(name + "-colonly", size, loc, None, coll=coll, rot=rot)
    ob.display_type = "WIRE"
    ob.hide_render = True
    return ob


def ring_collision(coll):
    fy = HUB_LEN / 2
    D = 2 * HUB_R
    side_w = (D - SLOT_W) / 2
    tb = (D - SLOT_H) / 2
    cols = [ccol("hub_top", (D, HUB_LEN, tb), (0, 0, SLOT_H / 2 + tb / 2), coll),
            ccol("hub_bot", (D, HUB_LEN, tb), (0, 0, -SLOT_H / 2 - tb / 2), coll),
            ccol("hub_l", (side_w, HUB_LEN, SLOT_H), (-SLOT_W / 2 - side_w / 2, 0, 0), coll),
            ccol("hub_r", (side_w, HUB_LEN, SLOT_H), (SLOT_W / 2 + side_w / 2, 0, 0), coll),
            ccol("hub_plug", (SLOT_W, HUB_LEN - SLOT_D, SLOT_H), (0, fy - SLOT_D - (HUB_LEN - SLOT_D) / 2, 0), coll)]
    r0, r1 = HUB_R, RR - RH / 2
    for i in range(4):
        a = math.radians(45 + 90 * i)
        rm = (r0 + r1) / 2
        cols.append(ccol(f"spoke{i}", (r1 - r0, 44, 44), (rm * math.cos(a), 0, rm * math.sin(a)), coll, rot=(0, -a, 0)))
    n = 24
    for i in range(n):
        a = 2 * math.pi * (i + 0.5) / n
        cols.append(ccol(f"ring{i}", (2 * RR * math.tan(math.pi / n) + 6, RW + 18, RH + 18),
                         (RR * math.cos(a), 0, RR * math.sin(a)), coll, rot=(0, -a - math.pi / 2, 0)))
    return cols


# ------------------------------------------------------------------ mining station
def build_mining(d, coll):
    rng = G.rnd(7)
    geo, glows = [], []
    cw, cl, ch = 150.0, 220.0, 130.0
    front_y = cl / 2
    core = S.ybox("core", (cw, cl, ch), (0, 0, 0), "hull_dark", coll=coll)
    S.boolean_diff(core, slot_cutter(front_y))
    geo.append(core)
    geo.append(S.ybox("core_band", (cw + 6, 16, ch + 6), (0, front_y - 20, 0), "livery", coll=coll))
    S.boolean_diff(geo[-1], slot_cutter(front_y))
    # rusty upper module, horizontal side tanks, roof decks with a control tower, pipe runs
    geo.append(S.ybox("core_upper", (cw - 30, cl - 60, 26), (0, -20, ch / 2 + 13), "hull_rusty", coll=coll))
    for sx in (-1, 1):
        for k, z in enumerate((-30, 30) if d >= 1 else (0,)):
            geo.append(S.ycyl(f"stank{sx}{k}", 24, cl - 40, (sx * (cw / 2 + 24), -10, z), "hull", n=[8, 12, 20][d], coll=coll))
            if d >= 1:
                for j in range(3):
                    geo.append(S.ycyl(f"stband{sx}{k}{j}", 26, 6, (sx * (cw / 2 + 24), -70 + j * 60, z), "livery",
                                      n=[8, 12, 20][d], coll=coll))
    if d >= 1:
        geo.append(S.ybox("deck", (cw + 40, 70, 4), (0, 40, ch / 2 + 28), "metal_dark", coll=coll))
        tower = S.ycyl("tower", 14, 50, (30, 40, ch / 2 + 55), "hull", n=12, coll=coll, axis="Z")
        geo.append(tower)
        geo.append(S.ybox("tower_top", (44, 30, 14), (30, 40, ch / 2 + 86), "windows", coll=coll))
        glows.append(G.sphere("tower_beacon", 2.5, (30, 40, ch / 2 + 96), "EMITANIM_beacon_red", seg=8, rings=6, coll=coll))
        for k in range(6 if d >= 2 else 3):
            x = -cw / 2 + 12 + k * 22
            geo.append(S.beam(f"pipe{k}", (x, front_y - 30, ch / 2 + 3), (x, -front_y, ch / 2 + 3), 4,
                              "metal_bright" if k % 2 else "livery", coll))
            geo.append(S.beam(f"pipeb{k}", (x, front_y - 30, -ch / 2 - 3), (x, -front_y - 60, -ch / 2 - 3), 5,
                              "metal_dark", coll))
    fg, fgl = slot_frame(front_y, coll, d)
    tg, tgl, pad = tunnel_details(front_y, coll, d)
    geo += fg + tg
    glows += fgl + tgl
    # spine to the back
    spine_end = -front_y - 380
    if d >= 2:
        geo += S.truss("spine", (0, -front_y, 0), (0, spine_end, 0), 46, "metal_dark", coll, step=40)
    else:
        geo.append(S.beam("spine", (0, -front_y, 0), (0, spine_end, 0), 46 if d == 0 else 30, "metal_dark", coll))
    # skimmer arms
    for i, ang in enumerate((30, 150, 210, 330)):
        a = math.radians(ang)
        c, s = math.cos(a), math.sin(a)
        p0 = Vector((cw / 2 * c * 0.9, -40, ch / 2 * s * 0.9))
        p1 = Vector((340 * c, -150, 300 * s))
        if d >= 2:
            geo += S.truss(f"arm{i}", p0, p1, 18, "metal_dark", coll, step=26)
        else:
            geo.append(S.beam(f"arm{i}", p0, p1, 14, "metal_dark", coll))
        head = S.ycyl(f"skim{i}", 16, 70, p1 + Vector((0, -20, 0)), "hull_rusty", n=12, coll=coll)
        geo.append(head)
        geo.append(S.ycyl(f"skimc{i}", 16, 30, p1 + Vector((0, -70, 0)), "livery", n=12, r2=6, coll=coll))
        if d >= 1:
            glows.append(G.sphere(f"skimlight{i}", 3, p1 + Vector((0, 18, 0)), "EMIT_orange", seg=8, rings=6, coll=coll))
    # tanks
    for i in range(4 if d >= 1 else 2):
        a = math.radians(45 + 90 * i)
        geo.append(G.sphere(f"tank{i}", 32, (60 * math.cos(a), -front_y - 120, 60 * math.sin(a)), "hull",
                            seg=[10, 16, 24][d], rings=[6, 10, 14][d], coll=coll))
    # container racks along the spine
    pal = ["#c2452d", "#e8a23a", "#3f7fc9", "#5fae4e", "#d9d6cf", "#7a4b8f"]
    if d >= 1:
        for side in (-1, 1):
            for k in range(6):
                for row in range(3):
                    for col_ in range(2):
                        y = -front_y - 200 - k * 30
                        x = side * (38 + col_ * 14)
                        z = -20 + row * 14
                        mname = f"cont_{(k + row + col_ + (side > 0)) % len(pal)}"
                        if mname not in G.MATS:
                            S.pbr(mname, "hull_dark", pal[int(mname[-1])], tile=8)
                        geo.append(S.ybox(f"cont{side}_{k}_{row}_{col_}", (12, 28, 12), (x, y, z), mname, coll=coll))
    # cranes on the core roof
    if d >= 1:
        for i, x in enumerate((-45, 45)):
            geo.append(S.beam(f"crane_m{i}", (x, 20, ch / 2), (x, 20, ch / 2 + 80), 6, "livery", coll))
            geo.append(S.beam(f"crane_b{i}", (x, 20, ch / 2 + 80), (x + (90 if x > 0 else -90), -40, ch / 2 + 70), 5, "livery", coll))
    # flare stack
    geo.append(S.ycyl("flare_stack", 9, 60, (0, spine_end - 30, 0), "hull_dark", n=10, coll=coll))
    if d >= 1:
        flame = S.ycyl("flare_flame", 8, 45, (0, spine_end - 80, 0), "EMIT_flare", n=10, r2=0.5, coll=coll)
        glows.append(flame)
    # greebles
    if d >= 1:
        pts = []
        for k in range([0, 60, 260][d]):
            face = rng.choice(("x", "z"))
            sgn = rng.choice((-1, 1))
            y = -front_y + 10 + rng.random() * (cl - 30)
            if face == "x":
                pts.append((Vector((sgn * cw / 2, y, (rng.random() - 0.5) * ch * 0.9)), Vector((sgn, 0, 0))))
            else:
                pts.append((Vector(((rng.random() - 0.5) * cw * 0.9, y, sgn * ch / 2)), Vector((0, 0, sgn))))
        geo += S.greebles("gr", pts, rng, ["hull_rusty", "hull_dark", "metal_dark", "livery"], (3, 14), coll)
        for i, p in enumerate(((cw / 2, front_y, ch / 2), (-cw / 2, front_y, ch / 2), (cw / 2, front_y, -ch / 2),
                               (-cw / 2, front_y, -ch / 2))):
            glows.append(G.sphere(f"nav{i}", 2.5, p, "EMITANIM_beacon_red", seg=8, rings=6, coll=coll))
    return geo, glows, front_y, pad


def mining_collision(coll):
    fy = 110.0
    cols = [ccol("core_top", (150, 220, 45), (0, 0, 42.5), coll),
            ccol("core_bot", (150, 220, 45), (0, 0, -42.5), coll),
            ccol("core_l", (30, 220, SLOT_H), (-60, 0, 0), coll),
            ccol("core_r", (30, 220, SLOT_H), (60, 0, 0), coll),
            ccol("core_plug", (SLOT_W, 20, SLOT_H), (0, fy - SLOT_D - 10, 0), coll),
            ccol("spine", (60, 380, 60), (0, -fy - 190, 0), coll),
            ccol("tanks", (190, 70, 190), (0, -fy - 120, 0), coll),
            ccol("racks", (140, 180, 60), (0, -fy - 275, 4), coll)]
    for i, ang in enumerate((30, 150, 210, 330)):
        a = math.radians(ang)
        p0 = Vector((75 * math.cos(a) * 0.9, -40, 65 * math.sin(a) * 0.9))
        p1 = Vector((340 * math.cos(a), -150, 300 * math.sin(a)))
        ob = S.beam(f"arm{i}-colonly", p0, p1, 22, None, coll)
        ob.display_type = "WIRE"
        ob.hide_render = True
        cols.append(ob)
        cols.append(ccol(f"skim{i}", (34, 110, 34), p1 + Vector((0, -40, 0)), coll))
    return cols


# ------------------------------------------------------------------ 0.2.51: spindle station (the Azure Concord)
SP_HEAD_R, SP_HEAD_LEN = 105.0, 250.0
SP_DISCS = ((-330.0, 300.0), (-640.0, 265.0), (-930.0, 225.0))   # (y, rim radius)
SP_BACK = -1260.0


def build_spindle(d, coll):
    rng = G.rnd(51)
    geo, glows = [], []
    if "dome_glass" not in G.MATS:
        G.mat("dome_glass", "#a8dcea", rough=0.08, metal=0.3, emit="#ffe0b0", emit_strength=0.35)
    nh = [10, 16, 32][d]
    front_y = SP_HEAD_LEN / 2
    # docking head: a drum with a rounded back cap and a livery collar; the slot cut through its front
    head = S.ycyl("head", SP_HEAD_R, SP_HEAD_LEN, (0, 0, 0), "hull", n=nh, coll=coll)
    S.boolean_diff(head, slot_cutter(front_y))
    geo.append(head)
    geo.append(S.ycyl("head_back", SP_HEAD_R, 90, (0, -front_y - 45, 0), "hull", n=nh, r2=34, coll=coll))
    for k, (y, h, dr, m) in enumerate(((front_y - 14, 20, 7, "livery"), (front_y - 120, 10, 4, "hull_dark"))):
        r_ = S.ycyl(f"head_rim{k}", SP_HEAD_R + dr, h, (0, y, 0), m, n=nh, coll=coll)
        S.boolean_diff(r_, slot_cutter(front_y))
        geo.append(r_)
    fg, fgl = slot_frame(front_y, coll, d)
    geo += fg
    glows += fgl
    tg, tgl, pad = tunnel_details(front_y, coll, d)
    geo += tg
    glows += tgl
    if d >= 1:
        for i in range(16):
            a = 2 * math.pi * i / 16
            glows.append(S.ybox(f"head_light{i}", (5, 2, 5), ((SP_HEAD_R - 5) * math.cos(a), front_y + 3.5,
                                                               (SP_HEAD_R - 5) * math.sin(a)),
                                "EMIT_cyan" if i % 2 else "EMIT_white", coll=coll))
        # teal window band round the head
        glows.append(S.ycyl("head_band", SP_HEAD_R + 0.8, 10, (0, front_y - 60, 0), "windows", n=nh, coll=coll))
    # the spine: a needle from the head to the back, livery collars at the discs
    sp0 = -front_y - 80
    geo.append(S.ycyl("spine", 24, sp0 - SP_BACK, (0, (sp0 + SP_BACK) / 2, 0), "hull_dark", n=[8, 12, 20][d], coll=coll))
    if d >= 2:
        for side in (-1, 1):
            geo += S.truss(f"spine_truss{side}", (side * 34, sp0, 0), (side * 34, SP_BACK + 60, 0), 8, "metal_dark", coll, step=40)
    # habitat discs: a rim (window band outside), a thin web plate and four spokes, greenhouse domes on the front face
    for i, (y, R_) in enumerate(SP_DISCS):
        rw, rh = 56.0, 54.0
        rim = ring_mesh(f"disc_rim{i}", R_, rw, rh, [24, 48, 96][d], coll)
        rim.location = (0, y, 0)
        geo.append(rim)
        geo.append(S.ycyl(f"disc_web{i}", R_ - rh / 2, 14, (0, y, 0), "hull_dark", n=[16, 32, 48][d], coll=coll))
        geo.append(S.ycyl(f"disc_hub{i}", 46, 70, (0, y, 0), "hull", n=nh, coll=coll))
        geo.append(S.ycyl(f"disc_collar{i}", 50, 16, (0, y + 28, 0), "livery", n=nh, coll=coll))
        for k in range(4):
            a = math.radians(45 + 90 * k + 15 * i)
            c, s_ = math.cos(a), math.sin(a)
            geo.append(S.beam(f"disc_spoke{i}_{k}", (46 * c, y, 46 * s_), ((R_ - rh / 2) * c, y, (R_ - rh / 2) * s_), 26,
                              "hull", coll))
            if d >= 1:
                geo.append(S.beam(f"disc_spokel{i}_{k}", ((R_ - rh / 2 - 40) * c, y, (R_ - rh / 2 - 40) * s_),
                                  ((R_ - rh / 2 - 8) * c, y, (R_ - rh / 2 - 8) * s_), 32, "livery", coll))
        if d >= 1:
            nd = [0, 6, 10][d]
            for k in range(nd):
                a = 2 * math.pi * (k + 0.5) / nd
                rr = R_ + rng.uniform(-10, 10)
                glows.append(G.sphere(f"dome{i}_{k}", rng.uniform(8, 12), (rr * math.cos(a), y + rw / 2, rr * math.sin(a)),
                                      "dome_glass", seg=[8, 12, 16][d], rings=[5, 7, 9][d], coll=coll,
                                      scale=(1, 0.55, 1)))
            for k in range(8):
                a = 2 * math.pi * k / 8
                glows.append(G.sphere(f"disc_nav{i}_{k}", 3, ((R_ + rh / 2 + 3) * math.cos(a), y, (R_ + rh / 2 + 3) * math.sin(a)),
                                      "EMITANIM_beacon_white" if k % 2 else "EMITANIM_beacon_red", seg=8, rings=6, coll=coll))
    # back: radiator fins, a tank cluster and the mast with its beacon
    for k in range(4):
        a = math.radians(90 * k)
        c, s_ = math.cos(a), math.sin(a)
        geo.append(S.ybox(f"fin{k}", (150, 260, 3), (110 * c, SP_BACK + 170, 110 * s_), "solar" if d >= 1 else "hull",
                          coll=coll, rot=(0, -a, 0)))
    for k in range(3 if d >= 1 else 1):
        a = 2 * math.pi * k / 3
        geo.append(G.sphere(f"sp_tank{k}", 34, (52 * math.cos(a) if d >= 1 else 0, SP_BACK + 50, 52 * math.sin(a) if d >= 1 else 0),
                            "hull", seg=[10, 14, 20][d], rings=[6, 9, 12][d], coll=coll))
    geo.append(S.ycyl("sp_mast", 3, 200, (0, SP_BACK - 100, 0), "metal_bright", n=8, coll=coll))
    if d >= 1:
        glows.append(G.sphere("BEACON_sp_glow", 3.5, (0, SP_BACK - 204, 0), "EMITANIM_beacon_red", seg=8, rings=6, coll=coll))
    # greebles on the head skin and the disc hubs
    if d >= 1:
        pts = []
        for k in range([0, 60, 220][d]):
            a = rng.random() * 2 * math.pi
            yy = -front_y + 20 + rng.random() * (SP_HEAD_LEN - 60)
            n = Vector((math.cos(a), 0, math.sin(a)))
            pts.append((n * SP_HEAD_R * 0.985 + Vector((0, yy, 0)), n))
        geo += S.greebles("gr", pts, rng, ["hull", "hull_dark", "metal_dark", "livery"], (4, 12), coll)
    return geo, glows, front_y, pad


def spindle_collision(coll):
    fy = SP_HEAD_LEN / 2
    D = 2 * SP_HEAD_R
    side_w = (D - SLOT_W) / 2
    tb = (D - SLOT_H) / 2
    cols = [ccol("head_top", (D, SP_HEAD_LEN, tb), (0, 0, SLOT_H / 2 + tb / 2), coll),
            ccol("head_bot", (D, SP_HEAD_LEN, tb), (0, 0, -SLOT_H / 2 - tb / 2), coll),
            ccol("head_l", (side_w, SP_HEAD_LEN, SLOT_H), (-SLOT_W / 2 - side_w / 2, 0, 0), coll),
            ccol("head_r", (side_w, SP_HEAD_LEN, SLOT_H), (SLOT_W / 2 + side_w / 2, 0, 0), coll),
            ccol("head_plug", (SLOT_W, SP_HEAD_LEN - SLOT_D, SLOT_H), (0, fy - SLOT_D - (SP_HEAD_LEN - SLOT_D) / 2, 0), coll),
            ccol("head_back", (D, 90, D), (0, -fy - 45, 0), coll),
            ccol("spine", (60, -fy - 80 - SP_BACK, 60), (0, (-fy - 80 + SP_BACK) / 2, 0), coll),
            ccol("back", (260, 300, 260), (0, SP_BACK + 150, 0), coll)]
    for i, (y, R_) in enumerate(SP_DISCS):
        n = 20
        for k in range(n):
            a = 2 * math.pi * (k + 0.5) / n
            cols.append(ccol(f"disc{i}_{k}", (2 * R_ * math.tan(math.pi / n) + 6, 70, 66),
                             (R_ * math.cos(a), y, R_ * math.sin(a)), coll, rot=(0, -a - math.pi / 2, 0)))
        cols.append(ccol(f"web{i}", ((R_ - 27) * 1.4, 16, (R_ - 27) * 1.4), (0, y, 0), coll))
    return cols


# ------------------------------------------------------------------ assemble + export
def assemble(kind):
    coll = G.collection(f"station_{kind}")
    root = bpy.data.objects.new(f"station_{kind}", None)
    coll.objects.link(root)
    builder = {"ring": build_ring, "mining": build_mining, "spindle": build_spindle}[kind]
    stats = {}
    for d, lod in ((2, "LOD0"), (1, "LOD1"), (0, "LOD2")):
        geo, glows, front_y, pad = builder(d, coll)
        mesh = S.join_named(geo + glows, f"station_{kind}_{lod}", root)
        stats[lod] = S.tri_count(mesh)
        if d != 2:
            mesh.hide_render = True
    cols = {"ring": ring_collision, "mining": mining_collision, "spindle": spindle_collision}[kind](coll)
    for c in cols:
        c.parent = root
    slot = G.empty("DOCK_slot", (0, front_y, 0), coll=coll, size=20, parent=root)
    padn = G.empty("DOCK_pad", tuple(pad), coll=coll, size=10, parent=root)
    # three tunnel lights + a floodlight at the mouth (Godot energies come out RAW x 1/30)
    for i, y in enumerate((front_y - 30, front_y - 100, front_y - 170)):
        L = G.point_light(f"LIGHT_dock_{i}", (0, y, SLOT_H / 2 - 4), energy_w=60000, color="#dff2ff", radius=2, coll=coll)
        L.data.shadow_soft_size = 3
        L.parent = root
    print(f"station_{kind} tris", stats)
    return root, stats


def export(root, kind):
    saved = G.scale_lights_for_export(root)
    G.export_gltf(root, os.path.join(G.ASSETS, "architecture", f"station_{kind}.gltf"))
    G.restore_lights(saved)


def preview(root, kind):
    R.setup_render((1280, 720))
    sc = bpy.context.scene
    try:
        sc.eevee.taa_render_samples = 24
    except Exception:
        pass
    S.space_world("red" if kind == "mining" else "yellow", 0.5)
    S.star_light_dir((0.55, -1.0, -0.45), energy=5.0, color="#ffc09a" if kind == "mining" else "#fff0d8")
    if kind == "spindle":
        S.set_tint("hull", "#f2f4f2")
        S.set_tint("livery", "#1fb8a8")
    lod0 = bpy.data.objects[f"station_{kind}_LOD0"]
    shots = {"hero": (150, 18, 1.0), "back": (-35, 18, 1.0), "front": (180, 8, 0.85), "slot": (178, 3, 0.25)}
    out = []
    for nm, (yaw, pitch, scale) in shots.items():
        cam = R.frame_objects([lod0], yaw=yaw, pitch=pitch, lens=35, margin=1.05 * scale)
        cam.data.clip_end = 20000
        cam.data.clip_start = 1
        if nm == "slot":
            cam.location = (8, 520, 6)
            cam.rotation_euler = (Vector((0, 0, 0)) - Vector(cam.location)).to_track_quat("-Z", "Y").to_euler()
        p = os.path.join(G.RENDERS, "previews", f"station_{kind}_{nm}.png")
        R.render(p)
        out.append(p)
    if kind == "spindle":
        S.set_tint("hull", "#ffffff")
        S.set_tint("livery", "#e8762a")
    if kind == "ring":
        for nm, hull, liv in (("confed", "#c9d4e6", "#2f6fd0"), ("frontier", "#c8b69a", "#8a5a2b")):
            S.set_tint("hull", hull)
            S.set_tint("livery", liv)
            R.frame_objects([lod0], yaw=150, pitch=18, lens=35, margin=1.05).data.clip_end = 20000
            R.render(os.path.join(G.RENDERS, "previews", f"station_ring_{nm}.png"))
        S.set_tint("hull", "#ffffff")
        S.set_tint("livery", "#e8762a")
    # LOD strip
    for lod in ("LOD1", "LOD2"):
        lod0.hide_render = True
        ob = bpy.data.objects[f"station_{kind}_{lod}"]
        ob.hide_render = False
        R.frame_objects([ob], yaw=-35, pitch=18, lens=35, margin=1.05).data.clip_end = 20000
        R.render(os.path.join(G.RENDERS, "previews", f"station_{kind}_{lod}.png"))
        ob.hide_render = True
        lod0.hide_render = False
    return out


if __name__ == "__main__":
    G.reset()
    S.std_space_mats()
    for kind in ONLY:
        root, stats = assemble(kind)
        export(root, kind)
        if not NO_RENDER:
            preview(root, kind)
        # hide this station for the next one's previews
        for o in bpy.data.collections[f"station_{kind}"].all_objects:
            o.hide_render = True
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(G.BLEND, "stations.blend"))
    print("DONE")
