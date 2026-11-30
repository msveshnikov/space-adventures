"""Task 1: asteroids, rock chips, wreck debris, cargo container, beacons, jump buoy, training drone.

Run: blender -b --factory-startup -P blender/scripts/build_props.py -- [--only asteroids,chips,wrecks,small] [--no-render]
Out: assets/props/asteroids.gltf (asteroid_00..15, each with _LOD0/1/2 + -convcolonly hull),
     assets/props/rock_chips.gltf, assets/props/<prop>.gltf, renders/previews/props_*.png, blender/props.blend

Asteroids are modelled with a mean radius of 10 m; the system JSON scales each instance (30..400 m).
Their UVs are box-projected; Godot may switch them to triplanar mapping (decisions.md).
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, noise

sys.path.insert(0, os.path.dirname(__file__))
import lib_geo as G
import lib_space as S
import lib_render as R

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = ARGV[ARGV.index("--only") + 1].split(",") if "--only" in ARGV else ["asteroids", "chips", "wrecks", "small"]
NO_RENDER = "--no-render" in ARGV
PROPS = os.path.join(G.ASSETS, "props")

ROCK_MATS = ["rock_stone"] * 5 + ["rock_metal"] * 3 + ["rock_ice"] * 3 + ["rock_carbon"] * 3 + ["rock_iron"] * 2


def rock_mats():
    for m in set(ROCK_MATS):
        S.pbr(m, m, "#ffffff", tile=9.0, normal_strength=1.4)


# ------------------------------------------------------------------ asteroids
def rock_mesh(name, seed, radius=10.0, subdiv=4, craters=14, coll=None, mat=None, elong=None):
    rng = G.rnd(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    off = Vector((rng.random() * 100, rng.random() * 100, rng.random() * 100))
    sx = elong or (1.0, 0.55 + rng.random() * 0.4, 0.45 + rng.random() * 0.4)
    cr = []
    for _ in range(craters):
        c = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
        cr.append((c, 0.08 + rng.random() ** 2 * 0.42, 0.35 + rng.random() * 0.55))
    for v in bm.verts:
        d = v.co.normalized()
        # lumpy potato: big low-frequency bulges + medium fractal detail
        h = 1.0 + 0.32 * noise.fractal(d * 1.1 + off, 0.9, 2.0, 3) + 0.08 * noise.fractal(d * 4.0 + off, 0.7, 2.1, 4)
        for c, r, depth in cr:
            ang = d.angle(c)
            t = ang / r
            if t < 1.0:
                h -= depth * r * (1 - t * t) * 1.0
            elif t < 1.35:
                h += depth * r * 0.28 * (1 - abs(t - 1.12) / 0.16) if abs(t - 1.12) < 0.16 else 0
        p = d * h
        v.co = Vector((p.x * sx[0], p.y * sx[1], p.z * sx[2])) * radius
    ob = G._obj(name, bm, mat, coll)
    G.smooth(ob, angle=180)
    return ob


def build_asteroids(coll):
    rock_mats()
    roots = []
    for i in range(16):
        root = bpy.data.objects.new(f"asteroid_{i:02d}", None)
        coll.objects.link(root)
        m = ROCK_MATS[i]
        lods = []
        base = rock_mesh(f"asteroid_{i:02d}_LOD0", 900 + i, subdiv=5, craters=14 + i % 9, coll=coll, mat=m)
        S.decimate(base, 0.56)                       # 5120 tris -> ~2.9k (budget 3k)
        if S.tri_count(base) > 3000:
            S.decimate(base, 3000 / S.tri_count(base))
        lods.append(base)
        for lod, ratio in (("LOD1", 0.3), ("LOD2", 0.07)):
            c = base.copy()
            c.data = base.data.copy()
            c.name = f"asteroid_{i:02d}_{lod}"
            coll.objects.link(c)
            S.decimate(c, ratio)
            lods.append(c)
        for o in lods:
            o.data.name = o.name
        for o in lods:
            G.world_uv(o)
            o.parent = root
        col = lods[2].copy()
        col.data = lods[2].data.copy()
        col.name = f"asteroid_{i:02d}-convcolonly"
        coll.objects.link(col)
        col.parent = root
        col.hide_render = True
        col.display_type = "WIRE"
        lods[1].hide_render = lods[2].hide_render = True
        root.location = ((i % 4) * 34 - 51, 0, -(i // 4) * 30 + 45)
        roots.append(root)
        print(f"asteroid_{i:02d}", m, [S.tri_count(o) for o in lods])
    return roots


def build_chips(coll):
    rock_mats()
    roots = []
    for i in range(8):
        ob = rock_mesh(f"rock_chip_{i}", 300 + i, radius=1.0, subdiv=2, craters=2, coll=coll,
                       mat=ROCK_MATS[(i * 3) % 16])
        S.decimate(ob, 0.6)
        G.world_uv(ob, 1.0)
        ob.location = (i * 3 - 10.5, 0, 0)
        roots.append(ob)
    return roots


# ------------------------------------------------------------------ wrecks
def torn(ob, rng, amt):
    """Jag the boundary verts of a mesh to make torn edges."""
    for v in ob.data.vertices:
        v.co += Vector((rng.random() - 0.5, rng.random() - 0.5, rng.random() - 0.5)) * amt


def build_wrecks(coll):
    rng = G.rnd(5)
    S.pbr("scorched", "hull_dark", "#4a3f38", tile=8)
    S.pbr("wreck_hull", "hull_panels", "#d8d2c8", tile=8)
    S.pbr("wreck_livery", "hull_panels", "#e8762a", tile=8)
    roots = []

    def asset(name, objs):
        root = bpy.data.objects.new(name, None)
        coll.objects.link(root)
        m = S.join_named(objs, name + "_mesh", root)
        roots.append(root)
        return root

    # 1. bent hull panel with ribs
    p = S.ybox("wp", (14, 10, 0.6), (0, 0, 0), "wreck_hull", coll=coll)
    bpy.context.view_layer.update()
    me = p.data
    for v in me.vertices:
        v.co.z += 0.08 * v.co.x ** 2 * 0.3 + (rng.random() - 0.5) * 0.5 * (abs(v.co.x) > 6)
    ribs = [S.ybox(f"wr{i}", (0.6, 10, 1.4), (-6 + i * 3, 0, -0.8), "scorched", coll=coll) for i in range(5)]
    stripe = S.ybox("wps", (14.2, 2, 0.7), (0, 2, 0.05), "wreck_livery", coll=coll)
    asset("wreck_panel", [p, stripe] + ribs)
    # 2. engine nozzle
    n1 = S.ycyl("wn1", 2.6, 6, (0, 0, 0), "scorched", n=16, coll=coll)
    n2 = S.ycyl("wn2", 2.6, 4, (0, -5, 0), "metal_dark", n=16, r2=3.6, coll=coll)
    n3 = S.ycyl("wn3", 3.0, 1.2, (0, 2.5, 0), "wreck_livery", n=16, coll=coll)
    ring = S.ycyl("wn4", 2.0, 0.8, (0, -7.2, 0), "EMIT_orange", n=16, coll=coll)
    asset("wreck_engine", [n1, n2, n3, ring])
    # 3. truss chunk with a broken end
    t = S.truss("wt", (0, -12, 0), (0, 12, 0), 3, "metal_dark", coll, step=3)
    for o in t[-6:]:
        o.location += Vector((rng.random() - 0.5, rng.random() - 0.5, rng.random() - 0.5)) * 1.5
    asset("wreck_truss", t)
    # 4. wing piece
    w = G.prism("ww", [(-8, -3), (8, -1), (8, 1), (-8, 3)], 0.8, m="wreck_hull", coll=coll)
    w.location.z = -0.4
    torn(w, rng, 0.4)
    ws = G.prism("wws", [(4, -1.3), (8, -1), (8, 1), (4, 1.6)], 0.9, m="wreck_livery", coll=coll)
    ws.location.z = -0.45
    asset("wreck_wing", [w, ws])
    for i, r in enumerate(roots):
        r.location = (i * 30 - 45, 0, 0)
    return roots


# ------------------------------------------------------------------ small props
def build_small(coll):
    roots = []

    def asset(name, objs, glows=(), extra=()):
        root = bpy.data.objects.new(name, None)
        coll.objects.link(root)
        S.join_named(list(objs) + list(glows), name + "_mesh", root)
        for e in extra:
            e.parent = root
        roots.append(root)
        return root

    S.pbr("container", "hull_dark", "#c8ccd2", tile=4)     # Godot tints by cargo
    # cargo container 3 x 6 x 3 (long along Y)
    c = [S.ybox("cbody", (3, 6, 3), (0, 0, 0), "container", bevel=0.15, coll=coll)]
    for y in (-2.9, 2.9):
        c.append(S.ybox(f"cend{y}", (3.2, 0.3, 3.2), (0, y, 0), "metal_dark", coll=coll))
    for k in range(4):
        c.append(S.ybox(f"crib{k}", (3.1, 0.25, 3.1), (0, -1.8 + k * 1.2, 0), "metal_dark", coll=coll))
    c.append(S.ybox("cstripe", (3.05, 1.0, 3.05), (0, 0, 0), "livery", coll=coll))
    gl = [S.ybox("clight", (0.4, 0.4, 0.15), (0, 2.6, 1.55), "EMITANIM_beacon_white", coll=coll)]
    asset("cargo_container", c, gl, [S.ybox("cargo_container-convcolonly", (3, 6, 3), (0, 0, 0), None, coll=coll)])
    roots[-1].children[-1].hide_render = True

    # navigation beacon ~25 m
    b = [S.ycyl("nb_mast", 0.8, 22, (0, 0, 0), "metal_bright", n=10, coll=coll, axis="Z"),
         S.ycyl("nb_body", 2.6, 6, (0, 0, -6), "hull", n=12, coll=coll, axis="Z"),
         S.ycyl("nb_band", 2.8, 1.2, (0, 0, -6), "livery", n=12, coll=coll, axis="Z")]
    for k in range(3):
        a = 2 * math.pi * k / 3
        b.append(S.beam(f"nb_fin{k}", (0, 0, -8), (5 * math.cos(a), 5 * math.sin(a), -11), 0.8, "hull_dark", coll))
    gl = [G.sphere("nb_top", 1.2, (0, 0, 11.5), "EMITANIM_beacon_white", seg=10, rings=8, coll=coll),
          G.torus("nb_ring", 3.2, 0.25, (0, 0, -3), "EMIT_cyan", n=24, nr=6, coll=coll)]
    asset("nav_beacon", b, gl, [G.empty("BEACON_light", (0, 0, 11.5), coll=coll)])

    # pirate beacon: crude scrap
    S.pbr("pirate_red", "hull_rusty", "#b0302a", tile=6)
    p = [S.ybox("pb_a", (4, 4, 10), (0, 0, 0), "hull_rusty", coll=coll),
         S.ybox("pb_b", (6, 2, 2), (1, 0.5, 3), "pirate_red", coll=coll, rot=(0.2, 0.1, 0.4)),
         S.ybox("pb_c", (2.5, 5, 2.5), (-1.5, 0, -4), "pirate_red", coll=coll, rot=(0.3, 0, -0.2)),
         S.beam("pb_ant", (0, 0, 5), (1.5, 0, 12), 0.4, "metal_dark", coll)]
    gl = [G.sphere("pb_light", 1.0, (1.6, 0, 12.5), "EMITANIM_beacon_red", seg=10, rings=8, coll=coll)]
    asset("pirate_beacon", p, gl, [G.empty("BEACON_light", (1.6, 0, 12.5), coll=coll)])

    # jump buoy: octahedral body with a glowing ring, marks the hyperspace exit point
    bmo = bmesh.new()
    pts = [(0, 0, 4), (0, 0, -4), (3, 0, 0), (-3, 0, 0), (0, 3, 0), (0, -3, 0)]
    vs = [bmo.verts.new(p_) for p_ in pts]
    for f in ((0, 2, 4), (0, 4, 3), (0, 3, 5), (0, 5, 2), (1, 4, 2), (1, 3, 4), (1, 5, 3), (1, 2, 5)):
        bmo.faces.new([vs[i] for i in f])
    bmesh.ops.recalc_face_normals(bmo, faces=bmo.faces)
    body = G._obj("jb_body", bmo, "hull", coll)
    j = [body, S.ybox("jb_band", (6.2, 0.6, 0.6), (0, 0, 0), "livery", coll=coll)]
    gl = [G.torus("jb_ring", 5.5, 0.3, (0, 0, 0), "EMIT_cyan", n=32, nr=6, coll=coll),
          G.sphere("jb_top", 0.6, (0, 0, 4.3), "EMITANIM_beacon_white", seg=8, rings=6, coll=coll)]
    asset("jump_buoy", j, gl)

    # training drone: target sphere with arms and orange stripes
    d = [G.sphere("td_body", 2.0, (0, 0, 0), "hull", seg=20, rings=12, coll=coll),
         G.torus("td_band", 2.05, 0.25, (0, 0, 0), "livery", n=24, nr=6, coll=coll),
         G.torus("td_band2", 2.05, 0.25, (0, 0, 0), "livery", n=24, nr=6, rot=(math.pi / 2, 0, 0), coll=coll)]
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        d.append(S.beam(f"td_arm{k}", (0, 0, 0), (3.2 * math.cos(a), 3.2 * math.sin(a), 0), 0.4, "metal_dark", coll))
        d.append(S.ycyl(f"td_pod{k}", 0.7, 1.4, (3.4 * math.cos(a), 3.4 * math.sin(a), 0), "hull_dark", n=10, coll=coll, axis="Z"))
    gl = [G.sphere("td_eye", 0.6, (0, 1.9, 0), "EMITANIM_beacon_red", seg=10, rings=8, coll=coll)]
    asset("training_drone", d, gl, [G.sphere("training_drone-convcolonly", 3.0, (0, 0, 0), None, seg=8, rings=6, coll=coll)])
    roots[-1].children[-1].hide_render = True
    for i, r in enumerate(roots):
        r.location = (i * 30 - 60, 0, 0)
    return roots


# ------------------------------------------------------------------ export + previews
def export_many(roots, path):
    """Several roots in one glTF (asteroids, chips)."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    saved = [(r, r.location.copy()) for r in roots]
    for r in roots:
        r.location = (0, 0, 0)
    bpy.ops.object.select_all(action="DESELECT")
    for r in roots:
        G.select_tree(r) if False else None
        stack = [r]
        while stack:
            o = stack.pop()
            o.select_set(True)
            stack.extend(o.children)
    tex_rel = os.path.relpath(G.TEX, os.path.dirname(path)).replace("\\", "/")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLTF_SEPARATE", use_selection=True, export_apply=True,
                              export_texture_dir=tex_rel, export_lights=True, export_extras=True, export_yup=True)
    for r, l in saved:
        r.location = l


