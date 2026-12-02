"""Compose the courtyard dressing and write game/assets/courtyard/props_layout.json.

  blender -b --factory-startup --python tools/blender/props_layout_build.py

The clusters are written out below by hand, in Godot axes (+X east, +Z south).
The script loads the ward so that every prop can be seated by ray cast: on the
real (uneven) ground, on whatever prop is already under it, or leaned until it
touches the real wall face. Run it again if the ward's ground or walls change.
"""
import json
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import props_scene as ps  # noqa: E402

RND = random.Random(1290)
SINK = 0.012          # props are pressed this far into the ground so nothing floats

# collision by file stem; anything not listed is "none"
CONVEX = {"barrel_a", "barrel_b", "wine_barrel", "crate_chest", "crate_long", "crate_long_open", "bucket", "tub",
          "chest", "stool_rough", "WoodenTable_02_1k", "fire_pit", "stump", "barrel_half"}
TRIMESH = {"trestle_table", "WoodenTable_01_1k", "wooden_table_02_1k", "ladder_long"}

SHORT = {
    "barrel_a": "wooden_barrels_01/barrel_a", "barrel_b": "wooden_barrels_01/barrel_b",
    "barrel_half": "wooden_barrels_01/barrel_half", "staves_a": "wooden_barrels_01/staves_a",
    "staves_b": "wooden_barrels_01/staves_b", "lid": "wooden_barrels_01/lid",
    "wine_barrel": "wine_barrel_01/wine_barrel",
    "crate_chest": "wooden_crate_01/crate_chest", "crate_long": "wooden_crate_02/crate_long",
    "crate_long_open": "wooden_crate_02/crate_long_open", "crate_long_lid": "wooden_crate_02/crate_long_lid",
    "bucket": "wooden_bucket_01/bucket", "tub": "wooden_bucket_02/tub",
    "basket_tray": "wicker_basket_01/basket_tray", "basket_open": "wicker_basket_02/basket_open",
    "basket_base": "wicker_basket_02/basket_base", "chest": "treasure_chest/chest",
    "bench": "WoodenTable_01/WoodenTable_01_1k", "round_stool": "WoodenTable_02/WoodenTable_02_1k",
    "small_table": "wooden_table_02/wooden_table_02_1k", "trestle_table": "painted_wooden_table/trestle_table",
    "stool_rough": "wooden_stool_02/stool_rough", "ladder_long": "wooden_ladder/ladder_long",
    "lantern": "wooden_lantern_01/lantern", "axe_sunk": "wooden_axe/axe_sunk", "axe_lean": "wooden_axe_02/axe_lean",
    "spade": "rusted_spade_01/spade", "pick": "picke_dirty_01/pick", "shield": "kite_shield/shield",
    "mace": "ornate_medieval_mace/mace", "war_hammer": "ornate_war_hammer/war_hammer",
    "fire_pit": "stone_fire_pit/fire_pit", "pot_lidded": "brass_pot_01/pot_lidded", "basin": "brass_pot_02/basin",
    "pan": "brass_pan_01/pan", "crock": "ceramic_pot/crock", "bowl_root": "wooden_bowl_01/bowl_root",
    "bowl": "wooden_bowl_02/bowl", "plate": "carved_wooden_plate/plate", "spoon": "wooden_spoon/spoon",
    "board": "wooden_cutting_board/board", "goblet_a": "brass_goblets/goblet_a", "goblet_b": "brass_goblets/goblet_b",
    "goblet_c": "brass_goblets/goblet_c", "apple": "food_apple_01/apple", "pomegranate": "food_pomegranate_01/pomegranate",
    "onion": "yellow_onion/onion", "stump": "tree_stump_01/stump", "branch_a": "dry_branches_medium_01/branch_a",
    "branch_b": "dry_branches_medium_01/branch_b", "branch_c": "dry_branches_medium_01/branch_c",
    "rat": "street_rat/rat",
}
for _i in (1, 2, 3, 4, 6):
    SHORT["rock_%d" % _i] = "rock_moss_set_01/rock_%d" % _i
for _i in (1, 2, 3, 4):
    SHORT["stave_%d" % _i] = "wooden_barrels_01/stave_%d" % _i
for _i in (1, 2, 3, 4, 5):
    SHORT["board_%d" % _i] = "wooden_barrels_01/board_%d" % _i
for _i in (1, 2, 3):
    SHORT["hoop_%d" % _i] = "wooden_barrels_01/hoop_%d" % _i
for _n in ("tuft_a", "tuft_b", "tuft_c", "tuft_d", "strip"):
    SHORT[_n] = "grass_medium_01/" + _n
for _n in ("dry_tuft_a", "dry_tuft_b", "dry_tuft_c"):
    SHORT[_n] = "grass_medium_02/" + _n
for _n in ("weeds_a", "weeds_b", "weed_c"):
    SHORT[_n] = "weed_plant_02/" + _n
for _n in ("nettles_a", "nettles_b", "nettle_c"):
    SHORT[_n] = "nettle_plant/" + _n
for _n in ("stalks_a", "stalks_b"):
    SHORT[_n] = "shrub_03/" + _n
PLANTS = {"grass_medium_01", "grass_medium_02", "weed_plant_02", "nettle_plant", "shrub_03"}

with open(os.path.join(ps.PROPS, "manifest.json"), encoding="utf-8") as _f:
    MAN = json.load(_f)

entries = []          # the layout
solid_boxes = []      # (xmin, xmax, zmin, zmax) of props standing on the ground, for the plant scatter
_ground = []          # BVH trees of the ground pieces


