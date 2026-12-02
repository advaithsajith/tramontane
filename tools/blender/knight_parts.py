"""The knight's parts, built from nothing on the library rig's rest pose (a T-pose).
Each function returns a finished mesh object skinned to the rig. See knight_lib for the toolkit.
"""
import math

from mathutils import Vector as V

import knight_lib as K
from knight_lib import B, hring, lerp, ring, spline, ss, tube_rings, w_bone, w_cloth, w_leg, w_upper

X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
PI = math.pi
D = math.radians

# ------------------------------------------------------------------ shared body measurements
# surcoat surface, the outermost torso layer:  z, half width, front depth, back depth, centre y
SUR = [(0.33, .285, .190, .200, 0.0), (0.45, .268, .180, .190, 0.0), (0.60, .248, .168, .178, 0.0),
       (0.80, .220, .156, .168, 0.0), (0.95, .210, .158, .167, 0.0), (1.04, .194, .154, .150, 0.0),
       (1.115, .180, .142, .132, 0.0), (1.20, .192, .158, .142, 0.004), (1.30, .222, .182, .166, 0.012),
       (1.40, .226, .180, .166, 0.022), (1.47, .230, .160, .152, 0.03)]
HEM_Z = 0.33
SPLIT_Z = 0.93
MAIL_HEM_Z = 0.512
# every skirt layer uses these same row heights, so the layers bend alike at hip and knee
SKIRT_ZS = [0.895, 0.86, 0.825, 0.79, 0.755, 0.72, 0.685, 0.65, 0.615, 0.58, 0.545, 0.512, 0.48, 0.45, 0.42, 0.39,
            0.365, 0.345, 0.33]
NSEG = 56           # columns per half ring on cloth layers
C1, C2 = 20, 43     # armhole columns
# leg: z, half width, centre y, half depth  (centre x is 0.089)
LEG = [(0.08, .039, .036, .046), (0.12, .039, .040, .046), (0.19, .041, .046, .048), (0.26, .046, .050, .056),
       (0.33, .054, .052, .066), (0.40, .060, .045, .068), (0.47, .058, .018, .066), (0.505, .060, .004, .068),
       (0.532, .063, -.002, .069), (0.555, .064, -.006, .069), (0.585, .067, -.012, .070), (0.65, .074, -.022, .074),
       (0.75, .082, -.022, .082), (0.85, .088, -.012, .092), (0.93, .090, 0.0, .100), (1.00, .088, 0.0, .095)]
LEGX = 0.089
ARM_Y, ARM_Z = 0.067, 1.441
# arm: x, half depth (y), half height (z)
ARM = [(0.15, .066, .060), (0.20, .070, .062), (0.26, .070, .062), (0.33, .066, .060), (0.40, .060, .056),
       (0.445, .057, .053), (0.466, .057, .052), (0.49, .057, .053), (0.54, .058, .056), (0.60, .054, .052),
       (0.66, .048, .046), (0.71, .043, .041), (0.748, .040, .037)]


def fold_amp(z):
    """Depth of the pleats as a fraction of the radius: gathered hard under the belt, deepening to the hem,
    with a little blousing above the belt."""
    below = ss(1.10, 1.07, z) * (0.035 + 0.075 * ss(1.0, 0.38, z))
    above = 0.022 * ss(1.13, 1.16, z) * ss(1.34, 1.20, z)
    return below + above


def fold_fn(z, scale=1.0):
    """Seven pleats per half: broad rounded ridges with sharp valleys, uneven in width and wandering a
    little with height. Flat-sloped at the centre lines so mirrored halves meet cleanly."""
    a = fold_amp(z) * scale
    sway = 0.03 * math.sin(7.0 * z)

    def f(t):
        tt = t + 0.035 * math.sin(5 * t) + sway * math.sin(t) * math.sin(3 * t)
        g = 2.0 * abs(math.cos(7 * tt)) ** 0.7 - 1.0
        return a * ((0.8 + 0.2 * math.cos(3 * t)) * 0.8 * g + 0.2 * math.cos(22 * t))
    return f


def split_gap(z):
    return 0.0 if z > SPLIT_Z - 1e-6 else 0.004 + 0.022 * ss(SPLIT_Z, 0.40, z)


def sur_pt(t, z, off=0.0, folds=True):
    """Point on the surcoat surface. t is the signed angle from the front (positive to the character's left)."""
    hw, yf, yb, cy = spline(SUR, z)
    a = abs(t)
    c, s_ = math.cos(a), math.sin(a)
    ry = yf if c > 0 else yb
    k = 1.0 + (fold_fn(z)(a) if folds else 0.0)
    x = hw * K.sp(s_, 2 / 2.3) * k
    y = cy - ry * K.sp(c, 2 / 2.3) * k
    n = V((s_ / hw, -c / ry, 0)).normalized()
    p = V((x, y, z)) + n * off
    if t < 0:
        p.x = -p.x
        n.x = -n.x
    return p, n


def arm_theta(row, n=NSEG):
    """Column angles for a torso row; columns C1..C2 are squeezed onto the armhole edge angles t1..t2."""
    t1, t2 = row
    out = []
    for j in range(n + 1):
        if j <= C1:
            a = t1 * j / C1
        elif j <= C2:
            a = t1 + (t2 - t1) * (j - C1) / (C2 - C1)
        else:
            a = t2 + (180 - t2) * (j - C2) / (n - C2)
        out.append(D(a))
    return out


# rows of the upper torso from the neck down to below the armhole: (kind or z, (t1, t2))
TOP_ROWS = [("N", (63, 135)), ("S", (66, 144)), (1.44, (64, 147)), (1.41, (64, 147)), (1.375, (66, 145)),
            (1.34, (69, 141)), (1.30, (76, 134)), (1.26, (88, 122)), (1.22, (63, 135))]


def zS(t):
    return 0.046 * math.sin(t) ** 2 + 0.012 * (1 - math.cos(t)) / 2


def zN(t):
    return 0.045 * math.sin(t) ** 2 + 0.025 * (1 - math.cos(t)) / 2


def torso_rings(inset, z_bottom, fold_scale=1.0, overlap=0.0):
    """Half rings of a torso layer from the neck down to z_bottom, inset inward from the surcoat surface."""
    rings = []
    for kind, tt in TOP_ROWS:
        th = arm_theta(tt)
        if kind == "N":
            rings.append(hring(1.50 - inset, .100 - inset, .100 - inset, .100 - inset, NSEG, cy=.012, zf=zN, th=th))
        elif kind == "S":
            rings.append(hring(1.462 - inset, .234 - inset, .156 - inset, .152 - inset, NSEG, cy=.03, zf=zS, th=th))
        else:
            hw, yf, yb, cy = spline(SUR, kind)
            rings.append(hring(kind, hw - inset, yf - inset, yb - inset, NSEG, cy=cy, th=th, fold=fold_fn(kind, fold_scale)))
    zs = [1.18, 1.15, 1.128, 1.10, 1.075, 1.04, 1.0, 0.965, SPLIT_Z] + SKIRT_ZS
    for z in zs:
        if z < z_bottom - 1e-6:
            continue
        hw, yf, yb, cy = spline(SUR, z)
        wav = 0.0
        rings.append(hring(z + wav, hw - inset, yf - inset, yb - inset, NSEG, cy=cy, fold=fold_fn(z, fold_scale), gap=split_gap(z) if not overlap else -overlap * ss(SPLIT_Z, SPLIT_Z - 0.10, z)))
    return rings


