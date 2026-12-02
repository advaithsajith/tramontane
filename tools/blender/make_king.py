"""Build King Aimeric: a heavy, bearded old king in a red robe, ermine mantle and trefoil crown, sword at his hip.

blender -b --factory-startup --python tools/blender/make_king.py [-- --no-bake] [--out=path.glb] [--size=2048]
Output: game/assets/characters/king.glb. Three texture sets: skin and hair; cloth; metal and jewels.
The robe and the mantle hang from six cloth_skirt_ bone chains (as on the knight) for the game to simulate.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import royal_common as R
from royal_common import B, D, E, K, P, V, X, Y, Z, PI, ss, w_bone, w_upper

H = dict(nose=1.25, brow=0.0045, lip=0.0025, chin=0.005, cheek=0.003, hollow=0.004, jaw=0.006, lid=6, browcol=(0.42, 0.40, 0.38))
MATS = {
    "skin": ("L", (0.58, 0.40, 0.32), 0.0, 0.6), "eye": ("L", (0.8, 0.78, 0.74), 0.0, 0.25),
    "hair": ("L", (0.50, 0.49, 0.47), 0.0, 0.5), "shoe": ("L", (0.12, 0.07, 0.04), 0.0, 0.6),
    "leather_scab": ("L", (0.07, 0.04, 0.028), 0.0, 0.55), "leather_belt": ("L", (0.13, 0.07, 0.04), 0.0, 0.55),
    "grip": ("L", (0.09, 0.05, 0.03), 0.0, 0.65),
    "robec": ("C", (0.35, 0.03, 0.03), 0.0, 0.8), "mantlec": ("C", (0.30, 0.02, 0.05), 0.0, 0.8),
    "fur": ("C", (0.85, 0.83, 0.78), 0.0, 0.95), "velvet": ("C", (0.30, 0.02, 0.03), 0.0, 0.9),
    "gold": ("M", (0.80, 0.58, 0.20), 1.0, 0.3), "gem": ("M", (0.02, 0.10, 0.30), 0.0, 0.15),
    "brass": ("M", (0.80, 0.58, 0.20), 1.0, 0.3), "steel": ("M", (0.30, 0.31, 0.32), 1.0, 0.45),
}


def specs(ec):
    return {
        "skin": R.skin_spec((0.60, 0.40, 0.32), (0.42, 0.20, 0.18), ec.y, H, age=1.0),
        "eye": R.eye_spec(ec, (0.20, 0.27, 0.33)),
        "hair": dict(tint=(0.55, 0.54, 0.52), tile="quilt", ts=0.012, nstr=1.0, var=0.3, rough=0.5, metal=0.0, bump=(50.0, 0.003, 1.0)),
        "shoe": dict(tint=(0.13, 0.075, 0.045), tile="leather", ts=0.08, nstr=1.0, var=0.2, rough=0.6, metal=0.0),
        "robec": dict(tint=(0.36, 0.03, 0.035), tile="weave", ts=0.03, nstr=0.5, var=0.25, var2=(2.5, 0.15), rough=0.8, metal=0.0,
                      bump=(7.0, 0.012, 1.0, (2.2, 2.2, 0.45)), dirt=(0.25, 0.05, 0.4), hem=0.10, mirrored=True),
        "mantlec": dict(tint=(0.30, 0.02, 0.06), tile="weave", ts=0.03, nstr=0.5, var=0.25, var2=(2.5, 0.15), rough=0.8, metal=0.0,
                        bump=(7.0, 0.012, 1.0, (2.2, 2.2, 0.45)), mirrored=True),
        "fur": dict(tint=(0.88, 0.86, 0.80), tile="quilt", ts=0.02, nstr=1.0, var=0.15, rough=0.95, metal=0.0, bump=(60.0, 0.004, 1.0),
                    flecks=(28.0, 0.70, (0.02, 0.02, 0.02))),
        "velvet": dict(tint=(0.32, 0.02, 0.03), tile="weave", ts=0.02, nstr=0.3, var=0.2, rough=0.95, metal=0.0),
        "gold": dict(tint=(0.85, 0.62, 0.22), tile="steel", ts=0.10, nstr=0.5, var=0.15, rough=0.3, metal=1.0, rust=0.0),
        "gem": dict(tint=(0.02, 0.10, 0.34), rough=0.12, metal=0.0, var=0.0),
        "brass": dict(tint=(0.85, 0.62, 0.22), tile="steel", ts=0.10, nstr=0.5, var=0.15, rough=0.3, metal=1.0, rust=0.0),
    }


def build_hair(rig):
    b = B("hair")
    zs = [1.555 + 0.02 * i for i in range(14)]

    def off(t, z):
        return 0.008 + 0.003 * math.sin(t * 9 + z * 60) + 0.012 * ss(1.62, 1.555, z)
    g, f, rows = R.shell(b, H, "hair", zs, lambda z: D(72) - D(80) * ss(1.75, 1.80, z), off, w_upper)
    b.lip(f, 0.004)
    b.mirror()
    return b.finish(rig, sharp_deg=70)


def build_beard(rig):
    """Short full beard and moustache; the mouth is left clear."""
    b = B("beard")
    wh = w_bone("DEF-head")
    zs = [1.578 + 0.008 * i for i in range(11)]
    n = 14
    rows = []
    for z in zs:
        t1 = D(30) + D(78) * ss(1.662, 1.628, z)
        row = []
        for j in range(n + 1):
            t = t1 * j / n
            o = 0.007 + 0.009 * R.g(z - 1.595, 0.02) * math.cos(t) ** 2 + 0.002 * math.sin(j * 2.3 + z * 90)
            row.append(R.head_pt(t, z, H, o))
        rows.append(row)

    def mouth(i, j):
        zc = (zs[i] + zs[i + 1]) / 2
        return 1.627 < zc < 1.645 and abs(rows[i][j].x) < 0.021
    g, f, _ = b.loft(rows, "hair", wh, skip=mouth, inside=V((0, 0, 1.63)), dens=1.6)
    b.lip(f, 0.005)
    b.mirror()
    return b.finish(rig, sharp_deg=70)


def build_crown(rig):
    b = B("crown")
    wh = w_bone("DEF-head")
    pts = R.band(b, H, 1.812, 0.017, 0.034, 0.004, "gold", n=32)
    gisl = K.new_island("gem")
    for k in range(0, 32, 4):
        p = pts[k]
        n = V((p.x, p.y, 0)).normalized()
        side = Z.cross(n).normalized()
        base = p + Z * 0.017 + n * 0.002
        # a trefoil: three leaves on a short stem
        for dx, dz, r in ((0, 0.040, 0.012), (-0.013, 0.024, 0.010), (0.013, 0.024, 0.010)):
            c = base + side * dx + Z * dz
            rg = [K.ring(c - n * 0.002, side, Z, r, r * 1.15, 8), K.ring(c + n * 0.003, side, Z, r * 0.7, r * 0.8, 8)]
            g, f, isl2 = b.loft(rg, "gold", wh, closed=True, inside=c - n * 0.01)
            b.cap(g[-1], c + n * 0.0045, "gold", wh, isl=isl2, inside=c - n * 0.01)
        P.strap(b, [base - Z * 0.004, base + Z * 0.03], 0.008, 0.003, "gold", wh, normals=[n, n])
        P.rivet(b, p + n * 0.004, n, wh, gisl, r=0.006, h=0.004, mat="gem")
    # velvet cap inside the crown
    b2 = B("cap")
    R.shell(b2, H, "velvet", [1.80, 1.815, 1.83, 1.84], lambda z: 0.0, lambda t, z: 0.012 + 0.03 * ss(1.80, 1.84, z), wh, n=14)
    b2.mirror()
    return [b.finish(rig, sharp_deg=40), b2.finish(rig, sharp_deg=75)]


def build_belt(rig):
    b = B("belt")
    E.strap_loop(b, 1.06, 0.004, 0.045, 0.005, "gold", K.w_cloth)
    isl = K.new_island("gem")
    for tdeg in range(-170, 180, 20):
        p, n = P.sur_pt(D(tdeg), 1.06, 0.009, folds=False)
        P.rivet(b, p, n, K.w_cloth, isl, r=0.007, h=0.004, mat="gem")
    # gold rings on the right hand
    for nm, s in (("DEF-f_ring.01.R", 0.5), ("DEF-f_index.01.R", 0.55)):
        bn = rig.data.bones[nm]
        c = bn.head_local.lerp(bn.tail_local, s)
        P.strap(b, K.ring(c, Y, Z, 0.0115, 0.0105, 10), 0.006, 0.002, "gold", w_bone(nm), axis_a=X, closed=True)
    return b.finish(rig, sharp_deg=40)


def main():
    P.SUR = [(0.03, .36, .30, .34, 0), (0.33, .30, .25, .27, 0), (0.60, .26, .215, .22, 0), (0.80, .245, .20, .20, 0),
             (0.95, .235, .195, .19, 0), (1.04, .225, .20, .17, 0), (1.115, .215, .205, .155, 0), (1.20, .215, .20, .155, .004),
             (1.30, .225, .19, .165, .012), (1.40, .23, .18, .165, .022), (1.47, .232, .16, .152, .03)]
    P.SPLIT_Z = 0.0
    P.SKIRT_ZS = P.SKIRT_ZS + R.SKIRT_EXTRA
    rig = E.setup(MATS)
    R.add_cloth_bones(rig)
    head, ec = R.build_head(rig, H)
    objs = [R.gown(rig, "body", "robec", 0.0, 0.08), head, build_hair(rig), build_beard(rig)] + build_crown(rig) + \
           [build_belt(rig), R.mantle(rig, "mantle", "mantlec", "fur", 1.0, 0.13, clasp="gold"), R.shoes(rig, "shoe"),
            P.build_scabbard(rig), P.build_sword(rig)]
    R.finish("king", rig, objs, MATS, specs(ec))


main()
