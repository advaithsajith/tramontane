"""Preview renders of a rigged .glb (the knight, or the source mannequin) in a neutral studio.

blender -b --factory-startup --python tools/blender/knight_render.py -- <file.glb> <out_dir> [shot,shot,...] [--size=960]

Shots are named below in SHOTS; each is (clip or None for the rest pose, frame fraction 0..1, camera).
The clip is looked up by name in the imported actions, so this checks the exported file, not the build scene.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
opts = [a for a in argv if a.startswith("--")]
argv = [a for a in argv if not a.startswith("--")]
GLB, OUT = os.path.abspath(argv[0]), os.path.abspath(argv[1])   # Blender resolves a relative render path against the drive root
SIZE = 960
for o in opts:
    if o.startswith("--size="):
        SIZE = int(o[7:])

# name: (clip, fraction through clip, camera azimuth deg (0 = front), elevation deg, target z, distance, lens)
SHOTS = {
    "front": (None, 0, 0, 4, 0.95, 5.6, 70),
    "side": (None, 0, 90, 4, 0.95, 5.6, 70),
    "back": (None, 0, 180, 4, 0.95, 5.6, 70),
    "threequarter": (None, 0, 35, 8, 0.95, 5.6, 70),
    "threequarter_idle": ("idle", 0.2, 35, 8, 0.95, 5.2, 70),
    "threequarter_back": ("idle", 0.2, 145, 8, 0.95, 5.2, 70),
    "walk": ("walk", 0.30, 60, 6, 0.95, 5.2, 70),
    "walk_b": ("walk", 0.80, -110, 6, 0.95, 5.2, 70),
    "jog": ("jog", 0.30, 70, 6, 0.95, 5.2, 70),
    "sprint": ("sprint", 0.30, 70, 6, 0.95, 5.2, 70),
    "sprint_b": ("sprint", 0.75, -25, 6, 0.95, 5.2, 70),
    "crouch_walk": ("crouch_walk", 0.30, 60, 8, 0.75, 5.2, 70),
    "crouch_walk_b": ("crouch_walk", 0.70, -140, 8, 0.75, 5.2, 70),
    "crouch_idle": ("crouch_idle", 0.3, 20, 8, 0.75, 5.2, 70),
    "sword_idle": ("sword_idle", 0.3, 30, 6, 0.95, 5.2, 70),
    "sword_attack": ("sword_attack", 0.45, 30, 6, 0.95, 5.6, 70),
    "roll": ("roll", 0.5, 60, 10, 0.6, 5.2, 70),
    "death": ("death", 0.98, 40, 30, 0.3, 5.6, 70),
    "closeup": ("idle", 0.2, 25, 2, 1.52, 2.1, 85),
    "closeup_side": ("idle", 0.2, 80, 2, 1.52, 2.1, 85),
    "legs": ("idle", 0.2, 20, 0, 0.45, 2.6, 85),
    "portrait": ("idle", 0.2, 22, 0, 1.66, 1.7, 85),
    "firstperson": ("sword_idle", 0.3, 0, 0, 0, 0, 0),
    "fp_hands": ("sword_idle", 0.3, 0, 0, 0, 0, 0),          # from the head, 70 degree field of view, down the arms
    "hero": ("idle", 0.2, 38, -7, 1.02, 4.3, 50),             # low three-quarter with a sun-like key
}
want = argv[2].split(",") if len(argv) > 2 else ["front", "side", "back", "threequarter"]

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 30
bpy.ops.import_scene.gltf(filepath=GLB)
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
for o in list(bpy.data.objects):
    if o.type == "MESH" and o.name.startswith("Icosphere"):
        bpy.data.objects.remove(o)

# studio: grey world, soft key, fill, rim, a neutral floor
world = bpy.data.worlds.new("studio")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs[0].default_value = (0.42, 0.44, 0.47, 1)
bg.inputs[1].default_value = 0.55
scene.world = world


def area(name, loc, energy, size, col=(1, 1, 1)):
    d = bpy.data.lights.new(name, "AREA")
    d.energy, d.size, d.color = energy, size, col
    o = bpy.data.objects.new(name, d)
    scene.collection.objects.link(o)
    o.location = loc
    v = Vector((0, 0, 1.0)) - Vector(loc)
    o.rotation_euler = v.to_track_quat("-Z", "Y").to_euler()
    return o


area("key", (2.6, -3.6, 3.4), 520, 3.0, (1.0, 0.97, 0.92))
area("fill", (-3.8, -2.2, 1.8), 150, 4.0, (0.9, 0.95, 1.0))
area("rim", (-1.5, 4.0, 3.2), 420, 2.5)
area("rim2", (3.5, 3.0, 2.0), 180, 2.5)

areas = [(o, o.data.energy) for o in bpy.data.objects if o.type == "LIGHT"]
sun_d = bpy.data.lights.new("sun", "SUN")
sun_d.energy, sun_d.angle, sun_d.color = 0.0, math.radians(2.0), (1.0, 0.93, 0.82)
sun = bpy.data.objects.new("sun", sun_d)
scene.collection.objects.link(sun)
sun.rotation_euler = (math.radians(52), 0, math.radians(-38))

bpy.ops.mesh.primitive_plane_add(size=40)
floor = bpy.context.object
fm = bpy.data.materials.new("floor")
fm.use_nodes = True
fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.33, 0.33, 0.34, 1)
fm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
floor.data.materials.append(fm)

cam_d = bpy.data.cameras.new("cam")
cam = bpy.data.objects.new("cam", cam_d)
scene.collection.objects.link(cam)
scene.camera = cam

for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
    try:
        scene.render.engine = eng
        break
    except TypeError:
        pass
try:
    scene.eevee.taa_render_samples = 24
    scene.eevee.use_shadows = True
    scene.eevee.use_gtao = True
except Exception:
    pass
try:
    scene.eevee.use_raytracing = True
except Exception:
    pass
scene.view_settings.view_transform = "Standard"
scene.view_settings.exposure = -0.2
scene.render.resolution_x = int(SIZE * 0.75)
scene.render.resolution_y = SIZE
scene.render.image_settings.file_format = "PNG"

acts = {a.name: a for a in bpy.data.actions}
# the source library's own names, so the same shots work on the unrenamed mannequin file
for k, v in {"idle": "Idle_Loop", "walk": "Walk_Loop", "jog": "Jog_Fwd_Loop", "sprint": "Sprint_Loop",
             "crouch_idle": "Crouch_Idle_Loop", "crouch_walk": "Crouch_Fwd_Loop", "sword_idle": "Sword_Idle",
             "sword_attack": "Sword_Attack", "roll": "Roll", "death": "Death01"}.items():
    if k not in acts and v in acts:
        acts[k] = acts[v]
os.makedirs(OUT, exist_ok=True)
if rig.animation_data is None:
    rig.animation_data_create()
for t in list(rig.animation_data.nla_tracks):
    t.mute = True


def set_pose(clip, frac):
    ad = rig.animation_data
    if clip is None or clip not in acts:
        ad.action = None
        for pb in rig.pose.bones:
            pb.location = (0, 0, 0)
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.scale = (1, 1, 1)
        scene.frame_set(0)
        return clip is None
    a = acts[clip]
    ad.action = a
    if a.slots:
        ad.action_slot = a.slots[0]
    f0, f1 = a.frame_range
    scene.frame_set(int(round(f0 + (f1 - f0) * frac)))
    return True


for name in want:
    clip, frac, az, el, tz, dist, lens = SHOTS[name]
    ok = set_pose(clip, frac)
    if not ok:
        print("SKIP", name, "no clip", clip)
        continue
    bpy.context.view_layer.update()
    sun_d.energy = 5.0 if name == "hero" else 0.0
    for o, e in areas:
        o.data.energy = e * (0.25 if name == "hero" else 1.0)
    if name in ("firstperson", "fp_hands"):
        # camera at the head bone looking forward and a little down; hide helm and coif like the game does
        for o in bpy.data.objects:
            if o.name in ("helm", "coif"):
                o.hide_render = True
        hb = rig.pose.bones["DEF-head"]
        hp = rig.matrix_world @ hb.head
        cam.location = hp + Vector((0, -0.09, 0.12))
        cam.rotation_euler = (math.radians(42), 0, math.radians(180))
        cam_d.lens = 15
        cam_d.clip_start = 0.05
        if name == "fp_hands":
            cam.location = hp + Vector((0, -0.08, 0.11))
            cam.rotation_euler = (math.radians(30), 0, math.radians(180))
            cam_d.sensor_fit = "HORIZONTAL"
            cam_d.angle = math.radians(70)
        scene.render.resolution_x, scene.render.resolution_y = SIZE, int(SIZE * 0.5625)
    else:
        hips = rig.matrix_world @ rig.pose.bones["DEF-hips"].head
        tgt = Vector((hips.x, hips.y, tz))
        a, e = math.radians(az), math.radians(el)
        cam.location = tgt + Vector((math.sin(a) * math.cos(e) * dist, -math.cos(a) * math.cos(e) * dist, math.sin(e) * dist))
        cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
        cam_d.lens = lens
        scene.render.resolution_x, scene.render.resolution_y = int(SIZE * 0.75), SIZE
    scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("RENDERED", scene.render.filepath)
    for o in bpy.data.objects:
        if o.name in ("helm", "coif"):
            o.hide_render = False
