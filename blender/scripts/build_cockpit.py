"""Task 2: the Sparrow cockpit seen from inside (first-person view).

Run: blender -b --factory-startup -P blender/scripts/build_cockpit.py -- [--no-render]
Out: assets/ships/cockpit_sparrow.gltf, blender/ships/cockpit_sparrow.blend,
     renders/previews/cockpit_{16x9,20x9}.png and cockpit_vs_concept.jpg (python step at the end of the README)

Eye (COCKPIT_eye) = origin, looking along Blender +Y (Godot -Z), up = +Z. Godot puts this model at the ship's
COCKPIT_eye node with the camera, vertical FOV 75 deg (Godot default keep-height).
Screens are separate nodes with 0..1 UVs; Godot assigns ViewportTextures to them by name:
  SCREEN_left  (shield, energy split, hull, ship icon)   SCREEN_radar (3D radar ellipse)
  SCREEN_right (speed, distance, missiles, laser heat)
EMITANIM_alarm* lamps pulse red during combat alert (cockpit_alarm.png).
The dashboard top sits at ~35% of the screen height (the concept's ~48% leaves too little view on phones).
"""
import bpy
import bmesh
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
OUT = os.path.join(G.ASSETS, "ships", "cockpit_sparrow.gltf")


def mats():
    S.pbr("ck_metal", "ck_metal_tex", "#ffffff", tile=0.45, normal_strength=1.2)
    S.pbr("ck_worn", "ck_grey_tex", "#ffffff", tile=0.45, normal_strength=1.2)
    S.pbr("ck_orange", "ck_orange_tex", "#ffffff", tile=0.4, normal_strength=1.2)
    S.pbr("ck_hazard", "hazard", "#ffffff", tile=0.3)
    G.mat("ck_black", "#141518", rough=0.5, metal=0.6)
    G.mat("ck_bezel", "#2a2c30", rough=0.35, metal=0.85)
    G.mat("ck_rubber", "#1b1c1f", rough=0.9, metal=0.0)
    S.glow("EMIT_btn_amber", "#ffa21a", 5)
    S.glow("EMIT_btn_red", "#ff2a2a", 5)
    S.glow("EMIT_btn_green", "#30ff80", 4)
    S.glow("EMIT_strip_cyan", "#3ee8ff", 3)
    S.glow("EMIT_lamp_amber", "#ffb43a", 7)
    S.glow("EMITANIM_alarm", "#ff2020", 1.0)
    for n in ("SCREEN_left", "SCREEN_radar", "SCREEN_right"):
        G.mat(n, "#06191c", rough=0.15, emit="#0d4a52", emit_strength=1.0)


def screen(name, center, w, h, yaw=0.0, tilt=12.0, coll=None):
    """Quad facing the eye (normal toward -Y), tilted back by `tilt` and turned by `yaw` (deg). UV 0..1."""
    bm = bmesh.new()
    vs = [bm.verts.new(c) for c in ((-w / 2, 0, -h / 2), (w / 2, 0, -h / 2), (w / 2, 0, h / 2), (-w / 2, 0, h / 2))]
    f = bm.faces.new(vs)
    uv = bm.loops.layers.uv.new("UVMap")
    for loop, c in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
        loop[uv].uv = c
    bm.normal_update()
    if f.normal.y > 0:
        f.normal_flip()
    ob = G._obj(name, bm, name, coll)
    ob.rotation_euler = (math.radians(-tilt), 0, math.radians(yaw))
    ob.location = center
    return ob


def place(objs, center, yaw, tilt):
    """Build parts around the origin in a screen's local frame (x right, -y toward the eye, z up), then move them."""
    piv = bpy.data.objects.new("piv", None)
    bpy.context.scene.collection.objects.link(piv)
    for o in objs:
        o.parent = piv
    piv.rotation_euler = (math.radians(-tilt), 0, math.radians(yaw))
    piv.location = center
    bpy.context.view_layer.update()
    for o in objs:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
    bpy.data.objects.remove(piv)
    return objs


