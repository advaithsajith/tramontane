"""Building blocks shared by the courtyard pieces: curtain-wall section, modelled
masonry (bossed blocks, quoins, voussoirs, copings), doors, roofs and timber.
Used by make_courtyard.py. Blender axes: X along the wall, -Y outside, Z up.
"""
import math
import random

from mathutils import Matrix, Vector

from common import TAU, Part, lerp, nz, pointed_arch, smoothstep, subdiv_poly

SAND = "large_sandstone_blocks_01"   # main wall faces, towers, keep, bossed blocks
DRESS = "medieval_blocks_03"         # dressed stone: quoins, surrounds, copings, steps, plinths, paving
RUB = "medieval_blocks_05"           # squared rubble: infill, repair patches, well shaft
COBBLE = "cobblestone_floor_04"
MUD = "brown_mud_dry"
TILE = "clay_roof_tiles_02"
PLANK = "old_planks_02"
STUD = "medieval_wood"
BEAM = "dark_wooden_planks"
LINEN = "rough_linen"
IRON = "iron"
ROPE = "rope"


def T(v):
    return Matrix.Translation(Vector(v))


def Rz(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Z")


def Rx(deg):
    return Matrix.Rotation(math.radians(deg), 4, "X")


def Ry(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Y")


def rs(rng):
    return (rng.random(), rng.random())


# --------------------------------------------------------------------------
# Curtain wall cross-section
# --------------------------------------------------------------------------
WALL_H = 9.0     # wall-walk level
HT = 1.0         # half thickness
PAR_T = 0.5      # parapet thickness
SILL = 9.95      # crenel sill
MER_TOP = 11.0   # merlon top (the sloped cap adds 0.2)
BAT_H = 2.2      # height of the battered base
BAT_OUT = 0.55   # how far the batter steps out at ground level
BAT_A = math.atan2(BAT_OUT, BAT_H)
OVER = 0.32      # wall-walk overhang on the courtyard side
SUNK = 0.25      # how far masonry continues below ground
CH = 0.03
FOOT_Y = -HT - BAT_OUT * (BAT_H + SUNK) / BAT_H
PROFILE_EDGE = 0.4
WALK_MID = (-HT + PAR_T + HT + OVER) / 2.0  # centre line of the wall-walk (y)
STRING = [(0.01, -0.09), (-0.05, -0.08), (-0.085, -0.03), (-0.085, 0.03), (-0.05, 0.08), (0.01, 0.09)]
# course lines of the bossed base, shared by every piece so courses run through
OUT_Z = [-0.12, 0.42, 0.84, 1.26, 1.68, 2.09]          # on the batter
OUT_Z2 = [2.31, 2.73, 3.15]                             # above the string course
IN_Z = [-0.12, 0.40, 0.82, 1.24, 1.66, 2.08, 2.50, 2.92]
BOSS_TOP = 3.15


def wall_profile():
    return [(FOOT_Y, -SUNK), (HT, -SUNK), (HT, WALL_H - 0.34), (HT + OVER, WALL_H - 0.22),
            (HT + OVER, WALL_H - CH), (HT + OVER - CH, WALL_H), (-HT + PAR_T, WALL_H),
            (-HT + PAR_T, SILL - CH), (-HT + PAR_T - CH, SILL), (-HT + CH, SILL - 0.04),
            (-HT, SILL - 0.04 - CH), (-HT, BAT_H)]


def wall_field(x, y, z):
    """Slow undulation of the masonry, periodic every 6 m along the wall so sections tile."""
    th = x / 6.0 * TAU
    cx, sx = math.cos(th) * 0.5, math.sin(th) * 0.5
    q = z * 0.4 + y * 0.31
    dy = 0.026 * nz(cx, sx, q) + 0.009 * nz(cx * 3 + 5.0, sx * 3 + 3.0, q * 2.6)
    dz = 0.008 * nz(cx * 2 + 11.0, sx * 2 + 7.0, q * 1.5 + 2.0)
    return dy, dz


def wall_disp(co):
    dy, dz = wall_field(co.x, co.y, co.z)
    return (0.0, dy, dz)


def pnoise(x, f, a, b, period=6.0):
    """Noise that repeats every `period` metres along x."""
    th = x / period * TAU
    r = period * f / TAU
    return nz(math.cos(th) * r + a, math.sin(th) * r, b)


def out_face(x, z, h, fx=None):
    """Point on the outside face (battered below BAT_H), raised h along the face normal."""
    if z < BAT_H:
        y = -HT - BAT_OUT * (BAT_H - z) / BAT_H
        ny, nzv = -math.cos(BAT_A), math.sin(BAT_A)
    else:
        y, ny, nzv = -HT, -1.0, 0.0
    dy, dz = wall_field(x if fx is None else fx, y, z)
    return (x, y + dy + ny * h, z + dz + nzv * h)


def in_face(x, z, h):
    dy, dz = wall_field(x, HT, z)
    return (x, HT + dy + h, z + dz)


# --------------------------------------------------------------------------
# Modelled masonry
# --------------------------------------------------------------------------
def stone(pc, lo, hi, mat=DRESS, bevel=0.018, chip=0.25, jit=0.003, xf=None, **kw):
    """One dressed block: chipped, bevelled, nudged, with its own bit of texture."""
    rng = pc.rng
    p = Part().box(lo, hi)
    if chip:
        p.chip(rng, chip, 0.045)
    if bevel:
        p.bevel(bevel)
    if jit:
        p.jitter(rng, jit)
    pc.add(p, mat, xf=xf, shift=rs(rng), **kw)


def seam_table(face, k):
    """The block that straddles a section joint on course k spans [joint-a, joint+b]; each
    neighbour models its half with the same boss height so the two halves read as one stone."""
    r = random.Random(7000 + 31 * k + (0 if face == "out" else 977))
    a = (0.22 if k % 2 == 0 else 0.48) + 0.05 * r.random()
    b = 0.72 - a + 0.05 * r.random()
    return a, b, 0.05 + 0.02 * r.random()


BOSS_J, BOSS_M = 0.012, 0.045


def boss_block(pc, to3d, u0, u1, v0, v1, h, open_l=False, open_r=False, flip=False, mat=SAND, tilt=0.0, **uvkw):
    """One rusticated block: a drafted margin and a rough pillow standing h proud of the face.
    to3d(u, v, height) maps face coordinates to space."""
    rng = pc.rng
    j, m = BOSS_J, BOSS_M
    if u1 - u0 < 0.3:
        m = 0.025
    nu = max(1, round((u1 - u0) / 0.36))
    ua = u0 if open_l else u0 + j + m
    ub = u1 if open_r else u1 - j - m
    cols = []
    if not open_l:
        cols.append((u0 + j, "b"))
    for i in range(nu + 1):
        seam = (i == 0 and open_l) or (i == nu and open_r)
        cols.append((lerp(ua, ub, i / nu), "s" if seam else "i"))
    if not open_r:
        cols.append((u1 - j, "b"))
    vs = [v0 + j, v0 + j + m, (v0 + v1) / 2, v1 - j - m, v1 - j]
    p = Part()
    grid = []
    um = (u0 + u1) / 2
    for (u, kind) in cols:
        col = []
        for jv, v in enumerate(vs):
            if kind == "b" or jv in (0, 4):
                hh = 0.0
            elif kind == "s":
                hh = h * (0.9 if jv == 2 else 0.8)
            else:
                hh = h * (0.68 + 0.42 * rng.random()) * (1.0 + tilt * (u - um))
            col.append(p.v(to3d(u, v, hh)))
        grid.append(col)
    for i in range(len(grid) - 1):
        for jv in range(4):
            q = [grid[i][jv], grid[i + 1][jv], grid[i + 1][jv + 1], grid[i][jv + 1]]
            p.f(q[::-1] if flip else q)
    pc.add(p, mat, keep_normals=True, shift=rs(rng), **uvkw)


def boss_rows(pc, to3d, x0, x1, zs, face, excl=(), miss=0.0, loose=0.0, ends=(True, True), flip=False,
              mat=SAND, k0=0, wmin=0.5, wmax=1.05, **uvkw):
    """Courses of bossed blocks between x0 and x1. excl: (x0, x1, z0, z1) areas kept clear."""
    rng = pc.rng
    for k in range(len(zs) - 1):
        z0, z1 = zs[k], zs[k + 1]
        a, b, hk = seam_table(face, k + k0)
        spans = []
        xl, xr = x0, x1
        if ends[0]:
            spans.append([x0, x0 + b, True, False])
            xl = x0 + b
        if ends[1]:
            xr = x1 - a
        x = xl
        while x < xr - 1e-6:
            w = rng.uniform(wmin, wmax)
            if xr - (x + w) < 0.4:
                w = xr - x
            spans.append([x, x + w, False, False])
            x += w
        if ends[1]:
            spans.append([x1 - a, x1, False, True])
        for (s0, s1, ol, orr) in spans:
            parts = [[s0, s1, ol, orr]]
            for (e0, e1, ez0, ez1) in excl:
                if ez0 < z1 - 0.06 and ez1 > z0 + 0.06:
                    nxt = []
                    for (c0, c1, cl, cr) in parts:
                        if e1 <= c0 or e0 >= c1:
                            nxt.append([c0, c1, cl, cr])
                            continue
                        if e0 - c0 > 0.2:
                            nxt.append([c0, e0, cl, False])
                        if c1 - e1 > 0.2:
                            nxt.append([e1, c1, False, cr])
                    parts = nxt
            for (c0, c1, cl, cr) in parts:
                mid = not (cl or cr)
                if mid and rng.random() < miss:
                    continue
                hh = hk if not mid else hk * rng.uniform(0.85, 1.25)
                tilt = 0.0
                if mid and rng.random() < loose:
                    hh *= 1.6
                    tilt = rng.uniform(-0.6, 0.6)
                boss_block(pc, to3d, c0, c1, z0, z1, hh, cl, cr, flip, mat, tilt, **uvkw)


def cordon(pc, pts, x0, x1, disp=None, mat=DRESS):
    """A string course cut into separate stones. pts: (y, z) profile."""
    rng = pc.rng
    x = x0
    while x < x1 - 1e-6:
        w = rng.uniform(0.7, 1.25)
        if x1 - (x + w) < 0.5:
            w = x1 - x
        a = x + (0.004 if x > x0 + 1e-6 else 0.0)
        b = x + w - (0.004 if x + w < x1 - 1e-6 else 0.0)
        o = rng.uniform(-0.005, 0.005)
        s = Part().prism([(y, z + o) for (y, z) in pts], "x", a, b, n=max(1, round(w / 0.5)))
        if disp:
            s.displace(disp)
        pc.add(s, mat, shift=rs(rng))
        x += w


def merlon(pc, pos, rot, w, t=0.49, z0=SILL - 0.12, z1=MER_TOP, slit=False, mat=SAND, capmat=DRESS, fancy=True):
    """One merlon with a sloped cap of two coping stones. Canonical: outer face toward -Y."""
    rng = pc.rng
    m = Part().box((-w / 2, -t / 2, z0), (w / 2, t / 2, z1))
    if slit:
        m.cut(Part().prism([(-0.035, -t / 2 - 0.2), (0.035, -t / 2 - 0.2), (0.16, t / 2 + 0.1), (-0.16, t / 2 + 0.1)],
                           "z", z0 + 0.27, z0 + 0.97))
    if fancy:
        m.chip(rng, 0.25, 0.05)
        m.bevel(0.02)
    xf = T(pos) @ Rz(rot + rng.uniform(-0.7, 0.7))
    pc.add(m, mat, xf=xf, shift=rs(rng))
    e = 0.05
    zc = z1 - 0.01
    split = rng.uniform(-0.2, 0.2) * w if fancy else None
    for xa, xb in (((-w / 2 - e, split - 0.003), (split + 0.003, w / 2 + e)) if fancy else ((-w / 2 - e, w / 2 + e),)):
        dz = rng.uniform(-0.006, 0.006)
        cap = Part().hexa([(xa, -t / 2 - e, zc), (xb, -t / 2 - e, zc), (xb, t / 2 + e, zc), (xa, t / 2 + e, zc),
                           (xa, -t / 2 - e, z1 + 0.07 + dz), (xb, -t / 2 - e, z1 + 0.07 + dz),
                           (xb, t / 2 + e, z1 + 0.20 + dz), (xa, t / 2 + e, z1 + 0.20 + dz)])
        if fancy:
            cap.chip(rng, 0.2, 0.035)
            cap.bevel(0.015)
        pc.add(cap, capmat, xf=xf, shift=rs(rng))


def voussoirs(pc, w, base, spring, mat=DRESS, k=0.9, n=6, thick=0.32, proud=0.045, depth=0.25, xf=None, jambs=True,
              key=True, jamb_w=(0.46, 0.30), bevel=0.015):
    """Individually modelled arch stones, a keystone and jamb stones round a pointed opening.
    Canonical: arch in the XZ plane, wall face at y=0, stones stand proud toward -Y."""
    rng = pc.rng
    half = w / 2.0
    R = k * w
    c = R - half
    a_end = math.acos(c / R)
    kw_ = min(0.12, 0.2 * w) if key else 0.0
    a_key = a_end - (kw_ / R if key else 0.0)
    for side in (1, -1):
        for i in range(n):
            g = 0.006
            t0 = a_key * i / n + g
            t1 = a_key * (i + 1) / n - (g if (i < n - 1 or key) else 0.0)
            r1 = R + thick * rng.uniform(0.9, 1.1)

            def P(r, t, y):
                return (side * (-c + r * math.cos(t)), y, spring + r * math.sin(t))

            pr = proud * rng.uniform(0.75, 1.25)
            st = Part().hexa([P(R, t0, -pr), P(r1, t0, -pr), P(r1, t0, depth), P(R, t0, depth),
                              P(R, t1, -pr), P(r1, t1, -pr), P(r1, t1, depth), P(R, t1, depth)])
            st.normals()
            if bevel:
                st.bevel(bevel)
            st.jitter(rng, 0.003)
            pc.add(st, mat, xf=xf, shift=rs(rng))
        if jambs:
            z = base
            j = 0
            while z < spring - 0.05:
                h = min(rng.uniform(0.36, 0.5), spring - z)
                if spring - (z + h) < 0.18:
                    h = spring - z
                wd = jamb_w[j % 2] * rng.uniform(0.92, 1.08)
                pr = proud * rng.uniform(0.75, 1.25)
                x0, x1 = side * half, side * (half + wd)
                st = Part().box((min(x0, x1), -pr, z + 0.006), (max(x0, x1), depth, z + h - 0.006))
                st.chip(rng, 0.15, 0.03)
                st.bevel(0.015)
                st.jitter(rng, 0.003)
                pc.add(st, mat, xf=xf, shift=rs(rng))
                z += h
                j += 1
    if key:
        apex = spring + R * math.sin(a_end)
        zi = spring + R * math.sin(a_key)
        pr = proud * 1.5
        ks = Part().hexa([(-kw_, -pr, zi - 0.02), (kw_, -pr, zi - 0.02), (kw_, depth, zi - 0.02), (-kw_, depth, zi - 0.02),
                          (-kw_ * 1.5, -pr, apex + thick + 0.07), (kw_ * 1.5, -pr, apex + thick + 0.07),
                          (kw_ * 1.5, depth, apex + thick + 0.07), (-kw_ * 1.5, depth, apex + thick + 0.07)])
        if bevel:
            ks.bevel(bevel)
        pc.add(ks, mat, xf=xf, shift=rs(rng))


def slit_surround(pc, xf, h=1.6, mat=DRESS, g=0.17):
    """Dressed stones framing an arrow slit. Canonical: slit along Z centred on the origin,
    wall face at y=0, outside toward -Y."""
    rng = pc.rng
    pr, dp = 0.03, 0.14
    for z0, z1 in ((-h / 2 - 0.25, -h / 2 - 0.008), (h / 2 + 0.008, h / 2 + 0.25)):
        stone(pc, (-0.44, -pr * 1.2, z0), (0.44, dp, z1), mat, bevel=0.014, chip=0.2, xf=xf)
    z = -h / 2
    j = 0
    while z < h / 2 - 0.05:
        hh = min(rng.uniform(0.34, 0.48), h / 2 - z)
        if h / 2 - (z + hh) < 0.16:
            hh = h / 2 - z
        for s in (-1, 1):
            w = 0.19 if (j + (1 if s > 0 else 0)) % 2 == 0 else 0.31
            x0, x1 = s * g, s * (g + w)
            stone(pc, (min(x0, x1), -pr * rng.uniform(0.7, 1.2), z + 0.005), (max(x0, x1), dp, z + hh - 0.005), mat,
                  bevel=0.012, chip=0.15, xf=xf)
        z += hh
        j += 1


def sill(pc, cx, hw, z, y, sgn, streak=True):
    """Sloped sill stone under a window in a wall face at `y` whose outward normal is sgn*Y."""
    a, b = y - sgn * 0.05, y + sgn * 0.11
    st = Part().hexa([(cx - hw, a, z - 0.32), (cx + hw, a, z - 0.32), (cx + hw, b, z - 0.32), (cx - hw, b, z - 0.32),
                      (cx - hw, a, z - 0.12), (cx + hw, a, z - 0.12), (cx + hw, b, z - 0.19), (cx - hw, b, z - 0.19)])
    st.normals()
    st.chip(pc.rng, 0.15, 0.03)
    st.bevel(0.012)
    pc.add(st, DRESS, shift=rs(pc.rng))
    if streak:
        pc.streak((cx, y, z - 0.3), (1, 0, 0), hw + 0.05, 2.6, 0.26)


def step_slab(pc, w, g, h, xf, mat=DRESS, wear=0.04, ns=8):
    """One worn stone step with a rounded nosing and a dished tread. Canonical: width along X
    centred, tread from y=0 (back) to y=g (nosing), top at z=0, block goes down to -h."""
    rng = pc.rng
    xc = rng.uniform(-0.15, 0.15) * w
    wr0 = wear * rng.uniform(0.5, 1.2)
    rings = []
    NS = ns
    for s in range(NS + 1):
        x = lerp(-w / 2, w / 2, s / NS)
        wr = wr0 * math.exp(-((x - xc) / (0.28 * w)) ** 2)
        rings.append([(x, 0.0, -h), (x, g + 0.015, -h), (x, g + 0.018, -0.10), (x, g + 0.028, -0.055 - wr * 0.3),
                      (x, g + 0.012, -0.018 - wr * 0.7), (x, g - 0.045, -wr * 0.95 - 0.003), (x, g * 0.45, -wr * 1.1),
                      (x, 0.0, -wr * 0.5)])
    p = Part().loft(rings)
    p.jitter(rng, 0.004)
    pc.add(p, mat, xf=xf, shift=rs(rng))


def studs(pc, pts, xf=None, r=0.026, out=(0, -1, 0)):
    """Forged nail heads: little iron pyramids at the given points, pointing along `out`."""
    o = Vector(out)
    for p in pts:
        p = Vector(p)
        pc.add(Part().cyl(p, p + o * (r * 1.1), r, r * 0.05, segs=4, caps=False), IRON, xf=xf)


def strap_hinge(pc, p, length, xf=None, width=0.07, out=(0, -1, 0), along=(1, 0, 0)):
    """Forged strap hinge: a tapering strap with a split, curled tip. Starts at p."""
    o = Vector(out).normalized()
    a = Vector(along).normalized()
    up = o.cross(a)
    p = Vector(p)
    e = p + a * length
    pc.add(Part().beam(p + o * 0.008, e + o * 0.008, 0.016, width, up=tuple(up), seg=0, taper=0.55), IRON, xf=xf)
    for s in (-1, 1):
        pc.add(Part().beam(e - a * 0.02 + o * 0.007, e + a * 0.09 + up * (s * 0.075) + o * 0.007, 0.014, 0.03,
                           up=tuple(up), seg=0, taper=0.5), IRON, xf=xf)
    studs(pc, [p + a * (length * f) + o * 0.015 for f in (0.12, 0.45, 0.8)], xf=xf, r=0.014, out=tuple(o))


def plank_door(pc, w, base, spring, k, n, xf, thick=0.08, mat=STUD, straps=(0.3, 0.72), stud_rows=False):
    """Arched plank door with strap hinges. Canonical: in the XZ plane, front toward -Y at y=0."""
    arch, apex = pointed_arch(w, base, spring, k, n)
    leaf = Part().prism(arch, "y", 0.0, thick)
    pc.add(leaf, mat, xf=xf)
    for f in straps:
        z = lerp(base, spring, f)
        strap_hinge(pc, (-w / 2 + 0.03, 0.0, z), w * 0.72, xf=xf, width=0.075 if w > 1.2 else 0.055)
    if stud_rows:
        pts = []
        z = base + 0.22
        row = 0
        while z < apex - 0.25:
            x = -w / 2 + 0.14 + (0.1 if row % 2 else 0.0)
            while x < w / 2 - 0.1:
                if z < spring or abs(x) < (w / 2) * (1 - ((z - spring) / (apex - spring)) ** 1.3) - 0.1:
                    pts.append((x, 0.0, z))
                x += 0.21
            z += 0.33
            row += 1
        studs(pc, pts, xf=xf, r=0.022)
    ring = Part().lathe([(0.055, -0.008), (0.075, -0.008), (0.075, 0.008), (0.055, 0.008)], 10, closed_profile=True)
    ring.xform(T((w * 0.3, -0.03, lerp(base, spring, 0.55))) @ Rx(90))
    pc.add(ring, IRON, xf=xf)
    pc.add(Part().cyl((w * 0.3, 0.0, lerp(base, spring, 0.55) + 0.065), (w * 0.3, -0.035, lerp(base, spring, 0.55) + 0.065),
                      0.02, 0.012, segs=5), IRON, xf=xf)


def peg(pc, p, axis, r=0.014, length=0.05):
    """A trenail head standing proud of a timber joint."""
    p = Vector(p)
    a = Vector(axis).normalized()
    pc.add(Part().cyl(p, p + a * length, r, r * 0.8, segs=5), BEAM, uv="grain", axis=tuple(a))


# --------------------------------------------------------------------------
# Roofs
# --------------------------------------------------------------------------
def tile_run(part, rng, p0, down, nrm, length, r=0.07, tile=0.42, lift=0.0):
    """A line of overlapping half-round cover tiles laid from p0 down the slope."""
    p0 = Vector(p0)
    d = Vector(down).normalized()
    n = Vector(nrm).normalized()
    s = n.cross(d)
    k = max(1, round(length / tile))
    tl = length / k
    for i in range(k):
        a = p0 + d * (tl * i - 0.03)
        b = p0 + d * (tl * (i + 1))
        ra, rb = r * 0.82, r * 1.0          # each tile is wider at its lower end and laps the next
        ha, hb = lift + r * 0.55, lift + r * 0.25
        rings = []
        for (c, rr, hh) in ((a, ra, ha), (b, rb, hb)):
            rr *= rng.uniform(0.94, 1.06)
            rings.append([tuple(c + s * (rr * math.cos(t)) + n * (hh + rr * 0.8 * math.sin(t)))
                          for t in (0.0, math.pi * 0.28, math.pi * 0.5, math.pi * 0.72, math.pi)])
        part.loft(rings, caps=False, closed=False)
        # close the lower end so it reads as a tile mouth
        vs = [part.v(q) for q in rings[1]]
        part.f(vs)


def cone_roof(pc, center, r, z0, apex, segs=24, drum_r=None, drum_z=None, ribs=36, drum_mat=SAND):
    """Low conical tile roof: underlay cone, radial runs of cover tiles, eave tiles, rafter ends."""
    rng = pc.rng
    cx, cy = center
    if drum_r:
        d = Part().lathe([(0, drum_z), (drum_r, drum_z), (drum_r, z0 + 0.02), (0, z0 + 0.02)], segs, center=center)
        pc.add(d, drum_mat, uv="cyl", center=center, radius=drum_r, mult=3)
    cone = Part().lathe([(0, z0 - 0.03), (r - 0.04, z0 - 0.03), (r, z0 + 0.04), (0, apex)], segs, center=center,
                        max_edge=1.0)

    def sag(co):
        rr = math.hypot(co.x - cx, co.y - cy)
        if co.z > z0 + 0.03 and rr > 0.01:
            a = math.atan2(co.y - cy, co.x - cx)
            return (0, 0, -0.08 * math.sin(math.pi * min(1.0, rr / r)) * (0.8 + 0.3 * nz(math.cos(a), math.sin(a), 0.5)))
        return (0, 0, 0)

    cone.displace(sag)
    pc.add(cone, TILE, uv="slope")
    slope = math.hypot(r, apex - z0)
    down = Vector((r, 0, -(apex - z0 - 0.04))).normalized()
    nrm = Vector((-(down.z), 0, down.x))
    tiles = Part()
    for i in range(ribs):
        frac = 0.9 if i % 4 == 0 else (0.62 if i % 2 == 0 else 0.36)
        run = Part()
        top = Vector((0, 0, apex)) + down * (slope * (1 - frac))
        tile_run(run, rng, top, down, nrm, slope * frac + 0.06, r=0.065 if frac < 0.9 else 0.08, tile=0.4)
        run.xform(T((cx, cy, 0)) @ Rz(360.0 * i / ribs + rng.uniform(-1.2, 1.2)))
        tiles.join(run)
    tiles.displace(sag)
    pc.add(tiles, TILE, uv="slope", keep_normals=True, shift=rs(rng))
    # rafter feet under the eave
    for i in range(segs):
        a = TAU * (i + 0.5) / segs
        d = Vector((math.cos(a), math.sin(a), 0))
        c = Vector((cx, cy, 0))
        p0 = c + d * (r - 0.55) + Vector((0, 0, z0 - 0.09 + 0.55 * (apex - z0) / r))
        p1 = c + d * (r + 0.07) + Vector((0, 0, z0 - 0.09 - 0.07 * (apex - z0) / r))
        pc.timber(tuple(p0), tuple(p1), 0.07, 0.09, BEAM, bevel=0, wob=0.003)
    cap = Part().lathe([(0, apex - 0.22), (0.2, apex - 0.2), (0.16, apex - 0.06), (0, apex + 0.02)], 10, center=center)
    pc.add(cap, DRESS, uv="cyl", center=center, radius=0.2)
    fin = Part().lathe([(0, apex - 0.06), (0.07, apex - 0.02), (0.09, apex + 0.1), (0.04, apex + 0.2),
                        (0.05, apex + 0.27), (0, apex + 0.46)], 8, center=center)
    pc.add(fin, IRON, uv="cyl", center=center, radius=0.1)


def tiled_pitch(pc, x0, x1, top, y_top, y_eave, slope, thick=0.07, verge=True, step=0.235, tile=0.43, cell=0.5):
    """A mono-pitch tile roof falling toward +Y: underlay slab, runs of cover tiles, verge and
    head courses. `top` is the height of the slab underside at y_top; slope is rise per metre."""
    rng = pc.rng
    Ls = math.hypot(y_eave - y_top, slope * (y_eave - y_top))
    ang = math.degrees(math.atan(slope))
    M = T((0, y_top, top)) @ Rx(-ang)
    slab = Part().gbox((x0, 0, 0), (x1, Ls, thick), cell)

    def sag(co):
        v = max(0.0, min(1.0, co.y / Ls))
        dz = -0.06 * math.sin(math.pi * v) * (0.6 + 0.4 * nz(co.x * 0.4, 0.0, 3.0)) + 0.014 * nz(co.x * 1.5, co.y * 1.5, 0.0)
        dz -= 0.03 * smoothstep(0.75, 1.0, v) * (0.5 + 0.5 * nz(co.x * 0.8, 2.0, 1.0))
        return (0.0, 0.0, dz)

    slab.displace(sag)
    slab.xform(M)
    pc.add(slab, TILE, uv="slope")
    tiles = Part()
    x = x0 + 0.11
    while x < x1 - 0.05:
        over = rng.uniform(0.02, 0.09)
        tile_run(tiles, rng, (x + rng.uniform(-0.012, 0.012), rng.uniform(0.0, 0.05), thick), (0, 1, 0), (0, 0, 1),
                 Ls + over, r=0.075 if step < 0.3 else 0.095, tile=tile)
        x += step
    # head course along the top edge, laid across
    x = x0
    while x < x1 - 0.2:
        tile_run(tiles, rng, (x, 0.06, thick + 0.05), (1, 0, 0), (0, 0, 1), min(0.45, x1 - x), r=0.1, tile=0.45)
        x += 0.45
    tiles.displace(sag)
    tiles.xform(M)
    pc.add(tiles, TILE, uv="slope", keep_normals=True)
    return M, Ls


def straw(pc, cx, cy, r, h, z=0.0, seed=0, squash=1.0):
    """A heap of straw: a lumpy mound with a ragged skirt."""
    rng = pc.rng
    p = Part()
    NS, NR = 14, 4
    top = p.v((cx, cy, z + h))
    rings = []
    for j in range(1, NR + 1):
        f = j / NR
        ring = []
        for s in range(NS):
            a = TAU * s / NS
            rr = r * f * (0.8 + 0.4 * nz(math.cos(a) * 2 + seed, math.sin(a) * 2, f * 2)) * (1.0 if j < NR else rng.uniform(0.9, 1.3))
            zz = z + h * (1 - f ** 1.6) * (0.85 + 0.3 * nz(a * 1.3 + seed, f * 3, 1.0))
            ring.append(p.v((cx + rr * math.cos(a), cy + rr * math.sin(a) * squash, max(z - 0.02, zz))))
        rings.append(ring)
    for s in range(NS):
        p.f([top, rings[0][s], rings[0][(s + 1) % NS]])
    for a, b in zip(rings[:-1], rings[1:]):
        for s in range(NS):
            t = (s + 1) % NS
            p.f([a[s], b[s], b[t], a[t]])
    pc.add(p, ROPE, keep_normals=True, shift=rs(rng))


def rope_coil(pc, c, r=0.2, turns=4, thick=0.022, axis="z"):
    """A coil of rope: stacked rings."""
    for i in range(turns):
        rr = r * (1.0 - 0.04 * i)
        ring = Part().lathe([(rr - thick, 0), (rr, -thick), (rr + thick, 0), (rr, thick)], 12, closed_profile=True)
        M = T((c[0], c[1], c[2] + thick * 1.7 * i)) if axis == "z" else T((c[0], c[1] + thick * 1.7 * i, c[2])) @ Rx(90)
        ring.xform(M @ Rz(pc.rng.uniform(0, 30)))
        pc.add(ring, ROPE)
