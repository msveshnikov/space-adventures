"""Ship kit: lofted hulls from cross-sections, engines, guns, wings, canopies, nav lights, LODs, export.

Axes: nose = Blender +Y (Godot -Z), up = +Z, right wing = +X (Godot +X), 1 unit = 1 m.
A hull is described by sections (y, w, h, zc, bev, topw):
  w/h = width/height, zc = vertical centre, bev = chamfer fraction (0..0.45),
  topw = top width / bottom width (hexagonal "wedge" profiles < 1).
Faces get a `kind`: top, tch (top chamfer), side, bch (bottom chamfer), bottom, cap - a material function
maps (segment index, kind) to a material name, so livery bands can be painted by rule.
"""
import bpy
import bmesh
import math
import os
from mathutils import Vector
import lib_geo as G
import lib_space as S

KINDS = {0: "bch", 1: "side", 2: "tch", 3: "top", 4: "tch", 5: "side", 6: "bch", 7: "bottom"}


# ------------------------------------------------------------------ materials
def ship_mats(p, hull_tex="hull_panels", hull="#ffffff", livery="#e8762a", dark="#3a3d42", tile=4.5):
    S.pbr(f"{p}_hull", hull_tex, hull, tile=tile)
    S.pbr(f"{p}_livery", hull_tex, livery, tile=tile)
    S.pbr(f"{p}_dark", "hull_dark", dark, tile=tile)
    S.pbr("ship_hazard", "hazard", "#ffffff", tile=1.5)
    G.mat("canopy", "#0a1219", rough=0.08, metal=0.85, emit="#1d4a5c", emit_strength=0.06)
    S.pbr("gun_metal", "ship_dark", "#4a4d53", tile=2.5)   # 0.2.48: worn steel, not flat black plastic
    S.pbr("nozzle", "ship_dark", "#34363a", tile=2.5)
    S.glow("EMIT_engine_cyan", "#38f0ff", 5)
    S.glow("EMIT_engine_red", "#ff4a1a", 5)
    S.glow("EMIT_engine_violet", "#c04aff", 5)
    S.glow("EMIT_nav_red", "#ff2020", 10)
    S.glow("EMIT_nav_green", "#20ff60", 10)
    S.glow("EMIT_amber", "#ffb030", 6)
    S.glow("EMIT_red_line", "#ff2030", 8)
    S.glow("EMITANIM_police_red", "#ff1a1a", 16)
    S.glow("EMITANIM_police_blue", "#1a5aff", 16)


def mfn_default(p):
    return lambda seg, kind: f"{p}_hull" if kind not in ("bottom", "bch") else f"{p}_dark"


# ------------------------------------------------------------------ hull loft
def section_pts(sec):
    y, w, h, zc, bev, topw = sec
    hw_b, hh = w / 2, h / 2
    hw_t = hw_b * topw
    b = bev
    return [(hw_b * (1 - b), zc - hh), (hw_b, zc - hh * (1 - 2 * b)), (hw_t, zc + hh * (1 - 2 * b)),
            (hw_t * (1 - b), zc + hh), (-hw_t * (1 - b), zc + hh), (-hw_t, zc + hh * (1 - 2 * b)),
            (-hw_b, zc - hh * (1 - 2 * b)), (-hw_b * (1 - b), zc - hh)]


def interp(secs, y):
    secs = sorted(secs, key=lambda s: -s[0])  # nose first
    if y >= secs[0][0]:
        return secs[0]
    if y <= secs[-1][0]:
        return secs[-1]
    for a, b in zip(secs, secs[1:]):
        if a[0] >= y >= b[0]:
            t = (a[0] - y) / (a[0] - b[0])
            return tuple(a[i] + (b[i] - a[i]) * t for i in range(6))
    return secs[-1]


def loft(name, secs, mfn, coll=None, caps=True, only=None, grow=1.0, sub=None):
    """Loft through sections ordered nose -> tail. `only` = set of kinds to keep (for livery bands).
    `sub` = (y0, y1, n): resample the sections between y0 and y1 (bands)."""
    if sub:
        y0, y1, n = sub
        secs = [interp(secs, y0 + (y1 - y0) * k / n) for k in range(n + 1)]
    secs = sorted(secs, key=lambda s: -s[0])
    bm = bmesh.new()
    rings = []
    for s_ in secs:
        pts = section_pts(s_)
        cx = 0.0
        cz = s_[3]
        rings.append([bm.verts.new(((x - cx) * grow + cx, s_[0], (z - cz) * grow + cz)) for x, z in pts])
    mats = []
    faces = []
    for i in range(len(rings) - 1):
        A, B = rings[i], rings[i + 1]
        for j in range(8):
            kind = KINDS[j]
            if only and kind not in only:
                continue
            f = bm.faces.new((A[j], A[(j + 1) % 8], B[(j + 1) % 8], B[j]))
            m = mfn(i, kind)
            if m not in mats:
                mats.append(m)
            faces.append((f, mats.index(m)))
    if caps and not only:
        for ring, rev in ((rings[0], False), (rings[-1], True)):
            try:
                f = bm.faces.new(list(reversed(ring)) if rev else ring)
                m = mfn(-1, "cap")
                if m not in mats:
                    mats.append(m)
                faces.append((f, mats.index(m)))
            except ValueError:
                pass
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
    for f, mi in faces:
        if f.is_valid:
            f.material_index = mi
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = G._obj(name, bm, None, coll)
    for m in mats:
        ob.data.materials.append(G.MATS.get(m) or G.mat(m, m))
    return ob


