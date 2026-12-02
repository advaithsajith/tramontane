"""Preview renders of the village kit and trees, from the exported .glb files.

  blender -b --factory-startup --python tools/blender/preview_village.py -- [--pieces] [--trees] [--hamlet]

Output: docs/previews/village/<piece>.png, trees_lineup.png, hamlet.png
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

import preview_courtyard as P  # noqa: E402

VILL = os.path.join(P.ROOT, "game", "assets", "village")
TREES = os.path.join(VILL, "trees")
P.OUT = os.path.join(P.ROOT, "docs", "previews", "village")
BUILDINGS = ["house_small", "house_two_storey", "house_timber", "workshop", "bread_oven", "well_village", "field_wall", "fence"]
TREE_NAMES = ["stone_pine", "holm_oak", "cypress", "olive"]


def load(name, folder):
    P.KIT = folder
    return P.load_piece(name)[0]


def place(name, folder, x, y, rot=0.0):
    src = load(name, folder)
    ob = bpy.data.objects.new(name + "_i", src.data)
    ob.location = (x, y, 0)
    ob.rotation_euler = (0, 0, math.radians(rot))
    bpy.context.scene.collection.objects.link(ob)
    src.hide_render = True
    return ob


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    os.makedirs(P.OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc, cam, sun = P.setup_scene((640, 480))
    man = P.mannequin()
    flr = P.floor()
    flr.data.materials[0].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.2, 0.24, 0.1, 1)
    if "--pieces" in argv:
        for nm in BUILDINGS:
            P.VIEWS[nm] = [(-62, 12)]
            load(nm, VILL).hide_render = True
        P.KIT = VILL
        for nm in BUILDINGS:
            P.render_piece(nm, cam, sun, man, flr)
    made = []
    if "--trees" in argv:
        sc.render.resolution_x, sc.render.resolution_y = 960, 540
        for i, nm in enumerate(TREE_NAMES):
            made.append(place(nm, TREES, -13.5 + 9 * i, 0))
            made.append(place(nm + "_far", TREES, -13.5 + 9 * i + 1.0, 16))
        man.hide_render = False
        man.location = (-9, -1, 0)
        cam.data.lens = 38
        P.aim(cam, (2, -40, 4.5), (2, 0, 6.2))
        P.sun_from(sun, (-0.5, -0.6, 0.7))
        P.render(os.path.join(P.OUT, "trees_lineup.png"))
        for o in made:
            o.hide_render = True
    if "--hamlet" in argv:
        sc.render.resolution_x, sc.render.resolution_y = 960, 600
        man.hide_render = False
        man.location = (1.5, -3.0, 0)
        for nm, folder, x, y, rot in (
                ("house_two_storey", VILL, -9, 6, 12), ("house_timber", VILL, 2.5, 9, -6), ("house_small", VILL, 12.5, 3, -35),
                ("bread_oven", VILL, 7.5, -1.5, -20), ("well_village", VILL, -1.0, -1.0, 30),
                ("field_wall", VILL, -13, -7, 0), ("field_wall", VILL, -7, -7, 0), ("field_wall", VILL, 16.5, -6, 60),
                ("fence", VILL, 5, -8.5, 8), ("stone_pine", TREES, -17, 12, 0), ("olive", TREES, 17, 11, 40),
                ("cypress", TREES, 8, 16, 0)):
            place(nm, folder, x, y, rot)
        cam.data.lens = 24
        P.aim(cam, (-2.5, -17, 1.65), (1.5, 4, 3.4))
        P.sun_from(sun, (-0.75, -0.45, 0.42))     # afternoon sun
        P.render(os.path.join(P.OUT, "hamlet.png"))


main()