def leg_c(z):
    rx, cy, ry = spline(LEG, z)
    return V((LEGX, cy, z)), rx, ry


def leg_ring(z, n, off=0.0):
    c, rx, ry = leg_c(z)
    return ring(c, X, Y, rx + off, ry + off, n)


def leg_pt(t, z, off=0.0):
    """Point on the leg surface; t is the angle from the front, positive toward the outside of the left leg."""
    c, rx, ry = leg_c(z)
    n = V((math.sin(t) / (rx + off + 1e-9), -math.cos(t) / (ry + off + 1e-9), 0)).normalized()
    return c + V(((rx + off) * math.sin(t), -(ry + off) * math.cos(t), 0)), n


def arm_ring(x, n, off=0.0):
    ry, rz = spline(ARM, x)
    droop = -0.006 * math.sin(clamp01((x - 0.2) / 0.55) * PI)
    return ring(V((x, ARM_Y, ARM_Z + droop)), Y, Z, ry + off, rz + off, n)


def clamp01(v):
    return max(0.0, min(1.0, v))


def strap_rings(path, width, thick, normals=None, axis_a=None, closed=False, sink=0.0):
    """Open 4-point sections of a flat strap lying on a surface: base edge, top edge, top edge, base edge."""
    m = len(path)
    out = []
    for i in range(m):
        if closed:
            T = (path[(i + 1) % m] - path[i - 1]).normalized()
        else:
            T = (path[min(i + 1, m - 1)] - path[max(i - 1, 0)]).normalized()
        if normals is not None:
            Bn = normals[i] - T * normals[i].dot(T)
            Bn.normalize()
            A = Bn.cross(T).normalized()
        else:
            A = axis_a - T * axis_a.dot(T)
            A.normalize()
            Bn = T.cross(A).normalized()
        h = width / 2
        p = path[i]
        out.append([p + A * h - Bn * sink, p + A * (h * 0.86) + Bn * thick, p - A * (h * 0.86) + Bn * thick, p - A * h - Bn * sink])
    return out


def strap(b, path, width, thick, mat, w, normals=None, axis_a=None, closed=False, sink=0.0, isl=None, dens=1.0):
    rg = strap_rings(path, width, thick, normals, axis_a, closed, sink)
    g, f, isl = b.loft(rg, mat, w, loop=closed, isl=isl, dens=dens)
    return g, f, isl


def rivet(b, p, n, w, isl, r=0.0045, h=0.0028, mat="steel"):
    U = n.orthogonal().normalized()
    Vv = n.cross(U)
    r0 = ring(p - n * 0.0006, U, Vv, r, r, 6)
    r1 = ring(p + n * (h * 0.7), U, Vv, r * 0.62, r * 0.62, 6)
    g, f, isl = b.loft([r0, r1], mat, w, closed=True, isl=isl, inside=p - n * 0.01)
    b.cap(g[1], p + n * h, mat, w, isl=isl, inside=p - n * 0.01)
    return isl


# ------------------------------------------------------------------ body

def finger_w(S, names, pts, base="DEF-hand"):
    """Weights along a finger: hand, then three phalanges, blended over a few millimetres at each knuckle."""
    lens = [0.0]
    for i in range(1, len(pts)):
        lens.append(lens[-1] + (pts[i] - pts[i - 1]).length)
    dirs = [(pts[i + 1] - pts[i]).normalized() for i in range(len(pts) - 1)]

    def f(p):
        best, bs = 1e9, 0.0
        for i in range(len(pts) - 1):
            t = (p - pts[i]).dot(dirs[i])
            L = lens[i + 1] - lens[i]
            if i == 0 and t < 0:
                tt = t
            elif i == len(pts) - 2 and t > L:
                tt = t
            else:
                tt = max(0.0, min(L, t))
            q = pts[i] + dirs[i] * tt
            d = (p - q).length
            if d < best:
                best, bs = d, lens[i] + tt
        a0 = ss(-0.010, 0.006, bs)
        a1 = ss(lens[1] - 0.006, lens[1] + 0.006, bs)
        a2 = ss(lens[2] - 0.005, lens[2] + 0.005, bs)
        return {base + S: 1 - a0, names[0] + S: a0 * (1 - a1), names[1] + S: a0 * a1 * (1 - a2), names[2] + S: a0 * a1 * a2}
    return f


def build_body(rig):
    b = B("body")
    bone = lambda n: rig.data.bones[n].head_local.copy()
    tail = lambda n: rig.data.bones[n].tail_local.copy()

    # hauberk: torso and skirt to the knee, worn under the surcoat
    rings = torso_rings(0.014, MAIL_HEM_Z)
    cut = next(i for i, rg in enumerate(rings) if rg[0].z < 1.0 + 1e-6 and i > 8)
    b.loft(rings[:cut + 1], "mail", w_cloth, dens=0.4)
    g, f, _ = b.loft(rings[cut:], "mail", w_cloth, dens=0.8)
    b.lip(f, 0.004, only=lambda p: p.z < MAIL_HEM_Z + 0.03 or (p.z < SPLIT_Z and abs(p.x) < 0.04))
    # gambeson hem showing below the mail
    gr = []
    for z in (0.545, 0.512, 0.48, 0.45):
        hw, yf, yb, cy = spline(SUR, z)
        gr.append(hring(z, hw - .026, yf - .026, yb - .026, NSEG, cy=cy, fold=fold_fn(z), gap=split_gap(z) + 0.003))
    g, f, _ = b.loft(gr, "gambeson", w_cloth)
    b.lip(f, 0.008, only=lambda p: p.z < 0.455)
    # gambeson collar, capped so first person never looks down into a hollow body
    cr = [hring(z, r, r * 1.05, r * 1.1, 12, cy=0.004 - (z - 1.5) * 0.08, p=2.0)
          for z, r in ((1.495, .084), (1.52, .073), (1.548, .069))]
    g, f, isl = b.loft(cr, "gambeson", w_upper, dens=0.6)
    b.cap(g[-1], V((0.0, 0.0, 1.556)), "gambeson", w_upper, isl=isl, inside=V((0, 0, 1.4)), wrap=False)

    # mail sleeve to the wrist; the forearm is on screen in first person, so it gets more texels
    xs = [0.15, 0.20, 0.26, 0.33, 0.39, 0.425, 0.447, 0.466, 0.485, 0.507, 0.54, 0.60, 0.66, 0.71, 0.748]
    b.loft([arm_ring(x, 20) for x in xs[:8]], "mail", w_upper, closed=True)
    g, f, _ = b.loft([arm_ring(x, 20) for x in xs[7:]], "mail", w_upper, closed=True, dens=1.5)
    b.lip(f, 0.004, only=lambda p: p.x > 0.74)

    # mail chausses
    zs = [1.0, 0.93, 0.85, 0.75, 0.65, 0.60, 0.572, 0.552, 0.532, 0.512, 0.49, 0.46, 0.40, 0.33, 0.26, 0.19, 0.12, 0.08]
    b.loft([leg_ring(z, 16) for z in zs[:5]], "mail", w_leg, closed=True, dens=0.5)     # thigh, under the skirts
    b.loft([leg_ring(z, 16) for z in zs[4:]], "mail", w_leg, closed=True)

    # hand in a heavy leather glove: palm, four fingers with swollen knuckles, and thumb
    S = ".L"
    HD = 2.2
    palm = [(0.728, .068, .034, .027), (0.75, .068, .039, .0265), (0.78, .069, .046, .024), (0.81, .070, .052, .0215),
            (0.84, .071, .0545, .0195), (0.866, .071, .053, .016)]
    pr = [ring(V((x, cy, 1.437)), Y, Z, ry, rz, 14, p=3.2) for x, cy, ry, rz in palm]
    g, f, isl = b.loft(pr, "glove", w_upper, closed=True, dens=HD)
    b.cap(g[-1], V((0.873, .071, 1.437)), "glove", w_upper, isl=isl, inside=V((0.8, .07, 1.437)))

    def digit(names, r, axis, back, taper):
        pts = [bone(names[0] + S), bone(names[1] + S), bone(names[2] + S), tail(names[2] + S)]
        d0 = (pts[1] - pts[0]).normalized()
        path, rad = [pts[0] - d0 * back], [r * 1.08]
        for i in range(3):
            for t_, k in ((0.10, 1.07), (0.32, 0.97), (0.62, 0.95), (0.90, 1.06)):
                path.append(pts[i].lerp(pts[i + 1], t_))
                rad.append(r * k * (1 - taper * i))
        tip = (pts[3] - pts[2]).normalized()
        path.append(pts[3] + tip * 0.001)
        rad.append(r * 0.82 * (1 - taper * 2))
        w = finger_w(S, names, pts)
        tr = tube_rings(path, rad, [x * 0.90 for x in rad], 8, axis, p=2.5)
        g, f, isl = b.loft(tr, "glove", w, closed=True, dens=HD)
        b.cap(g[-1], path[-1] + tip * 0.005, "glove", w, isl=isl, inside=path[-2])

    for nm, r in (("index", .0118), ("middle", .0122), ("ring", .0116), ("pinky", .0104)):
        digit(["DEF-f_%s.0%d" % (nm, i) for i in (1, 2, 3)], r, Y, 0.016, 0.05)
    digit(["DEF-thumb.0%d" % i for i in (1, 2, 3)], .0142, Z, 0.018, 0.08)

    b.mirror()
    return b.finish(rig)