def band(name, secs, y0, y1, mat, coll=None, only=("top", "tch", "side"), grow=1.012):
    return loft(name, secs, lambda s, k: mat, coll, only=set(only), grow=grow, sub=(y0, y1, 3))


# ------------------------------------------------------------------ parts
def engine(name, pos, r, length, housing, glow="EMIT_engine_cyan", coll=None, ring_mat=None):
    """Engine pod along -Y from pos (front of pod). Returns (objs, ENGINE empty)."""
    x, y, z = pos
    objs = [S.ycyl(f"{name}_pod", r, length, (x, y - length / 2, z), housing, n=16, coll=coll),
            S.ycyl(f"{name}_noz", r * 0.92, length * 0.28, (x, y - length - length * 0.12, z), "nozzle", n=16,
                   r2=r * 1.05, coll=coll, cap=False),
            S.ycyl(f"{name}_glow", r * 0.86, 0.06, (x, y - length - length * 0.05, z), glow, n=16, coll=coll)]
    for k in range(2):
        objs.append(S.ycyl(f"{name}_rib{k}", r * 1.04, length * 0.06, (x, y - length * (0.3 + 0.35 * k), z),
                           ring_mat or "gun_metal", n=16, coll=coll))
    e = G.empty(f"ENGINE_{name}", (x, y - length - length * 0.25, z), coll=coll, size=r)
    e.scale = (r, r, r)
    return objs, e


def gun(name, pos, length, r, coll=None, base=True):
    x, y, z = pos
    objs = [S.ycyl(f"{name}_barrel", r, length, (x, y + length / 2, z), "gun_metal", n=10, coll=coll),
            S.ycyl(f"{name}_muzzle", r * 1.5, length * 0.12, (x, y + length * 0.95, z), "gun_metal", n=10, coll=coll)]
    if base:
        objs.append(S.ybox(f"{name}_base", (r * 5, length * 0.35, r * 4), (x, y + length * 0.1, z), "gun_metal", coll=coll))
    hp = G.empty(f"HARDPOINT_laser_{name}", (x, y + length + 0.1, z), coll=coll, size=0.5)
    return objs, hp


def wing(name, pts, z, t, mat, coll=None, mirror=True, tip_mat=None, tip_frac=0.25, dihedral=0.0):
    """Planform polygon in (x, y) for the right wing (x > 0); mirrored to the left. Returns [(obj, side)]."""
    out = []
    for side in ((1, -1) if mirror else (1,)):
        p2 = [(x * side, y) for x, y in pts]
        if side < 0:
            p2 = list(reversed(p2))
        ob = G.prism(f"{name}_{'r' if side > 0 else 'l'}", p2, t, m=mat, coll=coll)
        ob.location.z = z - t / 2
        ob.rotation_euler.y = -side * math.radians(dihedral)
        out.append((ob, side))
        if tip_mat:
            xmax = max(x for x, _ in pts)
            tp = [(x, y) for x, y in pts if x >= xmax * (1 - tip_frac)]
            if len(tp) >= 2:
                ys = [y for _, y in tp]
                xa = xmax * (1 - tip_frac)
                poly = [(xa, min(ys)), (xmax, min(ys)), (xmax, max(ys)), (xa, max(ys))]
                poly = [(x * side, y) for x, y in poly]
                if side < 0:
                    poly = list(reversed(poly))
                tob = G.prism(f"{name}_tip_{'r' if side > 0 else 'l'}", poly, t * 1.1, m=tip_mat, coll=coll)
                tob.location.z = z - t * 0.55
                tob.rotation_euler.y = ob.rotation_euler.y
                out.append((tob, side))
    return out


def canopy(name, secs, coll=None, frame_mat="gun_metal", bars=2):
    """Glass loft + frame bars along it."""
    g = loft(name, secs, lambda s, k: "canopy", coll)
    objs = [g]
    srt = sorted(secs, key=lambda s: -s[0])
    for k in range(bars):
        t = (k + 1) / (bars + 1)
        y = srt[0][0] + (srt[-1][0] - srt[0][0]) * t
        sec = interp(secs, y)
        objs.append(loft(f"{name}_bar{k}", secs, lambda s, k_: frame_mat, coll, grow=1.04,
                         sub=(y + 0.06, y - 0.06, 1), only={"top", "tch", "side"}))
    return objs


def nav_lights(p, left, right, coll=None, r=0.12):
    a = G.sphere(f"{p}_navl", r, left, "EMIT_nav_red", seg=8, rings=6, coll=coll)
    b = G.sphere(f"{p}_navr", r, right, "EMIT_nav_green", seg=8, rings=6, coll=coll)
    la = G.empty("LIGHT_nav_l", left, coll=coll, size=0.3)
    lb = G.empty("LIGHT_nav_r", right, coll=coll, size=0.3)
    return [a, b], [la, lb]


