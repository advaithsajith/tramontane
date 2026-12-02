"""Print the objects, bones and animation clips in a .glb.
blender -b --factory-startup --python tools/blender/inspect_glb.py -- <file.glb>
"""
import sys

import bpy

path = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)
for o in bpy.data.objects:
    n = len(o.data.vertices) if o.type == "MESH" else ""
    print("OBJ", o.type, o.name, [round(v, 3) for v in o.dimensions], "verts", n,
          "loc", [round(v, 3) for v in o.location], "scale", [round(v, 3) for v in o.scale])
for a in bpy.data.armatures:
    print("ARM", a.name, len(a.bones))
    print("BONES", ", ".join("%s<%s" % (b.name, b.parent.name if b.parent else "-") for b in a.bones))
print("ACTIONS", len(bpy.data.actions))
print("CLIPS", ", ".join("%s(%d)" % (a.name, int(a.frame_range[1] - a.frame_range[0])) for a in bpy.data.actions))
