"""Space-specific Blender helpers on top of lib_geo: PBR texture-set materials, emissive lights,
truss beams, greeble scattering, LOD + collision helpers, previews against the generated sky.
Conventions (decisions.md): 1 unit = 1 m, ship nose / station front = Blender +Y (= Godot -Z).
"""
import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Matrix, Euler
import lib_geo as G
from lib_geo import hexrgb, MATS, MAT_TILE, TEX, ROOT


# ---------------------------------------------------------------- materials
def _tex_node(nt, fname, noncolor=False):
    path = os.path.join(TEX, fname)
    img = bpy.data.images.get(fname) or bpy.data.images.load(path)
    if noncolor:
        img.colorspace_settings.name = "Non-Color"
    n = nt.nodes.new("ShaderNodeTexImage")
    n.image = img
    return n


def pbr(name, texset, tint="#ffffff", tile=8.0, emit=False, emit_strength=4.0, normal_strength=1.0):
    """Material from assets/textures/<texset>_{albedo,normal,orm[,emit]}.png; tint -> baseColorFactor."""
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    alb = _tex_node(nt, f"{texset}_albedo.png")
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    nt.links.new(alb.outputs["Color"], mix.inputs[6])
    mix.inputs[7].default_value = hexrgb(tint) + (1.0,)
    nt.links.new(mix.outputs[2], b.inputs["Base Color"])
    if os.path.exists(os.path.join(TEX, f"{texset}_normal.png")):
        nrm = _tex_node(nt, f"{texset}_normal.png", True)
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = normal_strength
        nt.links.new(nrm.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    if os.path.exists(os.path.join(TEX, f"{texset}_orm.png")):
        orm = _tex_node(nt, f"{texset}_orm.png", True)
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(orm.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
        nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])
    if emit and os.path.exists(os.path.join(TEX, f"{texset}_emit.png")):
        e = _tex_node(nt, f"{texset}_emit.png")
        nt.links.new(e.outputs["Color"], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = emit_strength
    m.diffuse_color = hexrgb(tint) + (1.0,)
    MATS[name] = m
    MAT_TILE[name] = tile
    return m


def glow(name, color, strength=6.0, base="#202020"):
    """Flat emissive material (EMIT_* always on, EMITANIM_* animated by Godot)."""
    if name in MATS:
        return MATS[name]
    m = G.mat(name, base, rough=0.4, emit=color, emit_strength=strength)
    return m


def std_space_mats():
    pbr("hull", "hull_panels", "#ffffff", tile=26)
    pbr("hull_dark", "hull_dark", "#ffffff", tile=30)
    pbr("hull_rusty", "hull_rusty", "#ffffff", tile=26)
    pbr("livery", "hull_panels", "#e8762a", tile=26)        # recoloured per station by Godot
    pbr("hazard", "hazard", "#ffffff", tile=6)
    pbr("windows", "windows", "#ffffff", tile=36, emit=True, emit_strength=3.0)
    pbr("solar", "solar", "#ffffff", tile=10)
    G.mat("metal_dark", "#2b2e33", rough=0.5, metal=0.7)
    G.mat("metal_bright", "#9aa3ad", rough=0.35, metal=0.8)
    G.mat("tunnel_floor", "#3a3d44", rough=0.6, metal=0.4)
    glow("EMIT_white", "#e8f4ff", 8)
    glow("EMIT_cyan", "#38e8ff", 8)
    glow("EMIT_orange", "#ff8a2a", 8)
    glow("EMIT_flare", "#ffb050", 25, base="#ff8a2a")
    glow("EMITANIM_dock_green", "#3bff7a", 12)
    glow("EMITANIM_dock_red", "#ff3030", 12)
    glow("EMITANIM_beacon_red", "#ff2a2a", 20)
    glow("EMITANIM_beacon_white", "#ffffff", 20)


# ---------------------------------------------------------------- geometry helpers
def ybox(name, size, loc=(0, 0, 0), m=None, bevel=0.0, coll=None, rot=None):
    """Centred box (not base-anchored)."""
    ob = G.box(name, size, (0, 0, 0), m, bevel=bevel, coll=coll, base=False)
    ob.location = loc
    if rot:
        ob.rotation_euler = rot
    return ob


def ycyl(name, r, h, loc=(0, 0, 0), m=None, n=16, r2=None, coll=None, bevel=0.0, axis="Y", cap=True):
    """Cylinder centred at loc, along an axis (Y default)."""
    ob = G.cyl(name, r, h, (0, 0, 0), m, n=n, r2=r2, coll=coll, bevel=bevel, cap=cap)
    for v in ob.data.vertices:
        v.co.z -= h / 2
    if axis == "Y":
        ob.rotation_euler = (math.radians(-90), 0, 0)
    elif axis == "X":
        ob.rotation_euler = (0, math.radians(90), 0)
    ob.location = loc
    return ob


def beam(name, a, b, w, m=None, coll=None, square=True):
    """Box beam from point a to b, cross-section w."""
    a, b = Vector(a), Vector(b)
    d = b - a
    L = d.length
    ob = ybox(name, (w, L, w), (0, 0, 0), m, coll=coll)
    q = Vector((0, 1, 0)).rotation_difference(d.normalized())
    ob.rotation_mode = "QUATERNION"
    ob.rotation_quaternion = q
    ob.location = (a + b) / 2
    return ob


def truss(name, a, b, w, m="metal_dark", coll=None, rod=None, step=None):
    """Square lattice truss from a to b: 4 chords + diagonal braces. Returns list of objects."""
    a, b = Vector(a), Vector(b)
    d = (b - a)
    L = d.length
    t = d.normalized()
    up = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
    u = t.cross(up).normalized()
    v = t.cross(u).normalized()
    rod = rod or w * 0.08
    step = step or w * 1.2
    objs = []
    corners = [(u + v), (u - v), (-u - v), (-u + v)]
    for i, c in enumerate(corners):
        off = c * (w / 2)
        objs.append(beam(f"{name}_c{i}", a + off, b + off, rod, m, coll))
    n = max(1, int(L / step))
    for k in range(n):
        p0 = a + t * (k * L / n)
        p1 = a + t * ((k + 1) * L / n)
        for i in range(4):
            c0 = corners[i] * (w / 2)
            c1 = corners[(i + 1) % 4] * (w / 2)
            objs.append(beam(f"{name}_d{k}_{i}", p0 + c0, p1 + c1, rod * 0.7, m, coll))
    return objs


def greebles(name, surface_pts, rng, mats, size=(1, 4), coll=None, count=None):
    """Small boxes stuck on given (point, normal) pairs."""
    objs = []
    for i, (p, n) in enumerate(surface_pts):
        s = size[0] + rng.random() * (size[1] - size[0])
        dims = (s * (0.6 + rng.random()), s * (0.6 + rng.random()), s * (0.3 + rng.random() * 0.7))
        ob = ybox(f"{name}_{i}", dims, (0, 0, 0), rng.choice(mats), coll=coll)
        n = Vector(n).normalized()
        q = Vector((0, 0, 1)).rotation_difference(n)
        ob.rotation_mode = "QUATERNION"
        ob.rotation_quaternion = q @ Euler((0, 0, rng.choice((0.0, 1.5708)))).to_quaternion()
        ob.location = Vector(p) + n * dims[2] * 0.4
        objs.append(ob)
    return objs


def boolean_diff(target, cutter):
    mod = target.modifiers.new("cut", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.object = cutter
    for solver in ("EXACT", "MANIFOLD", "FLOAT", "FAST"):
        try:
            mod.solver = solver
            break
        except TypeError:
            continue
    G.apply_mods(target)
    bpy.data.objects.remove(cutter, do_unlink=True)


def decimate(ob, ratio):
    mod = ob.modifiers.new("dec", "DECIMATE")
    mod.ratio = ratio
    G.apply_mods(ob)


def join_named(objs, name, parent=None):
    objs = [o for o in objs if o is not None]
    bpy.context.view_layer.update()
    for o in objs:
        if o.type == "MESH":
            G.world_uv(o)
    for o in objs:
        if o.rotation_mode == "QUATERNION" or any(abs(x) > 1e-6 for x in o.rotation_euler) or o.location.length > 0:
            G.apply_xform(o)
    j = G.join(objs, name)
    if parent:
        j.parent = parent
    return j


def tri_count(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


# ---------------------------------------------------------------- previews
def space_world(sky="yellow", strength=0.6):
    w = bpy.data.worlds.get("SPACE") or bpy.data.worlds.new("SPACE")
    bpy.context.scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
    path = os.path.join(TEX, "sky", f"sky_{sky}.png")
    env = next((n for n in nt.nodes if n.type == "TEX_ENVIRONMENT"), None) or nt.nodes.new("ShaderNodeTexEnvironment")
    env.image = bpy.data.images.load(path, check_existing=True)
    nt.links.new(env.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = strength


def star_light(rot=(35, 0, -55), energy=6.0, color="#fff1d6"):
    from lib_render import sun
    return sun("STAR", energy=energy, rot=rot, color=color)


def set_tint(mat_name, color):
    m = MATS.get(mat_name) or bpy.data.materials.get(mat_name)
    for n in m.node_tree.nodes:
        if n.type == "MIX":
            n.inputs[7].default_value = hexrgb(color) + (1.0,)
    m.diffuse_color = hexrgb(color) + (1.0,)


def star_light_dir(direction, energy=5.0, color="#fff1d6"):
    """Sun whose light travels along `direction` (Blender coords)."""
    from lib_render import sun
    ob = sun("STAR", energy=energy, color=color)
    ob.rotation_mode = "QUATERNION"
    ob.rotation_quaternion = Vector(direction).normalized().to_track_quat("-Z", "Y")
    return ob