def res(short):
    return "res://assets/props/%s.gltf" % SHORT[short]


def info(short):
    return MAN[SHORT[short] + ".gltf"]


def heading(deg):
    """Unit (x, z) for a compass-style heading: 0 = +Z (south), 90 = +X (east)."""
    a = math.radians(deg)
    return math.sin(a), math.cos(a)


def euler_yxz(m):
    """Godot rotation_degrees (YXZ order) of a 3x3 rotation matrix in Godot axes."""
    m12 = max(-1.0, min(1.0, m[1][2]))
    if abs(m12) < 0.999999:
        x = math.asin(-m12)
        y = math.atan2(m[0][2], m[2][2])
        z = math.atan2(m[1][0], m[1][1])
    elif m12 < 0:
        x, y, z = math.pi / 2, math.atan2(m[0][1], m[0][0]), 0.0
    else:
        x, y, z = -math.pi / 2, math.atan2(-m[0][1], m[0][0]), 0.0
    e = [round(math.degrees(v), 2) for v in (x, y, z)]
    back = ps.godot_basis(e).to_3x3()
    err = max(abs(back[i][j] - m[i][j]) for i in range(3) for j in range(3))
    assert err < 2e-3, ("euler conversion", e, err)
    return e


def rot_m(axis, deg):
    return Matrix.Rotation(math.radians(deg), 3, axis)


def ground(x, z):
    """Height of the ward's ground (cobbles or dirt, whichever is on top)."""
    best = None
    for tree in _ground:
        loc, nrm, idx, dist = tree.ray_cast(ps.g2b((x, 5.0, z)), Vector((0, 0, -1)), 20.0)
        if loc is not None and (best is None or loc.z > best):
            best = loc.z
    assert best is not None, ("no ground under", x, z)
    return best


def ground_under(x, z, r):
    """Mean ground height under a footprint of radius r."""
    pts = [(x, z)] + [(x + r * 0.7 * math.cos(a), z + r * 0.7 * math.sin(a)) for a in (0.4, 1.97, 3.54, 5.11)]
    return sum(ground(px, pz) for px, pz in pts) / len(pts)


def surface(x, z, r=0.0, top=2.2):
    """Highest thing (ground or prop) under a footprint, looking down from `top`."""
    bpy.context.view_layer.update()
    pts = [(x, z)]
    if r > 0:
        pts += [(x + r * 0.75 * math.cos(a), z + r * 0.75 * math.sin(a)) for a in (0.3, 1.35, 2.4, 3.45, 4.5, 5.55)]
    best = None
    for px, pz in pts:
        p, ob = ps.ray((px, top, pz), (0, -1, 0), top + 2)
        if p is not None and (best is None or p[1] > best):
            best = p[1]
    return best


def add(short, pos, rot, scale=1.0, note="", solid=False, collision=None):
    stem = SHORT[short].split("/")[1]
    if collision is None:
        collision = "convex" if stem in CONVEX else "trimesh" if stem in TRIMESH else "none"
    e = {"file": res(short), "position": [round(v, 3) for v in pos], "rotation_deg": [round(v, 2) for v in rot],
         "scale": round(scale, 3), "collision": collision, "note": note}
    entries.append(e)
    ob = ps.place_prop(e, "P%03d_%s" % (len(entries), short))
    if solid:
        bpy.context.view_layer.update()
        pts = [ps.b2g(ob.matrix_world @ Vector(c)) for c in ob.bound_box]
        solid_boxes.append((min(p[0] for p in pts), max(p[0] for p in pts), min(p[2] for p in pts), max(p[2] for p in pts)))
    return e


def radius(short, scale=1.0):
    i = info(short)
    return scale * max(i["max"][0] - i["min"][0], i["max"][2] - i["min"][2]) / 2


def put(short, x, z, yaw=0.0, scale=1.0, note="", sink=SINK, solid=True):
    """Stand a prop on the ground."""
    y = ground_under(x, z, min(radius(short, scale), 0.5)) - sink
    return add(short, (x, y, z), (0, yaw, 0), scale, note, solid=solid)


def on(short, x, z, yaw=0.0, scale=1.0, note="", r=None, top=2.2, lift=0.0, tilt=(0.0, 0.0)):
    """Rest a prop on whatever is under it (a table, a barrel, a crate)."""
    if r is None:
        r = radius(short, scale) * 0.6
    y = surface(x, z, r, top) - info(short)["min"][1] * scale * 0 + lift
    return add(short, (x, y, z), (tilt[0], yaw, tilt[1]), scale, note)


def lean(short, x, z, to, tilt, scale=1.0, roll=0.0, front_out=False, gap=0.012, note=""):
    """Lean a tall prop on a wall. (x, z) is any point near the wall on the line
    of the prop; `to` is the heading toward the wall. The foot is put where the
    top just touches the wall face found by ray cast."""
    i = info(short)
    length = i["max"][1] * scale
    thick = (-i["min"][2] if front_out else i["max"][2]) * scale
    dx, dz = heading(to)
    t = math.radians(tilt)
    bpy.context.view_layer.update()
    hit, ob = ps.ray((x - dx * 1.5, length * math.cos(t) * 0.92, z - dz * 1.5), (dx, 0, dz), 6.0)
    assert hit is not None, ("no wall to lean on", short, x, z)
    reach = length * math.sin(t) * 0.92 + thick * math.cos(t) + gap
    fx, fz = hit[0] - dx * reach, hit[2] - dz * reach
    y = ground(fx, fz) - 0.005
    rot = (-tilt, to + 180.0, roll) if front_out else (tilt, to, roll)
    return add(short, (fx, y, fz), rot, scale, note)


