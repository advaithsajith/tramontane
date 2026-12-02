"""Writes game/assets/courtyard/props_layout.json: the ward's set dressing.

    python tools/make_props_layout.py

Clusters are authored by hand below; grass and weeds along the wall feet are
scattered with a fixed seed so the result is the same every run.
Axes are Godot's: +X east, +Z south, metres. Inner wall faces: x = +-17, z = +-14.
"""
import json
import os
import random

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "game", "assets", "courtyard", "props_layout.json")
props = []


def add(path, x, y, z, ry=0.0, rx=0.0, rz=0.0, scale=1.0, col="none", note=""):
    props.append({"file": "res://assets/props/" + path, "position": [round(x, 3), round(y, 3), round(z, 3)],
                  "rotation_deg": [rx, round(ry, 1), rz], "scale": scale, "collision": col, "note": note})


B = "wooden_barrels_01/"

# Guard post, just inside the gate on the west side.
add("wooden_stool_02/stool_rough.gltf", -3.4, 0, 12.4, 30, scale=2.2, col="convex", note="guard post")
add("wooden_lantern_01/lantern.gltf", -3.9, 0, 12.9, 15)
add("kite_shield/shield.gltf", -4.6, 0.02, 13.82, 8, rx=-14, note="leaning on the wall")
add("ornate_medieval_mace/mace.gltf", -4.05, 0.02, 13.86, 0, rx=-12)
add("ornate_war_hammer/war_hammer.gltf", -5.1, 0.02, 13.86, 20, rx=-10)
add("wooden_bucket_01/bucket.gltf", -2.9, 0, 13.3, 70, col="convex")

# Stores by the stable (east wall, north of the lean-to).
for i, (x, z, r) in enumerate([(16.2, -10.2, 10), (15.35, -10.5, 70), (16.3, -11.1, 140), (15.4, -11.4, 200)]):
    add(B + ("barrel_a.gltf" if i % 2 == 0 else "barrel_b.gltf"), x, 0, z, r, col="convex", note="stores")
add(B + "barrel_a.gltf", 15.85, 0.92, -10.75, 33, col="convex", note="stacked")
add("wooden_crate_02/crate_long.gltf", 14.3, 0, -10.4, 84, col="convex")
add("wooden_crate_02/crate_long_open.gltf", 14.35, 0.46, -10.45, 96, col="convex")
add("wooden_crate_02/crate_long_lid.gltf", 13.6, 0.02, -10.9, 40, rx=-62)
add("wooden_crate_01/crate_chest.gltf", 14.2, 0, -11.7, 10, col="convex")
add("wicker_basket_02/basket_open.gltf", 13.5, 0, -11.6, 50, scale=1.6)
add("wicker_basket_01/basket_tray.gltf", 14.2, 0.36, -11.7, 20, scale=1.4)
add("treasure_chest/chest.gltf", 16.35, 0, -12.2, -75, col="convex", note="half hidden behind the barrels")
add("street_rat/rat.gltf", 15.0, 0, -12.3, 120, scale=1.6, note="surprise")
add("wooden_ladder/ladder_long.gltf", 16.75, 0, -8.6, 90, rx=-9, col="trimesh", note="against the east wall")
add("rusted_spade_01/spade.gltf", 16.82, 0.02, -7.6, 90, rx=-8)
add("picke_dirty_01/pick.gltf", 16.8, 0.02, -7.1, 100, rx=-10)

# Wood yard, south-east corner.
add("tree_stump_01/stump.gltf", 12.5, 0.19, 11.0, 15, scale=0.55, col="convex", note="chopping block")
add("wooden_axe_02/axe_lean.gltf", 12.05, 0.02, 11.25, 60, rx=-18)
for i, (x, z, r) in enumerate([(13.8, 11.6, 80), (13.9, 11.9, 86), (14.0, 12.2, 78), (13.7, 12.5, 92), (14.1, 12.75, 84)]):
    add("dry_branches_medium_01/" + ["branch_b.gltf", "branch_c.gltf", "branch_b.gltf", "branch_a.gltf", "branch_c.gltf"][i],
        x, 0.07 + (0.12 if i == 3 else 0.0), z, r, note="cut wood")
