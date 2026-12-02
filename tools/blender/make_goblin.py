"""Build the goblin: a hunched, wiry marsh raider on the library rig, with the knight's fifteen clips.

blender -b --factory-startup --python tools/blender/make_goblin.py [-- --no-bake] [--out=path.glb] [--size=2048]
Output: game/assets/characters/goblin.glb. Two texture sets: rags and rope; hide, skin and bone.
The skeleton is the library's, so limb lengths are human; the goblin read comes from the oversized hooded
head and mask, big ears and hands, thin knobbly limbs, a humped back and clawed feet. The game scales it to 0.72.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import enemy_common as E
from enemy_common import B, D, K, P, V, X, Y, Z, ring, ss, w_bone, w_leg, w_upper

MATS = {
    "rag": ("C", (0.20, 0.19, 0.11), 0.0, 0.92), "hoodc": ("C", (0.13, 0.15, 0.09), 0.0, 0.92),
    "rope": ("C", (0.42, 0.34, 0.20), 0.0, 0.9), "dark": ("C", (0.004, 0.004, 0.004), 0.0, 1.0),
    "hide": ("L", (0.22, 0.15, 0.09), 0.0, 0.75), "gskin": ("L", (0.21, 0.25, 0.12), 0.0, 0.6),
    "bone": ("L", (0.62, 0.56, 0.42), 0.0, 0.6), "leather_thick": ("L", (0.15, 0.085, 0.045), 0.0, 0.6),
    "leather_belt": ("L", (0.13, 0.07, 0.04), 0.0, 0.55), "brass": ("L", (0.45, 0.32, 0.13), 1.0, 0.45),
}
SPECS = {
    "rag": dict(tint=(0.26, 0.24, 0.13), tile="weave", ts=0.045, nstr=1.0, var=0.35, var2=(3.0, 0.2), rough=0.93, metal=0.0, chips=True,
                bump=(40.0, 0.005, 1.0, (1.0, 1.0, 6.0)), dirt=(0.5, 0.1, 0.7)),
    "hoodc": dict(tint=(0.15, 0.17, 0.095), tile="weave", ts=0.07, nstr=1.0, var=0.35, var2=(3.0, 0.2), rough=0.93, metal=0.0,
                  bump=(8.0, 0.012, 1.0), mirrored=True),
    "rope": dict(tint=(0.48, 0.38, 0.22), tile="wrap", ts=0.03, nstr=1.0, var=0.2, rough=0.9, metal=0.0),
    "hide": dict(tint=(0.27, 0.18, 0.10), tile="leather", ts=0.16, nstr=1.2, var=0.35, var2=(2.5, 0.2), rough=0.8, metal=0.0,
                 bump=(14.0, 0.006, 1.0), dirt=(1.05, 0.75, 0.5), wear=(0.5, (0.45, 0.33, 0.2)), mirrored=True),
    "gskin": dict(tint=(0.25, 0.30, 0.13), tile="leather", ts=0.08, nstr=1.0, var=0.3, var2=(4.0, 0.2), rough=0.58, metal=0.0,
                  bump=(45.0, 0.002, 0.8), dirt=(0.35, 0.0, 0.8)),
    "bone": dict(tint=(0.70, 0.63, 0.47), tile="steel", ts=0.2, nstr=1.0, var=0.3, rough=0.6, metal=0.0, bump=(30.0, 0.002, 0.8), chips=True),
}
HM, DROP, FWD = 1.32, 0.045, 0.05        # hood scale, and how far the head hangs low and forward


def build_body(rig):
    b = B("body")
    # hide jerkin over a humped back, ragged at the hem
    rings = P.torso_rings(0.02, 0.79)
    for rg in rings:
        for p in rg:
            if p.y > 0.03:
                p.y += 0.06 * math.exp(-((p.z - 1.40) / 0.11) ** 2) * ss(0.03, 0.10, p.y)
    for j, p in enumerate(rings[-1]):
        p.z += 0.03 * math.sin(j * 0.9) * math.sin(j * 0.37 + 1) - 0.01
    g, f, _ = b.loft(rings, "hide", E.w_tunic)
    b.lip(f, 0.006, only=lambda p: p.z < 0.86)
    # thin arms and legs with knobbly joints
    xs = [0.14, 0.20, 0.26, 0.33, 0.39, 0.425, 0.447, 0.466, 0.485, 0.507, 0.54, 0.60, 0.66, 0.71, 0.742]
    b.loft([P.arm_ring(x, 12) for x in xs], "gskin", w_upper, closed=True)
    zs = [1.0, 0.93, 0.85, 0.75, 0.65, 0.60, 0.572, 0.552, 0.532, 0.512, 0.49, 0.46, 0.40, 0.33, 0.26, 0.19, 0.14, 0.10]
    b.loft([P.leg_ring(z, 12) for z in zs], "gskin", w_leg, closed=True)
    # rag wrappings on forearms and shins
    E.limb_wrap(b, [P.arm_ring(x, 12, 0.005 + 0.002 * (i % 2)) for i, x in enumerate((0.55, 0.59, 0.63, 0.67, 0.71, 0.735))], "rag", w_upper)
    E.limb_wrap(b, [P.leg_ring(z, 12, 0.005 + 0.003 * (i % 2)) for i, z in enumerate((0.44, 0.39, 0.33, 0.27, 0.21, 0.16))], "rag", w_leg)
    # big long-fingered hands ending in claws
    E.hand(b, rig, "gskin", "gskin", scale=1.38, taper=0.12, tip=0.35)
    # broad bare feet with three claws
    foot = P.boot_rings(12)[3:]
    for rg in foot[3:]:
        for p in rg:
            p.x = P.LEGX + (p.x - P.LEGX) * 1.25
    g, f, isl = b.loft(foot, "gskin", w_leg, closed=True)
    b.cap(g[-1], V((P.LEGX, -0.235, 0.022)), "gskin", w_leg, isl=isl, inside=V((P.LEGX, -0.15, 0.03)))
    for dx in (-0.028, 0.0, 0.028):
        c = V((P.LEGX + dx, -0.212 + abs(dx) * 0.5, 0.024))
        g, f, isl = b.loft([ring(c, X, Z, .010, .009, 6), ring(c + V((dx * 0.2, -0.025, -0.004)), X, Z, .006, .005, 6)], "bone", w_bone("DEF-toe.L"), closed=True)
        b.cap(g[-1], c + V((dx * 0.3, -0.05, -0.016)), "bone", w_bone("DEF-toe.L"), isl=isl, inside=c)
    b.mirror()
    return b.finish(rig)


def build_hood(rig):
    b = B("hood")
    E.hood(b, "hoodc", m=HM, drop=DROP, fwd=FWD, face_cols=6)
    b.mirror()
    return b.finish(rig, sharp_deg=75)


def build_mask(rig):
    """A mask of bone plates filling the hood's opening, with two slanting eye holes and a ragged lower edge."""
    b = B("mask")
    w = w_bone("DEF-head")
    rows = E.face_patch(b, "bone", "bone", 1.70, m=HM, drop=DROP, fwd=FWD, r=0.95, z0=1.56, z1=1.80, bulge=0.10, nu=12, nv=8)
    cz = 1.70 - DROP
    for sgn in (-1, 1):
        eye = []
        for k in range(8):
            a = 2 * math.pi * k / 8
            u, v = 0.055 * math.cos(a), 0.022 * math.sin(a)
            x = sgn * (0.062 + u)
            eye.append(V((x, -FWD - .136 * HM * 1.065 * math.cos(math.asin(min(0.99, abs(x) / (.118 * HM * 1.06)))) , cz + 0.045 + v + 0.35 * u)))
        cen = sum(eye, V()) / 8
        b.cap([b.vert(p, w) for p in eye], cen + V((0, 0.004, 0)), "dark", w, inside=cen + V((0, 0.2, 0)))
    # a row of teeth along the mask's lower edge
    for j, p in enumerate(rows[0][1:-1]):
        tip = p + V((0, -0.004, -0.03 - 0.012 * (j % 2)))
        r0 = ring(p + V((0, -0.002, 0.004)), X, Y, .009, .005, 5)
        g, f, isl = b.loft([r0, [q.lerp(tip, 0.6) for q in r0]], "bone", w, closed=True)
        b.cap(g[-1], tip, "bone", w, isl=isl, inside=p)
    return b.finish(rig, sharp_deg=40)