def lying(short, cx, cz, axis_to, spin=0.0, scale=1.0, note="", solid=True, y=None, pitch=90.0):
    """Lay a barrel or bucket on its side, centred on (cx, cz), top toward `axis_to`."""
    i = info(short)
    rad = scale * (i["max"][0] - i["min"][0]) / 2
    h = scale * i["max"][1]
    dx, dz = heading(axis_to)
    m = rot_m("Y", axis_to) @ rot_m("X", pitch) @ rot_m("Y", spin)
    ox, oz = cx - dx * h / 2, cz - dz * h / 2
    if y is None:
        y = ground_under(cx, cz, 0.2) + rad - SINK
    return add(short, (ox, y, oz), euler_yxz(m), scale, note, solid=solid)


def on_plane(short, x, z, pts, face_to, scale=1.0, note="", lift=0.0):
    """Seat a prop on a tilted surface defined by three (x, y, z) points."""
    a, b, c = (Vector(p) for p in pts)
    n = (b - a).cross(c - a).normalized()
    if n.y < 0:
        n = -n
    y = a.y - (n.x * (x - a.x) + n.z * (z - a.z)) / n.y
    fx, fz = heading(face_to)
    f = Vector((fx, 0, fz))
    f = (f - n * f.dot(n)).normalized()
    r = n.cross(f)
    m = Matrix((r, n, f)).transposed()      # columns: local X, Y, Z
    return add(short, (x, y + lift, z), euler_yxz(m), scale, note)


# ============================================================ the scene

bpy.ops.wm.read_factory_settings(use_empty=True)
layout, ward = ps.build_ward()
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
for ob in ward:
    if ob["piece"].startswith("ground"):
        _ground.append(BVHTree.FromObject(ob, dg))
assert _ground, "ward has no ground pieces"


# ------------------------------------------------------------ 1. guard post
# West of the gate passage, under the gate torch: a crate used as a table with
# the lantern and a cup on it, two stools, arms leaned in the angle of the
# gatehouse buttress, the slop bucket by the jamb.
N = "guard post: "
put("crate_chest", -2.78, 12.72, yaw=3, note=N + "crate used as a table")
on("lantern", -3.0, 12.7, yaw=35, note=N + "lantern on the crate", r=0.05)
on("goblet_b", -2.56, 12.63, yaw=120, note=N + "guard's cup", r=0.03)
on("apple", -2.44, 12.8, yaw=200, note=N + "apple", r=0.02)
put("stool_rough", -3.02, 11.82, yaw=14, scale=2.3, note=N + "stool (scan is a footstool, scaled up)")
put("round_stool", -4.02, 12.06, yaw=50, note=N + "second seat")
lean("shield", -3.66, 12.9, to=0, tilt=13, roll=3, front_out=True, note=N + "kite shield leaned on the gatehouse")
lean("mace", -4.0, 12.9, to=0, tilt=9, roll=-7, note=N + "mace leaned on the wall")
lean("war_hammer", -4.27, 12.9, to=0, tilt=11, roll=11, note=N + "war hammer in the buttress angle")
put("bucket", -2.02, 12.5, yaw=40, note=N + "bucket by the gate jamb")
# east of the passage: a bench in the sun for the men off watch
put("bench", 3.3, 12.64, yaw=2, scale=0.85, note="gate, east side: bench against the wall (low table used as a bench)")
on("bowl_root", 3.75, 12.62, yaw=70, note="gate, east side: bowl left on the bench", r=0.08)


# ------------------------------------------------------------ 2. stores by the stable
# In the angle between the stable's end wall and the east curtain: two rows of
# upright barrels, a pyramid of barrels on their sides, stacked crates,
# baskets, the ladder, and tools leaned on the stable's plank wall. The strong
# chest is pushed into the corner behind the barrels; a rat is making for it.
N = "stores: "
add("chest", (16.58, ground(16.58, 0.0) - SINK, 0.0), (0, 270, 0), note=N + "strongbox pushed into the corner, half hidden by the barrels",
    solid=True)
put("barrel_a", 16.54, 0.98, yaw=15, note=N + "barrel, back row")
put("barrel_b", 16.5, 1.78, yaw=140, note=N + "barrel, back row")
put("barrel_a", 16.55, 2.57, yaw=250, scale=0.97, note=N + "barrel, back row")
put("barrel_b", 15.74, 0.3, yaw=80, note=N + "barrel in front of the strongbox")
put("barrel_a", 15.76, 1.22, yaw=310, scale=1.03, note=N + "barrel, front row")
put("wine_barrel", 15.7, 2.08, yaw=200, note=N + "wine cask, front row")
on("crate_chest", 16.52, 1.38, yaw=93, note=N + "crate across two barrel heads", r=0.3)
on("basket_base", 16.55, 2.55, yaw=20, scale=1.25, note=N + "basket on a barrel", r=0.1)
on("basket_tray", 15.76, 1.22, yaw=25, note=N + "tray of onions and apples on a barrel", r=0.14)
for k, (ox, oz, what) in enumerate([(-0.09, -0.05, "onion"), (0.02, 0.06, "onion"), (0.1, -0.03, "onion"),
                                    (-0.02, -0.07, "apple"), (-0.11, 0.06, "apple")]):
    on(what, 15.76 + ox, 1.22 + oz, yaw=k * 67, note=N + what + " in the tray", r=0.0, lift=0.004,
       tilt=(RND.uniform(-25, 25), RND.uniform(-25, 25)))
