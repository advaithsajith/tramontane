"""Retarget combat clips from Universal Animation Library 2 (Unreal bone names)
onto the Library 1 rig the knight uses (Rigify DEF- names), and export them as
game/assets/characters/anim_combat.glb (armature and clips only).

    blender -b --factory-startup --python tools/blender/retarget_ual2.py

Both libraries share one mannequin, so the rest poses describe the same body.
Each source bone's rotation away from its rest pose is applied, in armature
space, to the matching target bone's rest pose.
"""
import json
import os

import bpy
from mathutils import Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "assets-src", "quaternius", "ual2", "std", "Unreal-Godot", "UAL2_Standard.glb")
TGT = os.path.join(ROOT, "assets-src", "quaternius", "ual1", "std", "Godot", "AnimationLibrary_Godot_Standard.glb")
OUT = os.path.join(ROOT, "game", "assets", "characters", "anim_combat.glb")
META = os.path.join(ROOT, "game", "assets", "characters", "anim_combat.json")

# output clip -> source actions played one after another
CLIPS = {
    "atk_left": ["Sword_Regular_A", "Sword_Regular_A_Rec"],
    "atk_right": ["Sword_Regular_B", "Sword_Regular_B_Rec"],
    "atk_overhead": ["Sword_Regular_C"],
    "atk_thrust": ["Sword_Dash"],
    "atk_heavy": ["Sword_Heavy_Combo"],
    "block": ["Sword_Block"],
    "knockback": ["Hit_Knockback"],
    "shield_idle": ["Idle_Shield_Loop"],
    "shield_bash": ["Shield_OneShot"],
    "guard_break": ["Idle_Shield_Break"],
    "punch": ["Melee_Hook", "Melee_Hook_Rec"],
}

BONE_MAP = {"root": "root", "pelvis": "DEF-hips", "spine_01": "DEF-spine.001", "spine_02": "DEF-spine.002",
            "spine_03": "DEF-spine.003", "neck_01": "DEF-neck", "Head": "DEF-head"}
for side, s in (("l", "L"), ("r", "R")):
    BONE_MAP.update({
        "clavicle_" + side: "DEF-shoulder." + s, "upperarm_" + side: "DEF-upper_arm." + s,
        "lowerarm_" + side: "DEF-forearm." + s, "hand_" + side: "DEF-hand." + s,
        "thigh_" + side: "DEF-thigh." + s, "calf_" + side: "DEF-shin." + s,
        "foot_" + side: "DEF-foot." + s, "ball_" + side: "DEF-toe." + s})
    for finger, name in (("index", "f_index"), ("middle", "f_middle"), ("ring", "f_ring"), ("pinky", "f_pinky"), ("thumb", "thumb")):
        for n in (1, 2, 3):
            BONE_MAP["%s_0%d_%s" % (finger, n, side)] = "DEF-%s.0%d.%s" % (name, n, s)
REVERSE = {v: k for k, v in BONE_MAP.items()}
MOVING = ("root", "DEF-hips")  # bones whose position is animated


