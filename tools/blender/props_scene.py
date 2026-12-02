"""Shared helpers for the prop-dressing scripts (props_layout_build.py and
preview_props.py): loading the ward and prop files into Blender, converting
between Godot and Blender axes, ray casts, a preview camera and light.

Godot is +Y up, +Z south; Blender is +Z up. A point (x, y, z) in Godot is
(x, -z, y) in Blender. A layout entry's rotation_deg is a Godot Node3D
`rotation_degrees`, i.e. Euler YXZ: basis = Ry * Rx * Rz.
"""
import json
import math
import os

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
GAME = os.path.join(ROOT, "game")
KIT = os.path.join(GAME, "assets", "courtyard")
TEX = os.path.join(GAME, "assets", "textures")
PROPS = os.path.join(GAME, "assets", "props")
LAYOUT = os.path.join(KIT, "props_layout.json")
OUT = os.path.join(ROOT, "docs", "previews", "props")

# Godot -> Blender change of basis
C = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
CI = C.inverted()


def g2b(p):
    return Vector((p[0], -p[2], p[1]))


def b2g(v):
    return (v[0], v[2], -v[1])


def godot_basis(rot_deg):
    rx, ry, rz = (math.radians(a) for a in rot_deg)
    return Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rx, 4, "X") @ Matrix.Rotation(rz, 4, "Z")


def godot_xform(position, rot_deg, scale=1.0):
    """Blender world matrix for a Godot position / rotation_degrees / scale."""
    mg = Matrix.Translation(Vector(position)) @ godot_basis(rot_deg) @ Matrix.Scale(scale, 4)
    return C @ mg @ CI


def res_to_path(res):
    assert res.startswith("res://"), res
    return os.path.join(GAME, *res[6:].split("/"))


# ---------------------------------------------------------------- the ward

FLAT = {"iron": ((0.05, 0.05, 0.055), 0.55, 1.0), "rope": ((0.42, 0.33, 0.2), 0.95, 0.0)}
_mats = {}
_pieces = {}


def _sock(coll, ident):
    return next(s for s in coll if s.identifier == ident)