# barrels on their sides, two and one, heads to the wall
lying("barrel_b", 16.5, 3.36, axis_to=90, spin=40, note=N + "barrel on its side")
lying("wine_barrel", 16.48, 4.13, axis_to=90, spin=200, note=N + "cask on its side")
_gy = ground(16.5, 3.74)
lying("barrel_a", 16.46, 3.745, axis_to=90, spin=120, note=N + "barrel on top of the two",
      y=_gy + 0.381 + math.sqrt(0.762 ** 2 - 0.385 ** 2) - SINK - 0.01, solid=False)
add("stave_4", (16.2, ground(16.2, 2.93) + 0.0, 2.95), (0, 95, 28), note=N + "stave wedged under the barrel as a chock")
add("stave_4", (16.25, ground(16.25, 4.55) + 0.0, 4.55), (0, 268, 28), note=N + "chock")
# crates
put("crate_long", 14.9, 3.02, yaw=95, note=N + "long crate")
put("crate_long", 14.96, 3.6, yaw=87, note=N + "long crate")
on("crate_long", 14.82, 3.3, yaw=9, note=N + "crate stacked across the two", r=0.22)
put("crate_chest", 14.2, 4.45, yaw=33, note=N + "small crate")
put("basket_open", 14.95, 2.2, yaw=250, scale=1.5, note=N + "open basket, lid beside it")
on("pomegranate", 14.93, 2.22, yaw=10, scale=1.0, note=N + "pomegranate in the basket", r=0.0, lift=-0.11)
lean("ladder_long", 15.9, 5.12, to=90, tilt=0, note=N + "ladder against the curtain") if False else None
# tools on the stable's plank end wall
lean("spade", 14.3, -0.2, to=180, tilt=12, roll=5, note=N + "spade leaned on the stable")
lean("pick", 14.78, -0.2, to=180, tilt=10, roll=-9, note=N + "pick leaned on the stable")
put("tub", 13.95, 0.62, yaw=30, note=N + "tub")
# the rat
_ry = ground(15.12, 0.72)
add("rat", (15.12, _ry - 0.002, 0.72), (0, 118, 0), scale=2.0, note=N + "rat making for the gap between the barrels (scan is half size)")


# ------------------------------------------------------------ 3. the cart being unloaded
# The cart is tipped onto its shafts (bed slopes down to the west). One crate
# is still aboard; the rest is on the cobbles behind the tail, on its way to
# the stores: an opened crate, a stack of two, barrels, a cask on its side.
N = "cart: "


def cart_xz(lx, lz):
    return 7.0 - 0.94 * lx - 0.342 * lz, 6.5 + 0.342 * lx - 0.94 * lz


_bed = []
bpy.context.view_layer.update()
for lx, lz in ((0.2, 0.3), (1.0, 0.3), (0.6, -0.3)):
    wx, wz = cart_xz(lx, lz)
    p, ob = ps.ray((wx, 1.25 - 0.25 * lx, wz), (0, -1, 0), 1.0)
    assert p is not None and p[1] > 0.4, ("cart bed not found", lx, lz, p)
    _bed.append(p)
_cx, _cz = cart_xz(0.78, 0.12)
on_plane("crate_long", _cx, _cz, _bed, face_to=200, note=N + "crate still aboard, slid to the front board")
_cx, _cz = cart_xz(0.05, -0.38)
on_plane("basket_base", _cx, _cz, _bed, face_to=140, scale=1.3, note=N + "basket aboard")
put("crate_long_open", 9.42, 6.62, yaw=24, note=N + "crate opened on the cobbles")
on("crate_long_lid", 9.52, 6.78, yaw=52, note=N + "its lid shoved aside", r=0.25, lift=0.003)
on("onion", 9.38, 6.5, yaw=30, note=N + "onion in the open crate", r=0.0, lift=-0.33, tilt=(20, 40))
on("onion", 9.47, 6.82, yaw=130, note=N + "onion in the open crate", r=0.0, lift=-0.33, tilt=(-30, 10)) if False else None
put("crate_chest", 9.22, 5.18, yaw=-22, note=N + "crate, bottom of a stack of two")
on("crate_chest", 9.25, 5.2, yaw=-9, note=N + "crate, top of the stack", r=0.2)
put("barrel_a", 10.52, 6.32, yaw=70, note=N + "barrel set down")
put("barrel_b", 11.22, 5.78, yaw=190, scale=0.98, note=N + "barrel set down")
lying("wine_barrel", 10.42, 4.72, axis_to=112, spin=75, note=N + "wine cask on its side, being rolled to the stores")
add("stave_4", (10.2, ground(10.2, 5.13), 5.13), (0, 110, 26), note=N + "chock under the cask")
put("basket_open", 8.72, 7.3, yaw=100, scale=1.4, note=N + "basket on the cobbles")
on("apple", 10.5, 6.34, yaw=0, note=N + "apple on a barrel head", r=0.0)


# ------------------------------------------------------------ 4. wood yard
# North-west, in the dirt strip under the west curtain: an old stump used as
# the chopping block with the axe left in it, a stack of cut branches against
# the wall, an old barrel being broken up for kindling, offcuts all round.
N = "wood yard: "
SX, SZ = -15.4, -7.55
add("stump", (SX, ground(SX, SZ) - 0.03, SZ), (0, 40, 0), scale=1.15, note=N + "stump used as the chopping block", solid=True)
bpy.context.view_layer.update()
_top = None
for i in range(-6, 7):
    for j in range(-6, 7):
        p, ob = ps.ray((SX + i * 0.05, 2.0, SZ + j * 0.05), (0, -1, 0), 3.0)
        if p is not None and (_top is None or p[1] > _top[1]):
            _top = p
