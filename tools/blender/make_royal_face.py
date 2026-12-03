"""A realistic face for the princess or the King, made with MPFB (MakeHuman for Blender, CC0 assets).

  blender -b --python tools/blender/make_royal_face.py -- --who=princess [--shot=C:/x.png]

Reads the royal's existing model to measure the old scripted head, builds a MakeHuman of the right sex and
age with the CC0 system skin, eyes, brows and lashes, cuts out the head and neck, scales and places it over
the old head (so the hair, veil, crown and beard shells still fit), and exports
game/assets/characters/<who>_face.glb in the model's own space. The game hangs it on the DEF-head bone and
hides the old head (see enemy.gd). No GPL code ships: only the CC0 mesh and textures are exported.
"""
import importlib
import os
import sys

import addon_utils
import bpy
from mathutils import Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
CHAR = os.path.join(ROOT, "game", "assets", "characters")
DATA = os.path.expandvars(r"%APPDATA%\Blender Foundation\Blender\5.3\extensions\.user\user_default\mpfb\data")
NECK_CUT = 1.47      # keep everything above this (the old head's neck began at 1.475; the collar hides the edge)

WHO = {
    "princess": {
        "macro": {"gender": 0.0, "age": 0.44, "muscle": 0.42, "weight": 0.42, "proportions": 0.75, "height": 0.45,
                  "cupsize": 0.5, "firmness": 0.6, "race": {"caucasian": 0.9, "african": 0.02, "asian": 0.08}},
        "skin": "young_caucasian_female/young_caucasian_female.mhmat",
        "eyes": "brownlight", "brows": "eyebrow010", "lashes": "eyelashes02", "tint": (0.93, 0.80, 0.72),
        "hair": "long01", "hair_tint": (0.55, 0.32, 0.2),
    },
    # The player's knight, bareheaded once his helm comes off. His rig is the same as
    # the royals', so his face is fitted to the King's old head.
    "knight": {
        "macro": {"gender": 1.0, "age": 0.55, "muscle": 0.7, "weight": 0.5, "proportions": 0.6, "height": 0.55,
                  "cupsize": 0.5, "firmness": 0.5, "race": {"caucasian": 0.85, "african": 0.05, "asian": 0.1}},
        "skin": "middleage_caucasian_male/middleage_caucasian_male.mhmat",
        "eyes": "brown", "brows": "eyebrow002", "lashes": "eyelashes01", "tint": (0.9, 0.76, 0.66),
        "hair": "short02", "hair_tint": (0.45, 0.32, 0.22),
        "measure": "king",
    },
    "king": {
        "macro": {"gender": 1.0, "age": 0.88, "muscle": 0.5, "weight": 0.62, "proportions": 0.5, "height": 0.55,
                  "cupsize": 0.5, "firmness": 0.4, "race": {"caucasian": 0.92, "african": 0.02, "asian": 0.06}},
        "skin": "old_caucasian_male/old_caucasian_male.mhmat",
        "eyes": "bluegreen", "brows": "eyebrow001", "lashes": "eyelashes01", "tint": (0.92, 0.78, 0.70),
        "hair": "short02", "hair_tint": (2.6, 2.5, 2.4), "hair_grey": True,
    },
}


def arg(name, default=None):
    for a in sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []:
        if a.startswith("--" + name + "="):
            return a.split("=", 1)[1]
    return default


def mhmat_texture(mhmat):
    """The diffuse texture a MakeHuman .mhmat names, as an absolute path."""
    folder = os.path.dirname(mhmat)
    for line in open(mhmat, encoding="utf-8", errors="ignore"):
        bits = line.split()
        if len(bits) >= 2 and bits[0] == "diffuseTexture":
            return os.path.join(folder, bits[1])
    return None


