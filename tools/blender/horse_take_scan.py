"""Scan the one long take in the Sketchfab horse to find its separate cycles.
Prints, every 4 frames: pelvis forward travel, height, and how fast the legs move.
blender -b --factory-startup --python tools/blender/horse_take_scan.py -- <horse.glb>
"""
import sys

import bpy

path = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
act = bpy.data.actions[0]
f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
scene = bpy.context.scene
print("FPS", scene.render.fps, "RANGE", f0, f1)
pelvis = next(b for b in arm.pose.bones if "Pelvis" in b.name)
legs = [b for b in arm.pose.bones if "Calf" in b.name or "Forearm" in b.name]
prev = None
for f in range(f0, f1 + 1, 4):
    scene.frame_set(f)
    p = arm.matrix_world @ pelvis.head
    q = [b.matrix.to_quaternion() for b in legs]
    if prev:
        move = sum(a.rotation_difference(b).angle for a, b in zip(q, prev[1]))
        print("F %4d  y=%6.2f z=%5.2f dy=%6.3f legs=%5.2f" % (f, p.y, p.z, p.y - prev[0].y, move))
    prev = (p, q)