_h = 232.0
_m = rot_m("Y", _h) @ rot_m("X", 114.0) @ rot_m("Z", 6.0)
_blade = _m @ Vector((0, 0, 1))
add("axe_sunk", tuple(Vector(_top) + _blade * 0.03), euler_yxz(_m), note=N + "axe sunk in the block")
lean("axe_lean", -16.9, -8.7, to=270, tilt=12, roll=-8, note=N + "second axe against the wall")
# the stack: sticks laid along the wall, five courses
_k = 0
for course, count in enumerate((5, 5, 4, 3, 2)):
    for c in range(count):
        kind = ("branch_b", "branch_c", "branch_b", "branch_c", "branch_a")[(_k * 3 + course) % 5]
        if kind == "branch_a" and course < 3:
            kind = "branch_b"
        x = -16.82 + 0.1 * c + 0.05 * course + RND.uniform(-0.015, 0.015)
        z = -9.95 + RND.uniform(-0.12, 0.12)
        y = ground(x, z) + 0.05 + course * 0.062
        m = rot_m("Y", RND.choice((0, 180)) + RND.uniform(-5, 5)) @ rot_m("Z", RND.uniform(0, 360)) @ rot_m("X", RND.uniform(-3, 3))
        add(kind, (x, y, z), euler_yxz(m), scale=RND.uniform(0.95, 1.1), note=N + "stacked branch, course %d" % (course + 1))
        _k += 1
# loose branches waiting to be cut, by the block
for k, (x, z, yw) in enumerate([(-14.3, -6.25, 62), (-14.42, -6.05, 71), (-14.15, -6.4, 48), (-14.55, -6.5, 95), (-13.9, -6.0, 20)]):
    kind = ("branch_a", "branch_b", "branch_a", "branch_c", "branch_b")[k]
    m = rot_m("Y", yw) @ rot_m("Z", RND.uniform(0, 360))
    add(kind, (x, ground(x, z) + (0.07 if kind == "branch_a" else 0.04) + 0.03 * (k % 2), z), euler_yxz(m),
        scale=RND.uniform(1.0, 1.2), note=N + "branch waiting to be cut")
# the old barrel being broken up
put("barrel_half", -13.85, -8.45, yaw=200, note=N + "old barrel being broken up for kindling", sink=0.005)
put("staves_a", -14.25, -9.25, yaw=75, note=N + "staves still hooped", sink=0.004, solid=False)
put("lid", -13.3, -9.0, yaw=140, note=N + "barrel head", sink=0.002, solid=False)
for k, (what, x, z, yw) in enumerate([
        ("board_1", -14.55, -7.1, 30), ("board_3", -14.3, -7.75, 110), ("board_2", -14.72, -8.3, 65),
        ("stave_4", -14.5, -6.95, 150), ("board_4", -13.95, -7.4, 15), ("hoop_2", -13.6, -8.0, 80),
        ("board_5", -14.85, -8.75, 170), ("stave_3", -13.5, -8.85, 40), ("board_1", -15.1, -6.5, 100),
        ("hoop_1", -14.0, -6.9, 200), ("board_3", -15.85, -6.55, 75), ("stave_1", -13.25, -7.6, 300)]):
    add(what, (x, ground(x, z) - 0.002, z), (0, yw, 0), note=N + "offcut", scale=RND.uniform(0.9, 1.1))
put("basket_base", -15.95, -9.2, yaw=10, scale=1.7, note=N + "kindling basket")
on("board_3", -15.95, -9.2, yaw=40, scale=0.5, note=N + "kindling in the basket", r=0.0, lift=-0.1, tilt=(0, 38))
on("board_1", -15.93, -9.22, yaw=110, scale=0.5, note=N + "kindling in the basket", r=0.0, lift=-0.1, tilt=(0, -42))


# ------------------------------------------------------------ 5. the well
# Buckets and washing things on the side toward the keep; the far side is left
# to the grass.
N = "well: "
WX, WZ = -6.5, -3.5


def well_xz(angle, r):
    a = math.radians(angle)
    return WX + r * math.cos(a), WZ + r * math.sin(a)


x, z = well_xz(-20, 2.25)
put("tub", x, z, yaw=15, note=N + "wash tub")
x, z = well_xz(12, 2.08)
put("bucket", x, z, yaw=200, note=N + "bucket")
x, z = well_xz(48, 2.45)
lying("bucket", x, z, axis_to=215, spin=30, pitch=96, note=N + "bucket tipped over")
x, z = well_xz(-48, 2.2)
put("basket_open", x, z, yaw=160, scale=1.5, note=N + "basket")
x, z = well_xz(-34, 2.95)
put("crock", x, z, yaw=80, scale=0.62, note=N + "water crock")
x, z = well_xz(80, 2.15)
put("stool_rough", x, z, yaw=-25, scale=2.3, note=N + "stool")
x, z = well_xz(200, 1.95)
add("rock_3", (x, ground(x, z) - 0.02, z), (0, 50, 0), scale=0.16, note=N + "mossy stone", collision="none")


# ------------------------------------------------------------ 6. outdoor mess by the keep steps
# East of the steps: a trestle table and benches with the remains of a meal,
# a fire ring with the pot in the embers, a small table for the cook.
N = "mess: "
TX, TZ, TYAW = 5.3, -10.7, 4.0
put("trestle_table", TX, TZ, yaw=TYAW, scale=0.8, note=N + "trestle table (scan stands 0.96 m high; scaled to 0.77 m; blue paint recoloured to wood)")
put("bench", TX - 0.05, TZ - 0.84, yaw=TYAW - 1, scale=0.85, note=N + "bench, keep side")
put("bench", TX + 0.22, TZ + 0.92, yaw=TYAW - 11, scale=0.85, note=N + "bench pushed back askew")
put("stool_rough", TX + 1.46, TZ + 0.1, yaw=84, scale=2.3, note=N + "stool at the head of the table")


