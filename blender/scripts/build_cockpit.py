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
    S.pbr("ck_metal", "hull_dark", "#7a7d83", tile=1.2, normal_strength=0.7)
    S.pbr("ck_worn", "hull_rusty", "#9a958e", tile=1.0, normal_strength=0.7)
    S.pbr("ck_orange", "hull_panels", "#ee7a26", tile=1.0, normal_strength=0.6)
    S.pbr("ck_hazard", "hazard", "#ffffff", tile=0.4)
    G.mat("ck_black", "#141518", rough=0.5, metal=0.6)
    G.mat("ck_bezel", "#25272b", rough=0.35, metal=0.8)
    S.glow("EMIT_btn_amber", "#ffa21a", 4)
    S.glow("EMIT_btn_red", "#ff2a2a", 4)
    S.glow("EMIT_btn_green", "#30ff80", 3)
    S.glow("EMIT_strip_cyan", "#3ee8ff", 3)
    S.glow("EMITANIM_alarm", "#ff2020", 1.0)
    for n in ("SCREEN_left", "SCREEN_radar", "SCREEN_right"):
        m = G.mat(n, "#06191c", rough=0.15, emit="#0d4a52", emit_strength=1.0)


def screen(name, center, w, h, yaw=0.0, tilt=35.0, coll=None):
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


def bezel(name, center, w, h, yaw, tilt, coll, t=0.035, depth=0.03):
    objs = []
    for (dx, dz, bw, bh) in ((0, h / 2 + t / 2, w + 2 * t, t), (0, -h / 2 - t / 2, w + 2 * t, t),
                             (w / 2 + t / 2, 0, t, h), (-w / 2 - t / 2, 0, t, h)):
        b = S.ybox(f"{name}_{dx}_{dz}", (bw, depth, bh), (dx, depth / 2 + 0.002, dz), "ck_bezel", coll=coll)
        objs.append(b)
    back = S.ybox(f"{name}_back", (w + 2 * t, 0.05, h + 2 * t), (0, 0.04, 0), "ck_metal", coll=coll)
    objs.append(back)
    pivot = bpy.data.objects.new(f"{name}_pivot", None)
    coll.objects.link(pivot)
    for o in objs:
        o.parent = pivot
    pivot.rotation_euler = (math.radians(-tilt), 0, math.radians(yaw))
    pivot.location = center
    bpy.context.view_layer.update()
    for o in objs:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
    bpy.data.objects.remove(pivot)
    return objs


