"""List what is inside each scouted prop glTF: objects, triangles, bounds.

  blender -b --factory-startup --python tools/blender/props_survey.py -- <out.json> name,name,...

Names are scout folder names without the `polyhaven__` prefix. Bounds are
printed in Godot axes (+Y up) so they can be used directly for the layout.
"""
import json
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SCOUT = os.path.join(ROOT, "assets-src", "scout")


def find_gltf(name):
    for sub in ("props", "plants"):
        d = os.path.join(SCOUT, sub, "polyhaven__" + name)
        if os.path.isdir(d):
            for f in os.listdir(d):
                if f.endswith(".gltf"):
                    return os.path.join(d, f)
    raise FileNotFoundError(name)


def b2g(v):
    return [round(v.x, 3), round(v.z, 3), round(-v.y, 3)]


def survey(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=find_gltf(name))
    dg = bpy.context.evaluated_depsgraph_get()
    out = []
    for ob in bpy.data.objects:
        if ob.type != "MESH":
            continue
        me = ob.data
        me.calc_loop_triangles()
        pts = [ob.matrix_world @ v.co for v in me.vertices]
        lo = Vector([min(p[a] for p in pts) for a in range(3)])
        hi = Vector([max(p[a] for p in pts) for a in range(3)])
        gl, gh = b2g(lo), b2g(hi)
        mats = []
        for s in ob.material_slots:
            m = s.material
            mats.append({"name": m.name, "blend": getattr(m, "blend_method", "?"),
                         "surface_render_method": getattr(m, "surface_render_method", "?")})
        out.append({
            "object": ob.name, "mesh": me.name, "users": me.users, "tris": len(me.loop_triangles),
            "origin": b2g(ob.matrix_world.translation),
            "min": [min(gl[0], gh[0]), min(gl[1], gh[1]), min(gl[2], gh[2])],
            "max": [max(gl[0], gh[0]), max(gl[1], gh[1]), max(gl[2], gh[2])],
            "size_xyz": [round(abs(gh[i] - gl[i]), 3) for i in range(3)],
            "parent": ob.parent.name if ob.parent else None,
            "materials": mats,
        })
    return out


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    res = {}
    for name in argv[1].split(","):
        try:
            res[name] = survey(name)
        except Exception as e:  # keep going, report at the end
            res[name] = {"error": repr(e)}
        print("SURVEY", name, json.dumps(res[name]), flush=True)
    with open(argv[0], "w", encoding="utf-8") as f:
        json.dump(res, f, indent=1)


main()
