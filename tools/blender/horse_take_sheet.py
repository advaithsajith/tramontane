"""Contact sheet of the horse's long take, side view, to find its cycles.
blender -b --factory-startup --python tools/blender/horse_take_sheet.py -- <horse.glb> <out.png> f1,f2,...
"""
import os
import sys

import bpy

args = sys.argv[sys.argv.index("--") + 1:]
path, out, frames = args[0], args[1], [int(x) for x in args[2].split(",")]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)
scene = bpy.context.scene
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.render.resolution_x = 240
scene.render.resolution_y = 200
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
scene.collection.objects.link(cam)
cam.data.type = "ORTHO"
cam.data.ortho_scale = 3.4
cam.location = (6.0, 0.0, 1.1)
cam.rotation_euler = (1.5708, 0.0, 1.5708)
scene.camera = cam
tmp = os.path.dirname(out)
files = []
for f in frames:
    scene.frame_set(f)
    p = os.path.join(tmp, "hf_%04d.png" % f)
    scene.render.filepath = p
    bpy.ops.render.render(write_still=True)
    files.append((f, p))
# Tile with Blender's image API.
cols = 8
rows = (len(files) + cols - 1) // cols
W, H = 240, 200
sheet = bpy.data.images.new("sheet", W * cols, H * rows)
px = [0.0] * (W * cols * H * rows * 4)
for i, (f, p) in enumerate(files):
    im = bpy.data.images.load(p)
    src = list(im.pixels)
    cx, cy = (i % cols) * W, (rows - 1 - i // cols) * H
    for y in range(H):
        row = src[y * W * 4:(y + 1) * W * 4]
        start = ((cy + y) * W * cols + cx) * 4
        px[start:start + W * 4] = row
sheet.pixels = px
sheet.filepath_raw = out
sheet.file_format = "PNG"
sheet.save()
print("SHEET", out, [f for f, _ in files])