def load(path, keep_name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    arm = None
    for o in set(bpy.data.objects) - before:
        if o.type == "ARMATURE":
            arm = o
    arm.name = keep_name
    return arm


def assign(arm, action):
    ad = arm.animation_data or arm.animation_data_create()
    ad.action = action
    if hasattr(ad, "action_slot") and getattr(action, "slots", None):
        ad.action_slot = action.slots[0]


bpy.ops.wm.read_factory_settings(use_empty=True)
src = load(SRC, "SRC")
src_actions = {a.name: a for a in bpy.data.actions}
tgt = load(TGT, "Rig")
tgt_old_actions = [a for a in bpy.data.actions if a.name not in src_actions]
scene = bpy.context.scene
scene.render.fps = 30

# Drop everything but the two armatures.
# Keep the target's skinned mannequin: without a skin the exporter writes no bone tracks.
for o in list(bpy.data.objects):
    if o not in (src, tgt) and not (o.type == "MESH" and o.parent == tgt and o.find_armature() == tgt):
        bpy.data.objects.remove(o, do_unlink=True)
if tgt.animation_data:
    tgt.animation_data.action = None
    # The importer parks every library clip on its own NLA track; drop them.
    for tr in list(tgt.animation_data.nla_tracks):
        tgt.animation_data.nla_tracks.remove(tr)
for a in tgt_old_actions:
    bpy.data.actions.remove(a)

order = []  # target bones, parents first


def walk(b):
    order.append(b.name)
    for c in b.children:
        walk(c)


for b in tgt.data.bones:
    if b.parent is None:
        walk(b)

rest_t = {b.name: b.matrix_local.copy() for b in tgt.data.bones}
rest_s = {b.name: b.matrix_local.copy() for b in src.data.bones}
for pb in tgt.pose.bones:
    pb.rotation_mode = "QUATERNION"

meta = {}
tracks = []
for out_name, parts in CLIPS.items():
    missing = [p for p in parts if p not in src_actions]
    if missing:
        print("SKIP", out_name, "missing", missing)
        continue
    act = bpy.data.actions.new(out_name)
    assign(tgt, act)
    frame_out = 0
    marks = []
    for part in parts:
        a = src_actions[part]
        assign(src, a)
        f0, f1 = int(round(a.frame_range[0])), int(round(a.frame_range[1]))
        # The first frame of a follow-on part repeats the previous part's last frame.
        start = f0 + (1 if marks else 0)
        for f in range(start, f1 + 1):
            scene.frame_set(f)
            bpy.context.view_layer.update()
            pose = {}
            for name in order:
                b = tgt.data.bones[name]
                parent = b.parent.name if b.parent else None
                parent_m = pose[parent] if parent else Matrix.Identity(4)
                parent_rest = rest_t[parent] if parent else Matrix.Identity(4)
                local_rest = parent_rest.inverted() @ rest_t[name]
                follow = parent_m @ local_rest  # where the bone sits if it does not move itself
                s_name = REVERSE.get(name)
                if s_name is None or s_name not in src.pose.bones:
                    pose[name] = follow
                    continue
                s_m = src.pose.bones[s_name].matrix
                delta = s_m.to_3x3() @ rest_s[s_name].to_3x3().inverted()
                rot = (delta @ rest_t[name].to_3x3()).to_4x4()
                if name in MOVING:
                    loc = rest_t[name].translation + (s_m.translation - rest_s[s_name].translation)
                else:
                    loc = follow.translation
                m = rot
                m.translation = loc
                pose[name] = m
                basis = follow.inverted() @ m
                pb = tgt.pose.bones[name]
                pb.rotation_quaternion = basis.to_quaternion()
                pb.keyframe_insert("rotation_quaternion", frame=frame_out)
                if name in MOVING:
                    pb.location = basis.translation
                    pb.keyframe_insert("location", frame=frame_out)
            frame_out += 1
        marks.append(round((frame_out - 1) / 30.0, 4))
    meta[out_name] = {"length": round((frame_out - 1) / 30.0, 4), "part_ends": marks}
    print("SLOT", out_name, [sl.identifier for sl in act.slots], "assigned", tgt.animation_data.action_slot.identifier if tgt.animation_data.action_slot else None)
    track = tgt.animation_data.nla_tracks.new()
    track.name = out_name
    strip = track.strips.new(out_name, 0, act)
    # Blender 5 actions are slotted: a strip with no slot plays nothing (a T-pose on export).
    if hasattr(strip, "action_slot") and getattr(act, "slots", None):
        strip.action_slot = act.slots[0]
    print("KEYS", out_name, sum(len(fc.keyframe_points) for layer in act.layers for st in layer.strips
                               for cb in st.channelbags for fc in cb.fcurves) if hasattr(act, "layers") else "?")
    tgt.animation_data.action = None
    tracks.append(out_name)
    print("CLIP", out_name, meta[out_name])

bpy.data.objects.remove(src, do_unlink=True)
bpy.ops.object.select_all(action="DESELECT")
tgt.select_set(True)
for o in bpy.data.objects:
    if o.parent == tgt:
        o.select_set(True)
bpy.context.view_layer.objects.active = tgt
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_animations=True,
                          export_animation_mode="NLA_TRACKS", export_yup=True, export_skins=True,
                          export_force_sampling=True, export_bake_animation=False, export_optimize_animation_size=False)
with open(META, "w", encoding="utf-8", newline="\n") as f:
    json.dump(meta, f, indent=1)
print("EXPORTED", OUT, len(tracks), "clips")
