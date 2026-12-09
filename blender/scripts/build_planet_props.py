"""0.2.36: nature props for planet surfaces (concept/planet/nature_props_sheet.png).

Run: blender -b --factory-startup -P blender/scripts/build_planet_props.py -- [--no-render]
Out: assets/props/planet_props.gltf (one mesh per prop at the origin, base on the ground, Blender Z up),
     renders/previews/planet_props.png
Godot scatters them with MultiMesh per biome (scripts/space/planet_surface.gd) and tints each instance
(rocks: grey granite / red sandstone / blue-grey / black; leaves a little lighter or darker), so the rock and
leaf materials are close to white or mid green here.
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Matrix, noise

sys.path.insert(0, os.path.dirname(__file__))
import lib_geo as G
import lib_space as S
import lib_render as R

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
NO_RENDER = "--no-render" in ARGV


def mats():
    G.mat("bark", "#5e4430", rough=0.95)
    G.mat("leaf_pine", "#3d6b31", rough=0.9)
    G.mat("leaf_round", "#4a8a3c", rough=0.85)   # 0.2.38: was teal (#4f9a7a)
    G.mat("leaf_palm", "#7da23e", rough=0.8)
    G.mat("leaf_bush", "#5d9440", rough=0.85)
    G.mat("cactus", "#6a9442", rough=0.8)
    G.mat("deadwood", "#8c7a66", rough=0.95)
    G.mat("charred", "#221d1b", rough=0.9)
    G.mat("ice", "#b8e6f6", rough=0.15, emit="#6fc8ff", emit_strength=0.25)
    G.mat("basalt_prop", "#2a292e", rough=0.9)
    S.glow("EMIT_lava", "#ff6a1a", 6)
    S.pbr("rock_prop", "ground/rock", "#ffffff", tile=5)
    # 0.2.51: the Concord's worlds (concept/concord/concord_landscapes.png)
    G.mat("crystal_cyan", "#a8ecff", rough=0.12, emit="#38d0ff", emit_strength=1.6)
    G.mat("crystal_violet", "#d8b0ff", rough=0.12, emit="#a050ff", emit_strength=1.6)
    G.mat("fungus", "#e8dcc2", rough=0.75)
    G.mat("fungus_gill", "#a8987a", rough=0.9)
    G.mat("leaf_alien", "#c8306e", rough=0.8)
    G.mat("leaf_fern", "#d8502a", rough=0.8)
    for n in ("leaf_palm", "leaf_fern"):
        G.MATS[n].use_backface_culling = False


def jitter(ob, amp, scale=1.0, seed=0):
    """Displace vertices along their normals by 3D noise (rocks, crowns)."""
    me = ob.data
    off = Vector((seed * 17.3, seed * 5.1, seed * 9.7))
    for v in me.vertices:
        n = noise.noise(v.co * scale + off)
        v.co += v.normal * n * amp


def ico(name, r, loc, m, sub=2, scale=(1, 1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=r)
    bmesh.ops.scale(bm, vec=scale, verts=bm.verts)
    ob = G._obj(name, bm, m)
    ob.location = loc
    return ob


def tilt(ob, rx=0.0, ry=0.0, rz=0.0):
    ob.rotation_euler = (math.radians(rx), math.radians(ry), math.radians(rz))
    return ob


# ------------------------------------------------------------------ trees and plants
def pine():
    rng = G.rnd(1)
    parts = [G.cyl("p_trunk", 0.55, 15, (0, 0, 0), "bark", n=8, r2=0.18)]
    tiers = 7
    for i in range(tiers):
        t = i / (tiers - 1)
        r = 4.6 * (1 - t) + 1.1
        z = 2.6 + t * 11.0
        c = G.cyl(f"p_t{i}", r, 3.6 + 0.6 * (1 - t), (rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), z), "leaf_pine",
                  n=9, r2=0.15)
        tilt(c, rng.uniform(-4, 4), rng.uniform(-4, 4), rng.uniform(0, 40))
        parts.append(c)
    parts.append(G.cyl("p_top", 0.9, 3.2, (0, 0, 14.4), "leaf_pine", n=7, r2=0.05))
    return S.join_named(parts, "pine")


def broadleaf():
    rng = G.rnd(2)
    parts = [tilt(G.cyl("b_trunk", 0.8, 6.0, (0, 0, 0), "bark", n=8, r2=0.55), 0, 6, 0)]
    for k, (ax, ay, L) in enumerate(((35, 0, 5.5), (-30, 120, 5.0), (28, 240, 4.6))):
        b = G.cyl(f"b_br{k}", 0.45, L, (0, 0, 5.2), "bark", n=6, r2=0.22)
        b.rotation_euler = (math.radians(ax), 0, math.radians(ay))
        parts.append(b)
    for k, (x, y, z, r) in enumerate(((0, 0, 10.5, 4.2), (3.2, 1.0, 9.0, 3.0), (-3.0, 1.5, 9.2, 3.1), (0.5, -3.0, 9.0, 2.9),
                                      (-1.2, -1.0, 12.4, 2.7), (2.0, -1.8, 11.4, 2.4))):
        c = ico(f"b_cr{k}", r, (x, y, z), "leaf_round", sub=2, scale=(1, 1, 0.72))
        jitter(c, r * 0.18, 0.9, k)
        parts.append(c)
    return S.join_named(parts, "broadleaf")


def palm():
    parts = []
    # curved trunk: stacked short cylinders along an arc, with rings
    n = 9
    pts = []
    for i in range(n + 1):
        t = i / n
        pts.append(Vector((2.6 * t * t, 0, 11.0 * t)))
    for i in range(n):
        a, b = pts[i], pts[i + 1]
        r0 = 0.55 - 0.18 * i / n
        seg = S.beam(f"pl_tr{i}", a, b, r0 * 1.8, "bark")
        parts.append(seg)
        parts.append(S.beam(f"pl_ring{i}", a + (b - a) * 0.15, a + (b - a) * 0.25, r0 * 2.15, "deadwood"))
    top = pts[-1]
    # fronds: drooping strips (two quads wide), double-sided material
    for k in range(9):
        ang = 2 * math.pi * k / 9
        d = Vector((math.cos(ang), math.sin(ang), 0))
        side = Vector((-d.y, d.x, 0))
        bm = bmesh.new()
        rows = []
        L = 6.5
        for j in range(6):
            t = j / 5
            c = top + d * (L * t) + Vector((0, 0, 1.2 * t - 4.2 * t * t))
            w = 1.1 * math.sin(math.pi * min(t * 1.15, 1.0)) + 0.05
            rows.append([bm.verts.new(c - side * w), bm.verts.new(c + Vector((0, 0, 0.25 * (1 - t)))),
                         bm.verts.new(c + side * w)])
        for j in range(5):
            for q in range(2):
                bm.faces.new((rows[j][q], rows[j][q + 1], rows[j + 1][q + 1], rows[j + 1][q]))
        parts.append(G._obj(f"pl_f{k}", bm, "leaf_palm"))
    parts.append(G.sphere("pl_nuts", 0.9, top + Vector((0, 0, -0.6)), "deadwood", seg=8, rings=6))
    return S.join_named(parts, "palm")


def cactus():
    parts = [G.cyl("c_main", 0.85, 7.5, (0, 0, 0), "cactus", n=10), G.sphere("c_top", 0.85, (0, 0, 7.5), "cactus", seg=10, rings=6)]
    for k, (sx, z0, z1, h) in enumerate(((1, 2.8, 4.0, 3.2), (-1, 3.8, 5.0, 2.4))):
        parts.append(tilt(G.cyl(f"c_arm{k}", 0.5, 1.8, (sx * 0.5, 0, z0), "cactus", n=8), 0, sx * 90, 0))
        parts.append(G.cyl(f"c_up{k}", 0.5, h, (sx * 2.2, 0, z0 - 0.4), "cactus", n=8))
        parts.append(G.sphere(f"c_ut{k}", 0.5, (sx * 2.2, 0, z0 - 0.4 + h), "cactus", seg=8, rings=5))
    return S.join_named(parts, "cactus")


def branches(name, mat_name, seed, n, L, base_r, up=0.55, z0=0.0, spread=1.0):
    rng = G.rnd(seed)
    parts = []
    for k in range(n):
        ang = 2 * math.pi * (k + rng.uniform(-0.3, 0.3)) / n
        d = Vector((math.cos(ang) * spread, math.sin(ang) * spread, up + rng.uniform(-0.15, 0.25))).normalized()
        a = Vector((0, 0, z0))
        b = a + d * L * rng.uniform(0.7, 1.1)
        parts.append(S.beam(f"{name}_b{k}", a, b, base_r, mat_name))
        # a fork at the tip
        for f in (-1, 1):
            d2 = (d + Vector((math.cos(ang + f * 1.2), math.sin(ang + f * 1.2), 0.3)) * 0.6).normalized()
            parts.append(S.beam(f"{name}_f{k}{f}", b, b + d2 * L * 0.45, base_r * 0.55, mat_name))
    return parts


def shrub():
    parts = branches("sh", "deadwood", 5, 9, 1.8, 0.12, up=0.9, spread=0.8)
    parts.append(ico("sh_base", 0.5, (0, 0, 0.1), "deadwood", sub=1, scale=(1, 1, 0.4)))
    return S.join_named(parts, "shrub")


def deadtree():
    parts = [tilt(G.cyl("d_trunk", 0.7, 8.0, (0, 0, 0), "charred", n=7, r2=0.3), 4, -3, 0)]
    parts += branches("d", "charred", 6, 5, 3.6, 0.32, up=0.8, z0=6.0)
    parts += branches("d2", "charred", 8, 3, 2.4, 0.25, up=0.5, z0=3.5)
    for k in range(3):
        a = 2 * math.pi * k / 3
        parts.append(S.ybox(f"d_ember{k}", (0.5, 0.25, 0.9), (math.cos(a) * 0.72, math.sin(a) * 0.72, 0.6), "EMIT_lava",
                            rot=(0, 0, a)))
    return S.join_named(parts, "deadtree")


def bush():
    parts = []
    for k, (x, y, z, r) in enumerate(((0, 0, 1.0, 1.5), (1.2, 0.3, 0.8, 1.1), (-1.1, 0.5, 0.8, 1.1), (0.2, -1.1, 0.7, 1.0))):
        c = ico(f"bu{k}", r, (x, y, z), "leaf_bush", sub=2, scale=(1, 1, 0.8))
        jitter(c, r * 0.2, 1.4, k + 3)
        parts.append(c)
    return S.join_named(parts, "bush")


# ------------------------------------------------------------------ rocks, ice, basalt
def boulder(name, seed, r, scale):
    c = ico(name + "_g", r, (0, 0, r * scale[2] * 0.55), "rock_prop", sub=3, scale=scale)
    jitter(c, r * 0.22, 0.55, seed)
    jitter(c, r * 0.06, 2.5, seed + 11)
    # flatten the bottom a little so it sits on slopes
    for v in c.data.vertices:
        if v.co.z < -r * scale[2] * 0.3:
            v.co.z = -r * scale[2] * 0.3 + (v.co.z + r * scale[2] * 0.3) * 0.3
    return S.join_named([c], name)


def pillar():
    rng = G.rnd(9)
    parts = []
    z = 0.0
    for k in range(6):
        h = rng.uniform(2.0, 3.6)
        w = 6.0 - k * 0.35 + rng.uniform(-0.5, 0.5)
        b = ico(f"pi{k}", 1.0, (rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), z + h / 2), "rock_prop", sub=2,
                scale=(w / 2, w / 2 * rng.uniform(0.75, 1.0), h / 2 * 1.2))
        jitter(b, 0.25, 0.8, k)
        parts.append(b)
        z += h * 0.62
    parts.append(ico("pi_cap", 1.0, (0.2, 0, z + 0.6), "rock_prop", sub=2, scale=(2.6, 2.2, 1.0)))
    return S.join_named(parts, "pillar")


def ice_shards():
    rng = G.rnd(10)
    parts = []
    for k, (h, r, rx, ry) in enumerate(((7.5, 1.0, 0, 0), (5.0, 0.8, 22, 10), (4.2, 0.7, -18, 25), (3.0, 0.6, 12, -30),
                                        (2.4, 0.5, -28, -12))):
        x, y = (rng.uniform(-1.2, 1.2), rng.uniform(-1.2, 1.2)) if k else (0, 0)
        col = G.cyl(f"is{k}", r, h, (0, 0, 0), "ice", n=6)
        tip = G.cyl(f"ist{k}", r, r * 2.2, (0, 0, h), "ice", n=6, r2=0.02)
        j = S.join_named([col, tip], f"is_j{k}")
        j.rotation_euler = (math.radians(rx), math.radians(ry), rng.uniform(0, 6.28))
        j.location = (x, y, -0.3)
        parts.append(j)
    return S.join_named(parts, "ice_shards")


def basalt():
    rng = G.rnd(11)
    parts = []
    for k in range(9):
        a = rng.uniform(0, 6.28)
        d = 0 if k == 0 else rng.uniform(1.0, 2.6)
        h = (6.5 if k == 0 else rng.uniform(1.5, 5.5))
        parts.append(G.cyl(f"bs{k}", 0.85, h, (math.cos(a) * d, math.sin(a) * d, 0), "basalt_prop", n=6))
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.4
        parts.append(S.ybox(f"bs_glow{k}", (1.6, 0.25, 0.3), (math.cos(a) * 1.9, math.sin(a) * 1.9, 0.1), "EMIT_lava",
                            rot=(0, 0, a)))
    return S.join_named(parts, "basalt_cols")


# ------------------------------------------------------------------ 0.2.51: crystal, alien jungle, acid worlds
def crystal_spires():
    """A cluster of tall faceted crystals, cyan and violet (they glow), 10-14 m before scaling."""
    rng = G.rnd(21)
    parts = []
    for k in range(9):
        h = 13.0 if k == 0 else rng.uniform(3.0, 10.0)
        r = 1.5 if k == 0 else rng.uniform(0.6, 1.3)
        m = "crystal_cyan" if k % 3 != 1 else "crystal_violet"
        col = G.cyl(f"cs{k}", r, h, (0, 0, 0), m, n=6, r2=r * 0.8)
        tip = G.cyl(f"cst{k}", r * 0.8, r * 2.6, (0, 0, h), m, n=6, r2=0.03)
        j = S.join_named([col, tip], f"cs_j{k}")
        a = rng.uniform(0, 6.28)
        d = 0 if k == 0 else rng.uniform(1.2, 3.2)
        lean = 0 if k == 0 else rng.uniform(12, 38)
        j.rotation_euler = (math.radians(lean) * math.cos(a), math.radians(lean) * math.sin(a), rng.uniform(0, 6.28))
        j.location = (math.cos(a) * d, math.sin(a) * d, -0.4)
        parts.append(j)
    parts.append(boulder("cs_base", 41, 2.4, (1.3, 1.2, 0.45)))
    return S.join_named(parts, "crystal_spires")


def crystal_small():
    rng = G.rnd(22)
    parts = []
    for k in range(5):
        h = rng.uniform(1.2, 3.2)
        r = rng.uniform(0.3, 0.6)
        m = "crystal_violet" if k % 2 else "crystal_cyan"
        col = G.cyl(f"cm{k}", r, h, (0, 0, 0), m, n=5, r2=r * 0.8)
        tip = G.cyl(f"cmt{k}", r * 0.8, r * 2.2, (0, 0, h), m, n=5, r2=0.02)
        j = S.join_named([col, tip], f"cm_j{k}")
        a = rng.uniform(0, 6.28)
        j.rotation_euler = (math.radians(rng.uniform(10, 45)) * math.cos(a), math.radians(rng.uniform(10, 45)) * math.sin(a), 0)
        j.location = (math.cos(a) * rng.uniform(0, 0.8), math.sin(a) * rng.uniform(0, 0.8), -0.2)
        parts.append(j)
    return S.join_named(parts, "crystal_small")


def fungus_tower():
    """A pale bulbous fungus tower with a wide cap and drips (acid worlds), ~16 m."""
    parts = [G.cyl("fu_stalk", 1.6, 12.0, (0, 0, 0), "fungus", n=12, r2=1.0)]
    b = ico("fu_bulb", 2.4, (0, 0, 2.0), "fungus", sub=2, scale=(1, 1, 1.1))
    jitter(b, 0.35, 0.8, 3)
    parts.append(b)
    cap = ico("fu_cap", 6.0, (0, 0, 13.2), "fungus", sub=3, scale=(1, 1, 0.42))
    jitter(cap, 0.5, 0.5, 5)
    parts.append(cap)
    parts.append(G.cyl("fu_gill", 5.6, 0.6, (0, 0, 11.6), "fungus_gill", n=16, r2=1.6))
    for k in range(7):
        a = 2 * math.pi * k / 7 + 0.3
        parts.append(G.cyl(f"fu_drip{k}", 0.35, 2.4 + (k % 3), (math.cos(a) * 5.0, math.sin(a) * 5.0, 11.4 - 2.4 - (k % 3)),
                           "fungus", n=6, r2=0.08))
    for k in range(3):
        a = 2 * math.pi * k / 3 + 1.0
        sm = ico(f"fu_small{k}", 1.2, (math.cos(a) * 3.2, math.sin(a) * 3.2, 2.6 + k), "fungus", sub=2, scale=(1, 1, 0.45))
        parts.append(sm)
        parts.append(G.cyl(f"fu_ss{k}", 0.4, 2.6 + k, (math.cos(a) * 3.2, math.sin(a) * 3.2, 0), "fungus", n=6))
    return S.join_named(parts, "fungus_tower")


def alien_tree():
    """An umbrella tree of the alien jungle: a leaning trunk, a few branches and flat wide magenta crowns, ~16 m."""
    rng = G.rnd(23)
    parts = [tilt(G.cyl("at_trunk", 0.9, 10.0, (0, 0, 0), "bark", n=8, r2=0.5), 5, -4, 0)]
    for k, (ax, ay, L) in enumerate(((42, 20, 6.0), (-38, 150, 5.5), (35, 260, 5.0))):
        br = G.cyl(f"at_br{k}", 0.4, L, (0, 0, 9.0), "bark", n=6, r2=0.18)
        br.rotation_euler = (math.radians(ax), 0, math.radians(ay))
        parts.append(br)
    for k, (x, y, z, r) in enumerate(((0, 0, 14.0, 6.0), (4.2, 1.5, 12.6, 3.8), (-4.0, 2.0, 12.8, 3.6), (1.0, -4.2, 12.4, 3.6))):
        c = ico(f"at_cr{k}", r, (x, y, z), "leaf_alien", sub=2, scale=(1, 1, 0.28))
        jitter(c, r * 0.1, 0.9, k + 30)
        parts.append(c)
    return S.join_named(parts, "alien_tree")


def fern():
    """Red-orange alien fern: arched flat fronds round a stub, ~3 m."""
    parts = [G.cyl("fe_base", 0.25, 0.6, (0, 0, 0), "bark", n=6)]
    for k in range(9):
        a = 2 * math.pi * k / 9
        fr = S.ybox(f"fe_fr{k}", (0.9, 3.2, 0.05), (-1.5 * math.sin(a), 1.5 * math.cos(a), 0.9), "leaf_fern",
                    rot=(math.radians(-35), 0, a))
        parts.append(fr)
    return S.join_named(parts, "fern")


def assemble():
    objs = [pine(), broadleaf(), palm(), cactus(), shrub(), deadtree(), bush(),
            boulder("boulder_a", 1, 2.2, (1.2, 1.0, 0.8)), boulder("boulder_b", 2, 1.6, (1.0, 0.8, 0.9)),
            boulder("boulder_c", 3, 3.0, (1.3, 1.1, 0.6)), pillar(), ice_shards(), basalt(),
            crystal_spires(), crystal_small(), fungus_tower(), alien_tree(), fern()]
    coll = G.collection("planet_props")
    root = bpy.data.objects.new("planet_props", None)
    coll.objects.link(root)
    for o in objs:
        o.parent = root
        print(o.name, "tris", S.tri_count(o))
    return root, objs


def preview(objs):
    R.setup_render((2200, 600))
    R.world("#5a5f68", 0.8)
    R.sun(energy=4.0, rot=(50, 0, -30))
    x = 0.0
    for o in objs:
        o.location = (x, 0, 0)
        x += 13.0
    R.camera("CAM", (x / 2 - 6, -150 * x / 170.0, 20), (x / 2 - 6, 0, 5), lens=30)
    R.render(os.path.join(G.RENDERS, "previews", "planet_props.png"))
    for o in objs:
        o.location = (0, 0, 0)


if __name__ == "__main__":
    G.reset()
    mats()
    root, objs = assemble()
    G.export_gltf(root, os.path.join(G.ASSETS, "props", "planet_props.gltf"))
    if not NO_RENDER:
        preview(objs)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(G.BLEND, "planet_props.blend"))
    print("DONE")
