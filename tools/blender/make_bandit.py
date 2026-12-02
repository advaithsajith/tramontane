"""Build the bandit: a hooded outlaw of about 1290 on the library rig, with the knight's fifteen clips.

blender -b --factory-startup --python tools/blender/make_bandit.py [-- --no-bake] [--out=path.glb] [--size=2048]
Output: game/assets/characters/bandit.glb. Two texture sets: cloth, and leather with skin and metal fittings.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import enemy_common as E
from enemy_common import B, D, K, P, V, X, Y, Z, ring, ss, w_leg, w_upper

MATS = {
    "quilt_g": ("C", (0.42, 0.36, 0.27), 0.0, 0.92), "hose": ("C", (0.20, 0.19, 0.17), 0.0, 0.9),
    "cloak": ("C", (0.16, 0.24, 0.22), 0.0, 0.9), "hoodc": ("C", (0.22, 0.17, 0.12), 0.0, 0.9),
    "wrap": ("C", (0.40, 0.36, 0.30), 0.0, 0.9), "dark": ("C", (0.004, 0.004, 0.004), 0.0, 1.0),
    "skin": ("L", (0.45, 0.30, 0.22), 0.0, 0.6), "leather_thick": ("L", (0.15, 0.085, 0.045), 0.0, 0.6),
    "leather_boot": ("L", (0.10, 0.06, 0.035), 0.0, 0.65), "leather_belt": ("L", (0.13, 0.07, 0.04), 0.0, 0.55),
    "leather_scab": ("L", (0.07, 0.04, 0.028), 0.0, 0.55), "grip": ("L", (0.09, 0.05, 0.03), 0.0, 0.65),
    "brass": ("L", (0.45, 0.32, 0.13), 1.0, 0.45), "steel": ("L", (0.30, 0.31, 0.32), 1.0, 0.45),
}
SPECS = {
    "quilt_g": dict(tint=(0.30, 0.245, 0.17), tile="quilt", ts=0.16, nstr=1.0, var=0.28, var2=(2.5, 0.15), rough=0.92, metal=0.0,
                    dirt=(0.95, 0.70, 0.5), mirrored=True),
    "hose": dict(tint=(0.23, 0.21, 0.185), tile="weave", ts=0.04, nstr=0.8, var=0.25, rough=0.92, metal=0.0, dirt=(0.45, 0.15, 0.7),
                 bump=(9.0, 0.006, 0.8, (2.0, 2.0, 0.5))),
    "cloak": dict(tint=(0.14, 0.25, 0.23), tile="weave", ts=0.06, nstr=1.0, var=0.32, var2=(3.0, 0.2), rough=0.92, metal=0.0, chips=True,
                  bump=(7.0, 0.012, 1.0, (2.2, 2.2, 0.5)), mirrored=True),
    "hoodc": dict(tint=(0.15, 0.115, 0.08), tile="weave", ts=0.06, nstr=1.0, var=0.3, rough=0.92, metal=0.0,
                  bump=(8.0, 0.010, 1.0), mirrored=True),
    "wrap": dict(tint=(0.24, 0.21, 0.17), tile="weave", ts=0.035, nstr=1.0, var=0.3, rough=0.9, metal=0.0, bump=(40.0, 0.004, 1.0, (1.0, 1.0, 6.0))),
    "skin": dict(tint=(0.52, 0.34, 0.25), tile="leather", ts=0.05, nstr=0.3, var=0.15, rough=0.6, metal=0.0, dirt=(1.6, 1.3, 0.25)),
}


def build_body(rig):
    b = B("body")
    rings = P.torso_rings(0.0, 0.72)
    for j, p in enumerate(rings[-1]):
        p.z += 0.006 * math.sin(j * 0.5)
    g, f, _ = b.loft(rings, "quilt_g", E.w_tunic)
    b.lip(f, 0.008, only=lambda p: p.z < 0.74)
    cr = [K.hring(z, r, r * 1.05, r * 1.1, 12, cy=0.004, p=2.0) for z, r in ((1.495, .09), (1.53, .072), (1.60, .066))]
    b.loft(cr, "wrap", w_upper, dens=0.6)
    xs = [0.15, 0.20, 0.26, 0.33, 0.39, 0.425, 0.447, 0.466, 0.485, 0.507, 0.54, 0.60, 0.66, 0.71, 0.742]
    g, f, _ = b.loft([P.arm_ring(x, 16) for x in xs], "quilt_g", w_upper, closed=True)
    b.lip(f, 0.005, only=lambda p: p.x > 0.73)
    zs = [1.0, 0.93, 0.85, 0.75, 0.65, 0.60, 0.572, 0.552, 0.532, 0.512, 0.49, 0.46, 0.40, 0.33, 0.26, 0.19, 0.12]
    b.loft([P.leg_ring(z, 14) for z in zs], "hose", w_leg, closed=True)
    E.hand(b, rig, "wrap", "skin")
    b.mirror()
    return b.finish(rig)


def build_hood(rig):
    b = B("hood")
    E.hood(b, "hoodc")
    b.mirror()
    E.face_patch(b, "wrap", "dark", 1.705, r=0.90, bulge=0.05)      # spans both sides, so it is added after mirroring
    return b.finish(rig, sharp_deg=75)


def build_cloak(rig):
    b = B("cloak")
    n = 28
    rows = []
    for s in (0.0, 0.15, 0.32, 0.5, 0.68, 0.85, 1.0, 1.12, 1.22):
        row = []
        for j in range(n + 1):
            t = math.pi * j / n
            p = P.mantle_pt(t, min(s, 1.0), 0.012)
            if s > 1.0:
                p.z -= (s - 1.0) * 0.55 * (0.4 + 0.6 * abs(math.cos(t)))
                p.y += (s - 1.0) * 0.10 * math.cos(t) * -1
            rip = 1.0 + 0.03 * ss(0.4, 1.0, s) * math.cos(11 * t)
            p.x *= rip
            if j == 0 or j == n:
                p.x = 0.0
            if s > 1.15:
                p.z += 0.012 * math.sin(j * 1.3)
            row.append(p)
        rows.append(row)
    g, f, _ = b.loft(rows, "cloak", w_upper, inside=V((0.05, 0.02, 1.35)))
    b.lip(f, 0.005, only=lambda p: p.z < 1.50)
    b.mirror()
    return b.finish(rig, sharp_deg=75)


def build_belt(rig):
    b = B("belt")
    E.strap_loop(b, 1.115, 0.003, 0.040, 0.005, "leather_belt", E.w_tunic)
    pf, nf = P.sur_pt(0.0, 1.115, 0.010, folds=False)
    side = Z.cross(nf).normalized()
    loop = [pf + side * (0.024 * K.sp(math.cos(2 * math.pi * k / 12), 0.55)) + Z * (0.027 * K.sp(math.sin(2 * math.pi * k / 12), 0.55)) for k in range(12)]
    b.loft(K.tube_rings(loop, .0034, .0030, 6, nf, closed=True), "brass", E.w_tunic, closed=True, loop=True)
    return b.finish(rig, sharp_deg=45)


def build_boots(rig):
    b = B("boots")
    rings = P.boot_rings(14)[2:]
    g, f, isl = b.loft(rings, "leather_boot", w_leg, closed=True)
    b.cap(g[-1], V((P.LEGX, -0.243, 0.024)), "leather_boot", w_leg, isl=isl, inside=V((P.LEGX, -0.15, 0.03)))
    b.lip(f, 0.006, only=lambda p: p.z > 0.17)
    P.strap(b, ring(V((P.LEGX, 0.040, 0.132)), X, -Y, .0475, .0545, 14), 0.014, 0.0035, "leather_belt", w_leg, axis_a=Z, closed=True)
    b.mirror()
    return b.finish(rig)


def build_bracers(rig):
    b = B("bracers")
    g, f, _ = b.loft([P.arm_ring(x, 16, 0.006) for x in (0.53, 0.58, 0.64, 0.69, 0.725)], "leather_thick", w_upper, closed=True)
    b.lip(f, 0.004)
    for x in (0.56, 0.69):
        P.strap(b, P.arm_ring(x, 14, 0.008), 0.012, 0.003, "leather_belt", w_upper, axis_a=X, closed=True)
    b.mirror()
    return b.finish(rig)


def main():
    # a leaner man than the knight: his padded coat is the outer layer, with only shallow folds in its skirt
    P.SUR = [(z, hw - .016, yf - .016, yb - .016, cy) for z, hw, yf, yb, cy in P.SUR]
    P.SPLIT_Z = 0.0
    P.fold_amp = lambda z: 0.02 * ss(1.09, 0.80, z)
    P.ARM = [(x, ry - .008, rz - .007) for x, ry, rz in P.ARM]
    rig = E.setup(MATS)
    objs = [f(rig) for f in (build_body, build_hood, build_cloak, build_belt, build_boots, build_bracers, P.build_pouch, P.build_dagger)]
    E.finish("bandit", rig, objs, MATS, SPECS)


main()
