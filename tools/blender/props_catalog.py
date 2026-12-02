"""Which scouted props the courtyard dressing uses, and how each is prepared.

Pure data, imported both by tools/prepare_props.py (plain Python) and by
tools/blender/props_process.py (inside Blender).

CATALOG[<scout name>] = {
  "kind":   "props" | "plants"            folder under assets-src/scout/
  "as_is":  True                          copy <name>_<res>.gltf + .bin unchanged
  "variants": { <file stem>: spec }       game-ready files made by Blender
}

A variant spec:
  "parts":  [object name, ...]  or  [(object name, (dx, dy, dz), yaw_deg, scale), ...]
            Plain names keep the objects where they are in the source file.
            Tuples first move the object's own origin to 0, then scale, yaw and
            offset it (Godot axes, metres): used to compose plant clumps.
            "*" means every mesh in the file.
  "tris":   target triangle count (collapse decimation), None = leave alone
  "origin": "own"    the first part's own origin (Poly Haven puts it on the ground)
            "base"   bottom centre of the bounding box
            "center" centre of the bounding box
            "foot"   centroid of the lowest vertices (things that lean)
            "tip+z"  centroid of the vertices furthest along +Z (an axe's edge)
  "diffuse": file name of a replacement base-colour texture (see RECOLOUR)
"""
import random

RES_2K = {"kite_shield", "ornate_medieval_mace", "ornate_war_hammer"}


def gltf_name(name):
    return "%s_%s.gltf" % (name, "2k" if name in RES_2K else "1k")


def _clump(seed, picks, radius, scale=(0.9, 1.3)):
    """Scatter `picks` (object names, repeats allowed) inside a disc."""
    rnd = random.Random(seed)
    out = []
    for i, nm in enumerate(picks):
        r = radius * (rnd.random() ** 0.7) if i else 0.0
        a = rnd.uniform(0, 6.283)
        import math
        out.append((nm, (round(r * math.cos(a), 3), 0.0, round(r * math.sin(a), 3)),
                    round(rnd.uniform(0, 360), 1), round(rnd.uniform(*scale), 2)))
    return out


G1 = "grass_medium_01_%s_LOD0"
G2 = "grass_medium_02_%s"
WD = "weed_plant_02_%s_LOD0"
NT = "nettle_plant_%s_LOD0"
SH = "shrub_03_%s"
BP = "wooden_barrels_01_piece%02d"

