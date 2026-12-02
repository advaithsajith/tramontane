"""Build knight_standin.glb: the Quaternius UAL mannequin under the knight's contract.

Same skeleton, clip names and helm/coif/body mesh names as the real knight.glb, so
the player controller can be written and tested before the real model exists.

blender -b --factory-startup --python tools/blender/make_standin.py

Also prints each locomotion clip's natural ground speed (how fast the planted
foot travels backwards), which character_anim.gd uses to stop feet sliding.
"""
import os

import bmesh
import bpy

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "assets-src", "quaternius", "ual1", "std", "Godot",
                   "AnimationLibrary_Godot_Standard.glb")
OUT = os.path.join(ROOT, "game", "assets", "characters", "knight_standin.glb")

CLIPS = {
    "Idle_Loop": "idle",
    "Walk_Loop": "walk",
    "Jog_Fwd_Loop": "jog",
    "Sprint_Loop": "sprint",
    "Crouch_Idle_Loop": "crouch_idle",
    "Crouch_Fwd_Loop": "crouch_walk",
    "Jump_Start": "jump_start",
    "Jump_Loop": "fall",
    "Jump_Land": "land",
}
MOVING = ["walk", "jog", "sprint", "crouch_walk"]


def face_part(face, deform, head_i, neck_i):
    head = neck = 0.0
    for v in face.verts:
        w = v[deform]
        head += w.get(head_i, 0.0)
        neck += w.get(neck_i, 0.0)
    n = len(face.verts)
    if head / n >= 0.5:
        return "helm"
    if (head + neck) / n >= 0.5:
        return "coif"
    return "body"


def split_mannequin(src):
    """Three copies of the mesh, each keeping only its own faces."""
    head_i = src.vertex_groups["DEF-head"].index
    neck_i = src.vertex_groups["DEF-neck"].index
    made = {}
    for part in ("body", "helm", "coif"):
        ob = src.copy()
        ob.data = src.data.copy()
        ob.name = part
        ob.data.name = part
        src.users_collection[0].objects.link(ob)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        deform = bm.verts.layers.deform.verify()
        drop = [f for f in bm.faces if face_part(f, deform, head_i, neck_i) != part]
        bmesh.ops.delete(bm, geom=drop, context="FACES")
        bm.to_mesh(ob.data)
        bm.free()
        made[part] = ob
        print("PART %-5s faces %d" % (part, len(ob.data.polygons)))
    bpy.data.objects.remove(src, do_unlink=True)
    return made


def rename_clips(rig):
    ad = rig.animation_data
    if ad:
        ad.action = None
        for track in list(ad.nla_tracks):
            acts = [s.action for s in track.strips if s.action]
            if not acts or acts[0].name not in CLIPS:
                ad.nla_tracks.remove(track)
                continue
            new = CLIPS[acts[0].name]
            track.name = new
            for s in track.strips:
                s.name = new
    for act in list(bpy.data.actions):
        if act.name in CLIPS:
            act.name = CLIPS[act.name]
    for act in list(bpy.data.actions):
        if act.name not in CLIPS.values():
            bpy.data.actions.remove(act)


def set_action(rig, act):
    ad = rig.animation_data
    ad.action = act
    if act is not None and hasattr(ad, "action_slot") and ad.action_slot is None and act.slots:
        ad.action_slot = act.slots[0]


def natural_speed(rig, act):
    """Ground speed (m/s) the clip was animated for: how fast the ball of each
    foot travels backwards while it is planted (within 2 cm of its lowest point)."""
    scene = bpy.context.scene
    fps = scene.render.fps / scene.render.fps_base
    set_action(rig, act)
    f0, f1 = round(act.frame_range[0]), round(act.frame_range[1])
    fwd = rig.data.bones["DEF-toe.L"].head_local - rig.data.bones["DEF-foot.L"].head_local
    fwd.z = 0.0
    fwd.normalize()
    dist = 0.0
    steps = 0
    for side in ("L", "R"):
        pts = []
        for f in range(f0, f1 + 1):
            scene.frame_set(f)
            pts.append((rig.matrix_world @ rig.pose.bones["DEF-toe." + side].head).copy())
        floor = min(p.z for p in pts)
        for a, b in zip(pts, pts[1:]):
            back = -(b - a).dot(fwd)
            if a.z - floor < 0.02 and b.z - floor < 0.02 and back > 0.0:
                dist += back
                steps += 1
    length = (f1 - f0) / fps
    speed = dist / (steps / fps) if steps else 0.0
    return speed, length, steps


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # The library was animated at 30 fps. At Blender's default 24 the clip ends
    # fall between frames and the exporter cuts the loops short.
    bpy.context.scene.render.fps = 30
    bpy.ops.import_scene.gltf(filepath=SRC)
    rig = bpy.data.objects["Rig"]
    for ob in list(bpy.data.objects):
        if ob.type == "MESH" and ob.name != "Mannequin":
            bpy.data.objects.remove(ob, do_unlink=True)
    split_mannequin(bpy.data.objects["Mannequin"])
    rename_clips(rig)
    missing = [n for n in CLIPS.values() if n not in bpy.data.actions]
    if missing:
        raise SystemExit("missing clips: %s" % missing)

    tracks = list(rig.animation_data.nla_tracks)
    for t in tracks:
        t.mute = True
    fps = bpy.context.scene.render.fps
    for name in CLIPS.values():
        act = bpy.data.actions[name]
        length = (act.frame_range[1] - act.frame_range[0]) / fps
        if name in MOVING:
            speed, length, steps = natural_speed(rig, act)
            print("CLIP %-12s %.4f s  natural speed %.2f m/s  stride %.2f m per cycle  (%d planted samples)"
                  % (name, length, speed, speed * length, steps))
        else:
            print("CLIP %-12s %.4f s" % (name, length))
    set_action(rig, None)
    for t in tracks:
        t.mute = False
    bpy.context.scene.frame_set(0)

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_animations=True,
                              export_animation_mode="ACTIONS", export_skins=True)
    print("WROTE", OUT, os.path.getsize(OUT))


main()