# ------------------------------------------------------------------ surcoat

def build_surcoat(rig):
    b = B("surcoat")
    rings = torso_rings(0.0, HEM_Z)
    # a worn, uneven hem
    for j, p in enumerate(rings[-1]):
        p.z += 0.007 * math.sin(j * 0.37) + 0.005 * math.sin(j * 1.31 + 1.0) - 0.004
    for j, p in enumerate(rings[-2]):
        p.z += 0.004 * math.sin(j * 0.37)
    nrow = len(TOP_ROWS)

    def skip(i, j):
        return 1 <= i <= nrow - 3 and C1 <= j < C2
    g, f, _ = b.loft(rings, "surcoat", w_cloth, skip=skip)
    b.lip(f, 0.005)
    b.mirror()
    return b.finish(rig, sharp_deg=75)


# ------------------------------------------------------------------ coif

def zedge(t):
    a = math.degrees(t)
    wd = 45.0 if a < 95 else 50.0
    return 1.385 + 0.135 * math.exp(-((a - 95) / wd) ** 2)


def mantle_pt(t, s, off=0.0):
    """Point on the coif's mantle: t angle from the front (signed), s from 0 at the neck to 1 at the edge."""
    a = abs(t)
    hw, yf, yb, cy = lerp(.088, .276, s), lerp(.092, .202, s), lerp(.095, .188, s), lerp(.005, .025, s)
    z = 1.575 + (zedge(a) - 1.575) * s ** 1.3 - 0.005 * math.sin(PI * s)
    c, s_ = math.cos(a), math.sin(a)
    ry = yf if c > 0 else yb
    p = V((hw * K.sp(s_, 2 / 2.2), cy - ry * K.sp(c, 2 / 2.2), z + off))
    if t < 0:
        p.x = -p.x
    return p


def build_coif(rig):
    b = B("coif")
    n = 32
    # hood over the head (inside the helm) and the neck
    hood = [(1.838, .040, .045, .045, 0), (1.815, .072, .082, .085, 0), (1.775, .092, .106, .112, 0), (1.72, .098, .113, .119, 0),
            (1.66, .097, .110, .115, 0), (1.61, .090, .100, .105, .002), (1.59, .087, .094, .098, .004), (1.575, .088, .092, .095, .005)]
    hr = [hring(z, hw, yf, yb, n, cy=cy, p=2.1) for z, hw, yf, yb, cy in hood]

    def face(i, j):
        return 2 <= i <= 3 and j < 7
    g, f, isl = b.loft(hr, "mail", w_upper, skip=face, dens=0.35)
    b.cap(g[0], V((0, 0, 1.845)), "mail", w_upper, isl=isl, inside=V((0, 0, 1.7)))
    # mantle hanging over the shoulders: it sags between neck and shoulder, ripples toward the edge,
    # and the edge itself is uneven
    mr = []
    for s in (0.0, 0.12, 0.26, 0.40, 0.54, 0.68, 0.80, 0.90, 0.96, 1.0):
        row = []
        for j in range(n + 1):
            t = PI * j / n
            p = mantle_pt(t, s)
            rip = 1.0 + 0.022 * ss(0.5, 1.0, s) * math.cos(13 * t) * (0.6 + 0.4 * math.cos(4 * t))
            p.x *= rip
            p.y = 0.02 + (p.y - 0.02) * rip
            if j == 0 or j == n:
                p.x = 0.0
            if s > 0.85:
                p.z += (0.007 * math.sin(j * 1.7) + 0.005 * math.sin(j * 0.63 + 1.0)) * ss(0.85, 1.0, s)
            row.append(p)
        mr.append(row)
    g, f, _ = b.loft(mr, "mail", w_upper, inside=V((0.05, 0.02, 1.40)))
    b.lip(f, 0.005, only=lambda p: p.z < 1.535)
    b.mirror()
    return b.finish(rig, sharp_deg=75)


# ------------------------------------------------------------------ helm

HELM_Z0, HELM_Z1 = 1.570, 1.892
HELM_S = [(1.570, .972), (1.60, .992), (1.70, 1.0), (1.79, .995), (1.84, .968), (1.892, .93)]


def helm_pt(t, z):
    s = spline(HELM_S, z)[0]
    c, s_ = math.cos(t), math.sin(t)
    ry = .147 if c > 0 else .141
    ridge = 0.012 * math.exp(-(math.atan2(s_, c) / D(13)) ** 2)
    return V((.128 * s * K.sp(s_, 2 / 2.25), -.003 - (ry * K.sp(c, 2 / 2.25) + ridge) * s, z))


def helm_n(t, z):
    e = 1e-3
    du = helm_pt(t + e, z) - helm_pt(t - e, z)
    dv = helm_pt(t, z + e) - helm_pt(t, z - e)
    return du.cross(dv).normalized()


