"""Build the player knight from nothing: model, skin to the library rig, bake two 2K texture sets, export.

blender -b --factory-startup --python tools/blender/make_knight.py [-- --no-bake] [--out=path.glb] [--size=2048] [--dump=dir]

Output: game/assets/characters/knight.glb (one armature with the library's 53 bones plus 18 skirt cloth bones,
fourteen meshes, fifteen clips, three 2K texture sets).
Helpers beside this file: knight_lib.py (mesh toolkit), knight_parts.py (the parts), knight_tex.py (textures).
--no-bake skips the texture bake and uses flat colours, for quick checks of shape and skinning.
"""
import os
import sys
import time

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
ROOT = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(ROOT, "assets-src", "quaternius", "ual1", "std", "Godot", "AnimationLibrary_Godot_Standard.glb")
OUT = os.path.join(ROOT, "game", "assets", "characters", "knight.glb")
TEXDIR = os.path.join(ROOT, "game", "assets", "textures")

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
NO_BAKE = "--no-bake" in argv
SIZE = 2048
DUMP = None
for a in argv:
    if a.startswith("--dump="):
        DUMP = a[7:]
    if a.startswith("--out="):
        OUT = a[6:]
    if a.startswith("--size="):
        SIZE = int(a[7:])

CLIPS = {
    "Idle_Loop": "idle", "Walk_Loop": "walk", "Jog_Fwd_Loop": "jog", "Sprint_Loop": "sprint",
    "Crouch_Idle_Loop": "crouch_idle", "Crouch_Fwd_Loop": "crouch_walk", "Jump_Start": "jump_start",
    "Jump_Loop": "fall", "Jump_Land": "land", "Sword_Idle": "sword_idle", "Sword_Attack": "sword_attack",
    "Hit_Chest": "hit_chest", "Hit_Head": "hit_head", "Death01": "death", "Roll": "roll",
}

# bake material -> (atlas, flat preview colour, metallic, roughness).  M = metal and mail, C = cloth and leather
MATS = {
    "mail": ("M", (0.20, 0.21, 0.22), 1.0, 0.6),
    "steel": ("M", (0.30, 0.31, 0.32), 1.0, 0.45),
    "dark": ("M", (0.004, 0.004, 0.004), 0.0, 1.0),
    "brass": ("M", (0.45, 0.32, 0.13), 1.0, 0.45),
    "surcoat": ("C", (0.30, 0.045, 0.04), 0.0, 0.9),
    "gambeson": ("C", (0.60, 0.54, 0.42), 0.0, 0.92),
    "shield_face": ("C", (0.30, 0.045, 0.04), 0.0, 0.6),
    "glove": ("L", (0.17, 0.10, 0.05), 0.0, 0.6),
    "leather_thick": ("L", (0.15, 0.085, 0.045), 0.0, 0.6),
    "leather_boot": ("L", (0.10, 0.06, 0.035), 0.0, 0.65),
    "leather_belt": ("L", (0.13, 0.07, 0.04), 0.0, 0.55),
    "leather_scab": ("L", (0.07, 0.04, 0.028), 0.0, 0.55),
    "grip": ("L", (0.09, 0.05, 0.03), 0.0, 0.65),
    "shield_back": ("L", (0.22, 0.15, 0.09), 0.0, 0.8),
}


def log(*a):
    print("[knight]", *a)
    sys.stdout.flush()


def add_cloth_bones(rig, K, P):
    """Skirt chains for the game's spring bones. The 53 library bones are left exactly as they were."""
    import math
    before = {b.name: (b.parent.name if b.parent else None) for b in rig.data.bones}
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = rig.data.edit_bones
    made = []
    for nm, ang in zip(K.SK_NAMES, K.SK_ANG):
        for side, sgn in (("l", 1.0), ("r", -1.0)):
            prev = eb["DEF-hips"]
            for i in range(3):
                bn = eb.new("cloth_skirt_%s%s_%d" % (nm, side, i + 1))
                bn.head = P.sur_pt(sgn * math.radians(ang), K.SK_Z[i], -0.02, folds=False)[0]
                bn.tail = P.sur_pt(sgn * math.radians(ang), K.SK_Z[i + 1], -0.02, folds=False)[0]
                bn.parent = prev
                bn.use_connect = False
                bn.use_deform = True
                prev = bn
                made.append(bn.name)
    bpy.ops.object.mode_set(mode="OBJECT")
    after = {b.name: (b.parent.name if b.parent else None) for b in rig.data.bones}
    assert all(after.get(k) == v for k, v in before.items()) and len(after) == 53 + len(made), "library bones changed"
    return made


