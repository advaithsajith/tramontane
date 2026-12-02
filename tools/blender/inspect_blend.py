import bpy
for o in bpy.data.objects:
    print("OBJ", o.type, o.name, [round(v, 2) for v in o.dimensions], len(o.data.vertices) if o.type == "MESH" else "")
for a in bpy.data.armatures:
    print("ARM", a.name, len(a.bones), ", ".join(b.name for b in a.bones)[:600])
print("ACTIONS", ", ".join("%s(%d)" % (a.name, int(a.frame_range[1] - a.frame_range[0])) for a in bpy.data.actions))
