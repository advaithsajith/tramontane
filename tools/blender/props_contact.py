"""Contact-sheet thumbnails of scouted props, to judge look, period and scale.

  blender -b --factory-startup --python tools/blender/props_contact.py -- <out_dir> name,name,...

One 384 px render per glTF, with a 1.8 m red post beside anything large.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SCOUT = os.path.join(ROOT, "assets-src", "scout")


def find_gltf(name):
    if os.path.isfile(name):
        return name
    for sub in ("props", "plants"):
        d = os.path.join(SCOUT, sub, "polyhaven__" + name)
        if os.path.isdir(d):
            for f in os.listdir(d):
                if f.endswith(".gltf"):
                    return os.path.join(d, f)
    raise FileNotFoundError(name)


def shot(name, out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=find_gltf(name))
    pts = []
    for ob in bpy.data.objects:
        if ob.type == "MESH":
            pts += [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    lo = Vector([min(p[a] for p in pts) for a in range(3)])
    hi = Vector([max(p[a] for p in pts) for a in range(3)])
    cen, rad = (lo + hi) / 2, (hi - lo).length / 2
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x = sc.render.resolution_y = 384
    sc.eevee.taa_render_samples = 8
    sc.view_settings.view_transform = "AgX"
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.62, 0.75, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.2
    sc.world = w
    sd = bpy.data.lights.new("S", "SUN")
    sd.energy = 3.5
    sun = bpy.data.objects.new("S", sd)
    sc.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(50), 0, math.radians(35))
    # floor
    me = bpy.data.meshes.new("f")
    s = max(rad * 6, 1)
    me.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
    fl = bpy.data.objects.new("f", me)
    m = bpy.data.materials.new("f")
    m.diffuse_color = (0.3, 0.28, 0.25, 1)
    me.materials.append(m)
    sc.collection.objects.link(fl)
    fl.location.z = min(lo.z, 0)
    if rad > 0.45:
        pm = bpy.data.meshes.new("p")
        r = 0.03
        pm.from_pydata([(-r, -r, 0), (r, -r, 0), (r, r, 0), (-r, r, 0), (-r, -r, 1.8), (r, -r, 1.8), (r, r, 1.8), (-r, r, 1.8)], [],
                       [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7)])
        post = bpy.data.objects.new("p", pm)
        pmat = bpy.data.materials.new("p")
        pmat.diffuse_color = (0.8, 0.05, 0.05, 1)
        pm.materials.append(pmat)
        sc.collection.objects.link(post)
        post.location = (hi.x + 0.15, cen.y, 0)
        hi.z = max(hi.z, 1.8)
        cen, rad = (lo + hi) / 2, (hi - lo).length / 2
    cd = bpy.data.cameras.new("C")
    cd.lens = 60
    cd.clip_start = 0.005
    cam = bpy.data.objects.new("C", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    a, e = math.radians(-60), math.radians(28)
    d = Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e)))
    dist = rad / math.sin(math.atan(18 / 60)) * 1.05
    cam.location = cen + d * dist
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(out_dir, os.path.splitext(os.path.basename(name))[0] + ".png")
    bpy.ops.render.render(write_still=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    os.makedirs(argv[0], exist_ok=True)
    for name in argv[1].split(","):
        try:
            shot(name, argv[0])
            print("SHOT", name, flush=True)
        except Exception as e:
            print("SHOT FAILED", name, repr(e), flush=True)


main()