def build_helm(rig):
    b = B("helm")
    w = w_bone("DEF-head")
    NC = 64
    zs = [1.570, 1.60, 1.635, 1.67, 1.700, 1.712, 1.725, 1.737, 1.763, 1.789, 1.82, 1.85, 1.873, 1.886]
    rings = [[helm_pt(2 * PI * j / NC, z) for j in range(NC)] for z in zs]
    # rolled top edge and the flat top plate
    top = []
    for k, dz in ((0.955, 0.0055), (0.80, 0.0075), (0.45, 0.009)):
        top.append([V((p.x * k, -.003 + (p.y + .003) * k, HELM_Z1 - 0.006 + dz)) for p in rings[-1]])
    rings += top
    SL0, SL1 = 1, 9          # slit columns each side of the ridge
    SR = 5                   # slit row

    def slit(i, j):
        return i == SR and (SL0 <= j < SL1 or NC - SL1 <= j < NC - SL0)
    axis = V((0, -.003, 1.72))
    g, f, isl = b.loft(rings, "steel", w, closed=True, skip=slit, inside=axis, dens=1.15, anchor=0.5)
    b.cap(g[-1], V((0, -.003, HELM_Z1 + 0.0038)), "steel", w, isl=isl, inside=axis)
    b.lip(f, 0.004, only=lambda p: p.z < HELM_Z0 + 0.001)
    # the sights: recessed dark slots
    disl = K.new_island("dark")
    for j0, j1 in ((SL0, SL1), (NC - SL1, NC - SL0)):
        cols = list(range(j0, j1 + 1))
        outer = [[rings[i][j % NC] for j in cols] for i in (SR, SR + 1)]
        inner = [[p + (V((0, -.003, p.z)) - p).normalized() * 0.018 for p in row] for row in outer]
        mid = sum((p for row in outer for p in row), V()) / (2 * len(cols))
        b.loft(inner, "dark", w, isl=disl, inside=axis)
        for a_, c_ in ((outer[0], inner[0]), (outer[1], inner[1])):
            b.loft([a_, c_], "dark", w, isl=disl, inside=2 * (a_[len(a_) // 2]) - mid)
        for k in (0, -1):
            b.loft([[outer[0][k], outer[1][k]], [inner[0][k], inner[1][k]]], "dark", w, isl=disl, inside=2 * outer[0][k] - mid)
    # reinforcing bands
    risl = K.new_island("steel")

    def hband(z, width, t0, t1, nseg, closed=False, thick=0.0024, riv=0, rz=None):
        ts = [t0 + (t1 - t0) * i / nseg for i in range(nseg + (0 if closed else 1))]
        path = [helm_pt(t, z) for t in ts]
        nr = [helm_n(t, z) for t in ts]
        strap(b, path, width, thick, "steel", w, normals=nr, closed=closed, sink=0.002, dens=1.15)
        for i in range(riv):
            t = t0 + (t1 - t0) * (i + 0.5) / riv
            zz = z if rz is None else rz
            rivet(b, helm_pt(t, zz) + helm_n(t, zz) * thick, helm_n(t, zz), w, risl)

    hband(1.776, 0.026, 0, 2 * PI, NC, closed=True, riv=26)                 # brow band
    hband(HELM_Z0 + 0.011, 0.022, 0, 2 * PI, NC, closed=True, riv=18)       # bottom rim
    hband(1.874, 0.020, 0, 2 * PI, NC, closed=True, riv=24)                 # top plate flange
    a0, a1 = D(-62), D(62)
    hband(1.7435, 0.013, a0, a1, 24, riv=0)                                 # cross arm above the sights
    hband(1.6935, 0.013, a0, a1, 24, riv=0)                                 # cross arm below the sights
    for sgn in (-1, 1):
        for k in range(4):
            t = sgn * D(14 + 14 * k)
            for zz in (1.7435, 1.6935):
                rivet(b, helm_pt(t, zz) + helm_n(t, zz) * 0.0024, helm_n(t, zz), w, risl, r=0.0036)
        # flared ends closing the arms
        t = sgn * D(62)
        path = [helm_pt(t, 1.686), helm_pt(t, 1.7185), helm_pt(t, 1.751)]
        strap(b, path, 0.016, 0.0026, "steel", w, normals=[helm_n(t, p.z) for p in path], sink=0.002, dens=1.15)
    # vertical bar down the ridge, in two pieces above and below the sights
    for z0, z1, m in ((1.752, 1.886, 6), (HELM_Z0 + 0.002, 1.686, 6)):
        path = [helm_pt(0, lerp(z0, z1, i / m)) for i in range(m + 1)]
        nr = [helm_n(0, p.z) for p in path]
        strap(b, path, 0.026, 0.0028, "steel", w, normals=nr, sink=0.006, dens=1.15)
        for i in range(m):
            zz = lerp(z0, z1, (i + 0.5) / m)
            rivet(b, helm_pt(0, zz) + helm_n(0, zz) * 0.0028, helm_n(0, zz), w, risl, r=0.0036)
    # the bar's nose piece between the sights
    path = [helm_pt(0, z) for z in (1.686, 1.7185, 1.752)]
    strap(b, path, 0.020, 0.0028, "steel", w, normals=[helm_n(0, p.z) for p in path], sink=0.006, dens=1.15)
    # rivets round the flat top plate, and a cross of two bars riveted across it
    for k in range(14):
        a = 2 * PI * (k + 0.5) / 14
        q = helm_pt(a, 1.886)
        rivet(b, V((q.x * 0.80, -.003 + (q.y + .003) * 0.80, HELM_Z1 + 0.0022)), Z, w, risl, r=0.004)
    for ang in (0.0, PI / 2):
        q0, q1 = helm_pt(ang, 1.886), helm_pt(ang + PI, 1.886)
        c0 = V((0, -.003, HELM_Z1 + 0.0032))
        path = [c0 + (V((q0.x, q0.y + .003, 0)) * (0.88 * (1 - 2 * i / 6))) if i <= 3 else
                c0 + (V((q1.x, q1.y + .003, 0)) * (0.88 * (2 * i / 6 - 1))) for i in range(7)]
        strap(b, path, 0.022, 0.0022, "steel", w, normals=[Z] * 7, sink=0.003, dens=1.15)
    return b.finish(rig, sharp_deg=38)


# ------------------------------------------------------------------ gauntlets, greaves, boots

def build_gauntlets(rig):
    b = B("gauntlets")
    GD = 1.6
    cuff = [(0.758, .043, .040), (0.735, .046, .043), (0.70, .052, .049), (0.66, .060, .056), (0.63, .067, .063), (0.616, .072, .068)]
    ac = V((0, ARM_Y, ARM_Z - 0.003))
    rg = [ring(ac + X * x, Y, Z, ry + .004, rz + .004, 20) for x, ry, rz in cuff]
    g, f, _ = b.loft(rg, "leather_thick", w_upper, closed=True, dens=GD)
    b.lip(f, 0.005)
    # a rolled welt at the open end, a strap and buckle at the wrist
    strap(b, ring(ac + X * 0.616, Y, Z, .0775, .0735, 20), 0.013, 0.0045, "leather_thick", w_upper, axis_a=X, closed=True, dens=GD)
    strap(b, ring(ac + X * 0.742, Y, Z, .0505, .0475, 16), 0.015, 0.0032, "leather_belt", w_upper, axis_a=X, closed=True, dens=GD)
    bc = ac + X * 0.742 + Z * 0.0520
    loop = [bc + X * (0.009 * K.sp(math.cos(2 * PI * k / 8), 0.6)) + Y * (0.011 * K.sp(math.sin(2 * PI * k / 8), 0.6)) for k in range(8)]
    b.loft(tube_rings(loop, .0018, .0018, 5, Z, closed=True), "brass", w_upper, closed=True, loop=True)
    # stiff pad over the back of the hand
    rows = []
    for x in (0.752, 0.775, 0.80, 0.825, 0.846):
        hwid = lerp(.032, .050, clamp01((x - 0.752) / 0.08))
        rows.append([V((x, .070 + hwid * (2 * k / 8 - 1), 1.437 + 0.005 + lerp(.027, .020, clamp01((x - .74) / .12)) * math.sqrt(max(0.0, 1 - (0.90 * (2 * k / 8 - 1)) ** 2))))
                     for k in range(9)])
    g, f, _ = b.loft(rows, "leather_thick", w_upper, inside=V((0.8, .070, 1.40)), dens=GD)
    b.lip(f, 0.004)
    # padded roll over the knuckles
    kp = [V((0.857, y, 1.437 + 0.0225 - 2.2 * (y - .071) ** 2)) for y in (.020, .036, .054, .071, .088, .106, .122)]
    tr = tube_rings(kp, .0090, .0060, 8, X)
    g, f, isl = b.loft(tr, "leather_thick", w_upper, closed=True, dens=GD)
    b.cap(g[0], kp[0] - Y * 0.004, "leather_thick", w_upper, isl=isl, inside=kp[1])
    b.cap(g[-1], kp[-1] + Y * 0.004, "leather_thick", w_upper, isl=isl, inside=kp[-2])
    b.mirror()
    return b.finish(rig)


def build_greaves(rig):
    b = B("greaves")
    wk = lambda p: w_leg(V((p.x, p.y, 0.532 + (p.z - 0.532) * 0.35)))
    ws = w_bone("DEF-shin.L")
    risl = K.new_island("steel")
    # knee cop: a domed cap
    rows = []
    nu, nv = 12, 8
    for i in range(nv + 1):
        v = 2 * i / nv - 1
        z = lerp(0.468, 0.604, i / nv)
        row = []
        for j in range(nu + 1):
            u = 2 * j / nu - 1
            t = u * D(82)
            bulge = (max(0.0, math.cos(u * PI / 2)) ** 0.7) * (max(0.0, math.cos(v * PI / 2)) ** 0.7)
            p, nr = leg_pt(t, z, 0.010 + 0.024 * bulge)
            row.append(p)
        rows.append(row)
    g, f, _ = b.loft(rows, "steel", wk, inside=V((LEGX, 0.03, 0.535)))
    b.lip(f, 0.003)
    for sgn in (-1, 1):
        p, nr = leg_pt(sgn * D(66), 0.536, 0.0125)
        rivet(b, p, nr, wk, risl)
    path = [leg_pt(2 * PI * k / 16, 0.536, 0.006)[0] for k in range(16)]
    strap(b, path, 0.020, 0.004, "leather_belt", wk, axis_a=Z, closed=True)
    # shin plate
    rows = []
    for i in range(9):
        z = lerp(0.452, 0.246, i / 8)
        ang = D(66) * (1 - 0.25 * ss(0.30, 0.246, z)) * (1 - 0.2 * ss(0.42, 0.452, z))
        row = []
        for j in range(11):
            u = 2 * j / 10 - 1
            t = u * ang
            p, nr = leg_pt(t, z, 0.007 + 0.005 * math.exp(-(u / 0.28) ** 2))
            row.append(p)
        rows.append(row)
    g, f, _ = b.loft(rows, "steel", ws, inside=V((LEGX, 0.06, 0.35)))
    b.lip(f, 0.003)
    for z in (0.415, 0.30):
        path = [leg_pt(2 * PI * k / 16, z, 0.004)[0] for k in range(16)]
        strap(b, path, 0.016, 0.0115, "leather_belt", ws, axis_a=Z, closed=True)
        for sgn in (-1, 1):
            p, nr = leg_pt(sgn * D(50), z, 0.0165)
            rivet(b, p, nr, ws, risl, r=0.0035)
    b.mirror()
    return b.finish(rig, sharp_deg=45)


BOOT_SECS = [(0.049, 0.268, 0, .056, .066, .064), (0.049, 0.235, 0, .052, .061, .060), (0.047, 0.19, 0, .048, .055, .054),
             (0.041, 0.14, 0, .046, .053, .052), (0.034, 0.105, 20, .045, .051, .058), (0.022, 0.082, 45, .045, .049, .083),
             (0.004, 0.066, 70, .046, .046, .068), (-0.02, 0.058, 85, .047, .043, .057), (-0.06, 0.050, 90, .049, .037, .050),
             (-0.10, 0.043, 90, .051, .031, .043), (-0.14, 0.037, 90, .049, .027, .037), (-0.18, 0.032, 92, .040, .022, .032),
             (-0.215, 0.028, 95, .026, .016, .028)]
SOLE_Z = 0.012


def boot_rings(n=16, grow=0.0):
    """Sections down the shaft, round the ankle and along the foot: centre (y, z), bend from straight down,
    half width, instep radius, sole-side radius. The upper stops at the top of the sole."""
    rings = []
    for y, z, a, rx, rf, rk in BOOT_SECS:
        a = D(a)
        N2 = V((0, -math.cos(a), math.sin(a)))
        rg = ring(V((LEGX, y, z)), X, N2, rx + grow, rf + grow, n, p=2.0, rv2=rk + grow, p2=4.5 if a > 0.5 else 2.0)
        for p in rg:
            p.z = max(p.z, SOLE_Z)
        rings.append(rg)
    return rings


def build_boots(rig):
    b = B("boots")
    rings = boot_rings()
    g, f, isl = b.loft(rings, "leather_boot", w_leg, closed=True)
    b.cap(g[-1], V((LEGX, -0.243, 0.024)), "leather_boot", w_leg, isl=isl, inside=V((LEGX, -0.15, 0.03)))
    b.lip(f, 0.005, only=lambda p: p.z > 0.25)
    # side seams: raised welts down the outside and inside
    for k, nx in ((0, 1.0), (8, -1.0)):
        path = [rg[k].copy() for rg in rings[:-2]]
        strap(b, path, 0.007, 0.0018, "leather_boot", w_leg, normals=[V((nx, 0, 0))] * len(path), sink=0.001)
    # sole cut to the footprint of the upper, a welt proud of it, and a low heel (the waist of the sole is lifted)
    secs = [(0.092, .016), (0.082, .030), (0.055, .040), (0.02, .043), (-0.02, .0445), (-0.06, .0465), (-0.10, .0485),
            (-0.14, .0465), (-0.18, .038), (-0.215, .0245), (-0.243, .008)]
    rg = []
    for y, hw_ in secs:
        zb = 0.007 * ss(0.03, 0.005, y) * ss(-0.075, -0.04, y)
        w_ = hw_ + 0.002
        rg.append([V((LEGX - w_, y, SOLE_Z + 0.003)), V((LEGX - w_, y, zb)), V((LEGX + w_, y, zb)), V((LEGX + w_, y, SOLE_Z + 0.003))])
    b.loft(rg, "leather_belt", w_leg, inside=V((LEGX, -0.06, 0.03)))
    # folded top
    cf = [ring(V((LEGX, 0.049, z)), X, -Y, r, r + .011, 16) for z, r in ((0.270, .0590), (0.240, .0625), (0.214, .0600))]
    g, f, _ = b.loft(cf, "leather_boot", w_leg, closed=True)
    b.lip(f, 0.005, only=lambda p: p.z < 0.22)
    # ankle strap
    strap(b, ring(V((LEGX, 0.040, 0.132)), X, -Y, .0475, .0545, 16), 0.014, 0.0035, "leather_belt", w_leg, axis_a=Z, closed=True)
    b.mirror()
    return b.finish(rig)


def build_spurs(rig):
    """Prick spurs: an iron band round the heel, a short neck with a single point, and a strap over the instep."""
    b = B("spurs")
    w = w_bone("DEF-foot.L")
    path, nr = [], []
    for k in range(11):
        a = D(-105 + 210 * k / 10)
        path.append(V((LEGX + 0.050 * math.sin(a), 0.036 + 0.052 * math.cos(a), 0.050 + 0.010 * math.cos(a))))
        nr.append(V((math.sin(a), math.cos(a), 0)))
    strap(b, path, 0.009, 0.003, "steel", w, normals=nr)
    c0 = V((LEGX, 0.088, 0.060))
    pts = [c0, c0 + V((0, .022, .003)), c0 + V((0, .029, .004)), c0 + V((0, .034, .0046))]
    rad = [.0044, .0036, .0072, .0052]
    g, f, isl = b.loft(tube_rings(pts, rad, rad, 6, X), "steel", w, closed=True)
    b.cap(g[-1], c0 + V((0, .058, .0075)), "steel", w, isl=isl, inside=pts[-2])
    a = D(80)
    loop = ring(V((LEGX, -0.012, 0.049)), X, V((0, -math.cos(a), math.sin(a))), .0515, .041, 14, p=2.0, rv2=.050, p2=4.5)
    for p in loop:
        p.z = max(p.z, 0.007)
    strap(b, loop, 0.011, 0.003, "leather_belt", w, axis_a=V((0, -1, 0.15)).normalized(), closed=True)
    b.mirror()
    return b.finish(rig, sharp_deg=40)


# ------------------------------------------------------------------ belt, scabbard, sword

SC_M = V((0.232, -0.03, 0.955))
SC_D = V((0.035, 0.42, -0.90)).normalized()
SC_A = SC_D.cross(X).normalized()            # width axis of the blade (forward and down)
SC_B = SC_D.cross(SC_A).normalized()         # thickness axis


def belt_z(t):
    return 1.030 - 0.045 * math.sin(t)


def build_belt(rig):
    b = B("belt")
    n = 56
    ts = [2 * PI * k / n - PI for k in range(n)]
    pn = [sur_pt(t, 1.115, 0.003, folds=False) for t in ts]
    strap(b, [p for p, _ in pn], 0.038, 0.0048, "leather_belt", w_cloth, normals=[q for _, q in pn], closed=True)
    # buckle
    pf, nf = sur_pt(0.0, 1.115, 0.010, folds=False)

    def buckle(c, nrm, wdt, hgt, tongue=True):
        side = Z.cross(nrm).normalized()
        loop = []
        for k in range(12):
            a = 2 * PI * k / 12
            loop.append(c + side * (wdt / 2 * K.sp(math.cos(a), 0.55)) + Z * (hgt / 2 * K.sp(math.sin(a), 0.55)))
        tr = tube_rings(loop, .0034, .0030, 6, nrm, closed=True)
        b.loft(tr, "brass", w_cloth, closed=True, loop=True)
        if tongue:
            tp = [c - side * (wdt / 2) + nrm * 0.002, c + nrm * 0.004, c + side * (wdt / 2 + 0.004) + nrm * 0.003]
            tr = tube_rings(tp, .0022, .0020, 5, nrm)
            b.loft(tr, "brass", w_cloth, closed=True)
    buckle(pf, nf, 0.046, 0.052)
    # the free end, tucked and hanging
    path, nr = [], []
    for t, z, off in ((0.10, 1.116, .011), (0.30, 1.113, .012), (0.42, 1.100, .013), (0.47, 1.07, .013), (0.48, 1.03, .012),
                      (0.48, 0.98, .012), (0.48, 0.93, .013), (0.48, 0.885, .015)):
        p, q = sur_pt(t, z, off)
        path.append(p)
        nr.append(q)
    path = K.smooth_path(path, 3)
    nr = [sur_pt(math.atan2(p.x, -p.y), p.z)[1] for p in path]
    g, f, _ = strap(b, path, 0.034, 0.004, "leather_belt", w_cloth, normals=nr)
    tip = path[-1] + (path[-1] - path[-2]).normalized() * 0.012
    strap(b, [path[-1], tip], 0.036, 0.0052, "brass", w_cloth, normals=[nr[-1], nr[-1]])
    # sword belt, hanging lower on the left hip
    pn = [sur_pt(t, belt_z(t), 0.004, folds=False) for t in ts]
    strap(b, [p for p, _ in pn], 0.032, 0.0045, "leather_belt", w_cloth, normals=[q for _, q in pn], closed=True)
    tb = D(-28)
    pf, nf = sur_pt(tb, belt_z(tb), 0.010, folds=False)
    buckle(pf, nf, 0.038, 0.044)
    # two hangers from the sword belt to the scabbard
    for t, s in ((D(74), 0.045), (D(118), 0.15)):
        p0, n0 = sur_pt(t, belt_z(t), 0.006, folds=False)
        p1 = SC_M + SC_D * s - SC_A * 0.012 + SC_B * 0.0
        mid = (p0 + p1) / 2 + n0 * 0.004
        path = K.smooth_path([p0 + Z * 0.012, p0 - Z * 0.012, mid, p1], 3)
        strap(b, path, 0.020, 0.0035, "leather_belt", w_cloth, normals=[n0] * len(path))
    return b.finish(rig, sharp_deg=45)


def build_scabbard(rig):
    b = B("scabbard")
    w = w_bone("DEF-hips")
    st = [(0.004, .0330, .0125), (0.03, .0325, .0122), (0.10, .0315, .0118), (0.30, .0295, .0110), (0.50, .0265, .0102),
          (0.66, .0235, .0094), (0.76, .0200, .0086), (0.81, .0165, .0078), (0.835, .0110, .0060)]
    rg = [ring(SC_M + SC_D * s, SC_A, SC_B, ra, rb, 12, p=2.5) for s, ra, rb in st]
    g, f, isl = b.loft(rg, "leather_scab", w, closed=True)
    b.cap(g[-1], SC_M + SC_D * 0.842, "leather_scab", w, isl=isl, inside=SC_M + SC_D * 0.8)
    b.lip(f, 0.003, only=lambda p: (p - SC_M).dot(SC_D) < 0.006)
    # mouth band, two suspension bands, and a metal chape
    for s, wd, mat, th in ((0.016, 0.026, "leather_belt", .003), (0.045, 0.018, "leather_belt", .0035), (0.15, 0.018, "leather_belt", .0035)):
        ra, rb = lerp(.033, .031, s / 0.15), lerp(.0125, .0116, s / 0.15)
        path = ring(SC_M + SC_D * s, SC_A, SC_B, ra + .0005, rb + .0005, 14, p=2.5)
        strap(b, path, wd, th, mat, w, axis_a=SC_D, closed=True)
    ch = [(0.755, .0215, .0100), (0.79, .0195, .0094), (0.82, .0165, .0086), (0.840, .0118, .0068)]
    rg = [ring(SC_M + SC_D * s, SC_A, SC_B, ra, rb, 12, p=2.5) for s, ra, rb in ch]
    g, f, isl = b.loft(rg, "brass", w, closed=True)
    b.cap(g[-1], SC_M + SC_D * 0.849, "brass", w, isl=isl, inside=SC_M + SC_D * 0.8)
    return b.finish(rig, sharp_deg=45)


def build_sword(rig):
    b = B("sword")
    w = w_bone("DEF-hips")
    G = SC_M - SC_D * 0.012          # centre of the guard, just above the scabbard mouth
    d, a, t = SC_D, SC_A, SC_B
    # blade: flattened hexagon with a shallow fuller
    st = [(0.0, .052, .0052, 1), (0.10, .050, .0050, 1), (0.30, .046, .0046, 1), (0.48, .042, .0042, 1), (0.52, .041, .0041, 0),
          (0.66, .036, .0036, 0), (0.74, .028, .0031, 0), (0.778, .016, .0026, 0)]
    rg = []
    for s, wd, th, fu in st:
        c = G + d * (0.006 + s)
        h, wf, fd = wd / 2, wd * 0.20, 0.0013 * fu
        rg.append([c + a * h, c + a * wf + t * (th / 2), c + t * (th / 2 - fd), c - a * wf + t * (th / 2),
                   c - a * h, c - a * wf - t * (th / 2), c - t * (th / 2 - fd), c + a * wf - t * (th / 2)])
    g, f, isl = b.loft(rg, "steel", w, closed=True)
    b.cap(g[-1], G + d * 0.806, "steel", w, isl=isl, inside=G + d * 0.7)
    # crossguard
    xs = [-0.098, -0.092, -0.05, -0.015, 0.015, 0.05, 0.092, 0.098]
    path = [G + a * x for x in xs]
    ra = [.0030, .0055, .0062, .0078, .0078, .0062, .0055, .0030]
    tr = tube_rings(path, ra, [r * 1.05 for r in ra], 8, d, p=3.5)
    g, f, isl = b.loft(tr, "steel", w, closed=True)
    b.cap(g[0], path[0] - a * 0.002, "steel", w, isl=isl, inside=path[1])
    b.cap(g[-1], path[-1] + a * 0.002, "steel", w, isl=isl, inside=path[-2])
    # grip
    gs = [(0.007, .0128, .0105), (0.03, .0135, .0110), (0.06, .0128, .0105), (0.09, .0115, .0096), (0.104, .0110, .0092)]
    rg = [ring(G - d * s, a, t, ra_, rb_, 12) for s, ra_, rb_ in gs]
    b.loft(rg, "grip", w, closed=True)
    # wheel pommel
    c = G - d * 0.128
    prof = [(.011, .0165), (.019, .0135), (.0255, .0090), (.0275, 0.0), (.0255, -.0090), (.019, -.0135), (.011, -.0165)]
    rg = [ring(c + t * h, d, a, r, r, 16) for r, h in prof]
    g, f, isl = b.loft(rg, "steel", w, closed=True)
    b.cap(g[0], c + t * 0.0185, "steel", w, isl=isl, inside=c)
    b.cap(g[-1], c - t * 0.0185, "steel", w, isl=isl, inside=c)
    return b.finish(rig, sharp_deg=35)


# ------------------------------------------------------------------ shield

SH_T0 = V((0, 0.240, 1.455))
SH_U = V((0, 0.03, 1)).normalized()
SH_O = V((0, 1, -0.03)).normalized()         # outward, away from the wearer's back
SH_W, SH_H, SH_R, SH_TH = 0.50, 0.66, 0.75, 0.012


def sh_hw(v):
    s = clamp01((v - 0.28) / 0.72)
    k = 1 - s ** 1.6
    top = 1 - 0.035 * (1 - clamp01(v / 0.03)) ** 2
    return SH_W / 2 * k * top


def sh_pt(x, v, depth=0.0):
    """Point on the shield: x across (metres), v from 0 at the top edge to 1 at the point, depth behind the face."""
    return SH_T0 + X * x - SH_U * (v * SH_H) - SH_O * (x * x / (2 * SH_R) + depth)


def build_shield(rig):
    b = B("shield")
    w = w_bone("DEF-spine.003")
    vs = [0.0, 0.03, 0.09, 0.18, 0.28, 0.37, 0.46, 0.55, 0.64, 0.73, 0.81, 0.88, 0.94, 0.985]
    nx = 12
    front = [[sh_pt(sh_hw(v) * (2 * k / nx - 1), v) for k in range(nx + 1)] for v in vs]
    back = [[sh_pt(sh_hw(v) * (2 * k / nx - 1), v, SH_TH) for k in range(nx + 1)] for v in vs]
    cen = sh_pt(0, 0.4, SH_TH / 2)
    b.loft(front, "shield_face", w, inside=cen - SH_O * 0.2, dens=1.0)
    b.loft(back, "shield_back", w, inside=cen + SH_O * 0.2, dens=0.55)
    # rim binding round the outline
    outline = [(-sh_hw(v), v) for v in vs] + [(sh_hw(v), v) for v in reversed(vs)]
    e0 = [sh_pt(x * 1.004, v, -0.0015) for x, v in outline]
    e1 = [sh_pt(x * 1.012, v, SH_TH / 2) for x, v in outline]
    e2 = [sh_pt(x * 1.004, v, SH_TH + 0.0015) for x, v in outline]
    i0 = [sh_pt(x * 0.93 if abs(x) > 0.02 else x, min(max(v, 0.022), 0.972), -0.0015) for x, v in outline]
    i2 = [sh_pt(x * 0.93 if abs(x) > 0.02 else x, min(max(v, 0.022), 0.972), SH_TH + 0.0015) for x, v in outline]
    rg = [[a_, c_, e_, f_, h_] for a_, c_, e_, f_, h_ in zip(i0, e0, e1, e2, i2)]
    b.loft(rg, "leather_belt", w, loop=True, inside=cen, dens=0.5)
    # rivets through the face where the straps are fixed
    risl = K.new_island("steel")
    for x, v in ((-0.16, 0.10), (0.16, 0.10), (-0.17, 0.30), (0.17, 0.30), (-0.07, 0.52), (0.07, 0.52), (0.0, 0.74)):
        rivet(b, sh_pt(x, v), SH_O, w, risl, r=0.006, h=0.0035)
    # arm straps on the inside
    for v0, v1, x in ((0.20, 0.44, -0.07), (0.20, 0.44, 0.09)):
        path = [sh_pt(x, lerp(v0, v1, i / 6), SH_TH + 0.004 + 0.03 * math.sin(PI * i / 6)) for i in range(7)]
        strap(b, path, 0.030, 0.004, "leather_belt", w, normals=[-SH_O] * 7)
    # guige: from the shield over the right shoulder, across the chest, under the left arm and back
    wg = w_upper
    cps = [sh_pt(-0.16, 0.10, SH_TH + 0.004), mantle_pt(D(-148), 0.70, 0.010), mantle_pt(D(-118), 0.40, 0.010),
           mantle_pt(D(-80), 0.36, 0.010), mantle_pt(D(-55), 0.55, 0.011), mantle_pt(D(-35), 0.78, 0.012),
           mantle_pt(D(-18), 0.96, 0.012)]
    # it leaves the mantle's edge high on the chest and runs above the charge to pass under the left arm
    for tdeg, z in ((-4, 1.372), (10, 1.360), (24, 1.348), (38, 1.333), (52, 1.313), (64, 1.290), (74, 1.270), (84, 1.254),
                    (98, 1.242), (112, 1.240), (126, 1.250)):
        cps.append(sur_pt(D(tdeg), z, 0.007)[0])
    cps.append(sh_pt(0.17, 0.30, SH_TH + 0.004))
    path = K.smooth_path(cps, 2)
    nr = []
    for p in path:
        c = V((0, 0.03, min(p.z, 1.42)))
        q = p - c
        nr.append(q.normalized() if q.length > 1e-6 else Z.copy())
    nr[0] = nr[-1] = -SH_O
    h = len(path) // 2            # two UV islands, so one long strap does not set the atlas scale
    strap(b, path[:h + 1], 0.030, 0.0042, "leather_belt", wg, normals=nr[:h + 1])
    strap(b, path[h:], 0.030, 0.0042, "leather_belt", wg, normals=nr[h:])
    return b.finish(rig, sharp_deg=45)


# ------------------------------------------------------------------ pouch and dagger on the right hip

def build_pouch(rig):
    b = B("pouch")
    w = w_bone("DEF-hips")
    t0 = D(-52)
    c, n = sur_pt(t0, 1.036, 0.028, folds=False)
    side = Z.cross(n).normalized()
    secs = [(0.052, .038, .015), (0.040, .049, .021), (0.010, .055, .025), (-0.025, .057, .027), (-0.050, .052, .024), (-0.062, .040, .016)]
    rg = [ring(c + Z * dz, side, n, a_, b_, 14, p=3.0) for dz, a_, b_ in secs]
    g, f, isl = b.loft(rg, "leather_thick", w, closed=True)
    b.cap(g[0], c + Z * 0.057, "leather_thick", w, isl=isl, inside=c)
    b.cap(g[-1], c - Z * 0.067, "leather_thick", w, isl=isl, inside=c)
    # flap folded over the top and down the front, held by a brass stud
    fp = K.smooth_path([c + Z * 0.050 - n * 0.016, c + Z * 0.061 - n * 0.002, c + Z * 0.058 + n * 0.016,
                        c + Z * 0.036 + n * 0.027, c + Z * 0.008 + n * 0.031, c - Z * 0.016 + n * 0.031], 3)
    strap(b, fp, 0.108, 0.004, "leather_belt", w, normals=[(q - (c + Z * 0.015)).normalized() for q in fp])
    rivet(b, c - Z * 0.004 + n * 0.0345, n, w, K.new_island("brass"), r=0.006, h=0.004, mat="brass")
    # two loops over the waist belt
    for dt in (-0.14, 0.14):
        pn = [sur_pt(t0 + dt, z, off, folds=False) for z, off in ((1.060, .014), (1.092, .012), (1.139, .012), (1.146, .003))]
        strap(b, [q for q, _ in pn], 0.018, 0.003, "leather_belt", w, normals=[m for _, m in pn])
    return b.finish(rig, sharp_deg=45)


def build_dagger(rig):
    b = B("dagger")
    w = w_bone("DEF-hips")
    t0 = D(-124)
    m, n = sur_pt(t0, 1.050, 0.020, folds=False)
    d = V((-0.03, 0.14, -0.99)).normalized()
    a = d.cross(n).normalized()
    t_ = a.cross(d).normalized()
    st = [(0.0, .0170, .0082), (0.02, .0165, .0080), (0.12, .0125, .0064), (0.20, .0085, .0050), (0.228, .0055, .0038)]
    rg = [ring(m + d * s, a, t_, ra, rb, 10, p=2.4) for s, ra, rb in st]
    g, f, isl = b.loft(rg, "leather_scab", w, closed=True)
    b.cap(g[-1], m + d * 0.234, "leather_scab", w, isl=isl, inside=m + d * 0.2)
    b.lip(f, 0.003, only=lambda p: (p - m).dot(d) < 0.004)
    strap(b, ring(m + d * 0.014, a, t_, .0178, .0090, 12, p=2.4), 0.020, 0.003, "leather_belt", w, axis_a=d, closed=True)
    ch = [(0.185, .0100, .0058), (0.21, .0082, .0050), (0.232, .0058, .0040)]
    g, f, isl = b.loft([ring(m + d * s, a, t_, ra, rb, 10, p=2.4) for s, ra, rb in ch], "brass", w, closed=True)
    b.cap(g[-1], m + d * 0.240, "brass", w, isl=isl, inside=m + d * 0.2)
    # hanger from the waist belt
    pn = [sur_pt(t0, z, off, folds=False) for z, off in ((1.146, .003), (1.139, .012), (1.092, .012), (1.062, .016))]
    strap(b, [q for q, _ in pn] + [m + d * 0.014 + t_ * 0.011], 0.016, 0.003, "leather_belt", w, normals=[q for _, q in pn] + [n])
    # hilt: short guard, corded grip and a small wheel pommel
    G = m - d * 0.010
    xs = [-0.030, -0.025, 0.0, 0.025, 0.030]
    ra = [.0028, .0046, .0058, .0046, .0028]
    path = [G + a * x for x in xs]
    g, f, isl = b.loft(tube_rings(path, ra, ra, 8, d, p=3.5), "steel", w, closed=True)
    b.cap(g[0], path[0] - a * 0.002, "steel", w, isl=isl, inside=path[1])
    b.cap(g[-1], path[-1] + a * 0.002, "steel", w, isl=isl, inside=path[-2])
    gs = [(0.006, .0105, .0090), (0.03, .0118, .0100), (0.06, .0110, .0094), (0.086, .0100, .0086)]
    b.loft([ring(G - d * s_, a, t_, ra_, rb_, 10) for s_, ra_, rb_ in gs], "grip", w, closed=True)
    c = G - d * 0.100
    prof = [(.006, .0100), (.0125, .0080), (.0165, 0.0), (.0125, -.0080), (.006, -.0100)]
    g, f, isl = b.loft([ring(c + t_ * h, d, a, r, r, 12) for r, h in prof], "steel", w, closed=True)
    b.cap(g[0], c + t_ * 0.0112, "steel", w, isl=isl, inside=c)
    b.cap(g[-1], c - t_ * 0.0112, "steel", w, isl=isl, inside=c)
    return b.finish(rig, sharp_deg=38)