def build(coll):
    """Layout in view space (u = x/y, v = z/y; vertical FOV 75 deg -> v in [-0.767, 0.767], u in [-1.36, 1.36] at 16:9):
    dashboard lip v ~ -0.25 (35% of the height from the bottom), screens centred at v ~ -0.44,
    top bar v ~ 0.71, pillars lean outward and leave the frame at the top corners."""
    geo, glows, screens = [], [], []
    # --- dashboard: slanted panel the screens sit on, plus the raised centre hood
    dash = bmesh.new()
    prof = [(-1.75, 1.05, -0.26), (1.75, 1.05, -0.26), (1.75, 0.6, -0.72), (-1.75, 0.6, -0.72)]
    v = [dash.verts.new(p) for p in prof]
    dash.faces.new(v)
    vb = [dash.verts.new((x, y + 0.3, z - 0.2)) for x, y, z in prof]
    dash.faces.new(list(reversed(vb)))
    for i in range(4):
        dash.faces.new((v[i], v[(i + 1) % 4], vb[(i + 1) % 4], vb[i]))
    bmesh.ops.recalc_face_normals(dash, faces=dash.faces)
    geo.append(G._obj("dash", dash, "ck_metal", coll))
    geo.append(S.ybox("dash_lip", (3.5, 0.35, 0.05), (0, 1.07, -0.25), "ck_worn", coll=coll))
    geo.append(S.ybox("hood", (0.52, 0.2, 0.06), (0, 0.97, -0.185), "ck_metal", coll=coll, rot=(math.radians(10), 0, 0)))
    for x in (-0.17, 0.17):
        glows.append(S.ybox(f"hood_lamp{x}", (0.06, 0.02, 0.02), (x, 0.875, -0.19), "EMIT_btn_amber", coll=coll))
    # --- screens: radar in the middle, two wide side screens turned toward the eye
    for name, c, w, h, yaw in (("SCREEN_radar", (0, 0.9, -0.34), 0.40, 0.23, 0.0),
                               ("SCREEN_left", (-0.56, 0.86, -0.35), 0.56, 0.22, -18.0),
                               ("SCREEN_right", (0.56, 0.86, -0.35), 0.56, 0.22, 18.0)):
        screens.append(screen(name, c, w, h, yaw, 15, coll))
        geo += bezel(name + "_bz", c, w, h, yaw, 15, coll, t=0.045, depth=0.035)
    # --- button rows under the side screens
    for side in (-1, 1):
        for k in range(6):
            mt = ("EMIT_btn_amber", "EMIT_btn_red", "EMIT_btn_green")[(k + (side > 0)) % 3] if k % 2 == 0 else "ck_black"
            x = side * (0.36 + (k % 3) * 0.05)
            z = -0.52 - (k // 3) * 0.045
            b = S.ybox(f"btn{side}_{k}", (0.04, 0.02, 0.032), (x, 0.74 - (k // 3) * 0.03, z), mt, coll=coll,
                       rot=(math.radians(-38), 0, 0))
            (glows if mt.startswith("EMIT") else geo).append(b)
    # --- canopy pillars (thin, leaning outward) and the top bar
    for side in (-1, 1):
        geo.append(S.beam(f"pillar{side}", (side * 0.8, 1.02, -0.25), (side * 0.98, 0.56, 0.62), 0.06, "ck_worn", coll))
        geo.append(S.beam(f"pillar_stripe{side}", (side * 0.8, 1.0, -0.21), (side * 0.85, 0.86, 0.05), 0.062, "ck_orange", coll))
        geo.append(S.beam(f"pillar_o{side}", (side * 1.6, 0.9, -0.3), (side * 1.45, 0.3, 0.75), 0.1, "ck_metal", coll))
        glows.append(S.ybox(f"alarm_lamp{side}", (0.05, 0.02, 0.035), (side * 0.82, 0.74, 0.53), "EMITANIM_alarm", coll=coll))
        glows.append(S.ybox(f"alarm_lamp_low{side}", (0.045, 0.02, 0.03), (side * 0.8, 0.98, -0.2), "EMITANIM_alarm", coll=coll))
    geo.append(S.beam("topbar", (-1.1, 0.75, 0.535), (1.1, 0.75, 0.535), 0.055, "ck_metal", coll))
    geo.append(S.ybox("topvent", (0.5, 0.3, 0.08), (0, 0.7, 0.57), "ck_worn", coll=coll))
    geo.append(S.beam("topbar_o", (-1.6, 0.3, 0.8), (1.6, 0.3, 0.8), 0.12, "ck_metal", coll))
    # --- side consoles, centre column (stick housing) and pipes, mostly below the frame
    for side in (-1, 1):
        geo.append(S.ybox(f"console{side}", (0.45, 0.6, 0.22), (side * 0.95, 0.55, -0.55), "ck_metal", coll=coll,
                          rot=(0, side * math.radians(-12), 0)))
        geo.append(S.ybox(f"console_band{side}", (0.46, 0.09, 0.23), (side * 0.95, 0.7, -0.55), "ck_orange", coll=coll,
                          rot=(0, side * math.radians(-12), 0)))
        geo.append(S.ycyl(f"pipe{side}", 0.025, 0.7, (side * 0.75, 0.55, -0.62), "ck_black", n=8, coll=coll))
        glows.append(S.ybox(f"strip{side}", (0.006, 0.45, 0.01), (side * 1.18, 0.55, -0.43), "EMIT_strip_cyan", coll=coll))
    geo.append(S.ybox("column", (0.26, 0.22, 0.3), (0, 0.6, -0.6), "ck_worn", coll=coll, rot=(math.radians(-25), 0, 0)))
    geo.append(S.ybox("column_top", (0.22, 0.16, 0.05), (0, 0.58, -0.44), "ck_metal", coll=coll))
    geo.append(S.ybox("column_haz", (0.27, 0.03, 0.07), (0, 0.5, -0.52), "ck_hazard", coll=coll, rot=(math.radians(-25), 0, 0)))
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