def tbl(lx, lz):
    a = math.radians(TYAW)
    return TX + lx * math.cos(a) + lz * math.sin(a), TZ - lx * math.sin(a) + lz * math.cos(a)


for what, lx, lz, yw, sc in [
        ("basin", 0.05, -0.02, 20, 1.0), ("bowl", -0.52, 0.22, 0, 1.25), ("bowl", 0.5, 0.25, 130, 1.25),
        ("bowl", -0.3, -0.27, 250, 1.25), ("bowl_root", 0.68, -0.2, 40, 0.8), ("plate", -0.72, -0.24, 0, 1.0),
        ("plate", 0.3, -0.3, 70, 1.0), ("plate", -0.12, 0.3, 200, 1.0), ("goblet_a", -0.38, 0.05, 0, 0.8),
        ("goblet_b", 0.42, -0.02, 90, 0.8), ("goblet_c", -0.8, 0.12, 180, 0.8), ("spoon", -0.5, -0.02, 310, 1.0),
        ("spoon", 0.22, 0.2, 75, 1.0), ("board", 0.78, 0.18, 12, 0.8), ("crock", -0.2, 0.0, 30, 0.42),
        ("pomegranate", -0.68, 0.33, 0, 1.0)]:
    x, z = tbl(lx, lz)
    on(what, x, z, yaw=yw + TYAW, scale=sc, note=N + what.replace("_", " ") + " on the table", r=0.04)