def build_ears(rig):
    """Large ragged ears poking out through the sides of the hood."""
    b = B("ears")
    w = w_bone("DEF-head")
    cz = 1.70 - DROP
    base = V((0.118 * HM, 0.01 - FWD, cz + 0.02))
    tip = base + V((0.20, 0.07, 0.11))
    rows = []
    for s in (0.0, 0.3, 0.6, 0.85, 1.0):
        c = base.lerp(tip, s) + V((0, 0, -0.02 * math.sin(math.pi * s)))
        hw = 0.065 * (1 - s) ** 0.8 + 0.004
        rows.append([c + V((0, -0.012 * (1 - s), hw)), c + V((0.004, 0.014 * (1 - s), 0.25 * hw)), c + V((0, -0.006, -hw * (0.8 + 0.3 * math.sin(s * 9))))])
    g, f, _ = b.loft(rows, "gskin", w, inside=base + V((0.1, 0.2, 0)))
    b.lip(f, 0.004)
    b.mirror()
    return b.finish(rig, sharp_deg=60)


def build_belt(rig):
    """Rope belt hung with finger-bone trophies."""
    b = B("belt")
    n = 40
    path = [P.sur_pt(2 * math.pi * k / n - math.pi, 1.10 + 0.012 * math.sin(k * 0.5), -0.014, folds=False)[0] for k in range(n)]
    b.loft(K.tube_rings(path, .010, .010, 6, Z, closed=True), "rope", E.w_tunic, closed=True, loop=True)
    wh = w_bone("DEF-hips")
    for tdeg, ln in ((28, .09), (40, .12), (52, .08), (-150, .10), (140, .11)):
        p, nrm = P.sur_pt(D(tdeg), 1.085, -0.004, folds=False)
        pts = [p, p - Z * ln * 0.5 + nrm * 0.004, p - Z * ln]
        g, f, isl = b.loft(K.tube_rings(pts, [.007, .0045, .0075], [.006, .004, .0065], 6, nrm), "bone", wh, closed=True)
        b.cap(g[0], p + Z * 0.004, "bone", wh, isl=isl, inside=pts[1])
        b.cap(g[-1], pts[-1] - Z * 0.004, "bone", wh, isl=isl, inside=pts[1])
    return b.finish(rig, sharp_deg=50)


def main():
    P.SUR = [(z, hw - .012, yf - .012, yb - .012, cy) for z, hw, yf, yb, cy in P.SUR]
    P.SPLIT_Z = 0.0
    P.fold_amp = lambda z: 0.03 * ss(1.05, 0.80, z)
    knob = lambda x: 1.0 + 0.30 * math.exp(-((x - 0.466) / 0.03) ** 2)
    P.ARM = [(x, (ry - .026 + 0.004 * (x < 0.3)) * knob(x), (rz - .024) * knob(x)) for x, ry, rz in P.ARM]
    kn = lambda z: 1.0 + 0.30 * math.exp(-((z - 0.532) / 0.035) ** 2)
    P.LEG = [(z, rx * 0.66 * kn(z), cy, ry * 0.66 * kn(z)) for z, rx, cy, ry in P.LEG]
    rig = E.setup(MATS)
    objs = [f(rig) for f in (build_body, build_hood, build_mask, build_ears, build_belt, P.build_pouch)]
    E.finish("goblin", rig, objs, MATS, SPECS)


main()
