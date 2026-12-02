"""Shared parts for the two story characters with bare faces (make_princess.py, make_king.py).

Builds on enemy_common (which builds on the knight's toolkit). The head is a lofted skull whose front is
pushed in and out by a handful of smooth features (nose, sockets, brow, lips, chin, cheeks), with separate
eyeballs and lids; hair, veil, beard and crowns are shells offset from the same head surface.
Skirts hang from the knight's cloth_skirt_ bone chains so the game can simulate them.
"""
import math

import bpy

import enemy_common as E
from enemy_common import B, D, K, P, V, X, Y, Z, ring, ss, w_bone, w_leg, w_upper
from knight_lib import lerp, sp, spline

PI = math.pi
E.TRI_LIMIT = 40000
SKIRT_EXTRA = [0.28, 0.23, 0.18, 0.13, 0.08, 0.03]
HEAD_TAB = [(1.475, .130, .095, .100, .020), (1.50, .070, .058, .065, .016), (1.53, .052, .052, .058, .014),
            (1.56, .051, .052, .058, .012), (1.585, .054, .060, .062, .010), (1.60, .058, .080, .072, .006),
            (1.615, .062, .090, .080, .004), (1.64, .068, .095, .088, .002), (1.67, .073, .097, .094, 0.0),
            (1.71, .076, .096, .099, 0.0), (1.74, .0775, .097, .101, 0.0), (1.78, .075, .093, .100, 0.0),
            (1.81, .064, .078, .088, .002), (1.83, .036, .045, .055, .004)]
EYE_X, EYE_Z, EYE_R = 0.031, 1.712, 0.0125


def g(a, s):
    return math.exp(-(a / s) ** 2)


def face(x, z, H):
    """How far the face stands forward of the plain skull at (x, z)."""
    ax = abs(x)
    nz = H["nose"]
    if z > 1.728:
        h = 0.006 * ss(1.748, 1.728, z)
    elif z > 1.672:
        h = lerp(0.006, 0.022 * nz, (1.728 - z) / 0.056)
    else:
        h = 0.022 * nz * ss(1.659, 1.671, z)
    d = h * g(x, 0.0095 + 0.0045 * ss(1.705, 1.672, z))
    d += 0.007 * nz * g(ax - 0.013, 0.006) * g(z - 1.669, 0.006)
    d -= 0.007 * g(ax - EYE_X, 0.015) * g(z - EYE_Z, 0.010)
    d += H["brow"] * g(z - 1.731, 0.007) * g(ax - 0.030, 0.030)
    d += H["lip"] * g(x, 0.021) * (g(z - 1.641, 0.0045) + 1.15 * g(z - 1.629, 0.005))
    d -= 0.0035 * g(z - 1.6355, 0.0014) * g(x, 0.024)
    d += H["chin"] * g(x, 0.022) * g(z - 1.610, 0.011)
    d += H["cheek"] * g(ax - 0.048, 0.020) * g(z - 1.688, 0.018)
    d -= H.get("hollow", 0.0) * g(ax - 0.052, 0.016) * g(z - 1.648, 0.016)
    return d


def head_pt(t, z, H, off=0.0):
    """Point on the left half of the head: t from 0 at the front centre to pi at the back."""
    hw, yf, yb, cy = spline(HEAD_TAB, z)
    hw += H.get("jaw", 0.0) * g(z - 1.625, 0.03)
    c, s_ = math.cos(t), math.sin(t)
    ry = yf if c > 0 else yb
    x = hw * sp(s_, 2 / 2.2)
    y = cy - ry * sp(c, 2 / 2.2)
    if c > 0:
        y -= face(x, z, H) * ss(0.0, 0.45, c)
    n = V((s_ / hw, -c / ry, 0)).normalized()
    p = V((x, y, z)) + n * off
    if t <= 0 or t >= PI - 1e-9:
        p.x = 0.0
    return p


