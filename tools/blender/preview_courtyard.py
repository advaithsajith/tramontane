"""Preview renders of the courtyard kit, made from the exported .glb files.

  blender -b --factory-startup --python tools/blender/preview_courtyard.py -- [--pieces a,b|all] [--ward] [--views 1,2,3]

Re-imports each .glb (which also checks the export), binds the real textures by
material slot name, multiplies albedo by the `Col` vertex colour the way the
game does, and renders with EEVEE under a sun and sky light.
Output: docs/previews/courtyard/<piece>.png, <piece>_b.png, ward_*.png
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
KIT = os.path.join(ROOT, "game", "assets", "courtyard")
TEX = os.path.join(ROOT, "game", "assets", "textures")
OUT = os.path.join(ROOT, "docs", "previews", "courtyard")

COL_ONLY = False   # --colonly: show just the baked vertex colour
# the game rescales UVs per texture: authored 1 UV = 2 m, these tile at another real size
TILE_M = {"large_sandstone_blocks_01": 3.0}
FLAT = {"iron": ((0.05, 0.05, 0.055), 0.55, 1.0), "rope": ((0.42, 0.33, 0.2), 0.95, 0.0)}
_mats = {}


def sock(coll, ident):
    """Find a node socket by identifier (Mix node sockets share display names)."""
    return next(s for s in coll if s.identifier == ident)


def pv_material(name):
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
    sock(mix.inputs, "Factor_Float").default_value = 1.0
    nt.links.new(vc.outputs["Color"], sock(mix.inputs, "B_Color"))
    nt.links.new(sock(mix.outputs, "Result_Color"), bsdf.inputs["Base Color"])
    folder = os.path.join(TEX, name)
    if COL_ONLY:
        em = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(vc.outputs["Color"], em.inputs["Color"])
        nt.links.new(em.outputs["Emission"], nt.nodes["Material Output"].inputs["Surface"])
    elif name in FLAT or not os.path.isdir(folder):
        col, rough, metal = FLAT.get(name, ((0.5, 0.5, 0.5), 0.9, 0.0))
        sock(mix.inputs, "A_Color").default_value = (col[0], col[1], col[2], 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
    else:
        if name in TILE_M:
            tc = nt.nodes.new("ShaderNodeTexCoord")
            mapping = nt.nodes.new("ShaderNodeMapping")
            k = 2.0 / TILE_M[name]
            mapping.inputs["Scale"].default_value = (k, k, 1.0)
            nt.links.new(tc.outputs["UV"], mapping.inputs["Vector"])

        def tex(fn, colorspace):
            img = bpy.data.images.load(os.path.join(folder, fn))
            if img.size[0] > 1024:
                img.scale(1024, 1024)
            img.colorspace_settings.name = colorspace
            node = nt.nodes.new("ShaderNodeTexImage")
            node.image = img
            if name in TILE_M:
                nt.links.new(mapping.outputs["Vector"], node.inputs["Vector"])
            return node

        alb = tex("albedo.jpg", "sRGB")
        nt.links.new(alb.outputs["Color"], sock(mix.inputs, "A_Color"))
        nrm = tex("normal.jpg", "Non-Color")
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(nrm.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        orm = tex("orm.jpg", "Non-Color")
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(orm.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    mat.use_backface_culling = name != "rough_linen"
    _mats[name] = mat
    return mat


_cache = {}


def load_piece(name):
    """Import a piece once; returns (mesh object, [child empties])."""
    if name in _cache:
        return _cache[name]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(KIT, name + ".glb"))
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    assert len(meshes) == 1, (name, [o.name for o in new])
    ob = meshes[0]
    for slot in ob.material_slots:
        base = slot.material.name.split(".")[0]
        if base.startswith("leaves_"):
            continue   # keeps its embedded alpha-cut texture
        old = slot.material
        slot.material = pv_material(base)
        if old.users == 0:
            bpy.data.materials.remove(old)
    assert ob.data.color_attributes, name + " has no vertex colour"
    assert ob.data.uv_layers, name + " has no UVs"
    _cache[name] = (ob, [o for o in new if o is not ob])
    return _cache[name]


def setup_scene(res):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.eevee.taa_render_samples = 16
    try:
        sc.eevee.use_shadows = True
        sc.eevee.use_raytracing = False
    except Exception:
        pass
    sc.render.image_settings.file_format = "PNG"
    try:
        sc.view_settings.view_transform = "Standard" if COL_ONLY else "AgX"
        sc.view_settings.look = "None" if COL_ONLY else "AgX - Medium High Contrast"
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
    cam_d.clip_start = 0.05
    cam_d.clip_end = 400
    return sc, cam, sun


def aim(ob, frm, to):
    ob.location = frm
    ob.rotation_euler = (Vector(to) - Vector(frm)).to_track_quat("-Z", "Y").to_euler()


def sun_from(sun, direction_to_sun):
    d = Vector(direction_to_sun).normalized()
    sun.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()


def render(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("RENDERED", path, flush=True)


def mannequin():
    """1.75 m scale figure."""
    me = bpy.data.meshes.new("man")
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=10, radius1=0.2, radius2=0.16, depth=1.45,
                          matrix=__import__("mathutils").Matrix.Translation((0, 0, 0.725)))
    bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.12,
                              matrix=__import__("mathutils").Matrix.Translation((0, 0, 1.63)))
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("man", me)
    m = bpy.data.materials.new("man")
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.5, 0.12, 0.1, 1)
    me.materials.append(m)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def floor():
    me = bpy.data.meshes.new("floor")
    s = 80
    me.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
    ob = bpy.data.objects.new("floor", me)
    m = bpy.data.materials.new("floor")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.32, 0.29, 0.25, 1)
    b.inputs["Roughness"].default_value = 1.0
    me.materials.append(m)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# view azimuths in degrees (0 = camera on +X looking toward -X; 90 = camera on the
# courtyard side, +Y), elevation in degrees. Two views per building piece.
VIEWS = {
    "wall_straight": [(125, 14), (-55, 12)],
    "wall_straight_a": [(125, 14), (-55, 12)],
    "wall_straight_b": [(125, 14), (-55, 12)],
    "wall_straight_c": [(125, 14), (-55, 12)],
    "hoarding": [(-60, 12), (120, 10)],
    "wall_stair": [(65, 16), (115, 22)],
    "wall_corner": [(-135, 14), (45, 30)],
    "tower_round": [(45, 12), (-120, 12)],
    "gatehouse": [(-70, 10), (70, 12)],
    "keep_front": [(72, 8), (110, 20)],
    "ground_cobble": [(-60, 40)],
    "ground_dirt": [(-60, 40)],
    "well": [(55, 18)],
    "cart": [(60, 16)],
    "stable_leanto": [(60, 14), (125, 10)],
    "torch_sconce": [(40, 10)],
    "banner": [(60, 5)],
}


def render_piece(name, cam, sun, man, flr):
    ob, kids = load_piece(name)
    for o in (ob, *kids):
        o.hide_render = False
    pts = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    lo = Vector([min(p[a] for p in pts) for a in range(3)])
    hi = Vector([max(p[a] for p in pts) for a in range(3)])
    cen = (lo + hi) / 2
    rad = (hi - lo).length / 2
    wall_mounted = name in ("torch_sconce", "banner")
    flr.hide_render = name.startswith("ground") or wall_mounted
    man.hide_render = wall_mounted or rad < 0.5
    man.location = (hi.x + 0.6 if not name.startswith("ground") else 3.0, min(hi.y, 2.5) + 0.3 if name != "cart" else hi.y + 0.5, 0)
    cam.data.lens = 40
    fov = 2 * math.atan(18 / cam.data.lens)   # horizontal, 36 mm sensor
    asp = bpy.context.scene.render.resolution_y / bpy.context.scene.render.resolution_x
    dist = rad / math.sin(min(fov, 2 * math.atan(math.tan(fov / 2) * asp)) / 2) * 1.02
    for i, (az, el) in enumerate(VIEWS.get(name, [(60, 15)])):
        a, e = math.radians(az), math.radians(el)
        d = Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e)))
        aim(cam, cen + d * dist, cen)
        s = math.radians(az + 55)
        sun_from(sun, (math.cos(s), math.sin(s), 0.85))
        render(os.path.join(OUT, name + ("" if i == 0 else "_" + "abcdef"[i]) + ".png"))
    for o in (ob, *kids):
        o.hide_render = True


def g2b(p):
    return Vector((p[0], -p[2], p[1]))


def build_ward():
    with open(os.path.join(KIT, "layout.json")) as fh:
        lay = json.load(fh)
    col = bpy.context.scene.collection
    n = 0
    for e in lay["placements"]:
        src, kids = load_piece(e["piece"])
        inst = bpy.data.objects.new("%s_%02d" % (e["piece"], n), src.data)
        inst.location = g2b(e["position"])
        inst.rotation_euler = (0, 0, math.radians(e["rotation_y_deg"]))
        col.objects.link(inst)
        n += 1
    for ob, kids in _cache.values():
        ob.hide_render = True
    return lay


WARD_VIEWS = {
    # name: (camera position, target, lens) in Godot axes
    "1": ("ward_gate_to_keep", (0.6, 1.7, 12.3), (0.0, 5.5, -14.0), 18),
    "2": ("ward_along_wall", (-13.2, 1.7, 13.2), (-17.2, 5.0, -12.0), 22),
    "3": ("ward_overview", (31.0, 27.0, 36.0), (0.0, 3.5, 0.0), 30),
    "4": ("ward_outside_gate", (-10.0, 1.7, 36.0), (0.0, 6.0, 15.0), 28),
    "5": ("ward_keep_to_gate", (-3.0, 3.2, -10.5), (2.0, 4.5, 15.0), 18),
    "6": ("ward_wallwalk", (-17.3, 10.7, 12.0), (-17.4, 9.8, -12.0), 20),
    "7": ("ward_stable", (6.0, 1.7, 3.0), (16.0, 1.8, -5.0), 24),
    "8": ("ward_top", (0.0, 70.0, 0.5), (0.0, 0.0, 0.0), 30),
    "9": ("ward_corner", (31.0, 5.0, 30.0), (16.0, 5.5, 14.0), 35),
    "10": ("ward_closeup_wallfoot", (-13.4, 1.55, -7.2), (-17.0, 1.3, -10.8), 24),
    "11": ("ward_closeup_keepdoor", (2.4, 2.7, -8.6), (0.0, 3.4, -13.2), 26),
    "12": ("ward_closeup_outside", (-12.5, 1.6, 20.5), (-9.5, 1.6, 16.3), 24),
}


def check():
    """Re-import every .glb and print what the game will get."""
    total = 0
    for f in sorted(os.listdir(KIT)):
        if not f.endswith(".glb"):
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=os.path.join(KIT, f))
        meshes = [o for o in bpy.data.objects if o.type == "MESH"]
        empties = [o.name for o in bpy.data.objects if o.type == "EMPTY"]
        ob = meshes[0]
        me = ob.data
        me.calc_loop_triangles()
        uv = me.uv_layers.active.data
        ratios = []
        for t in me.loop_triangles:
            a3 = t.area
            if a3 < 1e-5:
                continue
            u = [uv[i].uv for i in t.loops]
            a2 = abs((u[1][0] - u[0][0]) * (u[2][1] - u[0][1]) - (u[2][0] - u[0][0]) * (u[1][1] - u[0][1])) / 2
            ratios.append((a2 / a3, a3))
        tot = sum(a for _, a in ratios)
        good = sum(a for r, a in ratios if 0.19 < r < 0.33)
        cols = [c.name + ":" + c.domain for c in me.color_attributes]
        vals = [d.color[0] for d in me.color_attributes[0].data] if me.color_attributes else [1]
        dims = [round(v, 2) for v in ob.dimensions]
        print("CHECK %-14s meshes=%d tris=%5d slots=%s col=%s colrange=%.2f..%.2f mean=%.3f uv_density_ok=%.0f%% dims=%s rot=%s scale=%s empties=%s" % (
            f[:-4], len(meshes), len(me.loop_triangles), [s.material.name for s in ob.material_slots], cols,
            min(vals), max(vals), sum(vals) / len(vals), 100 * good / max(tot, 1e-9), dims,
            [round(v, 2) for v in ob.rotation_euler], [round(v, 2) for v in ob.scale], empties), flush=True)
        imgs = [i.name for i in bpy.data.images]
        if imgs:
            print("   EMBEDDED IMAGES:", imgs)
        total += len(me.loop_triangles)
    print("CHECK total triangles, one of each piece:", total)


def main():
    global COL_ONLY, OUT
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

    def opt(k, default=None):
        return argv[argv.index(k) + 1] if k in argv else default

    if "--colonly" in argv:
        COL_ONLY = True
        OUT = opt("--out", OUT)
    os.makedirs(OUT, exist_ok=True)
    if "--check" in argv:
        check()
        return
    bpy.ops.wm.read_factory_settings(use_empty=True)
    pieces = opt("--pieces")
    if pieces:
        sc, cam, sun = setup_scene((768, 576))
        names = [f[:-4] for f in sorted(os.listdir(KIT)) if f.endswith(".glb")] if pieces == "all" else pieces.split(",")
        man = mannequin()
        flr = floor()
        for nm in names:
            ob, kids = load_piece(nm)
            for o in (ob, *kids):
                o.hide_render = True
        for nm in names:
            render_piece(nm, cam, sun, man, flr)
    if "--ward" in argv:
        if not pieces:
            sc, cam, sun = setup_scene((960, 600))
        else:
            bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 960, 600
            for o in bpy.data.objects:
                if o.name in ("man", "floor"):
                    o.hide_render = True
        build_ward()
        sun_from(sun, g2b((0.62, 1.0, 0.5)))   # morning sun from the south-east
        for key in opt("--views", "1,2,3").split(","):
            nm, pos, tgt, lens = WARD_VIEWS[key]
            cam.data.lens = lens
            aim(cam, g2b(pos), g2b(tgt))
            render(os.path.join(OUT, nm + ".png"))


if __name__ == "__main__":
    main()
