"""Export the CC0 Quaternius horse (rig and animations) at real size for the game.

    blender -b assets-src/quaternius/animals/Blends/Horse.blend --python tools/blender/export_horse.py

The mesh is low-poly; it is a stand-in until a realistic body is skinned to
the same rig. Clips are renamed: idle, walk, walk_slow, run, jump, death.
"""
import os

import bpy

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "game", "assets", "characters", "horse.glb")
SCALE = 0.3  # the source horse is about 9 units nose to tail

arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
arm.name = "Rig"
for o in bpy.data.objects:
    o.select_set(o.type in ("ARMATURE", "MESH"))
bpy.context.view_layer.objects.active = arm
arm.scale = [s * SCALE for s in arm.scale]
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
names = {"Idle": "idle", "Walk": "walk", "WalkSlow": "walk_slow", "Run": "run", "Jump": "jump", "Death": "death"}
ad = arm.animation_data or arm.animation_data_create()
for tr in list(ad.nla_tracks):
    ad.nla_tracks.remove(tr)
ad.action = None
for a in list(bpy.data.actions):
    if a.name not in names:
        continue
    # Scaling the armature does not scale keyed bone locations: do it by hand.
    fcurves = []
    if hasattr(a, "layers"):
        for layer in a.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    fcurves.extend(bag.fcurves)
    else:
        fcurves = list(a.fcurves)
    for fc in fcurves:
        if fc.data_path.endswith(".location"):
            for kp in fc.keyframe_points:
                kp.co[1] *= SCALE
                kp.handle_left[1] *= SCALE
                kp.handle_right[1] *= SCALE
    a.name = names[a.name]
    track = ad.nla_tracks.new()
    track.name = a.name
    strip = track.strips.new(a.name, int(a.frame_range[0]), a)
    if hasattr(strip, "action_slot") and getattr(a, "slots", None):
        strip.action_slot = a.slots[0]
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_animations=True,
                          export_animation_mode="NLA_TRACKS", export_yup=True, export_skins=True,
                          export_force_sampling=True)
dims = [round(v, 2) for v in next(o for o in bpy.data.objects if o.type == "MESH").dimensions]
print("EXPORTED", OUT, "size", dims)
