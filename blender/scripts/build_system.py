"""Task 3: assemble a star system in Blender from assets/levels/system_<id>.json and render check shots.

Run: blender -b --factory-startup -P blender/scripts/build_system.py -- --id 0 [--id 1 ...] [--fields-only]
Out: renders/system_<id>_{jump,station,belt}.png
JSON axes are Godot (+Y up); Blender is +Z up: blender(x, y, z) = (x_g, -z_g, y_g).
Needs blender/stations.blend and blender/props.blend (build_stations.py, build_props.py).
"""
import bpy
import json
import math
import os
import sys
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(__file__))
import lib_geo as G
import lib_space as S
import lib_render as R
import style_check as SC
from galaxy_gen import Rng

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
IDS = [int(ARGV[i + 1]) for i, a in enumerate(ARGV) if a == "--id"] or [0, 1]
LEVELS = os.path.join(G.ASSETS, "levels")
ROCKS = {"stone": [0, 1, 2, 3, 4], "metal": [5, 6, 7], "ice": [8, 9, 10], "carbon": [11, 12, 13], "iron": [14, 15]}


def gb(v):
    """Godot -> Blender coordinates."""
    return Vector((v[0], -v[2], v[1]))


def orient(obj, fwd_g, up_g):
    """Point the object's Godot -Z (= Blender +Y) along fwd, keep up."""
    f = gb(fwd_g).normalized()
    u = gb(up_g).normalized()
    x = f.cross(u).normalized()
    u = x.cross(f).normalized()
    m = Matrix(((x.x, f.x, u.x), (x.y, f.y, u.y), (x.z, f.z, u.z)))
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = m.to_quaternion()