def front_y(x, z, H):
    best = None
    for k in range(200):
        p = head_pt(PI / 2 * k / 200, z, H)
        if best is None or abs(p.x - x) < abs(best.x - x):
            best = p
    return best.y


def col_angles(n):
    return [PI * (j / n) ** 1.6 for j in range(n + 1)]


def build_head(rig, H):
    b = B("head")
    ts = col_angles(28)
    zs = [1.475, 1.50, 1.53, 1.56, 1.585] + [1.595 + 0.005 * i for i in range(34)] + [1.77, 1.78, 1.79, 1.80, 1.81, 1.82, 1.83]
    rows = [[head_pt(t, z, H) for t in ts] for z in reversed(zs)]
    g_, f, isl = b.loft(rows, "skin", w_upper, dens=2.6, inside=V((0, 0, 1.70)))
    b.cap(g_[0], V((0, 0.004, 1.838)), "skin", w_upper, isl=isl, inside=V((0, 0, 1.7)), wrap=False)
    wh = w_bone("DEF-head")
    # eyeball and lids
    ec = V((EYE_X, front_y(EYE_X, EYE_Z, H) + 0.0068, EYE_Z))
    rings = [ring(ec + Y * (EYE_R * math.sin(e)), X, Z, EYE_R * math.cos(e), EYE_R * math.cos(e), 12) for e in (D(-75), D(-45), D(-15), D(20), D(55))]
    g_, f, isl = b.loft(rings, "eye", wh, closed=True, dens=3.0)
    b.cap(g_[0], ec - Y * EYE_R, "eye", wh, isl=isl, inside=ec)
    r1 = EYE_R + 0.0013
    for e0, e1 in ((H.get("lid", 16) + 12, 80), (-80, -24)):
        rows = []
        for i in range(4):
            el = D(lerp(e0, e1, i / 3))
            rows.append([ec + V((r1 * math.sin(az) * math.cos(el), -r1 * math.cos(az) * math.cos(el), r1 * math.sin(el)))
                         for az in [D(-84 + 168 * k / 8) for k in range(9)]])
        b.loft(rows, "skin", wh, inside=ec, dens=2.6)
    # ear: a small shell standing off the side of the head
    base = head_pt(D(96), 1.705, H) + V((-0.002, 0.004, 0))
    er = []
    for el in (0, 30, 60):
        e = D(el)
        er.append(ring(base + X * (0.015 * math.sin(e)) + Y * (0.010 * math.sin(e)), Y, Z, 0.015 * math.cos(e) + 0.002, 0.031 * math.cos(e) + 0.003, 10))
    g_, f, isl = b.loft(er, "skin", wh, closed=True, dens=1.5)
    b.cap(g_[-1], base + V((0.017, 0.012, 0)), "skin", wh, isl=isl, inside=base)
    b.mirror()
    return b.finish(rig, sharp_deg=80), ec


def shell(b, H, mat, zs, t0, off, w, n=16, cap=True, dens=1.0):
    """A layer lying on the head (hair, veil, cap): rows at heights zs from angle t0(z) round to the back."""
    rows = []
    for z in zs:
        a0 = max(0.0, t0(z))
        o = off(0, z) if callable(off) else off
        rows.append([head_pt(a0 + (PI - a0) * j / n, z, H, off(a0 + (PI - a0) * j / n, z) if callable(off) else o) for j in range(n + 1)])
    g_, f, isl = b.loft(rows, mat, w, inside=V((0, 0, 1.70)), dens=dens)
    if cap:
        o = off(0, 1.84) if callable(off) else off
        b.cap(g_[-1], V((0, 0.004, 1.838 + o)), mat, w, isl=isl, inside=V((0, 0, 1.7)), wrap=False)
    return g_, f, rows


def band(b, H, z, off, width, thick, mat, n=36):
    """A closed band round the head (circlet, crown)."""
    pts = []
    for k in range(n):
        t = 2 * PI * k / n
        p = head_pt(t if t <= PI else 2 * PI - t, z, H, off)
        if t > PI:
            p.x = -p.x
        pts.append(p)
    P.strap(b, pts, width, thick, mat, w_bone("DEF-head"), axis_a=Z, closed=True)
    return pts


