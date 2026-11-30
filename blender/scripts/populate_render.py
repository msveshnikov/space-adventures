"""Task 4: check renders of populated systems (traffic at Helios Gate, a pirate ambush in the Kordit belt).

Run: blender -b --factory-startup -P blender/scripts/populate_render.py
Out: renders/populated_helios.png, renders/populated_kordit.png (+ *_vs_concept.jpg via the python step in README)
Uses build_system.py to assemble the system, then appends ships from blender/ships/<id>.blend.
"""
import bpy
import json
import math
import os
import sys
from mathutils import Vector

sys.path.insert(0, os.path.dirname(__file__))
import lib_geo as G
import lib_space as S
import lib_render as R
import build_system as BS
import style_check as SC


def ship(sid, pos_b, look_b, roll=0.0):
    blend = os.path.join(G.BLEND, "ships", f"{sid}.blend")
    with bpy.data.libraries.load(blend, link=False) as (src, dst):
        dst.objects = list(src.objects)
    objs = []
    for o in dst.objects:
        if o is None:
            continue
        if o.type in ("CAMERA", "LIGHT"):
            bpy.data.objects.remove(o)
            continue
        bpy.context.scene.collection.objects.link(o)
        objs.append(o)
    root = next(o for o in objs if o.parent is None and o.type == "EMPTY" and o.name.startswith(sid))
    for o in objs:
        o.hide_render = ("_LOD1" in o.name or "_LOD2" in o.name or "colonly" in o.name or o.type == "EMPTY")
    root.location = pos_b
    d = (Vector(look_b) - Vector(pos_b)).normalized()
    q = d.to_track_quat("Y", "Z")
    root.rotation_mode = "QUATERNION"
    root.rotation_quaternion = q
    root.rotation_quaternion.rotate(__import__("mathutils").Quaternion(d, roll))
    bpy.context.view_layer.update()
    return root


def beam(a, b, color="EMIT_laser_red", w=0.6):
    if color not in G.MATS:
        S.glow(color, {"EMIT_laser_red": "#ff3030", "EMIT_laser_orange": "#ff7a20"}[color], 30)
    o = S.beam("laser", a, b, w, color, None)
    return o


def plume(root, color="EMIT_engine_cyan", length=10.0):
    if color not in G.MATS:
        S.glow(color, {"EMIT_engine_cyan": "#38f0ff", "EMIT_engine_red": "#ff4a1a"}[color], 6)
    for e in [c for c in root.children_recursive if c.name.startswith("ENGINE_")]:
        p = e.matrix_world.translation
        back = (e.matrix_world.to_quaternion() @ Vector((0, -1, 0))).normalized()
        r = e.scale.x if e.scale.x > 0.01 else 1.0
        o = S.ycyl("plume", r * 0.75, length, (0, 0, 0), color, n=12, r2=0.05)
        o.rotation_mode = "QUATERNION"
        o.rotation_quaternion = (-back).to_track_quat("-Y", "Z") if False else back.to_track_quat("-Y", "Z")
        o.location = p + back * (length / 2)


def helios():
    sysd = json.load(open(os.path.join(BS.LEVELS, "system_0.json"), encoding="utf8"))
    BS.build(0, render=False)
    st = sysd["stations"][0]
    sp = BS.gb(st["position"])
    f = BS.gb(st["forward"]).normalized()
    side = f.cross(Vector((0, 0, 1))).normalized()
    up = Vector((0, 0, 1))
    # traders queueing to the slot, one leaving, police pair, the player's view from behind a Sparrow
    ships = [("trader", sp + f * 900 + up * 40, sp), ("trader", sp + f * 1700 + side * 120 + up * 90, sp),
             ("trader", sp + f * 2600 - side * 160 + up * 30, sp),
             ("police", sp + f * 1300 + side * 420 + up * 160, sp + f * 1300 + side * 420 + f * -500 + up * 200),
             ("police", sp + f * 1340 + side * 470 + up * 175, sp + f * 1340 + side * 470 + f * -500 + up * 215),
             ("sparrow", sp + f * 1500 - side * 190 + up * 70, sp)]
    for sid, p, look in ships:
        root = ship(sid, p, look)
        plume(root, "EMIT_engine_cyan", 14 if sid == "trader" else 7)
    cam = sp + f * 1900 + side * 520 + up * 160
    R.camera(loc=tuple(cam), target=tuple(sp + f * 650 + up * 40), lens=32)
    cam_o = bpy.context.scene.camera
    cam_o.data.clip_start = 1
    cam_o.data.clip_end = 3.0e6
    R.render(os.path.join(G.RENDERS, "populated_helios.png"))


def kordit():
    sysd = json.load(open(os.path.join(BS.LEVELS, "system_1.json"), encoding="utf8"))
    BS.build(1, render=False)
    fld = sysd["asteroid_fields"][0]
    c = BS.gb(fld["center"])
    st = BS.gb(sysd["stations"][0]["position"])
    to_st = (st - c).normalized()
    side = to_st.cross(Vector((0, 0, 1))).normalized()
    up = Vector((0, 0, 1))
    p_player = c - to_st * 1200 + side * 30
    pl = ship("sparrow", p_player, p_player + to_st * 100 + side * 30 + up * 8)
    plume(pl, "EMIT_engine_cyan", 9)
    raider = ship("pirate_raider", p_player + to_st * 120 + side * 45 + up * 22, p_player + to_st * 60 - side * 120 + up * 10, roll=0.6)
    plume(raider, "EMIT_engine_red", 6)
    hulk = ship("pirate_hulk", p_player + to_st * 230 - side * 60 + up * 40, p_player + to_st * 120 + side * 150 + up * 30)
    plume(hulk, "EMIT_engine_red", 7)
    hp = [o for o in pl.children_recursive if o.name.startswith("HARDPOINT_laser")]
    if hp:
        beam(hp[0].matrix_world.translation, raider.location + Vector((0, 0, 1)), "EMIT_laser_red", 0.35)
    beam(raider.location, p_player + side * 8, "EMIT_laser_orange", 0.3)
    beam(hulk.location + up * 3, p_player + up * 4 + side * -6, "EMIT_laser_orange", 0.3)
    # a close rock for depth
    cam = p_player - to_st * 38 - side * 22 + up * 11
    tgt = p_player + to_st * 150 + side * 10 + up * 14
    R.camera(loc=tuple(cam), target=tuple(tgt), lens=26)
    cam_o = bpy.context.scene.camera
    cam_o.data.clip_start = 1
    cam_o.data.clip_end = 3.0e6
    R.render(os.path.join(G.RENDERS, "populated_kordit.png"))


if __name__ == "__main__":
    helios()
    kordit()
    print("DONE")