def star(sysd):
    L = sysd["lighting"]
    ob = G.sphere("STAR_BODY", L["star_radius"], (0, 0, 0), None, seg=48, rings=24)
    m = bpy.data.materials.new("star_mat")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type == "BSDF_PRINCIPLED":
            nt.nodes.remove(n)
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = G.hexrgb(L["light_color"]) + (1,)
    em.inputs["Strength"].default_value = 40
    nt.links.new(em.outputs[0], next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL").inputs["Surface"])
    ob.data.materials.append(m)
    return ob


def place_station(st, stations_blend):
    kind = st["kind"]
    objs = SC.append_objects(stations_blend, [f"station_{kind}"])
    root = next(o for o in objs if o.name.startswith(f"station_{kind}") and o.type == "EMPTY" and o.parent is None)
    for o in objs:
        o.hide_render = ("_LOD1" in o.name or "_LOD2" in o.name or "colonly" in o.name or o.type == "EMPTY")
    root.location = gb(st["position"])
    orient(root, st["forward"], st["up"])
    for o in objs:
        if o.type == "MESH" and o.data.materials:
            for i, mt in enumerate(o.data.materials):
                if mt and mt.name.split(".")[0] in ("hull", "livery"):
                    c = mt.copy()
                    o.data.materials[i] = c
                    S.MATS[c.name] = c
                    S.set_tint(c.name, st["hull_tint"] if mt.name.startswith("hull") else st["livery"])
    return root


def field(f, rocks):
    r = Rng(f["seed"])
    n = Vector(gb(f["normal"])).normalized()
    a = n.cross(Vector((0, 0, 1)))
    if a.length < 1e-3:
        a = n.cross(Vector((1, 0, 0)))
    a.normalize()
    b = n.cross(a).normalized()
    c = gb(f["center"])
    mix = f.get("mix") or {"stone": 1}
    kinds = [(k, w) for k, w in mix.items()]
    out = []
    for i in range(f["count"]):
        ang = r.rng(0, 2 * math.pi)
        rad = f["radius"] * math.sqrt(r.next())
        t = r.rng(-0.5, 0.5) * f["thickness"] * (1 - 0.6 * rad / f["radius"])
        p = c + a * math.cos(ang) * rad + b * math.sin(ang) * rad + n * t
        k = r.weighted(kinds)
        idx = r.pick(ROCKS[k])
        src = rocks[idx]
        o = src.copy()
        bpy.context.scene.collection.objects.link(o)
        o.parent = None
        size = f["size"][0] + (r.next() ** 3) * (f["size"][1] - f["size"][0])
        s = size / 20.0
        o.scale = (s, s, s)
        o.location = p
        o.rotation_euler = (r.rng(0, 6.3), r.rng(0, 6.3), r.rng(0, 6.3))
        o.hide_render = False
        out.append(o)
    return out


def look(cam_pos_g, target_g, name, lens=28):
    loc = gb(cam_pos_g)
    tgt = gb(target_g)
    cam = R.camera(loc=tuple(loc), target=tuple(tgt), lens=lens)
    cam.data.clip_start = 5
    cam.data.clip_end = 3.0e6
    R.render(os.path.join(G.RENDERS, f"system_{name}.png"))


def build(sid, render=True):
    G.reset()
    S.std_space_mats()
    sysd = json.load(open(os.path.join(LEVELS, f"system_{sid}.json"), encoding="utf8"))
    L = sysd["lighting"]
    R.setup_render((1672, 941))
    try:
        bpy.context.scene.eevee.taa_render_samples = 24
    except Exception:
        pass
    S.space_world(os.path.basename(L["sky"])[4:-4], L["sky_energy"])
    star(sysd)
    for p in sysd["planets"]:
        SC.planet(f"planet_{p['id']}", os.path.basename(p["texture"]), p["radius"], tuple(gb(p["position"])),
                  clouds=None if p["clouds"] < 0 else p["clouds"], ring=None if p["ring"] < 0 else p["ring"],
                  rot=p["id"] * 1.3)
    sb = os.path.join(G.BLEND, "stations.blend")
    for st in sysd["stations"]:
        place_station(st, sb)
    rocks = {}
    if sysd["asteroid_fields"]:
        objs = SC.append_objects(os.path.join(G.BLEND, "props.blend"), [f"asteroid_{i:02d}" for i in range(16)])
        for o in objs:
            o.hide_render = True
        for i in range(16):
            rocks[i] = bpy.data.objects[f"asteroid_{i:02d}_LOD0"]
        for f in sysd["asteroid_fields"]:
            field(f, rocks)
    main = sysd["stations"][0]
    jump = next(m for m in sysd["markers"] if m["id"] == "jump_in")
    app = next(m for m in sysd["markers"] if m["id"] == "station_approach_0")
    # star light: from the star (origin) toward the main station
    sdir = (Vector(gb(main["position"]))).normalized()
    S.star_light_dir(tuple(sdir), energy=L["light_energy"] * 3.2, color=L["light_color"])
    tag = f"{sid}_{sysd['name_en'].lower().replace(' ', '_')}"
    if not render:
        return sysd
    # 1) just out of the jump: looking toward the main station, slightly off-axis so the planet is in frame
    jp = jump["position"]
    look(jp, main["position"], f"{tag}_jump", lens=24)
    # 2) station approach at 2.5 km, a little above the axis
    st_pos = Vector(main["position"])
    f = Vector(main["forward"])
    cam = st_pos + f * 2600 + Vector((0, 420, 0)) + f.cross(Vector((0, 1, 0))).normalized() * 600
    look(list(cam), main["position"], f"{tag}_station", lens=30)
    # 3) inside the belt (if any), looking at the station through the rocks
    if sysd["asteroid_fields"]:
        fc = Vector(sysd["asteroid_fields"][0]["center"])
        to_st = (st_pos - fc).normalized()
        cam = fc - to_st * 2500 + Vector((0, 300, 0))
        look(list(cam), main["position"], f"{tag}_belt", lens=26)
    print("built", tag)


if __name__ == "__main__":
    for sid in IDS:
        build(sid)
    print("DONE")
