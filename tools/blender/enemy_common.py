"""Shared pipeline for the enemy characters (make_goblin.py, make_bandit.py).

Reuses the knight's toolkit (knight_lib), part helpers (knight_parts) and bake (knight_tex) by import;
nothing here changes what make_knight.py builds. Each enemy script overrides knight_parts' body tables
in its own process, builds its meshes, then calls finish().
"""
import math
import os
import sys
import time

import bpy
from mathutils import Vector as V

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "tools"))
SRC = os.path.join(ROOT, "assets-src", "quaternius", "ual1", "std", "Godot", "AnimationLibrary_Godot_Standard.glb")
TEXDIR = os.path.join(ROOT, "game", "assets", "textures")

import knight_lib as K          # noqa: E402
import knight_parts as P        # noqa: E402
from knight_lib import B, hring, ring, ss, tube_rings, w_bone, w_leg, w_upper   # noqa: E402

X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
PI = math.pi
D = math.radians
CLIPS = {
    "Idle_Loop": "idle", "Walk_Loop": "walk", "Jog_Fwd_Loop": "jog", "Sprint_Loop": "sprint",
    "Crouch_Idle_Loop": "crouch_idle", "Crouch_Fwd_Loop": "crouch_walk", "Jump_Start": "jump_start",
    "Jump_Loop": "fall", "Jump_Land": "land", "Sword_Idle": "sword_idle", "Sword_Attack": "sword_attack",
    "Hit_Chest": "hit_chest", "Hit_Head": "hit_head", "Death01": "death", "Roll": "roll",
}
ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
NO_BAKE = "--no-bake" in ARGV
TRI_LIMIT = 30000
SIZE = 2048
OUT_OVERRIDE = None
for _a in ARGV:
    if _a.startswith("--size="):
        SIZE = int(_a[7:])
    if _a.startswith("--out="):
        OUT_OVERRIDE = _a[6:]


def log(*a):
    print("[enemy]", *a)
    sys.stdout.flush()


