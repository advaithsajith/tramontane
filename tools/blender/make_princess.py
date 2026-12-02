"""Build Princess Elisenda: bare-faced, veiled and circleted, in a long blue gown with a fur-caped mantle.

blender -b --factory-startup --python tools/blender/make_princess.py [-- --no-bake] [--out=path.glb] [--size=2048]
Output: game/assets/characters/princess.glb. Three texture sets: skin and hair; cloth; metal and jewels.
The gown's skirt and the mantle hang from six cloth_skirt_ bone chains (as on the knight) for the game to simulate.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import royal_common as R
from royal_common import B, D, E, K, P, V, X, Y, Z, PI, ss, w_bone, w_upper

H = dict(nose=0.80, brow=0.0008, lip=0.0042, chin=0.0035, cheek=0.004, jaw=-0.003, lid=20, browcol=(0.10, 0.045, 0.03))
INSET = 0.05
MATS = {
    "skin": ("L", (0.62, 0.44, 0.36), 0.0, 0.55), "eye": ("L", (0.8, 0.78, 0.74), 0.0, 0.25),
    "hair": ("L", (0.16, 0.06, 0.035), 0.0, 0.5), "shoe": ("L", (0.20, 0.12, 0.07), 0.0, 0.6),
    "gownc": ("C", (0.03, 0.07, 0.22), 0.0, 0.85), "mantlec": ("C", (0.10, 0.20, 0.16), 0.0, 0.85),
    "fur": ("C", (0.75, 0.70, 0.60), 0.0, 0.95), "veil": ("C", (0.80, 0.78, 0.72), 0.0, 0.8),
    "gold": ("M", (0.80, 0.58, 0.20), 1.0, 0.3), "gem": ("M", (0.35, 0.02, 0.04), 0.0, 0.15),
}


def specs(ec):
    return {
        "skin": R.skin_spec((0.66, 0.46, 0.37), (0.50, 0.17, 0.16), ec.y, H),
        "eye": R.eye_spec(ec, (0.16, 0.10, 0.05)),
        "hair": dict(tint=(0.20, 0.07, 0.04), tile="quilt", ts=0.014, nstr=1.0, var=0.25, rough=0.45, metal=0.0),
        "shoe": dict(tint=(0.22, 0.13, 0.075), tile="leather", ts=0.08, nstr=1.0, var=0.2, rough=0.6, metal=0.0),
        "gownc": dict(tint=(0.035, 0.075, 0.26), tile="weave", ts=0.03, nstr=0.6, var=0.25, var2=(2.5, 0.15), rough=0.8, metal=0.0,
                      bump=(7.0, 0.012, 1.0, (2.2, 2.2, 0.45)), dirt=(0.2, 0.0, 0.5), hem=0.05, mirrored=True),
        "mantlec": dict(tint=(0.10, 0.22, 0.17), tile="weave", ts=0.04, nstr=0.8, var=0.25, var2=(2.5, 0.15), rough=0.85, metal=0.0,
                        bump=(7.0, 0.012, 1.0, (2.2, 2.2, 0.45)), mirrored=True),
        "fur": dict(tint=(0.80, 0.75, 0.64), tile="quilt", ts=0.02, nstr=1.0, var=0.25, rough=0.95, metal=0.0, bump=(60.0, 0.004, 1.0)),
        "veil": dict(tint=(0.82, 0.80, 0.74), tile="weave", ts=0.02, nstr=0.5, var=0.12, rough=0.75, metal=0.0, bump=(9.0, 0.008, 1.0), mirrored=True),
        "gold": dict(tint=(0.85, 0.62, 0.22), tile="steel", ts=0.10, nstr=0.5, var=0.15, rough=0.3, metal=1.0, rust=0.0),
        "gem": dict(tint=(0.40, 0.02, 0.05), rough=0.12, metal=0.0, var=0.0),
    }


def build_hair(rig):
    """Hair drawn back under the veil, with a braid coiled over each ear."""
    b = B("hair")
    wh = w_bone("DEF-head")
    zs = [1.60 + 0.02 * i for i in range(12)]
    R.shell(b, H, "hair", zs, lambda z: D(95) - D(100) * ss(1.755, 1.80, z), 0.006, wh)
    c = R.head_pt(D(92), 1.695, H, 0.016)
    path, rad = [], []
    for k in range(34):
        a = 2 * PI * k / 14
        r = 0.040 * (1 - k / 44)
        path.append(c + V((0.004 + 0.012 * (k / 34), r * math.cos(a), r * math.sin(a))))
        rad.append(0.0125 * (1 - 0.3 * k / 34) * (1 + 0.12 * math.sin(k * 2.1)))
    g, f, isl = b.loft(K.tube_rings(path, rad, rad, 7, X), "hair", wh, closed=True)
    b.cap(g[-1], path[-1] + X * 0.006, "hair", wh, isl=isl, inside=path[-2])
    b.mirror()
    return b.finish(rig, sharp_deg=70)


def build_veil(rig):
    b = B("veil")
    zs = [1.38, 1.44, 1.50, 1.56] + [1.60 + 0.02 * i for i in range(12)]

    def off(t, z):
        return 0.013 + 0.10 * ss(1.60, 1.38, z) * ss(D(60), D(170), t)
    g, f, rows = R.shell(b, H, "veil", zs, lambda z: D(100) - D(104) * ss(1.775, 1.815, z), off, w_upper, dens=0.8)
    b.lip(f, 0.003)
    b.mirror()
    return b.finish(rig, sharp_deg=75)


def build_circlet(rig):
    b = B("circlet")
    pts = R.band(b, H, 1.792, 0.016, 0.013, 0.003, "gold")
    isl = K.new_island("gem")
    for k in (0, 3, 6, 30, 33):
        p = pts[k]
        n = V((p.x, p.y, 0)).normalized()
        P.rivet(b, p + n * 0.003, n, w_bone("DEF-head"), isl, r=0.005, h=0.004, mat="gem")
    return b.finish(rig, sharp_deg=40)


def build_girdle(rig):
    b = B("girdle")
    n = 44
    ts = [2 * PI * k / n - PI for k in range(n)]
    pn = [P.sur_pt(t, 1.035 - 0.03 * math.cos(t), -INSET + 0.004, folds=False) for t in ts]
    P.strap(b, [p for p, _ in pn], 0.022, 0.004, "gold", K.w_cloth, normals=[q for _, q in pn], closed=True)
    isl = K.new_island("gem")
    for k in range(0, n, 4):
        P.rivet(b, pn[k][0] + pn[k][1] * 0.004, pn[k][1], K.w_cloth, isl, r=0.006, h=0.004, mat="gem")
    path = [P.sur_pt(0.03, z, -INSET + 0.012)[0] for z in (1.0, 0.92, 0.82, 0.72, 0.62)]
    P.strap(b, path, 0.02, 0.004, "gold", K.w_cloth, normals=[V((0, -1, 0))] * 5)
    return b.finish(rig, sharp_deg=40)


def main():
    want = [(0.03, .34, .30, .36, 0), (0.33, .27, .22, .26, 0), (0.60, .215, .165, .19, 0), (0.80, .185, .14, .155, 0),
            (0.95, .172, .125, .14, 0), (1.04, .16, .118, .125, 0), (1.115, .135, .105, .10, 0), (1.20, .14, .115, .105, .004),
            (1.30, .158, .135, .12, .012), (1.40, .165, .13, .125, .02), (1.47, .168, .12, .115, .028)]
    P.SUR = [(z, hw + INSET, yf + INSET, yb + INSET, cy) for z, hw, yf, yb, cy in want]
    P.SPLIT_Z = 0.0
    P.SKIRT_ZS = P.SKIRT_ZS + R.SKIRT_EXTRA
    P.ARM = [(x, ry - .024, rz - .022) for x, ry, rz in P.ARM]
    P.LEG = [(z, rx * 0.8, cy, ry * 0.8) for z, rx, cy, ry in P.LEG]
    rig = E.setup(MATS)
    R.add_cloth_bones(rig)
    head, ec = R.build_head(rig, H)
    objs = [R.gown(rig, "body", "gownc", INSET, 0.03), head, build_hair(rig), build_veil(rig), build_circlet(rig), build_girdle(rig),
            R.mantle(rig, "mantle", "mantlec", "fur", 0.80, 0.08, clasp="gold"), R.shoes(rig, "shoe")]
    R.finish("princess", rig, objs, MATS, specs(ec))


main()