add("dry_branches_medium_01/branch_b.gltf", 13.9, 0.2, 12.05, 70)
add("dry_branches_medium_01/branch_c.gltf", 13.85, 0.2, 12.4, 100)
for name, x, z, r in [("stave_1.gltf", 12.9, 10.2, 20), ("stave_2.gltf", 12.2, 10.5, 110), ("board_2.gltf", 11.7, 11.6, 60),
                      ("board_4.gltf", 13.1, 11.2, 150), ("hoop_2.gltf", 11.9, 12.1, 0)]:
    add(B + name, x, 0.01, z, r, note="offcuts")
add(B + "barrel_half.gltf", 11.3, 0, 12.9, 40, col="convex")

# The well.
add("wooden_bucket_01/bucket.gltf", -5.2, 0, -2.6, 200, col="convex", note="well")
add("wooden_bucket_02/tub.gltf", -7.7, 0, -2.5, 30, col="convex")
add("wicker_basket_02/basket_base.gltf", -5.6, 0, -4.7, 10, scale=1.6)

# Outdoor mess, west of the keep steps.
T = (-6.0, -10.5)
add("painted_wooden_table/trestle_table.gltf", T[0], 0, T[1], 6, col="trimesh", note="mess table")
top = 0.96
add("wooden_bowl_01/bowl_root.gltf", T[0] - 0.6, top, T[1] + 0.1, 0)
add("food_apple_01/apple.gltf", T[0] - 0.62, top + 0.04, T[1] + 0.08, 0)
add("food_apple_01/apple.gltf", T[0] - 0.52, top + 0.04, T[1] + 0.14, 60)
add("food_pomegranate_01/pomegranate.gltf", T[0] - 0.68, top + 0.04, T[1] + 0.16, 20)
add("carved_wooden_plate/plate.gltf", T[0] + 0.1, top, T[1] + 0.3, 0)
add("carved_wooden_plate/plate.gltf", T[0] + 0.55, top, T[1] - 0.28, 0)
add("wooden_spoon/spoon.gltf", T[0] + 0.3, top, T[1] + 0.32, 75)
add("brass_goblets/goblet_a.gltf", T[0] + 0.25, top, T[1] - 0.1, 0)
add("brass_goblets/goblet_b.gltf", T[0] + 0.75, top, T[1] + 0.2, 0)
add("brass_goblets/goblet_c.gltf", T[0] - 0.2, top + 0.07, T[1] - 0.3, 30, rz=90, note="knocked over")
add("wooden_cutting_board/board.gltf", T[0] - 0.95, top, T[1] - 0.2, 12)
add("yellow_onion/onion.gltf", T[0] - 0.9, top + 0.04, T[1] - 0.2, 0)
add("yellow_onion/onion.gltf", T[0] - 1.0, top + 0.04, T[1] - 0.13, 40)
add("brass_pot_02/basin.gltf", T[0] + 0.95, top, T[1] - 0.05, 20)
add("wooden_table_02/wooden_table_02_1k.gltf", T[0] + 0.3, 0, T[1] + 1.15, 4, scale=0.6, col="trimesh", note="used as a bench")
add("wooden_stool_02/stool_rough.gltf", T[0] - 0.9, 0, T[1] - 1.0, 15, scale=2.2, col="convex")
add("wooden_stool_02/stool_rough.gltf", T[0] + 0.7, 0, T[1] - 1.05, -20, scale=2.2, col="convex")
add("stone_fire_pit/fire_pit.gltf", -9.6, 0.19, -8.6, 0, col="trimesh", note="cook fire")
add("brass_pot_01/pot_lidded.gltf", -9.6, 0.28, -8.6, 30)
add("brass_pan_01/pan.gltf", -8.7, 0.02, -8.1, 140)
add("ceramic_pot/crock.gltf", -10.6, 0, -9.4, 0, col="convex")
add("wine_barrel_01/wine_barrel.gltf", -8.3, 0, -11.6, 0, col="convex")

