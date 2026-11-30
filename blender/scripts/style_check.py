"""Task 1 style check: stations, planets, asteroids and sky together, compared with the concept art.

Run: blender -b --factory-startup -P blender/scripts/style_check.py
Out: renders/style_check_helios.png, renders/style_check_kordit.png (+ side-by-side *_vs_concept.jpg)
Links the assets from blender/stations.blend and blender/props.blend (run build_stations / build_props first).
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


def append_objects(blend, names):
    with bpy.data.libraries.load(blend, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if any(n == x or n.startswith(x + "_") or n.startswith(x + "-") for x in names)]
    out = []
    for o in dst.objects:
        if o is not None:
            bpy.context.scene.collection.objects.link(o)
            out.append(o)
    return out


def sphere_map(nt, tex):
    """Equirect lookup from object-space direction (UV spheres made by bmesh carry no UVs)."""
    tc = nt.nodes.new("ShaderNodeTexCoord")
    tex.projection = "SPHERE"
    nt.links.new(tc.outputs["Object"], tex.inputs["Vector"])


def planet(name, kind, radius, loc, clouds=None, ring=None, rot=0.0):
    ob = G.sphere(name, radius, loc, None, seg=128, rings=64)
    m = bpy.data.materials.new(name + "_mat")
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(os.path.join(G.TEX, "planets", f"{kind}_albedo.png"))
    sphere_map(nt, t)
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.7
    ob.data.materials.append(m)
    ob.rotation_euler = (0, 0, rot)
    # atmosphere shell: fresnel-weighted emission
    atm = G.sphere(name + "_atm", radius * 1.025, loc, None, seg=96, rings=48)
    am = bpy.data.materials.new(name + "_atm")
    am.use_nodes = True
    ant = am.node_tree
    for n in list(ant.nodes):
        if n.type == "BSDF_PRINCIPLED":
            ant.nodes.remove(n)
    out = next(n for n in ant.nodes if n.type == "OUTPUT_MATERIAL")
    em = ant.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (0.35, 0.6, 1.0, 1) if kind.startswith(("terran", "ocean")) else (1.0, 0.7, 0.45, 1)
    em.inputs["Strength"].default_value = 2.0
    fr = ant.nodes.new("ShaderNodeLayerWeight")
    fr.inputs["Blend"].default_value = 0.35
    tr = ant.nodes.new("ShaderNodeBsdfTransparent")
    mix = ant.nodes.new("ShaderNodeMixShader")
    ramp = ant.nodes.new("ShaderNodeMath")
    ramp.operation = "POWER"
    ramp.inputs[1].default_value = 2.5
    ant.links.new(fr.outputs["Facing"], ramp.inputs[0])
    ant.links.new(ramp.outputs[0], mix.inputs["Fac"])
    ant.links.new(tr.outputs[0], mix.inputs[1])
    ant.links.new(em.outputs[0], mix.inputs[2])
    ant.links.new(mix.outputs[0], out.inputs["Surface"])
    try:
        am.surface_render_method = "BLENDED"
    except Exception:
        am.blend_method = "BLEND"
    atm.data.materials.append(am)
    objs = [ob, atm]
    if clouds is not None:
        cl = G.sphere(name + "_cl", radius * 1.01, loc, None, seg=128, rings=64)
        cm = bpy.data.materials.new(name + "_clm")
        cm.use_nodes = True
        cnt = cm.node_tree
        cb = next(n for n in cnt.nodes if n.type == "BSDF_PRINCIPLED")
        ct = cnt.nodes.new("ShaderNodeTexImage")
        ct.image = bpy.data.images.load(os.path.join(G.TEX, "planets", f"clouds_{clouds}.png"))
        ct.image.colorspace_settings.name = "Non-Color"
        sphere_map(cnt, ct)
        cb.inputs["Base Color"].default_value = (1, 1, 1, 1)
        cnt.links.new(ct.outputs["Color"], cb.inputs["Alpha"])
        try:
            cm.surface_render_method = "BLENDED"
        except Exception:
            cm.blend_method = "BLEND"
        cl.data.materials.append(cm)
        cl.rotation_euler = (0, 0, rot + 0.7)
        objs.append(cl)
    if ring is not None:
        import bmesh
        bm = bmesh.new()
        n = 128
        r0, r1 = radius * 1.3, radius * 2.3
        inner = [bm.verts.new((r0 * math.cos(2 * math.pi * i / n), r0 * math.sin(2 * math.pi * i / n), 0)) for i in range(n)]
        outer = [bm.verts.new((r1 * math.cos(2 * math.pi * i / n), r1 * math.sin(2 * math.pi * i / n), 0)) for i in range(n)]
        for i in range(n):
            bm.faces.new((inner[i], outer[i], outer[(i + 1) % n], inner[(i + 1) % n]))
        rob = G._obj(name + "_ring", bm, None)
        uv = rob.data.uv_layers.new()
        for poly in rob.data.polygons:
            for li in poly.loop_indices:
                v = rob.data.vertices[rob.data.loops[li].vertex_index].co
                uv.data[li].uv = ((v.length - r0) / (r1 - r0), 0.5)
        rm = bpy.data.materials.new(name + "_ringm")
        rm.use_nodes = True
        rnt = rm.node_tree
        rb = next(n_ for n_ in rnt.nodes if n_.type == "BSDF_PRINCIPLED")
        rt = rnt.nodes.new("ShaderNodeTexImage")
        rt.image = bpy.data.images.load(os.path.join(G.TEX, "planets", f"ring_{ring}.png"))
        rnt.links.new(rt.outputs["Color"], rb.inputs["Base Color"])
        rnt.links.new(rt.outputs["Alpha"], rb.inputs["Alpha"])
        try:
            rm.surface_render_method = "BLENDED"
        except Exception:
            rm.blend_method = "BLEND"
        rob.data.materials.append(rm)
        rob.location = loc
        rob.rotation_euler = (math.radians(75), math.radians(12), 0)
        objs.append(rob)
    return objs


def scatter_asteroids(roots, n, center, spread, size, seed):
    rng = G.rnd(seed)
    out = []
    lod0 = [bpy.data.objects[r.name + "_LOD0"] for r in roots if r.name + "_LOD0" in bpy.data.objects]
    for i in range(n):
        src = rng.choice(lod0)
        o = src.copy()
        bpy.context.scene.collection.objects.link(o)
        o.parent = None
        o.location = Vector(center) + Vector(((rng.random() - 0.5) * spread[0], (rng.random() - 0.5) * spread[1],
                                              (rng.random() - 0.5) * spread[2]))
        s = size[0] + rng.random() ** 2 * (size[1] - size[0])
        o.scale = (s, s, s)
        o.rotation_euler = (rng.random() * 6.3, rng.random() * 6.3, rng.random() * 6.3)
        o.hide_render = False
        out.append(o)
    return out


def scene_helios():
    G.reset()
    R.setup_render((1672, 941))
    sc = bpy.context.scene
    try:
        sc.eevee.taa_render_samples = 32
        sc.eevee.use_bloom = True
    except Exception:
        pass
    S.space_world("yellow", 0.55)
    S.star_light_dir((0.9, -0.35, -0.25), energy=5.5, color="#fff0d6")
    st = append_objects(os.path.join(G.BLEND, "stations.blend"), ["station_ring"])
    for o in st:
        o.hide_render = ("_LOD1" in o.name or "_LOD2" in o.name or "colonly" in o.name or o.type == "EMPTY")
    root = bpy.data.objects["station_ring"]
    root.location = (0, 0, 0)
    root.rotation_euler = (math.radians(8), 0, math.radians(-25))
    planet("helios_prime", "terran_0", 9000, (-6000, -16000, -6500), clouds=0, rot=1.2)
    cam = R.camera(loc=(1150, 1350, 260), target=(-250, -900, -250), lens=30)
    cam.data.clip_end = 100000
    cam.data.clip_start = 2
    R.render(os.path.join(G.RENDERS, "style_check_helios.png"))


def scene_kordit():
    G.reset()
    R.setup_render((1672, 941))
    sc = bpy.context.scene
    try:
        sc.eevee.taa_render_samples = 32
    except Exception:
        pass
    S.space_world("red", 0.5)
    S.star_light_dir((0.8, -0.5, -0.3), energy=4.0, color="#ffb488")
    st = append_objects(os.path.join(G.BLEND, "stations.blend"), ["station_mining"])
    for o in st:
        o.hide_render = ("_LOD1" in o.name or "_LOD2" in o.name or "colonly" in o.name or o.type == "EMPTY")
    root = bpy.data.objects["station_mining"]
    root.rotation_euler = (math.radians(5), 0, math.radians(-35))
    planet("kordit_giant", "gas_orange_0", 30000, (12000, -60000, 4000), ring=0, rot=0.4)
    ast = append_objects(os.path.join(G.BLEND, "props.blend"), [f"asteroid_{i:02d}" for i in range(16)])
    roots = [o for o in ast if o.type == "EMPTY"]
    for o in ast:
        o.hide_render = True
    scatter_asteroids(roots, 70, (700, 700, 0), (2600, 1800, 900), (1.5, 9.0), 3)
    cam = R.camera(loc=(1100, 1500, 220), target=(-200, -600, -60), lens=28)
    cam.data.clip_end = 200000
    cam.data.clip_start = 2
    R.render(os.path.join(G.RENDERS, "style_check_kordit.png"))


def side_by_side():
    from PIL import Image  # noqa (not in Blender's python usually)


if __name__ == "__main__":
    scene_helios()
    scene_kordit()
    print("DONE")