CATALOG = {
    # ------------------------------------------------------------ containers
    "wooden_barrels_01": {"kind": "props", "variants": {
        "barrel_a": {"parts": ["wooden_barrels_01_barrel01"], "tris": 2000, "origin": "own"},
        "barrel_b": {"parts": ["wooden_barrels_01_barrel02"], "tris": 2000, "origin": "own"},
        "barrel_half": {"parts": [BP % 1], "tris": 1000, "origin": "base"},
        "staves_a": {"parts": [BP % 2], "tris": 500, "origin": "base"},
        "staves_b": {"parts": [BP % 3], "tris": 500, "origin": "base"},
        "stave_1": {"parts": [BP % 4], "tris": None, "origin": "base"},
        "stave_2": {"parts": [BP % 5], "tris": None, "origin": "base"},
        "stave_3": {"parts": [BP % 6], "tris": None, "origin": "base"},
        "stave_4": {"parts": [BP % 7], "tris": None, "origin": "base"},
        "lid": {"parts": [BP % 8], "tris": 300, "origin": "base"},
        "board_1": {"parts": [BP % 10], "tris": None, "origin": "base"},
        "board_2": {"parts": [BP % 11], "tris": None, "origin": "base"},
        "board_3": {"parts": [BP % 12], "tris": None, "origin": "base"},
        "board_4": {"parts": [BP % 13], "tris": None, "origin": "base"},
        "board_5": {"parts": [BP % 14], "tris": None, "origin": "base"},
        "hoop_1": {"parts": [BP % 15], "tris": None, "origin": "base"},
        "hoop_2": {"parts": [BP % 16], "tris": None, "origin": "base"},
        "hoop_3": {"parts": [BP % 17], "tris": None, "origin": "base"},
    }},
    "wine_barrel_01": {"kind": "props", "variants": {
        "wine_barrel": {"parts": ["*"], "tris": 2000, "origin": "own"},
    }},
    "wooden_crate_01": {"kind": "props", "variants": {
        "crate_chest": {"parts": ["*"], "tris": 1000, "origin": "base"},
    }},
    "wooden_crate_02": {"kind": "props", "variants": {
        "crate_long": {"parts": ["*"], "tris": 1000, "origin": "base"},
        "crate_long_open": {"parts": ["wooden_crate_02_crate"], "tris": 900, "origin": "base"},
        "crate_long_lid": {"parts": ["wooden_crate_02_lid"], "tris": 200, "origin": "base"},
    }},
    "wooden_bucket_01": {"kind": "props", "variants": {
        "bucket": {"parts": ["*"], "tris": 1000, "origin": "own"},
    }},
    "wooden_bucket_02": {"kind": "props", "variants": {
        "tub": {"parts": ["*"], "tris": 1100, "origin": "own"},
    }},
    "wicker_basket_01": {"kind": "props", "variants": {
        "basket_tray": {"parts": ["*"], "tris": 6000, "origin": "own"},
    }},
    "wicker_basket_02": {"kind": "props", "variants": {
        "basket_open": {"parts": ["*"], "tris": 2200, "origin": "own"},
        "basket_base": {"parts": ["wicker_basket_02_base"], "tris": 1400, "origin": "own"},
    }},
    "treasure_chest": {"kind": "props", "variants": {
        "chest": {"parts": ["*"], "tris": 3000, "origin": "base"},
    }},
    # ------------------------------------------------------------ furniture
    "WoodenTable_01": {"kind": "props", "as_is": True, "variants": {}},      # used as a bench
    "WoodenTable_02": {"kind": "props", "as_is": True, "variants": {}},      # round carved stool
    "wooden_table_02": {"kind": "props", "as_is": True, "variants": {}},
    "painted_wooden_table": {"kind": "props", "variants": {
        "trestle_table": {"parts": ["*"], "tris": None, "origin": "own",
                          "diffuse": "painted_wooden_table_diff_wood_1k.jpg"},
    }},
    "wooden_stool_02": {"kind": "props", "variants": {
        "stool_rough": {"parts": ["*"], "tris": 1000, "origin": "own"},
    }},
    "wooden_ladder": {"kind": "props", "variants": {
        "ladder_long": {"parts": ["wooden_ladder_steps"], "tris": 1600, "origin": "foot", "special": "ladder"},
    }},
    "wooden_lantern_01": {"kind": "props", "variants": {
        "lantern": {"parts": ["*"], "tris": 1600, "origin": "base"},
    }},
    # ------------------------------------------------------------ tools and arms
    "wooden_axe": {"kind": "props", "variants": {
        "axe_sunk": {"parts": ["*"], "tris": 900, "origin": "tip+z"},
    }},
    "wooden_axe_02": {"kind": "props", "variants": {
        "axe_lean": {"parts": ["*"], "tris": 800, "origin": "foot"},
    }},
    "rusted_spade_01": {"kind": "props", "variants": {
        "spade": {"parts": ["*"], "tris": 900, "origin": "foot"},
    }},
    "picke_dirty_01": {"kind": "props", "variants": {
        "pick": {"parts": ["*"], "tris": 900, "origin": "foot"},
    }},
    "kite_shield": {"kind": "props", "variants": {
        "shield": {"parts": ["*"], "tris": 2400, "origin": "foot"},
    }},
    "ornate_medieval_mace": {"kind": "props", "variants": {
        "mace": {"parts": ["*"], "tris": 1600, "origin": "foot"},
    }},
    "ornate_war_hammer": {"kind": "props", "variants": {
        "war_hammer": {"parts": ["*"], "tris": 1000, "origin": "foot"},
    }},
    # ------------------------------------------------------------ kitchen
    "stone_fire_pit": {"kind": "props", "variants": {
        "fire_pit": {"parts": ["*"], "tris": 2000, "origin": "own"},
    }},
    "brass_pot_01": {"kind": "props", "variants": {"pot_lidded": {"parts": ["*"], "tris": 1100, "origin": "own"}}},
    "brass_pot_02": {"kind": "props", "variants": {"basin": {"parts": ["*"], "tris": 800, "origin": "own"}}},
    "brass_pan_01": {"kind": "props", "variants": {"pan": {"parts": ["*"], "tris": 600, "origin": "own"}}},
    "ceramic_pot": {"kind": "props", "variants": {"crock": {"parts": ["*"], "tris": 800, "origin": "own"}}},
    "wooden_bowl_01": {"kind": "props", "variants": {"bowl_root": {"parts": ["*"], "tris": 700, "origin": "own"}}},
    "wooden_bowl_02": {"kind": "props", "variants": {"bowl": {"parts": ["*"], "tris": 500, "origin": "own"}}},
    "carved_wooden_plate": {"kind": "props", "variants": {"plate": {"parts": ["*"], "tris": 400, "origin": "base"}}},
    "wooden_spoon": {"kind": "props", "variants": {"spoon": {"parts": ["*"], "tris": 300, "origin": "base"}}},
    "wooden_cutting_board": {"kind": "props", "variants": {"board": {"parts": ["*"], "tris": 250, "origin": "own"}}},
    "brass_goblets": {"kind": "props", "variants": {
        "goblet_a": {"parts": ["brass_goblet_01"], "tris": 500, "origin": "base"},
        "goblet_b": {"parts": ["brass_goblet_02"], "tris": 500, "origin": "base"},
        "goblet_c": {"parts": ["brass_goblet_03"], "tris": 500, "origin": "base"},
    }},
    "food_apple_01": {"kind": "props", "variants": {"apple": {"parts": ["*"], "tris": 400, "origin": "own"}}},
    "food_pomegranate_01": {"kind": "props", "variants": {"pomegranate": {"parts": ["*"], "tris": 400, "origin": "own"}}},
    "yellow_onion": {"kind": "props", "variants": {"onion": {"parts": ["*"], "tris": 300, "origin": "own"}}},
    # ------------------------------------------------------------ yard
    "tree_stump_01": {"kind": "props", "variants": {
        "stump": {"parts": ["*"], "tris": 3000, "origin": "own"},
    }},
    "dry_branches_medium_01": {"kind": "props", "variants": {
        "branch_a": {"parts": ["dry_branches_medium_01_a"], "tris": 500, "origin": "center"},
        "branch_b": {"parts": ["dry_branches_medium_01_b"], "tris": 450, "origin": "center"},
        "branch_c": {"parts": ["dry_branches_medium_01_c"], "tris": 450, "origin": "center"},
    }},
    "rock_moss_set_01": {"kind": "props", "variants": {
        "rock_1": {"parts": ["rock_moss_set_01_rock01"], "tris": 600, "origin": "own"},
        "rock_2": {"parts": ["rock_moss_set_01_rock02"], "tris": 600, "origin": "own"},
        "rock_3": {"parts": ["rock_moss_set_01_rock03"], "tris": 500, "origin": "own"},
        "rock_4": {"parts": ["rock_moss_set_01_rock04"], "tris": 600, "origin": "own"},
        "rock_6": {"parts": ["rock_moss_set_01_rock06"], "tris": 600, "origin": "own"},
    }},
    "street_rat": {"kind": "props", "variants": {
        "rat": {"parts": ["*"], "tris": 1500, "origin": "own"},
    }},
    # ------------------------------------------------------------ plants
    # (the tall_* blades of grass_medium_01 carry seed-head cards that need an
    # alpha map the JPEG download does not have, so so only the leafy tufts are used: large_*, mid_c, small_*, tiny_*)
    "grass_medium_01": {"kind": "plants", "variants": {
        "tuft_a": {"parts": _clump(11, [G1 % "large_b", G1 % "tiny_a", G1 % "tiny_e"], 0.2, (1.4, 1.7)),
                   "tris": 1500, "origin": "keep"},
        "tuft_b": {"parts": _clump(12, [G1 % "large_c", G1 % "small_b", G1 % "tiny_b"], 0.22, (1.3, 1.8)),
                   "tris": 1500, "origin": "keep"},
        "tuft_c": {"parts": _clump(13, [G1 % "small_a", G1 % "tiny_a", G1 % "tiny_d", G1 % "tiny_f"], 0.16, (1.3, 1.8)),
                   "tris": 800, "origin": "keep"},
        "tuft_d": {"parts": _clump(14, [G1 % "mid_c", G1 % "small_a", G1 % "tiny_e"], 0.2, (1.4, 1.8)),
                   "tris": 1300, "origin": "keep"},
        "strip": {"parts": _clump(15, [G1 % "mid_c", G1 % "small_a", G1 % "mid_c", G1 % "small_b", G1 % "small_a",
                                       G1 % "tiny_a", G1 % "tiny_e", G1 % "tiny_f", G1 % "tiny_b"], 0.6, (1.3, 1.9)),
                  "tris": 2200, "origin": "keep", "squash_z": 0.3},
    }},
    "grass_medium_02": {"kind": "plants", "variants": {
        "dry_tuft_a": {"parts": _clump(21, [G2 % "c", G2 % "a"], 0.12, (1.0, 1.3)), "tris": 1300, "origin": "keep"},
        "dry_tuft_b": {"parts": _clump(22, [G2 % "e"], 0.0, (0.9, 1.0)), "tris": 1100, "origin": "keep"},
        "dry_tuft_c": {"parts": _clump(23, [G2 % "a", G2 % "a"], 0.1, (0.9, 1.4)), "tris": 900, "origin": "keep"},
    }},
    "weed_plant_02": {"kind": "plants", "variants": {
        "weeds_a": {"parts": _clump(31, [WD % "a", WD % "d"], 0.2, (1.3, 1.8)), "tris": 1300, "origin": "keep"},
        "weeds_b": {"parts": _clump(32, [WD % "b", WD % "e", WD % "c"], 0.22, (1.2, 1.7)), "tris": 1500, "origin": "keep"},
        "weed_c": {"parts": _clump(33, [WD % "c"], 0.0, (1.5, 1.6)), "tris": 700, "origin": "keep"},
    }},
    "nettle_plant": {"kind": "plants", "variants": {
        "nettles_a": {"parts": _clump(41, [NT % "tall_a", NT % "medium_a", NT % "small_a"], 0.22, (2.4, 3.2)), "tris": 2200, "origin": "keep"},
        "nettles_b": {"parts": _clump(42, [NT % "tall_b", NT % "medium_b"], 0.18, (2.2, 3.0)), "tris": 1700, "origin": "keep"},
        "nettle_c": {"parts": _clump(43, [NT % "medium_a", NT % "small_b"], 0.12, (2.0, 2.6)), "tris": 1000, "origin": "keep"},
    }},
    "shrub_03": {"kind": "plants", "variants": {
        "stalks_a": {"parts": _clump(51, [SH % "a", SH % "c"], 0.15, (1.0, 1.4)), "tris": 1400, "origin": "keep"},
        "stalks_b": {"parts": _clump(52, [SH % "b", SH % "d", SH % "d"], 0.2, (0.9, 1.3)), "tris": 1700, "origin": "keep"},
    }},
}

# A derived base-colour map: the blue paint of the trestle table shifted to a
# brown wood stain. (prop, source texture, new texture)
RECOLOUR = [("painted_wooden_table", "painted_wooden_table_diff_1k.jpg", "painted_wooden_table_diff_wood_1k.jpg")]

# Poly Haven page ids, for the credit lines (the id is the folder name).