def tinted(path, tint, grey=False, size=1024):
    """A copy of a texture with the tint baked into its pixels (glTF cannot carry a mix node), at most `size` px."""
    import numpy as np
    img = bpy.data.images.load(path)
    if max(img.size) > size:
        img.scale(size, size * img.size[1] // img.size[0])
    if tint == (1, 1, 1) and not grey:
        return img
    px = np.array(img.pixels[:], dtype=np.float32).reshape(-1, 4)
    if grey:
        luma = px[:, :3] @ np.array([0.3, 0.59, 0.11], dtype=np.float32)
        px[:, :3] = np.clip(luma[:, None] * np.array(tint, dtype=np.float32), 0.0, 1.0)
    else:
        px[:, :3] = np.clip(px[:, :3] * np.array(tint, dtype=np.float32), 0.0, 1.0)
    out = bpy.data.images.new(os.path.basename(path) + "_t", img.size[0], img.size[1], alpha=True)
    out.pixels.foreach_set(px.ravel())
    out.file_format = "PNG"
    out.pack()
    return out


def material(name, tex, rough, alpha=False, sss=0.0, tint=(1, 1, 1), grey=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    if tex and os.path.exists(tex):
        img = nt.nodes.new("ShaderNodeTexImage")
        img.image = tinted(tex, tint, grey, 2048 if name == "face_skin" else 1024)
        nt.links.new(img.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha:
            nt.links.new(img.outputs["Alpha"], bsdf.inputs["Alpha"])
    if sss > 0.0:
        bsdf.inputs["Subsurface Weight"].default_value = sss
        bsdf.inputs["Subsurface Radius"].default_value = (1.0, 0.35, 0.2)
        bsdf.inputs["Subsurface Scale"].default_value = 0.01
    if alpha and hasattr(m, "surface_render_method"):
        m.surface_render_method = "DITHERED"
    return m


def baked_copy(obj, name):
    """A plain mesh object with every shape key and modifier (the helper mask) applied."""
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    mesh = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=dg)
    o = bpy.data.objects.new(name, mesh)
    o.matrix_world = obj.matrix_world.copy()
    bpy.context.scene.collection.objects.link(o)
    return o


def world_verts(o):
    return [o.matrix_world @ v.co for v in o.data.vertices]


def band_metrics(verts, top, lo, hi):
    """Depth (y extent) and centre y of the skull between top-hi and top-lo."""
    ys = [v.y for v in verts if top - hi <= v.z <= top - lo]
    return max(ys) - min(ys), (max(ys) + min(ys)) * 0.5


def main():
    who = arg("who", "princess")
    cfg = WHO[who]
    mod = next(m.__name__ for m in addon_utils.modules() if m.__name__.endswith(".mpfb"))
    addon_utils.enable(mod, default_set=True)
    HS = importlib.import_module(mod + ".services.humanservice").HumanService

    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)

    # --- measure the old scripted head ---
    bpy.ops.import_scene.gltf(filepath=os.path.join(CHAR, cfg.get("measure", who) + ".glb"))
    old = bpy.data.objects.get("head")
    ov = world_verts(old)
    o_top = max(v.z for v in ov)
    o_depth, o_cy = band_metrics(ov, o_top, 0.04, 0.12)
    front_is_neg_y = min(v.y for v in ov) < -0.08
    print("FACE old head top %.3f depth %.3f cy %.3f front -Y %s" % (o_top, o_depth, o_cy, front_is_neg_y))

    # --- a MakeHuman of the right sex and age ---
    base = HS.create_human(macro_detail_dict=cfg["macro"])
    eyes = HS.add_mhclo_asset(os.path.join(DATA, "eyes", "low-poly", "low-poly.mhclo"), base, asset_type="Eyes",
                              set_up_rigging=False, interpolate_weights=False, import_subrig=False, import_weights=False)
    brows = HS.add_mhclo_asset(os.path.join(DATA, "eyebrows", cfg["brows"], cfg["brows"] + ".mhclo"), base, asset_type="Eyebrows",
                               set_up_rigging=False, interpolate_weights=False, import_subrig=False, import_weights=False)
    lashes = HS.add_mhclo_asset(os.path.join(DATA, "eyelashes", cfg["lashes"], cfg["lashes"] + ".mhclo"), base, asset_type="Eyelashes",
                                set_up_rigging=False, interpolate_weights=False, import_subrig=False, import_weights=False)
    hair = HS.add_mhclo_asset(os.path.join(DATA, "hair", cfg["hair"], cfg["hair"] + ".mhclo"), base, asset_type="Hair",
                              set_up_rigging=False, interpolate_weights=False, import_subrig=False, import_weights=False)
    bpy.context.view_layer.update()

    parts = {"face_skin": base, "face_eyes": eyes, "face_brows": brows, "face_lashes": lashes, "face_hair": hair}
    baked = {}
    for name, src in parts.items():
        if src is None:
            print("FACE missing", name)
            continue
        baked[name] = baked_copy(src, name)
    for src in [base, eyes, brows, lashes, hair]:
        if src is not None:
            bpy.data.objects.remove(src)

    # --- fit over the old head: same skull depth, same crown, same centre; face the same way ---
    sv = world_verts(baked["face_skin"])
    n_top = max(v.z for v in sv)
    n_depth, n_cy = band_metrics(sv, n_top, 0.04 * n_top / o_top, 0.12 * n_top / o_top)
    nose_neg = min(v.y for v in sv if v.z > n_top - 0.2)
    nose_pos = max(v.y for v in sv if v.z > n_top - 0.2)
    new_front_neg = abs(nose_neg - n_cy) > abs(nose_pos - n_cy)
    flip = new_front_neg != front_is_neg_y
    s = o_depth / n_depth
    print("FACE new top %.3f depth %.3f scale %.3f flip %s" % (n_top, n_depth, s, flip))
    for o in baked.values():
        me = o.data
        mw = o.matrix_world
        for v in me.vertices:
            p = mw @ v.co
            if flip:
                p = Vector((-p.x, -p.y, p.z))
                cy = -n_cy
            else:
                cy = n_cy
            q = Vector((p.x * s, (p.y - cy) * s + o_cy, (p.z - n_top) * s + o_top))
            v.co = q
        o.matrix_world.identity()
        me.update()
        if flip:
            me.flip_normals()

    # --- keep the head and neck only ---
    import bmesh
    skin = baked["face_skin"]
    bm = bmesh.new()
    bm.from_mesh(skin.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < NECK_CUT or (v.co.z < o_top - 0.25 and abs(v.co.x) > 0.068)], context="VERTS")
    bm.to_mesh(skin.data)
    bm.free()
    bpy.ops.object.select_all(action="DESELECT")

    # --- materials (plain PBR so the glTF carries them) ---
    skin_tex = mhmat_texture(os.path.join(DATA, "skins", cfg["skin"]))
    eye_tex = os.path.join(DATA, "eyes", "materials", cfg["eyes"] + "_eye.png")
    brow_tex = os.path.join(DATA, "eyebrows", cfg["brows"], cfg["brows"] + ".png")
    lash_tex = os.path.join(DATA, "eyelashes", cfg["lashes"], cfg["lashes"] + ".png")
    mats = {"face_skin": material("face_skin", skin_tex, 0.5, sss=0.12, tint=cfg["tint"]),
            "face_eyes": material("face_eyes", eye_tex, 0.15),
            "face_brows": material("face_brows", brow_tex, 0.8, alpha=True),
            "face_lashes": material("face_lashes", lash_tex, 0.8, alpha=True),
            "face_hair": material("face_hair", os.path.join(DATA, "hair", cfg["hair"], cfg["hair"] + "_diffuse.png"), 0.55,
                                  alpha=True, tint=cfg["hair_tint"], grey=cfg.get("hair_grey", False))}
    for name, o in baked.items():
        o.data.materials.clear()
        o.data.materials.append(mats[name])
        for poly in o.data.polygons:
            poly.use_smooth = True

    tris = sum(len(p.vertices) - 2 for o in baked.values() for p in o.data.polygons)
    print("FACE triangles", tris)

    # --- export the face alone ---
    for o in baked.values():
        o.select_set(True)
    out = os.path.join(CHAR, who + "_face.glb")
    bpy.ops.export_scene.gltf(filepath=out, use_selection=True, export_format="GLB", export_animations=False,
                              export_skins=False, export_apply=True, export_image_format="AUTO")
    print("FACE wrote", out, os.path.getsize(out) // 1024, "KB")

    # --- a portrait to check, with the old head hidden ---
    shot = arg("shot")
    if shot:
        old.hide_render = True
        for gone in ("hair", "beard"):
            if bpy.data.objects.get(gone):
                bpy.data.objects[gone].hide_render = True
        for o in bpy.data.objects:
            if o.type == "ARMATURE":
                o.data.pose_position = "REST"
        for o in bpy.data.objects:
            if o.type == "MESH" and o.name not in baked and o.name not in (old.name, "hair", "beard"):
                o.hide_render = False
        scene = bpy.context.scene
        scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE_NEXT"
        scene.render.resolution_x, scene.render.resolution_y = 600, 750
        ydir = -1.0 if front_is_neg_y else 1.0
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        cam.data.lens = 85
        scene.collection.objects.link(cam)
        target = Vector((0.0, o_cy, o_top - 0.13))
        cam.location = target + Vector((0.28, ydir * 0.95, 0.03))
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.camera = cam
        for loc, energy, size in [((0.6, ydir * 1.2, 2.3), 120.0, 1.2), ((-1.0, ydir * 0.6, 1.8), 40.0, 2.0), ((0.0, -ydir * 1.0, 2.2), 60.0, 1.0)]:
            light = bpy.data.objects.new("L", bpy.data.lights.new("L", "AREA"))
            light.data.energy = energy
            light.data.size = size
            light.location = loc
            light.rotation_euler = (target - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
            scene.collection.objects.link(light)
        world = bpy.data.worlds.new("w")
        world.color = (0.25, 0.25, 0.27)
        scene.world = world
        scene.render.filepath = shot
        bpy.ops.render.render(write_still=True)
        print("FACE shot", shot)


main()