x, z = tbl(0.74, 0.17)
on("onion", x, z, yaw=40, note=N + "onion on the board", r=0.0)
x, z = tbl(0.86, 0.22)
on("apple", x, z, yaw=140, note=N + "apple on the board", r=0.0)
x, z = tbl(0.12, 0.31)
on("apple", x - 0.2, z, yaw=10, note=N + "apple on a plate", r=0.0)
# the fire
FX, FZ = 7.95, -8.05
add("fire_pit", (FX, ground(FX, FZ) + 0.02, FZ), (0, 30, 0), note=N + "fire ring", solid=True)
on("pot_lidded", FX - 0.05, FZ + 0.04, yaw=60, note=N + "pot in the embers", r=0.1, lift=-0.02)
put("pan", FX + 0.95, FZ - 0.42, yaw=215, note=N + "pan by the fire", sink=0.003, solid=False)
put("stool_rough", FX - 1.15, FZ + 0.42, yaw=-52, scale=2.3, note=N + "cook's stool")
for k, (x, z, yw) in enumerate([(FX + 0.85, FZ + 0.75, 35), (FX + 0.98, FZ + 0.68, 44), (FX + 0.92, FZ + 0.9, 20), (FX + 1.1, FZ + 0.8, 60)]):
    m = rot_m("Y", yw) @ rot_m("Z", RND.uniform(0, 360))
    add(("branch_c", "branch_b", "branch_c", "branch_b")[k], (x, ground(x, z) + 0.04 + 0.035 * (k // 2), z), euler_yxz(m),
        note=N + "firewood by the fire")
put("small_table", 9.2, -9.75, yaw=78, note=N + "cook's table")
on("board", 9.18, -9.6, yaw=60, note=N + "cutting board", r=0.1)
on("onion", 9.2, -9.56, yaw=0, note=N + "onion on the board", r=0.0)
on("onion", 9.11, -9.66, yaw=90, note=N + "onion on the board", r=0.0, tilt=(70, 0), lift=0.03)
on("bowl_root", 9.2, -10.05, yaw=110, note=N + "bowl", r=0.08)
on("goblet_a", 9.33, -9.82, yaw=0, scale=0.8, note=N + "cup", r=0.02)
put("bucket", 8.55, -10.3, yaw=120, note=N + "water bucket by the cook's table")
put("basket_open", 9.75, -8.85, yaw=300, scale=1.5, note=N + "basket")


# ------------------------------------------------------------ 7. the dump in the north-east corner
# Where broken things get thrown, between the keep and the tower.
N = "north-east corner: "
put("barrel_half", 11.3, -13.1, yaw=35, note=N + "broken barrel thrown in the corner", sink=0.006)
put("staves_b", 10.45, -13.05, yaw=110, note=N + "broken staves", sink=0.004, solid=False)
put("staves_a", 12.15, -12.7, yaw=310, note=N + "broken staves", sink=0.004, solid=False)
for what, x, z, yw in [("hoop_3", 11.75, -12.45, 20), ("stave_2", 10.95, -12.55, 95), ("board_4", 12.6, -13.3, 150),
                       ("stave_1", 9.9, -13.45, 80), ("hoop_2", 12.9, -12.6, 250)]:
    add(what, (x, ground(x, z) - 0.002, z), (0, yw, 0), note=N + "broken stave")
add("rock_3", (9.3, ground(9.3, -13.5) - 0.03, -13.5), (0, 200, 0), scale=0.2, note=N + "fallen stone", collision="none")
add("rock_6", (13.3, ground(13.3, -12.85) - 0.03, -12.85), (0, 30, 0), scale=0.14, note=N + "fallen stone", collision="none")


# ------------------------------------------------------------ 8. mossy stones in the damp southern corners
N = "south-west corner: "
for what, x, z, yw, sc in [("rock_1", -16.15, 13.2, 20, 0.26), ("rock_4", -15.3, 13.55, 140, 0.17), ("rock_6", -16.5, 12.2, 260, 0.14),
                           ("rock_2", -14.2, 13.7, 80, 0.1)]:
    add(what, (x, ground(x, z) - 0.03 * sc / 0.2, z), (0, yw, 0), scale=sc, note=N + "mossy stone",
        collision="convex" if sc > 0.2 else "none", solid=True)
N = "south-east corner: "
for what, x, z, yw, sc in [("rock_2", 16.2, 13.25, 200, 0.24), ("rock_3", 15.35, 13.6, 30, 0.2), ("rock_1", 16.55, 12.15, 110, 0.12),
                           ("rock_4", 13.9, 13.72, 300, 0.1)]:
    add(what, (x, ground(x, z) - 0.03 * sc / 0.2, z), (0, yw, 0), scale=sc, note=N + "mossy stone",
        collision="convex" if sc > 0.2 else "none", solid=True)
N = "wood yard: "
add("rock_4", (-15.75, ground(-15.75, -11.0) - 0.03, -11.0), (0, 10, 0), scale=0.15, note=N + "stone at the tower foot", collision="none")

HARD_COUNT = len(entries)


# ------------------------------------------------------------ 9. plants at the wall feet
# Tufts, weeds and nettles where cobble meets wall and in the dirt strips,
# grown in drifts rather than at even spacing; thick in the two shaded corners
# on the south side, thin and dry along the sunny north wall, none on trodden
# ground.
DAMP = ["tuft_a", "tuft_b", "tuft_d", "tuft_c", "strip", "weeds_a", "weeds_b", "weed_c", "nettles_a", "nettles_b",
        "nettle_c", "nettles_a", "tuft_a", "weeds_b"]
GREEN = ["tuft_a", "tuft_b", "tuft_c", "tuft_d", "strip", "weed_c", "weeds_a", "tuft_c", "dry_tuft_c"]
DRY = ["dry_tuft_a", "dry_tuft_b", "dry_tuft_c", "stalks_a", "stalks_b", "tuft_c", "dry_tuft_c", "dry_tuft_a"]
NETTLE = ["nettles_a", "nettles_b", "nettle_c", "nettles_a", "weeds_b", "tuft_b"]
KEEP_CLEAR = [(-2.6, 2.6, -9.9, 15.0),          # the path from gate to keep
              (-17.2, -15.0, 8.3, 10.9),        # foot of the wall stair
              (-2.3, 2.3, -13.3, -9.6)]         # the keep steps
plants = {"n": 0}


def blocked(x, z):
    for x0, x1, z0, z1 in KEEP_CLEAR:
        if x0 <= x <= x1 and z0 <= z <= z1:
            return True
    for x0, x1, z0, z1 in solid_boxes:
        if x0 - 0.02 <= x <= x1 + 0.02 and z0 - 0.02 <= z <= z1 + 0.02:
            return True
    return False


def plant(kind, x, z, note, scale=None):
    if blocked(x, z):
        return False
    sc = scale if scale is not None else RND.uniform(0.8, 1.3)
    if kind.startswith("nettle"):
        sc *= 1.15
    add(kind, (x, ground(x, z) - 0.015, z), (RND.uniform(-4, 4), RND.uniform(0, 360), RND.uniform(-4, 4)), sc, note)
    plants["n"] += 1
    return True


def wall_foot(p0, p1, to, drifts, palette, note, depth=0.3, weight=None, per=(2, 5)):
    """Drifts of plants along the foot of a wall from p0 to p1 (x, z). `to` is
    the heading toward the wall; each plant is pushed up to the real wall face."""
    dx, dz = heading(to)
    length = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
    ux, uz = (p1[0] - p0[0]) / length, (p1[1] - p0[1]) / length
    for _ in range(drifts):
        t = RND.random()
        if weight == "end":            # thicker toward p1
            t = t ** 0.45
        elif weight == "start":
            t = 1 - t ** 0.45
        centre = t * length
        kind0 = RND.choice(palette)
        for k in range(RND.randint(*per)):
            s = centre + RND.gauss(0, 0.32)
            if not 0 <= s <= length:
                continue
            kind = kind0 if RND.random() < 0.55 else RND.choice(palette)
            out = abs(RND.gauss(0, depth)) + (0.1 if kind == "strip" else 0.07)
            bx, bz = p0[0] + ux * s, p0[1] + uz * s
            hit, ob = ps.ray((bx - dx * 1.2, 0.1, bz - dz * 1.2), (dx, 0, dz), 3.0)
            if hit is None:
                continue
            x, z = hit[0] - dx * out, hit[2] - dz * out
            if kind == "strip":
                # the strip clump is long in X: lay it along the wall
                if blocked(x, z):
                    continue
                add(kind, (x, ground(x, z) - 0.015, z), (0, to + 90 + RND.uniform(-8, 8) + RND.choice((0, 180)), 0),
                    RND.uniform(0.9, 1.2), note)
                plants["n"] += 1
            else:
                plant(kind, x, z, note)


bpy.context.view_layer.update()
# south wall (courtyard face looks north: shaded and damp), thick toward the corners
wall_foot((-6.6, 13.6), (-16.8, 13.6), 0, 12, DAMP, "south wall foot, west", weight="end")
wall_foot((6.6, 13.6), (16.8, 13.6), 0, 12, DAMP, "south wall foot, east", weight="end")
# the two shaded corners proper
wall_foot((-16.6, 13.8), (-16.6, 11.0), 270, 7, NETTLE + DAMP, "south-west corner, west wall foot", weight="start", depth=0.4)
wall_foot((16.6, 13.8), (16.6, 9.2), 90, 8, NETTLE + DAMP, "south-east corner, east wall foot", weight="start", depth=0.4)
# gatehouse buttresses, away from the passage
wall_foot((-4.5, 12.5), (-5.9, 12.5), 0, 2, GREEN, "gatehouse foot", per=(1, 3), depth=0.15)
wall_foot((4.5, 12.5), (5.9, 12.5), 0, 3, GREEN, "gatehouse foot", per=(1, 3), depth=0.15)
# east wall dirt strip south of the stores
wall_foot((16.6, 9.2), (16.6, 5.6), 90, 4, GREEN, "east wall foot", depth=0.35)
# east wall north of the stable, a shaded nook
wall_foot((16.6, -8.9), (16.6, -11.0), 90, 4, NETTLE + GREEN, "east wall foot behind the stable", depth=0.4)
# side of the wall stair (its foot is kept clear)
wall_foot((-15.2, 7.4), (-15.2, -2.8), 270, 9, GREEN, "foot of the stair's side wall", depth=0.18)
# west wall north of the stair: the wood yard, only a little
wall_foot((-16.6, -3.3), (-16.6, -6.4), 270, 3, GREEN, "west wall foot", depth=0.3)
wall_foot((-16.6, -10.6), (-16.6, -11.2), 270, 2, NETTLE, "west wall foot by the tower", depth=0.3, per=(1, 3))
# north wall (sunny): thin and dry
wall_foot((-7.8, -13.6), (-14.0, -13.6), 180, 6, DRY, "north wall foot, west", per=(1, 4))
wall_foot((7.8, -13.6), (14.0, -13.6), 180, 7, DRY, "north wall foot, east (the dump)", per=(2, 4), depth=0.45)
# keep facade, away from the steps
wall_foot((-3.4, -12.4), (-7.3, -12.4), 180, 3, DRY, "keep foot, west", per=(1, 3), depth=0.15)
wall_foot((3.0, -12.4), (7.3, -12.4), 180, 2, DRY, "keep foot, east", per=(1, 2), depth=0.12)
# edge of the cobbles in the dirt strips, where nobody walks
for x, z, kind in [(15.2, 11.6, "weeds_a"), (15.45, 12.5, "tuft_c"), (15.1, 9.9, "weed_c"), (15.6, 10.7, "dry_tuft_c"),
                   (-15.3, 12.1, "weeds_b"), (-15.05, 13.0, "tuft_c"), (-15.6, 11.4, "weed_c"),
                   (15.3, 7.9, "tuft_c"), (-15.25, -4.6, "weed_c"), (-16.1, -4.1, "tuft_d"), (-16.3, -5.3, "dry_tuft_a")]:
    plant(kind, x, z, "dirt strip")
# the untrodden side of the well
for ang, r, kind in [(150, 1.92, "tuft_a"), (171, 1.88, "tuft_c"), (196, 2.02, "tuft_d"), (228, 1.9, "tuft_b"), (246, 1.95, "weed_c"),
                     (262, 1.86, "tuft_c"), (135, 1.95, "dry_tuft_c")]:
    x, z = well_xz(ang, r)
    plant(kind, x, z, "well: grass on the untrodden side")
# round the stump and the dump, things growing through the litter
for x, z, kind in [(-16.2, -7.0, "tuft_c"), (-16.5, -8.0, "weeds_a"), (-16.0, -8.5, "dry_tuft_c"), (-16.55, -7.3, "nettle_c"),
                   (11.9, -13.35, "stalks_a"), (10.9, -13.5, "nettle_c"), (12.5, -13.0, "dry_tuft_b"), (10.1, -12.9, "weed_c"),
                   (13.6, -13.4, "stalks_b"), (15.9, -11.6, "nettles_b"), (-15.9, -11.5, "nettles_a"), (-15.3, -12.0, "tuft_b")]:
    plant(kind, x, z, "growing through the litter")

# ============================================================ write and report
entries = [e for e in entries if e is not None]
with open(ps.LAYOUT, "w", encoding="utf-8", newline="\n") as fh:
    fh.write('{\n "props": [\n')
    fh.write(",\n".join("  " + json.dumps(e) for e in entries))
    fh.write("\n ]\n}\n")

by_file, total = {}, 0
for e in entries:
    key = e["file"][len("res://assets/props/"):]
    t = MAN[key]["tris"]
    c = by_file.setdefault(key, [0, t])
    c[0] += 1
    total += t
plant_tris = sum(n * t for k, (n, t) in by_file.items() if k.split("/")[0] in PLANTS)
plant_n = sum(n for k, (n, t) in by_file.items() if k.split("/")[0] in PLANTS)
for k in sorted(by_file):
    print("COUNT %-46s x%3d  %5d tris each  %6d" % (k, by_file[k][0], by_file[k][1], by_file[k][0] * by_file[k][1]))
print("TOTAL props placed %d (hard %d, plants %d); triangles %d (plants %d, the rest %d)" % (
    len(entries), len(entries) - plant_n, plant_n, total, plant_tris, total - plant_tris))
by_prop = {}
for k, (n, t) in by_file.items():
    c = by_prop.setdefault(k.split("/")[0], [0, 0])
    c[0] += n
    c[1] += n * t
print("BYPROP " + "; ".join("%s x%d %d" % (k, v[0], v[1]) for k, v in sorted(by_prop.items())))
assert total <= 300000, "over the 300,000 triangle budget"