def shoot(objs, name, sky="red", yaw=-30, pitch=15, margin=1.1, res=(1280, 720)):
    R.setup_render(res)
    S.space_world(sky, 0.45)
    S.star_light_dir((0.7, 0.6, -0.4), energy=4.5, color="#ffe8d0")
    meshes = []
    for r in objs:
        stack = [r]
        while stack:
            o = stack.pop()
            if o.type == "MESH" and not any(t in o.name for t in ("_LOD1", "_LOD2", "colonly")):
                meshes.append(o)
            stack.extend(o.children)
    cam = R.frame_objects(meshes, yaw=yaw, pitch=pitch, lens=40, margin=margin)
    cam.data.clip_end = 5000
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = o not in meshes
    R.render(os.path.join(G.RENDERS, "previews", f"props_{name}.png"))


if __name__ == "__main__":
    G.reset()
    S.std_space_mats()
    groups = {}
    if "asteroids" in ONLY:
        c = G.collection("asteroids")
        groups["asteroids"] = build_asteroids(c)
        export_many(groups["asteroids"], os.path.join(PROPS, "asteroids.gltf"))
    if "chips" in ONLY:
        c = G.collection("chips")
        groups["chips"] = build_chips(c)
        export_many(groups["chips"], os.path.join(PROPS, "rock_chips.gltf"))
    if "wrecks" in ONLY:
        c = G.collection("wrecks")
        groups["wrecks"] = build_wrecks(c)
        for r in groups["wrecks"]:
            G.export_gltf(r, os.path.join(PROPS, r.name + ".gltf"))
    if "small" in ONLY:
        c = G.collection("small")
        groups["small"] = build_small(c)
        for r in groups["small"]:
            G.export_gltf(r, os.path.join(PROPS, r.name + ".gltf"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(G.BLEND, "props.blend"))
    if not NO_RENDER:
        for k, roots in groups.items():
            shoot(roots, k, yaw=-10 if k == "asteroids" else -25, pitch=5 if k == "asteroids" else 18, margin=1.15)
    print("DONE")