def add_cloth_bones(rig):
    """The knight's six skirt chains, placed on this character's own skirt (P.SUR must already be set)."""
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = rig.data.edit_bones
    for nm, ang in zip(K.SK_NAMES, K.SK_ANG):
        for side, sgn in (("l", 1.0), ("r", -1.0)):
            prev = eb["DEF-hips"]
            for i in range(3):
                bn = eb.new("cloth_skirt_%s%s_%d" % (nm, side, i + 1))
                bn.head = P.sur_pt(sgn * D(ang), K.SK_Z[i], -0.02, folds=False)[0]
                bn.tail = P.sur_pt(sgn * D(ang), K.SK_Z[i + 1], -0.02, folds=False)[0]
                bn.parent, bn.use_connect, bn.use_deform = prev, False, True
                prev = bn
    bpy.ops.object.mode_set(mode="OBJECT")
    K.set_bones([b.name for b in rig.data.bones])


def gown(rig, name, mat, inset, hem, sleeve_mat=None, leg_mat=None, hands=True):
    """Body: a long gown or robe to the hem on the cloth chains, sleeves, legs beneath, and bare hands."""
    b = B(name)
    rings = P.torso_rings(inset, hem)
    for j, p in enumerate(rings[-1]):
        p.z = max(0.012, p.z + 0.006 * math.sin(j * 0.6))
    g_, f, _ = b.loft(rings, mat, K.w_cloth)
    b.lip(f, 0.005, only=lambda p: p.z < hem + 0.03)
    xs = [0.15, 0.20, 0.26, 0.33, 0.39, 0.425, 0.447, 0.466, 0.485, 0.507, 0.54, 0.60, 0.66, 0.71, 0.742]
    g_, f, _ = b.loft([P.arm_ring(x, 16) for x in xs], sleeve_mat or mat, w_upper, closed=True, dens=1.2)
    b.lip(f, 0.004, only=lambda p: p.x > 0.73)
    zs = [1.0, 0.85, 0.65, 0.572, 0.532, 0.49, 0.40, 0.26, 0.19, 0.12]
    b.loft([P.leg_ring(z, 10) for z in zs], leg_mat or mat, w_leg, closed=True, dens=0.4)
    if hands:
        E.hand(b, rig, "skin", "skin", dens=2.0, taper=0.07)
    b.mirror()
    return b.finish(rig, sharp_deg=75)


def shoes(rig, mat):
    b = B("shoes")
    rings = P.boot_rings(12)[3:]
    g_, f, isl = b.loft(rings, mat, w_leg, closed=True)
    b.cap(g_[-1], V((P.LEGX, -0.243, 0.024)), mat, w_leg, isl=isl, inside=V((P.LEGX, -0.15, 0.03)))
    b.mirror()
    return b.finish(rig)