def finish_glb(path, log):
    """Drop the cloth bones from every clip (the exporter samples all bones; the game simulates these),
    and strip JPEG colour profiles, which Godot 4.7's loader rejects."""
    sys.path.insert(0, os.path.join(ROOT, "tools"))
    import glb_fix
    doc, binary = glb_fix.read_glb(path)
    cloth = {i for i, n in enumerate(doc["nodes"]) if n.get("name", "").startswith("cloth_")}
    dropped = 0
    for a in doc.get("animations", []):
        keep = [c for c in a["channels"] if c["target"].get("node") not in cloth]
        dropped += len(a["channels"]) - len(keep)
        used = sorted({c["sampler"] for c in keep})
        remap = {s_: i for i, s_ in enumerate(used)}
        a["samplers"] = [a["samplers"][s_] for s_ in used]
        for c in keep:
            c["sampler"] = remap[c["sampler"]]
        a["channels"] = keep
    glb_fix.write_glb(path, doc, binary)
    n = glb_fix.strip_jpeg_icc(path)
    doc, binary = glb_fix.read_glb(path)
    bad = 0
    for im in doc.get("images", []):
        bv = doc["bufferViews"][im["bufferView"]]
        data = binary[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]]
        k = 2
        while k < len(data) - 4 and data[k] == 0xFF and data[k + 1] != 0xDA:
            if data[k + 1] == 0xE2:
                bad += 1
            k += 2 + int.from_bytes(data[k + 2:k + 4], "big")
    assert bad == 0, "an embedded JPEG still carries an APP2 segment"
    log("cloth bones %d, clip channels on them removed %d, colour profiles stripped %d, APP2 segments left %d"
        % (len(cloth), dropped, n, bad))


def main():
    t0 = time.time()
    import knight_lib as K
    import knight_parts as P

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 30        # the library was animated at 30 fps; at 24 the loop ends fall between frames
    bpy.ops.import_scene.gltf(filepath=SRC)
    rig = bpy.data.objects["Rig"]
    for ob in list(bpy.data.objects):
        if ob.type == "MESH":
            bpy.data.objects.remove(ob, do_unlink=True)
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)
    assert len(rig.data.bones) == 53, len(rig.data.bones)
    cloth = add_cloth_bones(rig, K, P)
    log("cloth chains:", ", ".join(sorted({c[:-2] for c in cloth})))
    K.set_bones([b.name for b in rig.data.bones])
    for name, (atlas, col, met, rough) in MATS.items():
        K.MAT_ATLAS[name] = atlas
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (*col, 1)
        bsdf.inputs["Metallic"].default_value = met
        bsdf.inputs["Roughness"].default_value = rough
        m.use_backface_culling = False

    rig.data.pose_position = "REST"
    builders = [P.build_body, P.build_helm, P.build_coif, P.build_surcoat, P.build_gauntlets, P.build_greaves,
                P.build_boots, P.build_spurs, P.build_belt, P.build_pouch, P.build_dagger, P.build_scabbard, P.build_sword,
                P.build_shield]
    objs = [f(rig) for f in builders]

    scales = K.pack_atlases(objs, pad_px=6, size=SIZE)
    for a, S in scales.items():
        log("atlas %s: %.3f m across, %.2f px per mm at %d" % (a, S, SIZE / S / 1000, SIZE))

    total = 0
    for ob in objs:
        me = ob.data
        tris = sum(len(p.vertices) - 2 for p in me.polygons)
        total += tris
        zs = [v.co.z for v in me.vertices]
        log("MESH %-10s tris %6d  verts %6d  z %.3f..%.3f  mats %s" % (ob.name, tris, len(me.vertices), min(zs), max(zs), [m.name for m in me.materials]))
    log("TOTAL tris %d" % total)
    assert total < 60000, "over the triangle budget"

    if NO_BAKE:
        for ob in objs:
            for layer in ("UVm",):
                ob.data.uv_layers.remove(ob.data.uv_layers[layer])
    else:
        import knight_tex as T
        T.bake_and_assign(objs, MATS, SIZE, TEXDIR, log, dump=DUMP)
    rig.data.pose_position = "POSE"

    # clips: keep the fifteen, under the game's names
    ad = rig.animation_data
    ad.action = None
    for track in list(ad.nla_tracks):
        acts = [s.action for s in track.strips if s.action]
        if not acts or acts[0].name not in CLIPS:
            ad.nla_tracks.remove(track)
            continue
        track.name = CLIPS[acts[0].name]
        for s in track.strips:
            s.name = track.name
    for act in list(bpy.data.actions):
        if act.name in CLIPS:
            act.name = CLIPS[act.name]
    for act in list(bpy.data.actions):
        if act.name not in CLIPS.values():
            bpy.data.actions.remove(act)
    missing = [n for n in CLIPS.values() if n not in bpy.data.actions]
    assert not missing, missing
    scene.frame_set(0)

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    kw = dict(filepath=OUT, export_format="GLB", export_animations=True, export_animation_mode="ACTIONS",
              export_skins=True, export_yup=True, export_apply=False, export_image_format="JPEG")
    try:
        bpy.ops.export_scene.gltf(export_image_quality=90, **kw)
    except TypeError:
        bpy.ops.export_scene.gltf(**kw)
    finish_glb(OUT, log)
    log("WROTE %s  %.1f MB  in %.0f s" % (OUT, os.path.getsize(OUT) / 1e6, time.time() - t0))


main()