def frame_ring(name, w, h, border, chamfer, depth, m, coll):
    """Chamfered (octagonal) screen bezel: an outer octagon around a w x h opening, extruded `depth` toward +Y."""
    def octo(W, H, c):
        return [(-W / 2 + c, -H / 2), (W / 2 - c, -H / 2), (W / 2, -H / 2 + c), (W / 2, H / 2 - c),
                (W / 2 - c, H / 2), (-W / 2 + c, H / 2), (-W / 2, H / 2 - c), (-W / 2, -H / 2 + c)]
    outer = octo(w + 2 * border, h + 2 * border, chamfer + border * 0.6)
    inner = octo(w, h, chamfer * 0.5)
    bm = bmesh.new()
    rings = []
    for (pts, y) in ((outer, -depth * 0.5), (inner, -depth * 0.2), (inner, depth * 0.5), (outer, depth * 0.5)):
        rings.append([bm.verts.new((x, y, z)) for x, z in pts])
    for a, b in ((0, 1), (1, 2), (3, 0)):
        A, B = rings[a], rings[b]
        for i in range(8):
            bm.faces.new((A[i], A[(i + 1) % 8], B[(i + 1) % 8], B[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return G._obj(name, bm, m, coll)


def bbox_(name, size, loc, m, coll, rot=None, bev=0.012):
    ob = G.box(name, size, (0, 0, 0), m, bevel=bev, coll=coll, base=False) if bev > 0 else G.box(name, size, (0, 0, 0), m, coll=coll, base=False)
    ob.location = loc
    if rot:
        ob.rotation_euler = rot
    return ob


SLIDE = 0.21        # how far the console and the screens go down in the picture (1.534 = the whole height)
SLIDE_TOP = 0.03    # and a little more for the cover above the screens


def slide_down(o, s):
    """z -= s * y in the eye's space: on screen the part moves straight down and keeps its size and shape."""
    bpy.context.view_layer.update()
    mw = o.matrix_world.copy()
    inv = mw.inverted()
    for v in o.data.vertices:
        w = mw @ v.co
        w.z -= s * w.y
        v.co = inv @ w
    o.data.update()


def build(coll):
    """View space at the eye: u = x/y, v = z/y; vertical FOV 75 deg -> v in [-0.767, 0.767] (16:9: u in [-1.36, 1.36]).
    Like cockpit_flight.png: dashboard top at v ~ -0.14 (about 40% of the height), three big screens in chunky
    chamfered bezels, a hood with amber lamps, button blocks, a control column, heavy orange-chipped pillars and a top
    frame with vents and corner lamps, hoses on the sides."""
    geo, glows, screens = [], [], []
    TILT = 12.0
    # --- console body: a deep slab under the screens + top cover strip + lower face
    geo.append(bbox_("console_top", (3.4, 0.55, 0.07), (0, 1.2, -0.125), "ck_orange", coll, rot=(math.radians(-8), 0, 0)))
    geo.append(bbox_("console_lip", (3.4, 0.05, 0.045), (0, 0.99, -0.137), "ck_metal", coll))
    geo.append(bbox_("console_body", (3.4, 0.6, 0.9), (0, 1.3, -0.62), "ck_worn", coll, bev=0.03))
    geo.append(bbox_("console_lower", (3.0, 0.08, 0.55), (0, 0.86, -0.7), "ck_worn", coll, rot=(math.radians(-28), 0, 0), bev=0.02))
    geo.append(bbox_("console_lower_band", (3.0, 0.085, 0.06), (0, 0.92, -0.47), "ck_orange", coll, rot=(math.radians(-28), 0, 0), bev=0.005))
    for sx in (-1, 1):
        geo.append(bbox_(f"console_wing{sx}", (0.7, 0.9, 0.5), (sx * 1.45, 0.75, -0.6), "ck_worn", coll,
                         rot=(0, 0, sx * math.radians(-25)), bev=0.04))
        geo.append(bbox_(f"console_wingtop{sx}", (0.72, 0.92, 0.06), (sx * 1.45, 0.75, -0.33), "ck_orange", coll,
                         rot=(0, 0, sx * math.radians(-25))))
    # --- screens with chamfered bezels and a dark backing plate
    for name, c, w, h, yaw in (("SCREEN_radar", (0, 0.9, -0.265), 0.44, 0.25, 0.0),
                               ("SCREEN_left", (-0.57, 0.87, -0.275), 0.60, 0.26, -16.0),
                               ("SCREEN_right", (0.57, 0.87, -0.275), 0.60, 0.26, 16.0)):
        screens.append(screen(name, c, w, h, yaw, TILT, coll))
        parts = [frame_ring(name + "_bezel", w, h, 0.05, 0.05, 0.07, "ck_worn", coll),
                 bbox_(name + "_back", (w + 0.14, 0.06, h + 0.14), (0, 0.05, 0), "ck_metal", coll),
                 bbox_(name + "_lip", (w * 0.5, 0.05, 0.03), (0, -0.03, h / 2 + 0.055), "ck_bezel", coll, bev=0.006)]
        # tiny status lamps on the bezel
        lamps = [bbox_(name + f"_lamp{k}", (0.03, 0.01, 0.012), ((k - 0.5) * w * 0.7, -0.04, h / 2 + 0.035), "EMIT_lamp_amber", coll, bev=0)
                 for k in range(2)]
        place(parts + lamps, c, yaw, TILT)
        geo += parts
        glows += lamps
    # dividers between screens
    for sx in (-1, 1):
        geo.append(bbox_(f"divider{sx}", (0.07, 0.35, 0.36), (sx * 0.255, 1.05, -0.3), "ck_metal", coll, bev=0.015))
    # --- hood over the radar with amber lamps
    geo.append(bbox_("hood", (0.62, 0.3, 0.07), (0, 1.02, -0.11), "ck_worn", coll, rot=(math.radians(12), 0, 0), bev=0.02))
    for x in (-0.2, 0.2):
        glows.append(bbox_(f"hood_lamp{x}", (0.07, 0.015, 0.022), (x, 0.88, -0.118), "EMIT_lamp_amber", coll, bev=0))
    # --- button blocks under the side screens (2 x 3 lit buttons in a housing)
    for sx in (-1, 1):
        hx = sx * 0.43
        geo.append(bbox_(f"btn_house{sx}", (0.24, 0.1, 0.13), (hx, 0.8, -0.5), "ck_metal", coll, rot=(math.radians(-30), 0, 0), bev=0.015))
        for k in range(6):
            mt = ["EMIT_btn_amber", "EMIT_btn_red", "ck_black", "EMIT_btn_amber", "ck_black", "EMIT_btn_red"][(k + (sx > 0) * 2) % 6]
            b = bbox_(f"btn{sx}_{k}", (0.055, 0.03, 0.04), (hx + (k % 3 - 1) * 0.07, 0.755 - (k // 3) * 0.03, -0.47 - (k // 3) * 0.05),
                      mt, coll, rot=(math.radians(-30), 0, 0), bev=0.006)
            (glows if mt.startswith("EMIT") else geo).append(b)
    # --- control column + yoke grips
    geo.append(bbox_("column", (0.3, 0.3, 0.42), (0, 0.66, -0.66), "ck_worn", coll, rot=(math.radians(-22), 0, 0), bev=0.03))
    geo.append(bbox_("column_band", (0.31, 0.06, 0.43), (0, 0.6, -0.65), "ck_orange", coll, rot=(math.radians(-22), 0, 0)))
    geo.append(bbox_("column_haz", (0.32, 0.02, 0.06), (0, 0.53, -0.5), "ck_hazard", coll, rot=(math.radians(-22), 0, 0), bev=0))
    for sx in (-1, 1):
        g = S.ycyl(f"grip{sx}", 0.035, 0.22, (sx * 0.13, 0.52, -0.46), "ck_rubber", n=10, coll=coll, axis="Z")
        g.rotation_euler = (math.radians(15), sx * math.radians(12), 0)
        geo.append(g)
    geo.append(bbox_("yoke_bar", (0.3, 0.05, 0.05), (0, 0.54, -0.56), "ck_metal", coll, bev=0.01))
    for o in geo + glows + screens:
        slide_down(o, SLIDE + (SLIDE_TOP if o.name.startswith(("console_top", "console_lip", "hood")) else 0.0))
    # --- canopy pillars: heavy, orange-chipped outer face, grey inner face, leaning outward
    for sx in (-1, 1):
        geo.append(S.beam(f"pillar{sx}", (sx * 0.86, 1.07, -0.37), (sx * 1.02, 0.56, 0.62), 0.092, "ck_orange", coll))
        geo.append(S.beam(f"pillar_in{sx}", (sx * 0.822, 1.045, -0.36), (sx * 0.985, 0.54, 0.6), 0.044, "ck_metal", coll))
        geo.append(S.beam(f"pillar_o{sx}", (sx * 1.6, 0.95, -0.55), (sx * 1.47, 0.3, 0.8), 0.115, "ck_worn", coll))
        for k in range(4):
            t = 0.15 + 0.22 * k
            p0 = Vector((sx * 0.86, 1.07, -0.37)).lerp(Vector((sx * 1.02, 0.56, 0.62)), t)
            geo.append(bbox_(f"pclamp{sx}{k}", (0.108, 0.088, 0.022), tuple(p0), "ck_metal", coll, bev=0.006))
        glows.append(bbox_(f"alarm_lamp{sx}", (0.06, 0.03, 0.012), (sx * 0.58, 0.735, 0.539), "EMITANIM_alarm", coll, bev=0))
        glows.append(bbox_(f"alarm_lamp_low{sx}", (0.045, 0.02, 0.03), (sx * 0.8, 1.0, -0.08 - SLIDE - SLIDE_TOP), "EMITANIM_alarm", coll, bev=0))
        # top corner amber lamps like the concept
        geo.append(bbox_(f"corner_lamp_house{sx}", (0.16, 0.1, 0.08), (sx * 0.86, 0.6, 0.6), "ck_metal", coll, bev=0.01))
        glows.append(bbox_(f"corner_lamp{sx}", (0.1, 0.02, 0.045), (sx * 0.86, 0.545, 0.6), "EMIT_lamp_amber", coll, bev=0))
    # --- top frame: thick bar with vents
    geo.append(S.beam("topbar", (-1.15, 0.72, 0.58), (1.15, 0.72, 0.58), 0.07, "ck_worn", coll))
    geo.append(bbox_("topvent", (0.6, 0.3, 0.07), (0, 0.66, 0.615), "ck_metal", coll, bev=0.015))
    for k in range(6):
        geo.append(bbox_(f"vent_slat{k}", (0.5, 0.012, 0.02), (0, 0.505 + 0.0, 0.585 + k * 0.01), "ck_black", coll, bev=0))
    geo.append(S.beam("topbar_o", (-1.6, 0.3, 0.82), (1.6, 0.3, 0.82), 0.16, "ck_worn", coll))
    # --- side hoses and consoles (mostly below the frame edges)
    for sx in (-1, 1):
        pts = [(sx * 0.95, 0.95, -0.38), (sx * 1.1, 0.8, -0.48), (sx * 1.05, 0.6, -0.62), (sx * 0.9, 0.5, -0.8)]
        geo.append(G.tube_path(f"hose{sx}", pts, 0.035, "ck_rubber", n=10, coll=coll))
        pts2 = [(sx * 0.75, 0.9, -0.45), (sx * 0.85, 0.75, -0.6), (sx * 0.78, 0.55, -0.85)]
        geo.append(G.tube_path(f"hose2{sx}", pts2, 0.022, "ck_orange", n=8, coll=coll))
        glows.append(bbox_(f"strip{sx}", (0.006, 0.45, 0.01), (sx * 1.2, 0.6, -0.36), "EMIT_strip_cyan", coll, bev=0))
    for o in geo + glows:
        if o.name.startswith(("hose", "strip")):
            slide_down(o, SLIDE)
    return geo, glows, screens


if __name__ == "__main__":
    G.reset()
    S.std_space_mats()
    mats()
    coll = G.collection("cockpit")
    geo, glows, screens = build(coll)
    root = bpy.data.objects.new("cockpit_sparrow", None)
    coll.objects.link(root)
    body = S.join_named(geo + glows, "cockpit_mesh", root)
    for s in screens:
        s.parent = root
    G.empty("COCKPIT_eye", (0, 0, 0), coll=coll, size=0.1, parent=root)
    L = G.point_light("LIGHT_cockpit_fill", (0, 0.75, -0.25), energy_w=6, color="#5ee8ff", radius=0.3, coll=coll)
    L.parent = root
    print("cockpit tris", S.tri_count(body))
    saved = G.scale_lights_for_export(root)
    G.export_gltf(root, OUT)
    G.restore_lights(saved)
    os.makedirs(os.path.join(G.BLEND, "ships"), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(G.BLEND, "ships", "cockpit_sparrow.blend"))
    if not NO_RENDER:
        S.space_world("yellow", 0.6)
        S.star_light_dir((-0.4, 0.8, -0.45), energy=3.0, color="#fff0d8")
        for tag, res in (("16x9", (1920, 1080)), ("20x9", (2400, 1080))):
            R.setup_render(res)
            cam = R.camera(loc=(0, 0, 0), target=(0, 10, 0), lens=30)
            cam.data.sensor_fit = "VERTICAL"
            cam.data.angle_y = math.radians(75)
            cam.data.clip_start = 0.02
            cam.data.clip_end = 5000
            R.render(os.path.join(G.RENDERS, "previews", f"cockpit_{tag}.png"))
    print("DONE")