def surface_greebles(name, secs, y0, y1, n, rng, mats, coll=None, size=(0.15, 0.6), on=("top", "side")):
    pts = []
    for _ in range(n):
        y = y0 + rng.random() * (y1 - y0)
        s_ = interp(secs, y)
        _, w, h, zc, bev, topw = s_
        if rng.random() < 0.5 and "top" in on:
            x = (rng.random() - 0.5) * w * topw * (1 - bev) * 0.9
            pts.append((Vector((x, y, zc + h / 2)), Vector((0, 0, 1))))
        elif "side" in on:
            sgn = rng.choice((-1, 1))
            z = zc + (rng.random() - 0.5) * h * (1 - 2 * bev) * 0.8
            tz = (z - zc + h / 2 * (1 - 2 * bev)) / max(1e-3, h * (1 - 2 * bev))
            x = sgn * (w / 2) * (1 + (topw - 1) * tz)
            pts.append((Vector((x, y, z)), Vector((sgn, 0, 0))))
    return S.greebles(name, pts, rng, mats, size, coll)


# ------------------------------------------------------------------ assembly, LODs, export
def finish_ship(sid, parts, debris, glows, empties, coll, anims=None, lod_ratios=(0.45, 0.14)):
    """parts: list of geometry objects for the body; debris: {name: [objs]} separate breakable parts.
    Builds root/<sid>_LOD0 (body + DEBRIS_* nodes), <sid>_LOD1, <sid>_LOD2, <sid>-convcolonly."""
    root = bpy.data.objects.new(sid, None)
    coll.objects.link(root)
    lod0 = bpy.data.objects.new(f"{sid}_LOD0", None)
    coll.objects.link(lod0)
    lod0.parent = root
    body = S.join_named(parts + glows, f"{sid}_body", lod0)
    deb = []
    for dn, objs in debris.items():
        d = S.join_named(objs, f"DEBRIS_{dn}", lod0)
        deb.append(d)
    all0 = [body] + deb
    tris0 = sum(S.tri_count(o) for o in all0)
    # LOD1/LOD2: joined copies, decimated
    copies = []
    for o in all0:
        c = o.copy()
        c.data = o.data.copy()
        coll.objects.link(c)
        c.parent = None
        c.matrix_world = o.matrix_world.copy()
        G.apply_xform(c)
        copies.append(c)
    l1 = G.join(copies, f"{sid}_LOD1")
    l1.parent = root
    S.decimate(l1, lod_ratios[0])
    l2 = l1.copy()
    l2.data = l1.data.copy()
    l2.name = f"{sid}_LOD2"
    coll.objects.link(l2)
    l2.parent = root
    S.decimate(l2, lod_ratios[1] / lod_ratios[0])
    for o in (l1, l2):
        o.data.name = o.name
        o.hide_render = True
    # convex collision from LOD2
    col = l2.copy()
    col.data = l2.data.copy()
    col.name = f"{sid}-convcolonly"
    col.data.name = col.name
    coll.objects.link(col)
    col.parent = root
    bm = bmesh.new()
    for v in col.data.vertices:
        bm.verts.new(v.co)
    bmesh.ops.convex_hull(bm, input=list(bm.verts))
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(col.data)
    bm.free()
    col.data.materials.clear()
    col.hide_render = True
    col.display_type = "WIRE"
    for e in empties:
        e.parent = lod0 if e.name.startswith("DEBRIS") else root
    stats = {"LOD0": tris0, "LOD1": S.tri_count(l1), "LOD2": S.tri_count(l2)}
    print(sid, "tris", stats)
    return root, stats


def export_ship(root, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    G.select_tree(root)
    tex_rel = os.path.relpath(G.TEX, os.path.dirname(path)).replace("\\", "/")
    kw = dict(filepath=path, export_format="GLTF_SEPARATE", use_selection=True, export_apply=True,
              export_texture_dir=tex_rel, export_lights=True, export_extras=True, export_yup=True,
              export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True)
    try:
        bpy.ops.export_scene.gltf(**kw)
    except TypeError:
        kw.pop("export_animation_mode", None)
        bpy.ops.export_scene.gltf(**kw)


def nla_anim(objs_frames, track):
    """objs_frames: [(obj, [(frame, data_path, value_tuple)])] -> one NLA track `track` on every object,
    so the glTF exporter (NLA_TRACKS mode) merges them into one animation named `track`."""
    for ob, keys in objs_frames:
        ob.animation_data_create()
        act = bpy.data.actions.new(f"{track}_{ob.name}")
        ob.animation_data.action = act
        for f, path, val in keys:
            setattr(ob, path, val)
            ob.keyframe_insert(path, frame=f)
        ob.animation_data.action = None
        tr = ob.animation_data.nla_tracks.new()
        tr.name = track
        tr.strips.new(track, int(min(k[0] for k in keys)), act)