def mantle(rig, name, cape_mat, fur_mat, sx, hem, t_front=105.0, clasp=None):
    """A fur shoulder cape with a long cape hanging from it down the back; an optional clasp at the chest."""
    b = B(name)
    n = 24
    rows = []
    for s in (0.05, 0.2, 0.4, 0.6, 0.8, 0.95, 1.03):
        row = []
        for j in range(n + 1):
            t = PI * j / n
            p = P.mantle_pt(t, min(s, 1.0), 0.014)
            p.x *= sx
            p.y = 0.02 + (p.y - 0.02) * (0.82 + 0.18 * sx)
            if s > 1.0:
                p.z -= 0.02
            if j == 0 or j == n:
                p.x = 0.0
            row.append(p)
        rows.append(row)
    g_, f, _ = b.loft(rows, fur_mat, w_upper, inside=V((0.05, 0.02, 1.35)))
    b.lip(f, 0.008)
    zs = [1.46, 1.40, 1.33, 1.26, 1.19, 1.115, 1.04, 0.965, 0.895, 0.825, 0.755, 0.685, 0.615, 0.545, 0.48, 0.42, 0.365, 0.33] + \
        [z for z in SKIRT_EXTRA if z >= hem - 1e-6]
    rows = []
    for z in zs:
        t0 = D(t_front)
        rows.append([P.sur_pt(t0 + (PI - t0) * j / 20, z, 0.022 + 0.02 * ss(1.3, 0.6, z))[0] for j in range(21)])
        rows[-1][-1].x = 0.0
    g_, f, _ = b.loft(rows, cape_mat, K.w_cloth, inside=V((0.0, 0.0, 0.8)))
    b.lip(f, 0.006)
    b.mirror()
    if clasp:
        p, nrm = P.sur_pt(0.0, 1.405, 0.03, folds=False)
        P.rivet(b, p, nrm, w_upper, K.new_island(clasp), r=0.032, h=0.012, mat=clasp)
        P.strap(b, [P.mantle_pt(D(a), 0.97, 0.02) * 1.0 for a in (-38, -20, 0, 20, 38)], 0.02, 0.004, clasp, w_upper,
                normals=[V((0, -1, 0.3)).normalized()] * 5)
    return b.finish(rig, sharp_deg=75)


def finish(name, rig, objs, mats, specs):
    """Export through the shared pipeline, then drop the cloth bones from every clip (the game simulates them)."""
    import os
    E.finish(name, rig, objs, mats, specs)
    import glb_fix
    out = E.OUT_OVERRIDE or os.path.join(E.ROOT, "game", "assets", "characters", name + ".glb")
    doc, binary = glb_fix.read_glb(out)
    cloth = {i for i, nd in enumerate(doc["nodes"]) if nd.get("name", "").startswith("cloth_")}
    for a in doc.get("animations", []):
        keep = [c for c in a["channels"] if c["target"].get("node") not in cloth]
        used = sorted({c["sampler"] for c in keep})
        remap = {s_: i for i, s_ in enumerate(used)}
        a["samplers"] = [a["samplers"][s_] for s_ in used]
        for c in keep:
            c["sampler"] = remap[c["sampler"]]
        a["channels"] = keep
    glb_fix.write_glb(out, doc, binary)
    E.log("cloth bones %d, removed from all clips" % len(cloth))


def skin_spec(tint, lip, eye_y, H, age=0.0):
    """Skin with warmer cheeks, coloured lips, darker under-eyes and painted brows; age adds blotch and lines."""
    fy = lambda x, z: front_y(x, z, H)
    spots = [(0.047, fy(0.047, 1.672) , 1.672, 0.026, 0.03, 0.022, (tint[0] * 1.02, tint[1] * 0.72, tint[2] * 0.70), 0.5),
             (0.0, fy(0.0, 1.636), 1.636, 0.022, 0.012, 0.0085, lip, 0.85),
             (EYE_X, fy(EYE_X, 1.700), 1.700, 0.016, 0.02, 0.006, (tint[0] * 0.62, tint[1] * 0.52, tint[2] * 0.58), 0.45),
             (0.033, fy(0.033, 1.7315) - 0.002, 1.7315 + 0.002, 0.021, 0.012, 0.0032, H["browcol"], 0.9)]
    return dict(tint=tint, tile="leather", ts=0.035, nstr=0.25 + 0.5 * age, var=0.10 + 0.12 * age, var2=(9.0, 0.06 + 0.08 * age),
                rough=0.55, metal=0.0, bump=(55.0, 0.0008 + 0.0022 * age, 0.7), spots=spots)


def eye_spec(ec, iris):
    y = ec.y - EYE_R
    return dict(tint=(0.80, 0.78, 0.74), rough=0.25, metal=0.0, var=0.0,
                spots=[(ec.x, y, ec.z, 0.0066, 0.006, 0.0066, iris, 1.0), (ec.x, y, ec.z, 0.0028, 0.006, 0.0028, (0.01, 0.01, 0.01), 1.0)])
