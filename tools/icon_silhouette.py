"""Blender: the Sparrow's silhouette for the Android themed (monochrome) icon, from the same three-quarter rear view as
concept/ui/app_icon.png; the engine glow is left out, so the nozzles are two round holes.

    blender -b --factory-startup -P tools/icon_silhouette.py -- <out.png>
"""
import math, sys, os
import bpy
from mathutils import Vector

out = sys.argv[sys.argv.index("--") + 1]
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "ships", "sparrow.gltf"))
# LOD0: the body plus the parts that break off (engines, wings)
parts = [o for o in bpy.data.objects if o.type == "MESH" and (o.name == "sparrow_body" or o.name.startswith("DEBRIS_"))]
for o in list(bpy.data.objects):
    if o.type == "MESH" and o not in parts:
        o.hide_render = True
for m in ([] if os.environ.get("ICON_SHADED") else bpy.data.materials):   # ICON_SHADED=1: a shaded look, for checking the angle
    m.diffuse_color = (0, 0, 0, 1) if m.name.startswith("EMIT_engine") else (1, 1, 1, 1)
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "STUDIO" if os.environ.get("ICON_SHADED") else "FLAT"
sc.display.shading.color_type = "MATERIAL"
sc.render.film_transparent = True
sc.render.resolution_x = sc.render.resolution_y = 1024
sc.view_settings.view_transform = "Standard"
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.type = "ORTHO"
yaw, pitch = math.radians(float(os.environ.get("ICON_YAW", "38"))), math.radians(float(os.environ.get("ICON_PITCH", "24")))
# the nose points +Y; the camera sits behind, to the left and above
d = Vector((math.sin(yaw), -math.cos(yaw), 0)) * math.cos(pitch) + Vector((0, 0, math.sin(pitch)))
bb = [o.matrix_world @ Vector(c) for o in parts for c in o.bound_box]
ctr = (Vector([min(b[i] for b in bb) for i in range(3)]) + Vector([max(b[i] for b in bb) for i in range(3)])) / 2
cam.location = ctr + d * 100
cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
cam.data.ortho_scale = max((b - ctr).length for b in bb) * 2.1
sc.render.filepath = out
bpy.ops.render.render(write_still=True)
print("silhouette", out)