def ward_material(name):
    """Kit materials are bound by slot name to game/assets/textures/<name>/."""
    if name in _mats:
        return _mats[name]
    mat = bpy.data.materials.new("PV_" + name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    vc = nt.nodes.new("ShaderNodeVertexColor")
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    _sock(mix.inputs, "Factor_Float").default_value = 1.0
    nt.links.new(vc.outputs["Color"], _sock(mix.inputs, "B_Color"))
    nt.links.new(_sock(mix.outputs, "Result_Color"), bsdf.inputs["Base Color"])
    folder = os.path.join(TEX, name)
    if name in FLAT or not os.path.isfile(os.path.join(folder, "albedo.jpg")):
        col, rough, metal = FLAT.get(name, ((0.5, 0.5, 0.5), 0.9, 0.0))
        _sock(mix.inputs, "A_Color").default_value = (col[0], col[1], col[2], 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
    else:
        def tex(fn, colorspace):
            img = bpy.data.images.load(os.path.join(folder, fn))
            if img.size[0] > 1024:
                img.scale(1024, 1024)
            img.colorspace_settings.name = colorspace
            node = nt.nodes.new("ShaderNodeTexImage")
            node.image = img
            return node

        alb = tex("albedo.jpg", "sRGB")
        nt.links.new(alb.outputs["Color"], _sock(mix.inputs, "A_Color"))
        if os.path.isfile(os.path.join(folder, "normal.jpg")):
            nrm = tex("normal.jpg", "Non-Color")
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nt.links.new(nrm.outputs["Color"], nm.inputs["Color"])
            nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        if os.path.isfile(os.path.join(folder, "orm.jpg")):
            orm = tex("orm.jpg", "Non-Color")
            sep = nt.nodes.new("ShaderNodeSeparateColor")
            nt.links.new(orm.outputs["Color"], sep.inputs["Color"])
            nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    mat.use_backface_culling = name != "rough_linen"
    _mats[name] = mat
    return mat


def _load_piece(name):
    if name in _pieces:
        return _pieces[name]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(KIT, name + ".glb"))
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    for ob in meshes:
        for slot in ob.material_slots:
            if slot.material:
                slot.material = ward_material(slot.material.name.split(".")[0])
    for o in new:
        o.hide_render = True
        o.hide_viewport = True
    _pieces[name] = meshes
    return meshes


def build_ward(only=None):
    """Instance every layout.json placement. Returns (layout dict, [objects])."""
    with open(os.path.join(KIT, "layout.json"), encoding="utf-8") as fh:
        lay = json.load(fh)
    col = bpy.context.scene.collection
    made = []
    for n, e in enumerate(lay["placements"]):
        if only and e["piece"] not in only:
            continue
        xf = godot_xform(e["position"], (0, e.get("rotation_y_deg", 0.0), 0))
        for src in _load_piece(e["piece"]):
            inst = bpy.data.objects.new("W_%s_%02d" % (e["piece"], n), src.data)
            inst.matrix_world = xf @ src.matrix_world
            inst["piece"] = e["piece"]
            col.objects.link(inst)
            made.append(inst)
    return lay, made


# ---------------------------------------------------------------- props

_props = {}


def load_prop(res):
    """Import a prop glTF once and return one joined mesh datablock whose
    coordinates are the file's own scene space (Blender axes)."""
    if res in _props:
        return _props[res]
    path = res_to_path(res)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    assert meshes, "no mesh in " + res
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    ob = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = ob.data
    me.name = "PROP_" + os.path.basename(path)
    me.use_fake_user = True
    for o in new:
        if o.name in bpy.data.objects:
            bpy.data.objects.remove(o)
    _props[res] = me
    return me


def tri_count(me):
    me.calc_loop_triangles()
    return len(me.loop_triangles)


def bounds_g(me):
    """(min, max) of a prop mesh in Godot axes."""
    pts = [b2g(v.co) for v in me.vertices]
    lo = [min(p[a] for p in pts) for a in range(3)]
    hi = [max(p[a] for p in pts) for a in range(3)]
    return lo, hi


def place_prop(entry, name=None):
    me = load_prop(entry["file"])
    ob = bpy.data.objects.new(name or ("P_" + me.name[5:]), me)
    ob.matrix_world = godot_xform(entry["position"], entry.get("rotation_deg", (0, 0, 0)), entry.get("scale", 1.0))
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ---------------------------------------------------------------- rays

def ray(origin_g, direction_g, dist=50.0):
    """Ray cast in Godot axes against everything in the scene.
    Returns (hit point in Godot axes, object) or (None, None)."""
    dg = bpy.context.evaluated_depsgraph_get()
    ok, loc, nrm, idx, ob, mat = bpy.context.scene.ray_cast(dg, g2b(origin_g), g2b(direction_g).normalized(), distance=dist)
    if not ok:
        return None, None
    return b2g(loc), ob


# ---------------------------------------------------------------- render

def setup_scene(res=(960, 600), samples=16):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.eevee.taa_render_samples = samples
    try:
        sc.eevee.use_shadows = True
        sc.eevee.use_raytracing = False
    except Exception:
        pass
    sc.render.image_settings.file_format = "PNG"
    try:
        sc.view_settings.view_transform = "AgX"
        sc.view_settings.look = "AgX - Medium High Contrast"
    except Exception as e:
        print("view transform:", e)
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    try:
        sky = world.node_tree.nodes.new("ShaderNodeTexSky")
        sky.sky_type = "HOSEK_WILKIE"
        sky.sun_direction = Vector((-0.45, -0.6, 0.66)).normalized()
        sky.turbidity = 3.0
        world.node_tree.links.new(sky.outputs["Color"], bg.inputs["Color"])
        bg.inputs["Strength"].default_value = 2.0
    except Exception as e:
        print("sky fallback:", e)
        bg.inputs["Color"].default_value = (0.5, 0.65, 0.9, 1.0)
        bg.inputs["Strength"].default_value = 1.0
    sc.world = world
    sun_d = bpy.data.lights.new("Sun", "SUN")
    sun_d.energy = 4.0
    sun_d.color = (1.0, 0.95, 0.86)
    sun_d.angle = math.radians(1.5)
    sun = bpy.data.objects.new("Sun", sun_d)
    sc.collection.objects.link(sun)
    cam_d = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_d)
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam_d.clip_start = 0.03
    cam_d.clip_end = 400
    return sc, cam, sun


def aim(ob, frm_g, to_g):
    ob.location = g2b(frm_g)
    ob.rotation_euler = (g2b(to_g) - g2b(frm_g)).to_track_quat("-Z", "Y").to_euler()


def sun_from(sun, dir_to_sun_g):
    d = g2b(dir_to_sun_g).normalized()
    sun.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("RENDERED", path, flush=True)


def mannequin(pos_g, yaw_deg=0.0):
    """1.8 m scale figure standing at a Godot position."""
    import bmesh
    me = bpy.data.meshes.new("man")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=10, radius1=0.2, radius2=0.17, depth=1.5,
                          matrix=Matrix.Translation((0, 0, 0.75)))
    bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.13, matrix=Matrix.Translation((0, 0, 1.67)))
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("man", me)
    m = bpy.data.materials.new("man")
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.45, 0.1, 0.08, 1)
    me.materials.append(m)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = g2b(pos_g)
    return ob