# Unloading at the cart.
add(B + "barrel_b.gltf", 8.9, 0, 8.3, 20, col="convex", note="cart")
add("wine_barrel_01/wine_barrel.gltf", 9.7, 0.38, 7.2, 35, rz=90, col="convex", note="on its side")
add("wooden_crate_02/crate_long.gltf", 5.4, 0, 8.4, 25, col="convex")
add("wooden_crate_01/crate_chest.gltf", 5.5, 0.46, 8.45, 40, col="convex")
add(B + "lid.gltf", 8.3, 0.01, 9.0, 10)

# Wall feet: grass, weeds and nettles, thick in the damp northern corners,
# thinning southward, with gaps at doors, the stair, the gate and the stable.
rng = random.Random(1290)
GRASS = ["grass_medium_01/tuft_a.gltf", "grass_medium_01/tuft_b.gltf", "grass_medium_01/tuft_c.gltf",
         "grass_medium_01/tuft_d.gltf", "grass_medium_02/dry_tuft_a.gltf", "grass_medium_02/dry_tuft_b.gltf",
         "grass_medium_02/dry_tuft_c.gltf", "weed_plant_02/weeds_a.gltf", "weed_plant_02/weeds_b.gltf",
         "weed_plant_02/weed_c.gltf"]
NETTLE = ["nettle_plant/nettles_a.gltf", "nettle_plant/nettles_b.gltf", "nettle_plant/nettle_c.gltf",
          "shrub_03/stalks_a.gltf", "shrub_03/stalks_b.gltf"]


def blocked(x, z):
    if z > 13 and abs(x) < 5.5:            # gate
        return True
    if z < -13 and abs(x) < 8.0:           # keep front and steps
        return True
    if x < -15.5 and -3.5 < z < 9.5:       # wall stair
        return True
    if x > 12.5 and -9.0 < z < 0.0:        # stable
        return True
    return False


def scatter(along, fixed, sign, lo, hi, step):
    t = lo
    while t < hi:
        t += step * rng.uniform(0.55, 1.6)
        off = rng.uniform(0.05, 0.55) ** 1.4  # hug the wall
        x, z = (t, fixed - sign * off) if along == "x" else (fixed - sign * off, t)
        if blocked(x, z):
            continue
        north = max(0.0, min(1.0, (6.0 - z) / 20.0))  # 1 in the north, 0 in the south
        if rng.random() > 0.35 + 0.65 * north:
            continue
        pool = NETTLE if rng.random() < 0.12 + 0.2 * north else GRASS
        add(rng.choice(pool), x, 0.0, z, rng.uniform(0, 360), scale=round(rng.uniform(0.8, 1.5), 2))
        if rng.random() < 0.45:  # clumps, not single plants
            add(rng.choice(GRASS), x + rng.uniform(-0.3, 0.3), 0.0, z + rng.uniform(-0.3, 0.3), rng.uniform(0, 360),
                scale=round(rng.uniform(0.7, 1.2), 2))


scatter("x", -14.0, -1, -16.5, 16.5, 0.55)   # north wall foot
scatter("x", 14.0, 1, -16.5, 16.5, 0.9)      # south wall foot
scatter("z", -17.0, -1, -13.5, 13.5, 0.7)    # west wall foot
scatter("z", 17.0, 1, -13.5, 13.5, 0.7)      # east wall foot
# Tufts round the well and the cook fire where water and ash collect.
for cx, cz, n in [(-6.5, -3.5, 7), (-9.6, -8.6, 4)]:
    for _ in range(n):
        a = rng.uniform(0, 6.283)
        r = rng.uniform(1.15, 1.6)
        import math
        add(rng.choice(GRASS), cx + math.cos(a) * r, 0.0, cz + math.sin(a) * r, rng.uniform(0, 360), scale=round(rng.uniform(0.7, 1.1), 2))

with open(OUT, "w", encoding="utf-8", newline="\n") as f:
    json.dump({"props": props}, f, indent=1)
print("wrote %d props to %s" % (len(props), OUT))