def setup(mats):
    """Fresh scene with the library rig in its rest pose and one flat material per bake material."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 30
    bpy.ops.import_scene.gltf(filepath=SRC)
    rig = bpy.data.objects["Rig"]
    for ob in list(bpy.data.objects):
        if ob.type == "MESH":
            bpy.data.objects.remove(ob, do_unlink=True)
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)
    assert len(rig.data.bones) == 53
    K.set_bones([b.name for b in rig.data.bones])
    for name, (atlas, col, met, rough) in mats.items():
        K.MAT_ATLAS[name] = atlas
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (*col, 1)
        bsdf.inputs["Metallic"].default_value = met
        bsdf.inputs["Roughness"].default_value = rough
        m.use_backface_culling = False
    rig.data.pose_position = "REST"
    return rig


def finish(name, rig, objs, mats, specs):
    t0 = time.time()
    out = OUT_OVERRIDE or os.path.join(ROOT, "game", "assets", "characters", name + ".glb")
    scales = K.pack_atlases(objs, pad_px=6, size=SIZE)
    total = 0
    for ob in objs:
        tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        total += tris
        log("MESH %-10s tris %6d" % (ob.name, tris))
    log("TOTAL tris %d; atlases %s" % (total, {a: "%.2f px/mm" % (SIZE / s / 1000) for a, s in scales.items() if s < 19}))
    assert total < TRI_LIMIT
    if NO_BAKE:
        for ob in objs:
            ob.data.uv_layers.remove(ob.data.uv_layers["UVm"])
    else:
        import knight_tex as T
        T.SPECS.update(specs)
        T.bake_and_assign(objs, mats, SIZE, TEXDIR, log)
        for m in bpy.data.materials:        # the game loads several characters: keep material names apart
            if m.name.startswith("knight_"):
                m.name = name + m.name[6:]
        for im in bpy.data.images:
            if im.name.startswith("knight_"):
                im.name = name + im.name[6:]
    rig.data.pose_position = "POSE"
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
    bpy.context.scene.frame_set(0)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    kw = dict(filepath=out, export_format="GLB", export_animations=True, export_animation_mode="ACTIONS",
              export_skins=True, export_yup=True, export_apply=False, export_image_format="JPEG")
    try:
        bpy.ops.export_scene.gltf(export_image_quality=90, **kw)
    except TypeError:
        bpy.ops.export_scene.gltf(**kw)
    import glb_fix
    n = glb_fix.strip_jpeg_icc(out)
    log("WROTE %s  %.1f MB, %d clips, colour profiles stripped %d, in %.0f s"
        % (out, os.path.getsize(out) / 1e6, len(bpy.data.actions), n, time.time() - t0))


# ---------------------------------------------------------------- shared part helpers

def w_tunic(p):
    """Torso above the hip line; below it a short tunic skirt follows the thighs."""
    if p.z >= 1.0:
        return w_upper(p)
    S = ".L" if p.x >= 0 else ".R"
    k = ss(1.0, 0.86, p.z)
    return {"DEF-hips": 1 - k, "DEF-thigh" + S: k}


def hand(b, rig, palm_mat, finger_mat, scale=1.0, taper=0.05, tip=0.82, dens=1.6):
    """Left hand (mirror afterwards). Built at the rig's size so the finger weights are right, then
    scaled about the wrist for big-handed builds."""
    bone = lambda n: rig.data.bones[n].head_local.copy()
    tail = lambda n: rig.data.bones[n].tail_local.copy()
    S = ".L"
    start = len(b.bm.verts)
    palm = [(0.728, .068, .030, .023), (0.75, .068, .036, .023), (0.78, .069, .044, .021), (0.81, .070, .050, .019),
            (0.84, .071, .052, .017), (0.866, .071, .050, .014)]
    pr = [ring(V((x, cy, 1.437)), Y, Z, ry, rz, 12, p=3.0) for x, cy, ry, rz in palm]
    g, f, isl = b.loft(pr, palm_mat, w_upper, closed=True, dens=dens)
    b.cap(g[-1], V((0.873, .071, 1.437)), palm_mat, w_upper, isl=isl, inside=V((0.8, .07, 1.437)))

    def digit(names, r, axis, back):
        pts = [bone(names[0] + S), bone(names[1] + S), bone(names[2] + S), tail(names[2] + S)]
        d0 = (pts[1] - pts[0]).normalized()
        path, rad = [pts[0] - d0 * back], [r * 1.05]
        for i in range(3):
            for t_, k in ((0.10, 1.10), (0.5, 0.92), (0.90, 1.08)):
                path.append(pts[i].lerp(pts[i + 1], t_))
                rad.append(r * k * (1 - taper * i))
        td = (pts[3] - pts[2]).normalized()
        path.append(pts[3] + td * 0.001)
        rad.append(r * tip * (1 - taper * 2))
        w = P.finger_w(S, names, pts)
        g, f, isl = b.loft(tube_rings(path, rad, [x * 0.9 for x in rad], 6, axis), finger_mat, w, closed=True, dens=dens)
        b.cap(g[-1], path[-1] + td * (0.004 if tip > 0.6 else 0.012), finger_mat, w, isl=isl, inside=path[-2])

    for nm, r in (("index", .0100), ("middle", .0104), ("ring", .0098), ("pinky", .0088)):
        digit(["DEF-f_%s.0%d" % (nm, i) for i in (1, 2, 3)], r, Y, 0.014)
    digit(["DEF-thumb.0%d" % i for i in (1, 2, 3)], .0122, Z, 0.016)
    if scale != 1.0:
        b.bm.verts.ensure_lookup_table()
        c = V((0.735, 0.068, 1.437))
        for v in list(b.bm.verts)[start:]:
            v.co = c + (v.co - c) * scale


HOOD = [(1.86, .050, .060, .075, .015), (1.84, .090, .100, .118, .012), (1.79, .112, .126, .136, .006),
        (1.72, .118, .136, .142, 0.0), (1.65, .115, .128, .136, 0.0), (1.59, .108, .112, .126, .005),
        (1.54, .116, .116, .128, .010), (1.49, .150, .132, .142, .015)]


def hood(b, mat, m=1.0, drop=0.0, fwd=0.0, n=20, face_cols=5):
    """Left half of a deep hood on the head bone (mirror afterwards), open at the face. m scales it about
    the middle of the head; drop and fwd let a hunched head hang low and forward."""
    head = {"DEF-head": 1.0}
    w = lambda p: head if p.z > 1.63 - drop else w_upper(p)     # the crown is rigid to the head; only the skirt of the hood bends
    rows = [hring(1.70 + (z - 1.70) * m - drop, hw * m, yf * m, yb * m, n, cy=cy * m - fwd, p=2.1) for z, hw, yf, yb, cy in HOOD]
    g, f, isl = b.loft(rows, mat, w, skip=lambda i, j: 2 <= i <= 4 and j < face_cols)
    apex = V((0, 0.06 * m - fwd, 1.70 + 0.185 * m - drop))
    b.cap(g[0], apex, mat, w, isl=isl, inside=V((0, -fwd, 1.70 - drop)), wrap=False)
    b.lip(f, 0.006)


def face_patch(b, mat_low, mat_high, z_split, m=1.0, drop=0.0, fwd=0.0, r=0.86, z0=1.585, z1=1.80, bulge=0.0, nu=10, nv=8):
    """A curved panel filling the hood's face opening: mat_low below z_split (a wrap or a mask), mat_high above."""
    w = w_bone("DEF-head")
    zs = [1.70 + (z0 + (z1 - z0) * i / nv - 1.70) * m - drop for i in range(nv + 1)]
    zc = 1.70 + (z_split - 1.70) * m - drop
    rows = []
    for i, z in enumerate(zs):
        row = []
        for j in range(nu + 1):
            u = 2 * j / nu - 1
            t = u * D(58)
            k = r + bulge * math.cos(u * PI / 2) * math.sin(PI * i / nv)
            row.append(V((.118 * m * k * math.sin(t), -fwd - .136 * m * k * math.cos(t), z)))
        rows.append(row)
    cut = min(range(len(zs)), key=lambda i: abs(zs[i] - zc))
    inside = V((0, -fwd, 1.70 - drop))
    if cut > 0:
        b.loft(rows[:cut + 1], mat_low, w, inside=inside)
    if cut < nv:
        b.loft(rows[cut:], mat_high, w, inside=inside)
    return rows


def limb_wrap(b, rings, mat, w, dens=1.0):
    g, f, _ = b.loft(rings, mat, w, closed=True, dens=dens)
    b.lip(f, 0.004)


def strap_loop(b, z, off, width, thick, mat, w, n=48):
    ts = [2 * PI * k / n - PI for k in range(n)]
    pn = [P.sur_pt(t, z, off, folds=False) for t in ts]
    P.strap(b, [p for p, _ in pn], width, thick, mat, w, normals=[q for _, q in pn], closed=True)
