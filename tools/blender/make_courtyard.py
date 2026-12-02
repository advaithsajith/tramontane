"""Build the Tramontane castle-courtyard kit from nothing and export one .glb per piece.

  blender -b --factory-startup --python tools/blender/make_courtyard.py [-- --only a,b]

Writes game/assets/courtyard/<piece>.glb, kit.json and layout.json, and prints a
table of piece, triangles, material slots. Blender axes while modelling: X along
the wall, -Y outside (enemy) face, +Y courtyard face, Z up, origin on the ground.
Shared masonry, roof and timber builders live in courtyard_parts.py and common.py.
"""
import json
import math
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402,F401
from mathutils import Vector  # noqa: E402

import common as C  # noqa: E402
from common import TAU, Part, Piece, lerp, nz, pointed_arch, smoothstep, subdiv_poly  # noqa: E402
from courtyard_parts import *  # noqa: E402,F401,F403
from courtyard_parts import (BAT_H, BAT_A, BOSS_TOP, CH, FOOT_Y, HT, IN_Z, MER_TOP, OUT_Z, OUT_Z2, OVER, PAR_T,  # noqa: E402
                             PROFILE_EDGE, SILL, STRING, SUNK, WALK_MID, WALL_H, Rx, Ry, Rz, T, boss_block,
                             boss_rows, cone_roof, cordon, in_face, merlon, out_face, peg, plank_door, pnoise,
                             rope_coil, rs, seam_table, sill, slit_surround, step_slab, stone, strap_hinge, straw,
                             studs, tile_run, tiled_pitch, voussoirs, wall_disp, wall_field, wall_profile)
from courtyard_parts import BEAM, COBBLE, DRESS, IRON, LINEN, MUD, PLANK, ROPE, RUB, SAND, STUD, TILE  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "courtyard")
PLANAR_XZ = dict(uv="planar", axes=((1, 0, 0), (0, 0, 1)))


def no_bottom(part):
    part.delete_faces(lambda c, n: n.z < -0.9 and c.z < -SUNK + 0.02)


# --------------------------------------------------------------------------
# Curtain walls
# --------------------------------------------------------------------------
BASE = dict(seed=11, loops=(0.0,), put_out=(0.75, 2.25, 3.75, 5.25), put_low=(), put_in=(2.25, 5.25), miss=0.0,
            loose=0.0, arch=None, patch=None, stubs=(), hoist=None, uv=(0.3, 1.125), moss=(0.2, 0.2), slit_m=1)
VARIANTS = {
    "": BASE,
    # a: two ground-level arrow loops in arched embrasures
    "_a": dict(BASE, seed=101, loops=(-1.5, 1.5), put_out=(0.6, 1.9, 3.3, 4.6), put_in=(1.2, 4.2), miss=0.02,
               uv=(0.0, 0.0), moss=(0.35, 0.25), slit_m=0),
    # b: a blocked-up arch on the courtyard side, two rows of putlog holes, stones missing
    "_b": dict(BASE, seed=202, loops=(), put_out=(1.1, 2.6, 4.1, 5.5), put_low=(1.1, 4.1), put_in=(0.9, 5.1),
               miss=0.07, loose=0.03, arch=0.3, uv=(0.62, 0.375), moss=(0.55, 0.3), slit_m=2),
    # c: one loop, a rubble repair, beam stubs and a hoist beam, loose stones, damp courtyard face
    "_c": dict(BASE, seed=303, loops=(1.25,), put_out=(0.9, 2.0, 3.9, 5.0), put_in=(4.6,), miss=0.03, loose=0.09,
               patch=(-2.75, -0.7, 3.5, 5.5), stubs=(0.9, 3.9), hoist=-1.7, uv=(1.13, 0.75), moss=(0.3, 0.75),
               slit_m=1),
}
STAIR_VAR = dict(BASE, seed=12, loops=(), put_in=(), uv=(0.45, 0.0), moss=(0.4, 0.3), miss=0.03)


def wall_mat(c, n):
    if n.z > 0.7 and WALL_H - 0.1 < c.z < WALL_H + 0.1:
        return DRESS
    return SAND


def build_wall(pc, x0, x1, var, skip_corbel=None, cover=()):
    """Curtain wall from x0 to x1 (multiples of 6 m keep the merlon rhythm)."""
    rng = pc.rng
    L = x1 - x0
    mods = [x0 + 3.0 + 6.0 * i for i in range(round(L / 6.0))]
    body = Part().prism(wall_profile(), "x", x0, x1, n=round(L / 0.3), max_edge=PROFILE_EDGE)
    within, excl_out, excl_in = [], [], list(cover)
    loops = [mc + lx for mc in mods for lx in var["loops"]]
    for cx in loops:
        # splayed, arched embrasure on the courtyard side narrowing to a slit through the batter
        nin = pointed_arch(1.1, 0.7, 2.0, 0.9, 4, cx)[0]
        nout = pointed_arch(0.14, 0.9, 1.82, 0.9, 4, cx)[0]
        body.cut(Part().loft([[(x, 1.4, z) for x, z in nin], [(x, -0.45, z) for x, z in nout]]))
        body.cut(Part().box((cx - 0.045, -2.2, 0.95), (cx + 0.045, -0.3, 1.9)))
        within.append(((cx - 0.7, 0.5, 0.5), (cx + 0.7, 1.5, 3.0)))
        pc.streak((cx, -1.2, 0.95), (1, 0, 0), 0.22, 1.0, 0.3)
        excl_out.append((cx - 0.52, cx + 0.52, 0.62, 2.2))
        excl_in.append((cx - 1.06, cx + 1.06, 0.45, 3.3))
    arches = [mc + var["arch"] for mc in mods] if var["arch"] is not None else []
    for cx in arches:
        ap, apex = pointed_arch(2.3, -0.4, 1.5, 0.9, 6, cx)
        body.cut(Part().prism(ap, "y", HT - 0.13, HT + 0.4))
        excl_in.append((cx - 1.7, cx + 1.7, -0.3, apex + 0.5))
    holes = Part()
    for mc in mods:
        for px in var["put_out"]:
            x = mc - 3.0 + px
            holes.box((x - 0.07, -1.5, 8.16), (x + 0.07, -0.68, 8.30))
            pc.streak((x, -HT, 8.16), (1, 0, 0), 0.13, 1.5, 0.2)
        for px in var["put_low"]:
            x = mc - 3.0 + px
            holes.box((x - 0.07, -1.5, 5.0), (x + 0.07, -0.68, 5.14))
            pc.streak((x, -HT, 5.0), (1, 0, 0), 0.13, 1.3, 0.2)
        for px in var["put_in"]:
            x = mc - 3.0 + px
            holes.box((x - 0.07, 0.7, 6.60), (x + 0.07, 1.5, 6.74))
            pc.streak((x, HT, 6.6), (1, 0, 0), 0.13, 1.3, 0.2)
    if holes.bm.verts:
        body.cut(holes)
    if within:
        body.bevel(0.025, within=within)
    body.tri_ngons()
    body.displace(wall_disp)
    no_bottom(body)
    pc.add(body, wall_mat, shift=var["uv"])

    for cx in loops:
        voussoirs(pc, 1.1, 0.7, 2.0, DRESS, k=0.9, n=4, thick=0.27, proud=0.055, depth=0.2, xf=T((cx, HT, 0)) @ Rz(180))
        stone(pc, (cx - 0.86, HT - 0.1, 0.50), (cx + 0.86, HT + 0.075, 0.70), DRESS, bevel=0.02)
        p = out_face(cx, 1.425, 0.0)
        slit_surround(pc, T(p) @ Rx(-math.degrees(BAT_A)), h=0.95, g=0.06)
    for cx in arches:
        # the blocking: squared rubble set back inside the old arch, a few stones standing proud
        inf = Part().prism(pointed_arch(2.36, -0.25, 1.5, 0.9, 6, cx)[0], "y", HT - 0.25, HT - 0.075)
        pc.add(inf, RUB, shift=rs(rng))
        apex = pointed_arch(2.3, 0, 1.5, 0.9, 6)[1]
        z = 0.02
        while z < apex - 0.5:
            h = rng.uniform(0.26, 0.38)
            hw = 1.1 if z + h < 1.5 else 1.1 * (1 - ((z + h - 1.5) / (apex - 1.5)) ** 1.4)
            x = cx - hw + rng.uniform(0.0, 0.2)
            while x < cx + hw - 0.3:
                w = min(rng.uniform(0.3, 0.6), cx + hw - x)
                if rng.random() < 0.8:
                    stone(pc, (x + 0.01, HT - 0.2, z + 0.01), (x + w - 0.01, HT - rng.uniform(0.015, 0.05), z + h - 0.01),
                          RUB, bevel=0.022, chip=0.3)
                x += w
            z += h
        voussoirs(pc, 2.3, 0.0, 1.5, DRESS, k=0.9, n=6, thick=0.3, proud=0.045, depth=0.2, xf=T((cx, HT, 0)) @ Rz(180))

    # string courses cut into stones: top of the batter, and under the parapet
    for zc in (BAT_H, WALL_H - 0.06):
        cordon(pc, [(-HT + a, zc + b) for a, b in STRING], x0, x1, disp=wall_disp)
    # stone water spouts draining the wall-walk, one per 6 m
    for mc in mods:
        x = mc - 1.0
        sp = Part().hexa([(x - 0.10, -HT - 0.50, WALL_H - 0.20), (x + 0.10, -HT - 0.50, WALL_H - 0.20),
                          (x + 0.12, -HT + 0.1, WALL_H - 0.12), (x - 0.12, -HT + 0.1, WALL_H - 0.12),
                          (x - 0.08, -HT - 0.52, WALL_H - 0.07), (x + 0.08, -HT - 0.52, WALL_H - 0.07),
                          (x + 0.12, -HT + 0.1, WALL_H + 0.06), (x - 0.12, -HT + 0.1, WALL_H + 0.06)])
        sp.chip(rng, 0.2, 0.03)
        sp.bevel(0.02)
        pc.add(sp, DRESS, shift=rs(rng))
        pc.streak((x, -HT, WALL_H - 0.2), (1, 0, 0), 0.3, 5.0, 0.32)
    # corbels under the wall-walk overhang
    cprof = [(HT - 0.03, WALL_H - 1.00), (HT + 0.09, WALL_H - 0.92), (HT + 0.14, WALL_H - 0.74),
             (HT + 0.15, WALL_H - 0.64), (HT + 0.24, WALL_H - 0.60), (HT + 0.31, WALL_H - 0.44),
             (HT + OVER + 0.012, WALL_H - 0.36), (HT + OVER + 0.012, WALL_H - 0.21), (HT - 0.03, WALL_H - 0.21)]
    x = x0 + 0.375
    while x < x1:
        if not (skip_corbel and skip_corbel(x)):
            cb = Part().prism(cprof, "x", x - 0.13, x + 0.13)
            cb.bevel(0.012, min_angle=40)
            cb.jitter(rng, 0.004)
            pc.add(cb, DRESS, shift=rs(rng))
        x += 0.75
    # merlons on a 2 m rhythm; crenels fall on the section joints and get sloped coping slabs
    k = 0
    x = x0 + 1.0
    while x < x1:
        merlon(pc, (x, -HT + PAR_T / 2, 0), 0.0, 1.3 + rng.uniform(-0.03, 0.03), slit=(k % 3 == var["slit_m"]))
        x += 2.0
        k += 1
    x = x0
    while x <= x1 + 1e-6:
        a, b = max(x0, x - 0.335), min(x1, x + 0.335)
        ya, yb = -HT - 0.045, -HT + PAR_T + 0.03
        cp = Part().hexa([(a, ya, SILL - 0.03), (b, ya, SILL - 0.03), (b, yb, SILL - 0.03), (a, yb, SILL - 0.03),
                          (a, ya, SILL + 0.03), (b, ya, SILL + 0.03), (b, yb, SILL + 0.065), (a, yb, SILL + 0.065)])
        cp.bevel(0.014, skip=lambda e: all(min(abs(v.co.x - x0), abs(v.co.x - x1)) < 1e-4 for v in e.verts))
        pc.add(cp, DRESS, shift=rs(rng))
        pc.streak((x, -HT, SILL - 0.05), (1, 0, 0), 0.42, 3.4, 0.3)
        x += 2.0

    # bossed base: lower three metres of both faces
    boss_rows(pc, out_face, x0, x1, OUT_Z, "out", excl=excl_out, miss=var["miss"], loose=var["loose"], **PLANAR_XZ)
    boss_rows(pc, out_face, x0, x1, OUT_Z2, "out", excl=excl_out, miss=var["miss"], loose=var["loose"],
              k0=len(OUT_Z) - 1, **PLANAR_XZ)
    boss_rows(pc, in_face, x0, x1, IN_Z, "in", excl=excl_in, miss=var["miss"], loose=var["loose"], flip=True,
              **PLANAR_XZ)

    for mc in mods:
        if var["patch"]:
            px0, px1, pz0, pz1 = var["patch"]
            z = pz0
            while z < pz1 - 0.1:
                h = rng.uniform(0.3, 0.42)
                x = mc + px0 + rng.uniform(0, 0.45)
                xe = mc + px1 - rng.uniform(0, 0.45)
                while x < xe:
                    w = rng.uniform(0.35, 0.7)
                    dy = wall_field(x + w / 2, HT, z)[0]
                    stone(pc, (x + 0.008, HT - 0.1, z + 0.008), (x + w - 0.008, HT + dy + rng.uniform(0.03, 0.065), z + h - 0.008),
                          RUB, bevel=0.022, chip=0.35)
                    x += w
                z += h
        for px in var["stubs"]:
            x = mc - 3.0 + px
            pc.timber((x, -0.8, 8.23), (x, -1.32 - rng.uniform(0, 0.12), 8.23), 0.115, 0.115, BEAM)
        if var["hoist"] is not None:
            x = mc + var["hoist"]
            pc.timber((x, 0.7, 7.9), (x, 2.4, 7.9), 0.13, 0.15, BEAM)
            pc.timber((x, 1.03, 6.72), (x, 2.05, 7.80), 0.10, 0.10, BEAM, up=(1, 0, 0))
            pc.timber((x, 1.06, 6.45), (x, 1.06, 7.98), 0.12, 0.08, BEAM)
            peg(pc, (x + 0.06, 1.3, 7.9), (1, 0, 0))
            peg(pc, (x + 0.05, 1.95, 7.74), (1, 0, 0))
            ring = Part().lathe([(0.05, -0.012), (0.075, -0.012), (0.075, 0.012), (0.05, 0.012)], 10, closed_profile=True)
            ring.xform(T((x, 2.22, 7.74)) @ Ry(90))
            pc.add(ring, IRON)
            pc.rod((x, 2.22, 7.68), (x, 2.22, 5.9), 0.013, ROPE, segs=5, nlen=3)
            pc.rod((x, 2.22, 5.9), (x, 2.22, 5.78), 0.012, IRON, segs=5)
            pc.rod((x, 2.22, 5.78), (x, 2.28, 5.70), 0.012, IRON, segs=5)
            pc.rod((x, 2.28, 5.70), (x, 2.33, 5.78), 0.012, IRON, segs=5)
            pc.col_floor[BEAM] = 0.3


def wall_moss(pc, var):
    """Damp, moss-dark patches low on the faces; strength per side from the variant."""
    mo, mi = var["moss"]
    sd = 3.0 + pc.rng.random() * 40.0

    def col(co, n, val, m):
        if m not in (SAND, DRESS, RUB) or abs(n.y) < 0.4:
            return val
        s = mo if n.y < 0 else mi
        f = pnoise(co.x, 0.5, sd, co.z * 0.45) + 0.45 * pnoise(co.x, 1.7, sd + 9.0, co.z * 1.4)
        damp = smoothstep(0.1, 0.7, f) * smoothstep(7.0, 1.2, co.z)
        return val * (1.0 - 0.6 * s * damp)

    pc.col_fn = col


def make_wall(suffix):
    def fn():
        var = VARIANTS[suffix]
        pc = Piece("wall_straight" + suffix, seed=var["seed"])
        pc.period_x = 6.0
        build_wall(pc, -3.0, 3.0, var)
        wall_moss(pc, var)
        return pc
    return fn


def make_wall_stair():
    pc = Piece("wall_stair", seed=12)
    pc.period_x = 6.0
    rng = pc.rng
    NR = 40
    RISE = WALL_H / NR
    GO = 0.28
    XS = 5.55            # foot of the flight; it climbs toward -X
    Y0, Y1 = HT - 0.08, 2.45
    XT = XS - (NR - 1) * GO   # where the top landing starts

    def zm(x):
        return min(WALL_H - 0.06, (XS - x) / GO * RISE - 0.07)

    cover = [(-6.0, 1.9, -1.0, 9.0)]
    x = 1.9
    while x < XS:
        cover.append((x, x + 0.6, -1.0, zm(x + 0.6)))
        x += 0.6
    build_wall(pc, -6.0, 6.0, STAIR_VAR, skip_corbel=lambda x: x < -4.2, cover=cover)
    wall_moss(pc, STAIR_VAR)
    # solid masonry under the flight, built as a gridded wedge
    xs = []
    x = XS
    while x > XT + 0.05:
        xs.append(x)
        x -= 0.42
    xs += [XT, -6.0]
    M = 8
    rings = []
    for x in xs:
        top = max(zm(x), -SUNK + 0.1)
        zs = [lerp(-SUNK, top, i / M) for i in range(M + 1)]
        rings.append([(x, Y0, z) for z in zs] + [(x, Y1 - 0.03, z) for z in reversed(zs)])
    mass = Part().loft(rings)
    NICHES = ((-3.6, 1.7, 1.7), (-0.9, 1.5, 1.2))
    niches = Part()
    for cx, wd, sp in NICHES:
        niches.prism(pointed_arch(wd, -0.6, sp, 0.9, 5, cx)[0], "y", Y1 - 1.0, Y1 + 0.5)
    mass.cut(niches)
    mass.tri_ngons()

    def mdy(x, z):
        return 0.02 * nz(x * 0.5, z * 0.5, 4.0)

    mass.displace(lambda co: (0.0, mdy(co.x, co.z) if co.y > 2.0 else 0.0, 0.0))
    no_bottom(mass)
    pc.add(mass, SAND, shift=(0.2, 0.375))
    excl = []
    for cx, wd, sp in NICHES:
        apex = pointed_arch(wd, 0, sp, 0.9, 5)[1]
        voussoirs(pc, wd, 0.0, sp, DRESS, k=0.9, n=5, thick=0.28, proud=0.04, depth=0.2,
                  xf=T((cx, Y1 - 0.03, 0)) @ Rz(180))
        excl.append((cx - wd / 2 - 0.5, cx + wd / 2 + 0.5, -1.0, apex + 0.45))
    # bossed base on the flank of the stair
    for k in range(len(IN_Z) - 1):
        xmax = XS - (IN_Z[k + 1] + 0.14) / RISE * GO
        boss_rows(pc, lambda u, v, h: (u, Y1 - 0.03 + mdy(u, v) + h, v), -6.0, xmax, IN_Z[k:k + 2], "in", excl=excl,
                  miss=0.03, ends=(False, False), flip=True, **PLANAR_XZ)
    # the treads, each its own worn slab; front of each step faces +X
    for i in range(NR - 1):
        xb = XS - (i + 1) * GO
        step_slab(pc, Y1 - Y0, GO, RISE + 0.09, T((xb, (Y0 + Y1) / 2, (i + 1) * RISE)) @ Rz(-90))
    step_slab(pc, Y1 - Y0, XT + 6.0, 0.14, T((-6.0, (Y0 + Y1) / 2, WALL_H)) @ Rz(-90), wear=0.015)
    # timber rail on the open side
    yr = Y1 - 0.07
    tops = []
    for i in list(range(1, NR - 1, 5)) + [NR - 1]:
        x = XS - (i + 0.5) * GO if i < NR - 1 else -5.85
        zt = (i + 1) * RISE if i < NR - 1 else WALL_H
        pc.timber((x, yr, zt - 0.05), (x, yr, zt + 0.98), 0.085, 0.085, BEAM)
        tops.append((x, zt))
    for (xa, za), (xb, zb) in zip(tops[:-1], tops[1:]):
        pc.timber((xa, yr, za + 0.96), (xb, yr, zb + 0.96), 0.07, 0.085, BEAM)
        pc.timber((xa, yr, za + 0.5), (xb, yr, zb + 0.5), 0.045, 0.07, BEAM, bevel=0.006)
        peg(pc, (xa, yr + 0.04, za + 0.93), (0, 1, 0))
    pc.col_floor[BEAM] = 0.35
    return pc


def make_wall_corner():
    """A solid right-angle corner. Arms leave along +X and +Y from the origin (the two wall
    ends stop at the origin); the courtyard is the +X+Y quadrant."""
    pc = Piece("wall_corner", seed=13)
    rng = pc.rng
    # grime and UVs continue those of the wall ends that meet here: the wall along +X ends at its
    # local x=-3, the wall along +Y ends at its local x=+3
    pc.period_x = 6.0
    pc.grime_map = lambda co: Vector((3.0, min(co.x, co.y), co.z))

    def corner_uv(f, pts):
        c = f.calc_center_median()
        arm_a = c.x > c.y
        top = abs(f.normal.z) > 0.7
        out = []
        for p in pts:
            xl, yl = (p.x - 3.0, p.y) if arm_a else (3.0 - p.y, p.x)
            out.append((xl * 0.5, (yl if top else p.z) * 0.5))
        return out

    prof = [(0.0, -SUNK), (FOOT_Y, -SUNK), (-HT, BAT_H), (-HT, SILL - 0.04 - CH), (-HT + CH, SILL - 0.04),
            (-HT + PAR_T - CH, SILL), (-HT + PAR_T, SILL - CH), (-HT + PAR_T, WALL_H), (0.0, WALL_H)]
    pts = subdiv_poly(prof, PROFILE_EDGE, closed=False)

    def sweep(points):
        rings = []
        for s in range(5):
            ring = []
            for (y, z) in points:
                dy, dz = wall_field(3.0, y, z) if y < -1e-6 else (0.0, 0.0)  # same undulation as a wall end
                y2, z2 = y + dy, z + dz
                a, m, b = Vector((0.0, y2, z2)), Vector((y2, y2, z2)), Vector((y2, 0.0, z2))
                ring.append(tuple(a.lerp(m, s / 2) if s <= 2 else m.lerp(b, (s - 2) / 2)))
            rings.append(ring)
        return rings

    shell = Part()
    vr = [[shell.v(c) for c in r] for r in sweep(pts)]
    for a, b in zip(vr[:-1], vr[1:]):
        for i in range(len(pts) - 1):
            shell.f([a[i], a[i + 1], b[i + 1], b[i]])
    shell.f(vr[0])            # the two faces that butt against the wall ends close the solid
    shell.f(list(reversed(vr[-1])))
    shell.weld(1e-5)
    pc.add(shell, lambda c, n: DRESS if (n.z > 0.7 and WALL_H - 0.1 < c.z < WALL_H + 0.1) else SAND, uv="custom",
           fn=corner_uv)
    for zc in (BAT_H, WALL_H - 0.06):
        sc = Part().loft(sweep([(-HT + a, zc + b) for a, b in STRING]), caps=False)
        pc.add(sc, DRESS)
    # L-shaped corner merlon with a two-stone cap
    Lp = [(-0.995, -0.995), (0.0, -0.995), (0.0, -0.505), (-0.505, -0.505), (-0.505, 0.0), (-0.995, 0.0)]
    m = Part().prism(Lp, "z", SILL - 0.12, MER_TOP)
    m.chip(rng, 0.25, 0.05)
    m.bevel(0.02)
    pc.add(m, SAND)
    for lo, hi in (((-1.05, -1.05, MER_TOP - 0.01), (0.05, -0.45, MER_TOP + 0.14)),
                   ((-1.05, -0.444, MER_TOP - 0.01), (-0.45, 0.05, MER_TOP + 0.14))):
        stone(pc, lo, hi, DRESS, bevel=0.03, chip=0.2)

    # bossed base: the halves that complete the walls' joint-straddling blocks, and battered quoins
    def fa(u, v, h):
        return out_face(u, v, h, 3.0)

    def fb(u, v, h):
        p = out_face(u, v, h, 3.0)
        return (p[1], p[0], p[2])

    courses = list(zip(OUT_Z[:-1], OUT_Z[1:])) + list(zip(OUT_Z2[:-1], OUT_Z2[1:]))
    for k, (z0, z1) in enumerate(courses):
        a, b, hk = seam_table("out", k)
        boss_block(pc, fa, -a, 0.0, z0, z1, hk, open_r=True, **PLANAR_XZ)
        boss_block(pc, fb, -b, 0.0, z0, z1, hk, open_r=True, flip=True, uv="planar", axes=((0, 1, 0), (0, 0, 1)))
        pr = 0.055 + rng.uniform(-0.008, 0.012)
        rings = []
        for z in (z0 + 0.008, z1 - 0.008):
            d = out_face(0.0, z, 0.0, 3.0)[1] - pr
            rings.append([(d, d, z), (-a - 0.012, d, z), (-a - 0.012, -b - 0.012, z), (d, -b - 0.012, z)])
        q = Part().loft(rings)
        q.chip(rng, 0.2, 0.05)
        q.bevel(0.028)
        pc.add(q, DRESS, shift=rs(rng))
    z = BOSS_TOP + 0.03
    j = 0
    while z < SILL - 0.5:
        la, lb = (0.82, 0.44) if j % 2 == 0 else (0.44, 0.82)
        la *= rng.uniform(0.92, 1.08)
        lb *= rng.uniform(0.92, 1.08)
        h = rng.uniform(0.40, 0.47)
        pr = 0.055 + rng.uniform(-0.01, 0.012)
        stone(pc, (-HT - pr, -HT - pr, z), (-HT + la, -HT + lb, z + h - 0.02), DRESS, bevel=0.03, chip=0.25)
        z += h
        j += 1
    # raised paving over the corner so the two wall-walks do not fight
    for lo, hi in (((-0.5, -0.5, WALL_H - 0.02), (0.42, HT + OVER + 0.07, WALL_H + 0.045)),
                   ((0.428, -0.5, WALL_H - 0.02), (HT + OVER + 0.07, 0.5, WALL_H + 0.04)),
                   ((0.428, 0.508, WALL_H - 0.02), (HT + OVER + 0.07, HT + OVER + 0.07, WALL_H + 0.048))):
        stone(pc, lo, hi, DRESS, bevel=0.015, chip=0.1)
    pc.streak((-HT, -HT - 0.1, SILL), (1, 0, 0), 0.5, 2.5, 0.12)
    return pc


# --------------------------------------------------------------------------
# Round work
# --------------------------------------------------------------------------
def slit_cutters(R, specs, center=(0.0, 0.0), h=1.6):
    flares = Part()
    slots = Part()
    for deg, zc in specs:
        M = T((center[0], center[1], 0)) @ Rz(deg)
        f = Part().prism([(R + 0.3, -0.17), (R + 0.3, 0.17), (R - 0.3, 0.04), (R - 0.3, -0.04)], "z",
                         zc - h / 2, zc + h / 2)
        f.xform(M)
        flares.join(f)
        s = Part().box((R - 0.95, -0.04, zc - h / 2 + 0.05), (R - 0.25, 0.04, zc + h / 2 - 0.05))
        s.xform(M)
        slots.join(s)
    return flares, slots


def round_disp(center, amp=0.028):
    def fn(co):
        rx, ry = co.x - center[0], co.y - center[1]
        r = math.hypot(rx, ry)
        if r < 0.5:
            return (0.0, 0.0, 0.0)
        a = math.atan2(ry, rx)
        d = amp * nz(math.cos(a) * 1.2, math.sin(a) * 1.2, co.z * 0.4) + \
            amp * 0.35 * nz(math.cos(a) * 4.0 + 3.0, math.sin(a) * 4.0, co.z * 1.3)
        return (rx / r * d, ry / r * d, 0.0)
    return fn


def round_face(cen, R, RB, BH, disp):
    """to3d for a battered drum: u is arc length at radius R, v is height."""
    ba = math.atan2(RB - R, BH)

    def f(u, z, h):
        th = u / R
        r = R + (RB - R) * (BH - z) / BH if z < BH else R
        nr, nv = (math.cos(ba), math.sin(ba)) if z < BH else (1.0, 0.0)
        p = Vector((cen[0] + r * math.cos(th), cen[1] + r * math.sin(th), z))
        d = disp(p)
        return (p.x + d[0] + math.cos(th) * nr * h, p.y + d[1] + math.sin(th) * nr * h, z + nv * h)
    return f


def round_boss(pc, cen, R, RB, BH, disp, arcs, top=3.14, wmin=0.45, wmax=0.85):
    """Bossed base round a drum. arcs: (deg0, deg1) stretches that get blocks."""
    zs = [-0.12, 0.42, 0.85, 1.28, 1.71, 2.14, BH - 0.1]
    f = round_face(cen, R, RB, BH, disp)
    kw = dict(uv="cyl", center=cen, radius=R, force=True, mult=3)
    for d0, d1 in arcs:
        u0, u1 = math.radians(d0) * R, math.radians(d1) * R
        boss_rows(pc, f, u0, u1, zs, "out", ends=(False, False), miss=0.02, loose=0.03, wmin=wmin, wmax=wmax, **kw)
        boss_rows(pc, f, u0, u1, [BH + 0.11, BH + 0.53, top + 0.0], "out", ends=(False, False), miss=0.02,
                  wmin=wmin, wmax=wmax, **kw)


def round_cordon(pc, cen, R, z, disp, n=28):
    rng = pc.rng
    for i in range(n):
        a0, a1 = TAU * i / n + 0.0015, TAU * (i + 1) / n - 0.0015
        o = rng.uniform(-0.005, 0.005)
        s = Part().lathe([(R - a, z + b + o) for a, b in STRING], 2, a0, a1, closed_profile=True, center=cen)
        s.displace(disp)
        pc.add(s, DRESS, uv="cyl", center=cen, radius=R, shift=rs(rng))


def round_merlons(pc, center, r_in, r_out, z0, z1, count, frac=0.6, phase=0.5, mat=SAND, capmat=DRESS, fancy=True):
    rng = pc.rng
    per = TAU / count
    for i in range(count):
        mid = (i + phase) * per
        half = per * frac / 2 * rng.uniform(0.96, 1.04)
        m = Part().sector(r_in, r_out, mid - half, mid + half, z0, z1, segs=3, center=center)
        if fancy:
            m.chip(rng, 0.25, 0.05)
        m.bevel(0.02)
        pc.add(m, mat, uv="cyl", center=center, radius=r_out, shift=rs(rng))
        e = 0.014 / r_out * 3.5
        sp = mid + half * rng.uniform(-0.3, 0.3)
        for a0, a1 in (((mid - half - e, sp - 0.002), (sp + 0.002, mid + half + e)) if fancy else ((mid - half - e, mid + half + e),)):
            cap = Part().lathe([(r_in - 0.05, z1 - 0.01), (r_out + 0.055, z1 - 0.01), (r_out + 0.055, z1 + 0.06),
                                (r_in - 0.05, z1 + 0.17)], 2, a0, a1, closed_profile=True, center=center)
            cap.bevel(0.015)
            pc.add(cap, capmat, uv="cyl", center=center, radius=r_out, shift=rs(rng))
        ca = mid + per / 2
        pc.streak((center[0] + math.cos(ca) * r_out, center[1] + math.sin(ca) * r_out, z0 + 0.05),
                  (-math.sin(ca), math.cos(ca), 0), 0.42, 3.2, 0.3)
        # sloped coping slab in the crenel
        c0, c1 = mid + half + 0.01, mid + per - half - 0.01
        cp = Part().lathe([(r_in - 0.03, z0 + 0.03), (r_out + 0.045, z0 + 0.03), (r_out + 0.045, z0 + 0.075),
                           (r_in - 0.03, z0 + 0.11)], 2, c0, c1, closed_profile=True, center=center)
        if fancy:
            cp.bevel(0.012)
        pc.add(cp, capmat, uv="cyl", center=center, radius=r_out, shift=rs(rng))


def make_tower():
    """Corner tower. Curtain walls leave along +X and +Y; the courtyard is the +X+Y quadrant."""
    pc = Piece("tower_round", seed=21, ao_dist=1.8)
    pc.col_floor = {STUD: 0.5}
    rng = pc.rng
    R, BH = 3.5, 2.6
    RB = 4.05
    TER, PSILL, PTOP = 11.5, 12.05, 12.9
    prof = [(0, -SUNK), (RB + (RB - R) * SUNK / BH, -SUNK), (R, BH), (R, 11.2), (R + 0.22, 11.42),
            (R + 0.22, PSILL), (3.25, PSILL), (3.25, TER), (0, TER)]
    body = Part().lathe(prof, 48, max_edge=0.45)
    specs = [(205, 4.7), (270, 5.2), (322, 4.7), (237, 8.2), (300, 8.2)]
    flares, slots = slit_cutters(R, specs)
    # door onto each wall-walk, and the ground door on the courtyard diagonal
    da, _ = pointed_arch(0.9, WALL_H, WALL_H + 1.3, 0.9, 4, WALK_MID)
    flares.prism(da, "x", 3.05, 4.0)
    flares.prism(da, "y", 3.05, 4.0)
    gd, gapex = pointed_arch(1.1, -0.5, 1.75, 0.9, 5)
    g = Part().prism(gd, "x", 2.9, 4.8)
    g.xform(Rz(45))
    flares.join(g)
    for i in range(12):
        a = math.radians(15 + 30 * i)
        if 0.2 < a < 1.4:
            continue  # courtyard side between the walls stays clean
        s = Part().box((R - 0.4, -0.07, 10.45), (R + 0.3, 0.07, 10.59))
        s.xform(Rz(math.degrees(a)))
        slots.join(s)
        pc.streak((math.cos(a) * R, math.sin(a) * R, 10.45), (-math.sin(a), math.cos(a), 0), 0.13, 1.4, 0.2)
    body.cut(flares)
    body.cut(slots)
    body.tri_ngons()
    disp = round_disp((0, 0))
    body.displace(disp)
    no_bottom(body)
    pc.add(body, SAND, uv="cyl", radius=R, mult=3)
    round_cordon(pc, (0, 0), R, BH, disp, n=30)
    round_boss(pc, (0, 0), R, RB, BH, disp, [(117, 333)])
    for deg, zc in specs:
        a = math.radians(deg)
        pc.streak((math.cos(a) * R, math.sin(a) * R, zc - 0.8), (-math.sin(a), math.cos(a), 0), 0.22, 1.6, 0.34)
        slit_surround(pc, Rz(deg) @ T((R + 0.02, 0, zc)) @ Rz(90))
    # corbel table under the parapet
    cp = [(R - 0.04, 10.92), (R + 0.07, 10.98), (R + 0.21, 11.2), (R + 0.25, 11.31), (R + 0.25, 11.45), (R - 0.04, 11.45)]
    for i in range(40):
        cb = Part().prism(cp, "y", -0.11, 0.11)
        cb.bevel(0.012)
        pc.add(cb, DRESS, xf=Rz(9 * i + 4.5), shift=rs(rng))
    round_merlons(pc, (0, 0), 3.27, R + 0.20, PSILL - 0.07, PTOP, 10)
    cone_roof(pc, (0, 0), 3.2, 12.15, 14.45, segs=24, drum_r=2.95, drum_z=TER - 0.05, ribs=36)
    # doors onto the wall-walks, each in a dressed frame
    for rot in (90, 180):   # canonical front (-Y) turned to face +X, then +Y
        wm = WALK_MID if rot == 90 else -WALK_MID
        plank_door(pc, 0.96, WALL_H - 0.02, WALL_H + 1.3, 0.9, 4, Rz(rot) @ T((wm, -3.17, 0)))
        voussoirs(pc, 0.9, WALL_H, WALL_H + 1.3, DRESS, k=0.9, n=4, thick=0.22, proud=0.04, depth=0.3,
                  xf=Rz(rot) @ T((wm, -3.44, 0)), jamb_w=(0.3, 0.2))
    # ground door inside a small projecting stone porch
    gx = Rz(45)
    porch = Part().box((3.2, -0.95, -SUNK), (4.16, 0.95, 3.15))
    porch.hexa([(3.2, -0.95, 3.15), (4.16, -0.95, 3.15), (4.16, 0.95, 3.15), (3.2, 0.95, 3.15),
                (3.2, -0.95, 3.75), (3.3, -0.95, 3.75), (3.3, 0.95, 3.75), (3.2, 0.95, 3.75)])
    porch.weld()
    porch.cut(Part().prism(gd, "x", 2.9, 4.8))
    porch.chip(rng, 0.2, 0.05)
    porch.bevel(0.03)
    pc.add(porch, DRESS, xf=gx)
    voussoirs(pc, 1.1, 0.0, 1.75, DRESS, k=0.9, n=5, thick=0.3, proud=0.04, depth=0.2, xf=gx @ T((4.16, 0, 0)) @ Rz(90))
    plank_door(pc, 1.16, -0.05, 1.75, 0.9, 5, gx @ T((3.55, 0, 0)) @ Rz(90), stud_rows=True)
    stone(pc, (3.5, -0.75, -0.1), (4.5, 0.75, 0.06), DRESS, bevel=0.02, xf=gx)

    def col(co, n, val, m):   # damp on the outward (shaded) half
        if m in (SAND, DRESS) and abs(n.z) < 0.6 and (co.x + co.y) < 0:
            a = math.atan2(co.y, co.x)
            f = nz(math.cos(a) * 2.2, math.sin(a) * 2.2, co.z * 0.4) + 0.4 * nz(math.cos(a) * 6, math.sin(a) * 6, co.z * 1.2)
            return val * (1.0 - 0.3 * smoothstep(0.1, 0.7, f) * smoothstep(8.0, 1.5, co.z))
        return val

    pc.col_fn = col
    return pc


def gate_leaf(pc, sx, half):
    """A heavy studded gate leaf standing open against the passage wall."""
    rng = pc.rng
    x0 = sx * (half - 0.10)                # face toward the passage
    xw = x0 + sx * 0.085                   # face against the wall
    y0, y1, z0, z1 = -1.1, 0.5, 0.06, 3.95
    leaf = Part().box((min(x0, xw), y0, z0), (max(x0, xw), y1, z1))
    leaf.bevel(0.012)
    pc.add(leaf, STUD)
    out = (-sx, 0, 0)
    for zz in (0.35, 1.25, 2.15, 3.05, 3.75):      # ledges
        pc.timber((x0 - sx * 0.035, y0 + 0.02, zz), (x0 - sx * 0.035, y1 - 0.02, zz), 0.07, 0.16, BEAM, up=(0, 0, 1),
                  bevel=0.01)
    pts = []
    for zz in (0.35, 1.25, 2.15, 3.05, 3.75):
        for i in range(6):
            pts.append((x0 - sx * 0.07, y0 + 0.14 + 0.26 * i, zz))
    for zz in (0.8, 1.7, 2.6, 3.42):
        for i in range(6):
            pts.append((x0, y0 + 0.14 + 0.26 * i, zz))
    studs(pc, pts, r=0.028, out=out)
    for zz in (0.8, 2.6):
        strap_hinge(pc, (x0, y0 + 0.02, zz + 0.2), 1.25, out=out, along=(0, 1, 0), width=0.09)
        pc.rod((xw, y0 - 0.03, zz + 0.08), (xw, y0 - 0.03, zz + 0.34), 0.03, IRON, segs=6)   # pintle
    # drawbar staples
    for yy in (-0.55, 0.15):
        pc.block((min(x0, x0 - sx * 0.09), yy - 0.02, 1.34), (max(x0, x0 - sx * 0.09), yy + 0.02, 1.62), IRON, bevel=0.004)
    pc.rod((x0 - sx * 0.05, y1 - 0.12, 1.9), (x0 - sx * 0.05, y1 - 0.12, 2.05), 0.02, IRON, segs=5)


def make_gatehouse():
    pc = Piece("gatehouse", seed=31, ao_dist=2.0)
    pc.col_floor = {STUD: 0.45, BEAM: 0.3, PLANK: 0.35}
    rng = pc.rng
    full_timber = pc.timber      # triangle budget: this piece's many timbers go unbevelled
    pc.timber = lambda *a, **k: full_timber(*a, **{**k, "bevel": 0, "seg": 2.0})
    D, TOPZ = 2.0, 11.5
    PW, SP = 3.0, 2.6
    GDX, GDW = -4.0, 0.95          # guard-room door
    GALX = 4.15                    # gallery doors at wall-walk level
    body = Part().gbox((-6, -D, -SUNK), (6, D, TOPZ), 0.7)
    arch, apex = pointed_arch(PW, -0.6, SP, 0.85, 6)
    body.cut(Part().prism(arch, "y", -D - 0.5, D + 0.5))
    body.cut(Part().box((-PW / 2 - 0.22, -1.5, -0.6), (PW / 2 + 0.22, -1.25, apex + 1.7)))  # portcullis slot
    cut = Part()
    gwins = [(-0.4, 7.5, 8.6, 0.4), (0.4, 7.5, 8.6, 0.4), (-4.0, 5.2, 6.1, 0.36), (4.0, 5.2, 6.1, 0.36)]
    for cx, b, sp_, w in gwins:
        cut.prism(pointed_arch(w, b, sp_, 1.0, 3, cx)[0], "y", D - 0.6, D + 0.3)
    cut.prism(pointed_arch(0.3, 7.5, 8.6, 1.0, 3, 0.0)[0], "y", -D - 0.3, -D + 0.7)
    side_door, _ = pointed_arch(0.9, WALL_H, WALL_H + 1.3, 0.9, 4, WALK_MID)
    cut.prism(side_door, "x", 5.6, 6.3)
    cut.prism(side_door, "x", -6.3, -5.6)
    gdoor, gd_apex = pointed_arch(GDW, -0.5, 1.75, 0.9, 5, GDX)
    cut.prism(gdoor, "y", D - 0.5, D + 0.3)
    for sx in (-1, 1):
        cut.prism(pointed_arch(0.85, WALL_H, WALL_H + 1.25, 0.9, 4, sx * GALX)[0], "y", D - 0.4, D + 0.3)
    cut.box((3.65, D - 0.5, 1.5), (4.35, D + 0.3, 2.3))            # barred guard-room window
    for yy in (-0.55, 0.25, 1.05):                                  # murder holes in the vault
        cut.box((-0.15, yy - 0.15, apex - 0.6), (0.15, yy + 0.15, apex + 1.6))
    for sx in (-1, 1):                                              # drawbar sockets
        cut.box((sx * 1.4 - 0.5, 0.58, 1.25), (sx * 1.4 + 0.5, 0.80, 1.47))
    body.cut(cut)
    body.tri_ngons()
    body.displace(lambda co: (0.0, 0.02 * nz(co.x * 0.35, co.z * 0.35, co.y * 0.3 + 8.0) if abs(co.y) > D - 0.05 else 0.0, 0.0))
    no_bottom(body)
    pc.add(body, lambda c, n: DRESS if (n.z > 0.7 and c.z > TOPZ - 0.1) else SAND, shift=(0.4, 0.75))
    pc.streak((0, -D, 7.45), (1, 0, 0), 0.3, 1.8, 0.28)

    # flanking towers: full drums whose rear halves are buried in the gatehouse block
    TR, BH = 2.0, 2.6
    TTER, TSILL, TTOP = 12.9, 13.5, 14.4
    for sx in (-1, 1):
        cen = (sx * 3.9, -D)
        prof = [(0, -SUNK), (2.4 + 0.4 * SUNK / BH, -SUNK), (TR, BH), (TR, 12.35), (TR + 0.18, 12.55),
                (TR + 0.18, TSILL), (TR - 0.27, TSILL), (TR - 0.27, TTER), (0, TTER)]
        tw = Part().lathe(prof, 28, center=cen, max_edge=0.75)
        specs = [(270 + sx * 28, 4.9), (270 - sx * 22, 8.3)]
        fl, sl = slit_cutters(TR, specs, center=cen)
        tw.cut(fl)
        tw.cut(sl)
        tw.tri_ngons()
        disp = round_disp(cen, 0.02)
        tw.displace(disp)
        no_bottom(tw)
        pc.add(tw, SAND, uv="cyl", center=cen, radius=TR, mult=3)
        round_cordon(pc, cen, TR, BH, disp, n=11)
        # exposed arc: clear of the block face behind and of the curtain wall on the outer side
        round_boss(pc, cen, TR, 2.4, BH, disp, [(172, 368)], wmin=0.6, wmax=1.0)
        for deg, zc in specs:
            a = math.radians(deg)
            pc.streak((cen[0] + math.cos(a) * TR, cen[1] + math.sin(a) * TR, zc - 0.8),
                      (-math.sin(a), math.cos(a), 0), 0.22, 1.6, 0.34)
            if zc < 6:
                slit_surround(pc, T((cen[0], cen[1], 0)) @ Rz(deg) @ T((TR + 0.02, 0, zc)) @ Rz(90))
        round_merlons(pc, cen, TR - 0.25, TR + 0.16, TSILL - 0.07, TTOP, 7, frac=0.58, fancy=False)
        cone_roof(pc, cen, 1.72, TSILL + 0.1, TSILL + 1.45, segs=16, drum_r=1.5, drum_z=TTER - 0.05, ribs=14)

    # parapets of the block: courtyard side carried out on a corbel table, short returns, and over the gate
    PS, PT = 12.4, 13.45
    PJ = 0.2
    pc.add(Part().gbox((-6, D - 0.27, TOPZ - 0.05), (6, D + PJ, PS), 1.0), SAND, shift=(0.1, 0.375))
    cb = [(D - 0.03, 10.72), (D + 0.08, 10.80), (D + 0.18, 11.02), (D + PJ + 0.01, 11.2), (D + PJ + 0.01, 11.47),
          (D - 0.03, 11.47)]
    for i in range(20):
        x = -5.7 + 0.6 * i
        c_ = Part().prism(cb, "x", x - 0.12, x + 0.12)
        pc.add(c_, DRESS, shift=rs(rng))
    for i in range(6):
        merlon(pc, (-5 + 2 * i, D + PJ - 0.235, 0), 180, 1.3, t=0.46, z0=PS - 0.1, z1=PT)
        pc.streak((-6 + 2 * i, D + PJ, PS), (1, 0, 0), 0.4, 3.2, 0.3)
    for sx in (-1, 1):
        pc.add(Part().gbox((sx * 6 - (0.47 if sx > 0 else 0), 0.05, TOPZ - 0.05),
                           (sx * 6 + (0 if sx > 0 else 0.47), D - 0.27, PS), 0.5), SAND)
        merlon(pc, (sx * (6 - 0.235), 0.72, 0), 90 * sx, 1.0, t=0.46, z0=PS - 0.1, z1=PT, fancy=False)
    pc.add(Part().gbox((-2.0, -D, TOPZ - 0.05), (2.0, -D + 0.47, PS), 0.5), SAND)
    for cx in (-1.0, 1.0):
        merlon(pc, (cx, -D + 0.235, 0), 0, 1.2, t=0.46, z0=PS - 0.1, z1=PT, slit=True)
    pc.streak((0, -D, PS), (1, 0, 0), 0.4, 3.2, 0.3)
    cordon(pc, [(-D + a, 6.6 + b) for a, b in STRING], -1.95, 1.95)
    cordon(pc, [(D - a, 6.6 + b) for a, b in STRING], -5.9, 5.9)

    # ---- courtyard face ----
    back = T((0, D, 0)) @ Rz(180)     # canonical masonry helpers face -Y; this turns them to the courtyard
    voussoirs(pc, PW, 0.0, SP, DRESS, k=0.85, n=7, thick=0.36, proud=0.05, depth=0.3, xf=T((0, -D, 0)))
    voussoirs(pc, PW, 0.0, SP, DRESS, k=0.85, n=7, thick=0.36, proud=0.05, depth=0.3, xf=back)
    # relieving arch above the gate arch
    voussoirs(pc, 4.6, SP + 0.2, SP + 0.2, DRESS, k=0.85, n=8, thick=0.3, proud=0.03, depth=0.2, xf=back, jambs=False,
              bevel=0)
    # guard-room door
    voussoirs(pc, GDW, 0.0, 1.75, DRESS, k=0.9, n=5, thick=0.26, proud=0.045, depth=0.25, jamb_w=(0.36, 0.24),
              xf=T((-GDX, 0, 0)) @ back if False else T((GDX, D, 0)) @ Rz(180))
    plank_door(pc, GDW + 0.06, -0.02, 1.75, 0.9, 5, T((GDX, D - 0.32, 0)) @ Rz(180), stud_rows=True)
    stone(pc, (GDX - 0.75, D - 0.05, -0.1), (GDX + 0.75, D + 0.42, 0.07), DRESS, bevel=0.02)
    # barred window of the guard room
    for lo, hi in (((3.45, D - 0.1, 2.3), (4.55, D + 0.05, 2.52)), ((3.5, D - 0.1, 1.3), (4.5, D + 0.07, 1.5)),
                   ((3.42, D - 0.1, 1.5), (3.65, D + 0.04, 2.3)), ((4.35, D - 0.1, 1.5), (4.58, D + 0.04, 2.3))):
        stone(pc, lo, hi, DRESS, bevel=0.015)
    for xx in (3.82, 4.0, 4.18):
        pc.rod((xx, D - 0.08, 1.48), (xx, D - 0.08, 2.32), 0.014, IRON, segs=5)
    pc.rod((3.63, D - 0.08, 1.9), (4.37, D - 0.08, 1.9), 0.012, IRON, segs=5)
    pc.streak((4.0, D, 1.4), (1, 0, 0), 0.5, 1.3, 0.25)
    # windows: twin light of the portcullis chamber with a colonnette, single lights at the sides
    voussoirs(pc, 1.2, 7.5, 8.62, DRESS, k=0.9, n=5, thick=0.2, proud=0.04, depth=0.2, xf=back, jamb_w=(0.26, 0.18))
    col_ = Part().lathe([(0.0, 7.5), (0.11, 7.5), (0.11, 7.6), (0.065, 7.66), (0.065, 8.45), (0.12, 8.56), (0.12, 8.64), (0.0, 8.64)],
                        8, center=(0.0, D - 0.08))
    pc.add(col_, DRESS, uv="cyl", center=(0.0, D - 0.08), radius=0.1)
    sill(pc, 0.0, 0.85, 7.5, D, 1)
    for cx in (-4.0, 4.0):
        voussoirs(pc, 0.36, 5.2, 6.1, DRESS, k=1.0, n=3, thick=0.17, proud=0.035, depth=0.2, xf=T((cx, D, 0)) @ Rz(180),
                  jamb_w=(0.24, 0.16), key=False, bevel=0)
        sill(pc, cx, 0.42, 5.2, D, 1)
    # quoins up both courtyard angles
    for sx in (-1, 1):
        z = BOSS_TOP + 0.03
        j = 0
        while z < 10.6:
            la, lb = ((0.8, 0.42) if j % 2 == 0 else (0.42, 0.8))
            h = rng.uniform(0.42, 0.5)
            pr = 0.05 + rng.uniform(-0.008, 0.01)
            xa, xb = sx * (6 + pr), sx * (6 - la * rng.uniform(0.92, 1.08))
            stone(pc, (min(xa, xb), D - lb, z), (max(xa, xb), D + pr, z + h - 0.02), DRESS, bevel=0.03, chip=0)
            z += h
            j += 1
    # bossed base across the courtyard face and round its angles
    half_a = PW / 2 + 0.5
    excl = [(-half_a, half_a, -1.0, 6.0), (GDX - 0.95, GDX + 0.95, -1.0, 3.3), (3.38, 4.62, 1.25, 2.56)]
    boss_rows(pc, lambda u, v, h: (u, D + 0.02 * nz(u * 0.35, v * 0.35, D * 0.3 + 8.0) + h, v), -6.0, 6.0, IN_Z, "gin",
              excl=excl, miss=0.02, loose=0.03, ends=(False, False), flip=True, **PLANAR_XZ)
    for sx in (-1, 1):   # the flanks, from the courtyard angle back to the curtain wall
        boss_rows(pc, lambda u, v, h, sx=sx: (sx * (6.0 + h), u, v), HT + OVER + 0.02, D, IN_Z, "gfl", miss=0.0,
                  ends=(False, False), flip=(sx < 0), uv="planar", axes=((0, 1, 0), (0, 0, 1)))

    # timber galleries from each wall-walk round to a door in the courtyard face
    for sx in (-1, 1):
        xin, xout = sx * 3.5, sx * 7.05            # inner end of the gallery, and its end beside the wall-walk
        ya, yb = D, D + 1.25
        for i in range(5):                          # deck boards
            y = ya + 0.13 + 0.25 * i
            pc.timber((xin + sx * rng.uniform(0, 0.05), y, WALL_H - 0.02), (xout, y, WALL_H - 0.02), 0.235, 0.045,
                      PLANK, bevel=0.005)
        for i in range(3):
            y = HT + OVER + 0.12 + 0.23 * i
            pc.timber((sx * 6.03, y, WALL_H - 0.02), (xout, y, WALL_H - 0.02), 0.22, 0.045, PLANK, bevel=0.005)
        for xj in (3.7, 4.75, 5.8):                 # joists on braces let into the wall
            x = sx * xj
            pc.timber((x, ya - 0.15, WALL_H - 0.115), (x, yb + 0.06, WALL_H - 0.115), 0.12, 0.14, BEAM)
            pc.timber((x, ya + 0.0, WALL_H - 1.35), (x, yb - 0.1, WALL_H - 0.2), 0.10, 0.10, BEAM, up=(1, 0, 0))
            pc.timber((x, ya + 0.04, WALL_H - 1.5), (x, ya + 0.04, WALL_H - 0.2), 0.12, 0.07, BEAM)
            peg(pc, (x + 0.05, yb - 0.25, WALL_H - 0.36), (1, 0, 0))
        pc.timber((sx * 6.85, HT + 0.4, WALL_H - 0.115), (sx * 6.85, yb + 0.06, WALL_H - 0.115), 0.12, 0.14, BEAM)
        pc.timber((xin, yb, WALL_H - 0.13), (xout, yb, WALL_H - 0.13), 0.11, 0.12, BEAM)
        # rail
        posts = [(sx * 3.56, yb), (sx * 4.75, yb), (sx * 5.9, yb), (sx * 7.0, yb), (sx * 7.0, HT + OVER + 0.3), (sx * 3.56, ya + 0.1)]
        for (x, y) in posts:
            pc.timber((x, y, WALL_H - 0.06), (x, y, WALL_H + 1.02), 0.08, 0.08, BEAM)
        for zz, w_, h_ in ((1.0, 0.07, 0.08), (0.52, 0.045, 0.065)):
            pc.timber((sx * 3.56, yb, WALL_H + zz), (sx * 7.0, yb, WALL_H + zz), w_, h_, BEAM, bevel=0.006)
            pc.timber((sx * 7.0, yb, WALL_H + zz), (sx * 7.0, HT + OVER + 0.3, WALL_H + zz), w_, h_, BEAM, bevel=0.006)
            pc.timber((sx * 3.56, ya + 0.1, WALL_H + zz), (sx * 3.56, yb, WALL_H + zz), w_, h_, BEAM, bevel=0.006)
        plank_door(pc, 0.9, WALL_H - 0.02, WALL_H + 1.25, 0.9, 4, T((sx * GALX, D - 0.3, 0)) @ Rz(180))
        voussoirs(pc, 0.85, WALL_H, WALL_H + 1.25, DRESS, k=0.9, n=4, thick=0.2, proud=0.035, depth=0.2,
                  xf=T((sx * GALX, D, 0)) @ Rz(180), jamb_w=(0.26, 0.18))
        # plank doors on the flanks, straight onto the wall-walks
        plank_door(pc, 0.96, WALL_H - 0.02, WALL_H + 1.3, 0.9, 4, T((sx * 5.68, WALK_MID, 0)) @ Rz(90 * sx))

    # raised portcullis: iron-shod timber grid hanging in its slot
    py = -1.375
    x = -1.5
    nails = []
    while x <= 1.5 + 1e-6:
        pc.timber((x, py, 3.5), (x, py, apex + 1.5), 0.09, 0.09, BEAM, bevel=0.008, wob=0.003)
        shoe = Part().loft([[(x - 0.055, py - 0.055, 3.62), (x + 0.055, py - 0.055, 3.62), (x + 0.055, py + 0.055, 3.62), (x - 0.055, py + 0.055, 3.62)],
                            [(x - 0.05, py - 0.05, 3.44), (x + 0.05, py - 0.05, 3.44), (x + 0.05, py + 0.05, 3.44), (x - 0.05, py + 0.05, 3.44)],
                            [(x - 0.006, py - 0.006, 3.2), (x + 0.006, py - 0.006, 3.2), (x + 0.006, py + 0.006, 3.2), (x - 0.006, py + 0.006, 3.2)]])
        pc.add(shoe, IRON)
        z = 3.74
        while z < apex + 0.1:
            nails.append((x, py - 0.085, z))
            z += 0.72
        x += 0.3
    z = 3.74
    while z < apex + 1.4:
        pc.timber((-1.62, py - 0.03, z), (1.62, py - 0.03, z), 0.07, 0.085, BEAM, up=(0, 1, 0), bevel=0.008, wob=0.003)
        z += 0.36
    studs(pc, nails, r=0.02)
    for xx in (-1.2, 1.2):   # lifting chains up into the slot
        pc.rod((xx, py - 0.07, apex + 0.2), (xx, py - 0.07, apex + 1.5), 0.016, IRON, segs=5)
    for sx in (-1, 1):
        gate_leaf(pc, sx, PW / 2)

    def col(co, n, val, m):   # the courtyard face looks north and stays damp
        if m in (SAND, DRESS) and n.y > 0.5 and co.y > D - 0.3:
            f = nz(co.x * 0.4, 3.0, co.z * 0.45) + 0.45 * nz(co.x * 1.6, 7.0, co.z * 1.3)
            return val * (1.0 - 0.42 * smoothstep(0.1, 0.7, f) * smoothstep(8.5, 1.0, co.z))
        return val

    pc.col_fn = col
    return pc


def make_keep():
    pc = Piece("keep_front", seed=41, ao_dist=2.2)
    pc.col_floor = {STUD: 0.5}
    rng = pc.rng
    W, D, TOP = 7.0, 1.5, 14.4
    WALK_Y = WALK_MID - 0.3   # where the curtain wall-walk meets the keep's flanks (keep sits 0.3 m inside the wall line)
    front = T((0, D, 0)) @ Rz(180)
    body = Part().gbox((-W, -D, -SUNK), (W, D, TOP), 0.5)
    cutA = Part()
    cutB = Part()
    door, dapex = pointed_arch(1.8, 1.4, 3.2, 0.9, 6)
    cutA.prism(door, "y", D - 0.62, D + 1.2)
    singles = [(-4.4, 5.8, 7.3, 0.36), (4.4, 5.8, 7.3, 0.36), (0.0, 6.6, 8.0, 0.36)]
    twins = [(-4.4, 10.0, 11.3), (4.4, 10.0, 11.3), (0.0, 10.4, 11.7)]
    wins = list(singles)
    for cx, b, s in twins:
        wins += [(cx - 0.38, b, s, 0.34), (cx + 0.38, b, s, 0.34)]
    for cx, b, s, w in wins:
        outer = pointed_arch(w + 0.26, b - 0.13, s, 1.0, 3, cx)[0]
        inner = pointed_arch(w, b, s, 1.0, 3, cx)[0]
        cutA.loft([[(x, D + 0.06, z) for x, z in outer], [(x, D - 0.2, z) for x, z in inner]])
        cutB.prism(inner, "y", D - 0.9, D - 0.15)
    for cx, b, s in twins:   # pierced roundel over each pair of lights
        oc = [(cx + 0.13 * math.cos(TAU * i / 10), s + 0.56 + 0.13 * math.sin(TAU * i / 10)) for i in range(10)]
        cutB.prism(oc, "y", D - 0.5, D + 0.2)
    sd, _ = pointed_arch(0.9, WALL_H, WALL_H + 1.3, 0.9, 4, WALK_Y)
    cutA.prism(sd, "x", W - 0.4, W + 0.3)
    cutA.prism(sd, "x", -W - 0.3, -W + 0.4)
    body.cut(cutA)
    body.cut(cutB)
    body.tri_ngons()
    body.displace(lambda co: (0.0, 0.02 * nz(co.x * 0.3, co.z * 0.3, co.y * 0.3 + 2.0) if abs(co.y) > D - 0.05 else 0.0, 0.0))
    no_bottom(body)
    pc.add(body, lambda c, n: DRESS if (n.z > 0.7 and c.z > TOP - 0.1) else SAND)

    # battered plinth all round, finished with a course of chamfered blocks
    def rect(hx, hy, z, nx=24, ny=6):
        r = [(lerp(-hx, hx, i / nx), -hy, z) for i in range(nx)]
        r += [(hx, lerp(-hy, hy, i / ny), z) for i in range(ny)]
        r += [(lerp(hx, -hx, i / nx), hy, z) for i in range(nx)]
        r += [(-hx, lerp(hy, -hy, i / ny), z) for i in range(ny)]
        return r

    PH = 2.0

    def pout(z):
        return 0.5 * (1 - (z + SUNK) / (PH + SUNK)) + 0.02

    plinth = Part().loft([rect(W + pout(z), D + pout(z), z) for z in (-SUNK, 0.5, 1.25, PH)])
    plinth.cut(Part().prism(door, "y", D - 0.62, D + 1.2))
    plinth.tri_ngons()
    no_bottom(plinth)
    pc.add(plinth, DRESS)
    for x0, x1, y, ax in ((-W - 0.03, -1.35, D, "x"), (1.35, W + 0.03, D, "x")):
        x = x0
        while x < x1 - 1e-6:
            w = rng.uniform(0.6, 1.0)
            if x1 - (x + w) < 0.4:
                w = x1 - x
            blk = Part().hexa([(x + 0.005, y - 0.05, PH - 0.3), (x + w - 0.005, y - 0.05, PH - 0.3),
                               (x + w - 0.005, y + pout(PH - 0.3) + 0.05, PH - 0.3), (x + 0.005, y + pout(PH - 0.3) + 0.05, PH - 0.3),
                               (x + 0.005, y - 0.05, PH + 0.06), (x + w - 0.005, y - 0.05, PH + 0.06),
                               (x + w - 0.005, y + 0.06, PH + 0.06), (x + 0.005, y + 0.06, PH + 0.06)])
            blk.chip(rng, 0.15, 0.03)
            blk.bevel(0.02)
            pc.add(blk, DRESS, shift=rs(rng))
            x += w
    for sx in (-1, 1):
        y = -D
        while y < D - 1e-6:
            w = min(rng.uniform(0.6, 1.0), D - y)
            xa, xb = sx * (W - 0.05), sx * (W + pout(PH - 0.3) + 0.05)
            blk = Part().hexa([(min(xa, xb), y + 0.005, PH - 0.3), (max(xa, xb), y + 0.005, PH - 0.3),
                               (max(xa, xb), y + w - 0.005, PH - 0.3), (min(xa, xb), y + w - 0.005, PH - 0.3),
                               (min(xa, sx * (W + 0.06)), y + 0.005, PH + 0.06), (max(xa, sx * (W + 0.06)), y + 0.005, PH + 0.06),
                               (max(xa, sx * (W + 0.06)), y + w - 0.005, PH + 0.06), (min(xa, sx * (W + 0.06)), y + w - 0.005, PH + 0.06)])
            blk.normals()
            blk.bevel(0.02)
            pc.add(blk, DRESS, shift=rs(rng))
            y += w

    # flat buttresses
    for cx, w in ((-6.35, 1.3), (6.35, 1.3), (-2.6, 1.0), (2.6, 1.0)):
        x0, x1 = cx - w / 2, cx + w / 2
        b = Part().gbox((x0, D - 0.05, -SUNK), (x1, D + 0.32, 12.9), 0.55)
        b.hexa([(x0, D - 0.05, 12.9), (x1, D - 0.05, 12.9), (x1, D + 0.32, 12.9), (x0, D + 0.32, 12.9),
                (x0, D - 0.05, 13.42), (x1, D - 0.05, 13.42), (x1, D + 0.02, 13.42), (x0, D + 0.02, 13.42)])
        b.weld(0.001)
        b.bevel(0.025, min_angle=20)
        no_bottom(b)
        pc.add(b, SAND, shift=rs(rng))
    # quoins on the two outer angles
    for sx in (-1, 1):
        z = PH + 0.2
        j = 0
        while z < 12.75:
            la, lb = (0.85, 0.45) if j % 2 == 0 else (0.45, 0.85)
            h = rng.uniform(0.44, 0.54)
            pr = 0.05 + rng.uniform(-0.008, 0.01)
            xa, xb = sx * (W + pr), sx * (W - la * rng.uniform(0.92, 1.08))
            stone(pc, (min(xa, xb), D + 0.32 - lb, z), (max(xa, xb), D + 0.32 + pr, z + h - 0.02), DRESS, bevel=0.03, chip=0.2)
            z += h
            j += 1
    # windows: dressed surrounds; the upper pairs share a hood arch, a colonnette and a roundel
    for cx, b, s, w in singles:
        voussoirs(pc, w + 0.26, b - 0.13, s, DRESS, k=1.0, n=3, thick=0.17, proud=0.035, depth=0.2,
                  xf=T((cx, D, 0)) @ Rz(180), jamb_w=(0.24, 0.16), key=False)
        sill(pc, cx, w / 2 + 0.36, b - 0.13, D, 1)
    for cx, b, s in twins:
        voussoirs(pc, 1.36, b - 0.13, s + 0.02, DRESS, k=0.9, n=5, thick=0.2, proud=0.045, depth=0.2,
                  xf=T((cx, D, 0)) @ Rz(180), jamb_w=(0.26, 0.18))
        cl = Part().lathe([(0.0, b - 0.13), (0.12, b - 0.13), (0.12, b - 0.02), (0.07, b + 0.05), (0.07, s - 0.12), (0.125, s - 0.02),
                           (0.125, s + 0.07), (0.0, s + 0.07)], 8, center=(cx, D - 0.06))
        pc.add(cl, DRESS, uv="cyl", center=(cx, D - 0.06), radius=0.1)
        sill(pc, cx, 0.95, b - 0.13, D, 1)
    # door, its stones, a carved shield over it, and the flight of steps
    voussoirs(pc, 1.8, 1.4, 3.2, DRESS, k=0.9, n=6, thick=0.34, proud=0.05, depth=0.3, xf=front)
    plank_door(pc, 1.86, 1.38, 3.2, 0.9, 6, T((0, D - 0.5, 0)) @ Rz(180), thick=0.1, straps=(0.14, 0.52, 0.9), stud_rows=True)
    zs_ = 5.55   # shield centre
    stone(pc, (-0.52, -0.03, zs_ - 0.62), (0.52, 0.2, zs_ + 0.56), DRESS, bevel=0.02, chip=0.15, xf=front)
    sh = [(-0.36, zs_ + 0.42), (0.36, zs_ + 0.42), (0.36, zs_ + 0.05), (0.31, zs_ - 0.2), (0.18, zs_ - 0.4), (0.0, zs_ - 0.52),
          (-0.18, zs_ - 0.4), (-0.31, zs_ - 0.2), (-0.36, zs_ + 0.05)]
    shp = Part().prism(sh, "y", -0.085, 0.0)
    shp.bevel(0.022)
    pc.add(shp, DRESS, xf=front, shift=rs(rng))
    # the charge: a tower
    twp = [(-0.13, zs_ - 0.25), (0.13, zs_ - 0.25), (0.11, zs_ + 0.1), (0.15, zs_ + 0.14), (0.15, zs_ + 0.27), (0.09, zs_ + 0.27),
           (0.09, zs_ + 0.2), (0.03, zs_ + 0.2), (0.03, zs_ + 0.27), (-0.03, zs_ + 0.27), (-0.03, zs_ + 0.2), (-0.09, zs_ + 0.2),
           (-0.09, zs_ + 0.27), (-0.15, zs_ + 0.27), (-0.15, zs_ + 0.14), (-0.11, zs_ + 0.1)]
    chg = Part().prism(twp, "y", -0.125, -0.07)
    chg.bevel(0.008)
    pc.add(chg, DRESS, xf=front, shift=rs(rng))
    SW = 3.8
    step_slab(pc, SW, 1.45, 1.4 + SUNK, T((0, D - 0.05, 1.4)), wear=0.03)
    for k2 in range(6):
        top = 1.4 - 0.2 * (k2 + 1)
        step_slab(pc, SW, 0.33, top + SUNK, T((0, D + 1.4 + 0.33 * k2, top)), wear=0.05)
    # corbelled machicolations: three-stone corbels, little arches between them, parapet above
    for i in range(16):
        x = -6.5625 + 0.875 * i
        for s_ in range(3):
            z0 = 13.25 + 0.38 * s_
            y1 = D + 0.25 * (s_ + 1)
            cp = Part().prism([(D - 0.03, z0 + 0.006), (y1 - 0.15, z0 + 0.006), (y1 - 0.03, z0 + 0.16), (y1, z0 + 0.30),
                               (y1, z0 + 0.374), (D - 0.03, z0 + 0.374)], "x", x - 0.15 - 0.01 * s_, x + 0.15 + 0.01 * s_)
            cp.bevel(0.012, min_angle=40)
            pc.add(cp, DRESS, shift=rs(rng))
    for i in range(15):
        xa, xb = -6.5625 + 0.875 * i, -6.5625 + 0.875 * (i + 1)
        gap0, gap1 = xa + 0.16, xb - 0.16
        soff = [(lerp(gap0, gap1, t / 6), 14.39 + 0.17 * math.sin(math.pi * t / 6)) for t in range(7)]
        ar = Part().prism([(xa, 14.75), (xa, 14.39)] + soff + [(xb, 14.39), (xb, 14.75)], "y", D + 0.40, D + 0.78)
        pc.add(ar, DRESS, shift=rs(rng))
    for xa, xb in ((-W, -6.5625), (6.5625, W)):
        pc.add(Part().box((xa, D + 0.40, 14.39), (xb, D + 0.78, 14.75)), DRESS)
    lint = Part().gbox((-W, D + 0.40, 14.75), (W, D + 0.78, 15.3), 0.55)
    lint.bevel(0.02)
    pc.add(lint, SAND)
    for i in range(8):
        merlon(pc, (-6.125 + 1.75 * i, D + 0.59, 0), 180, 1.1, t=0.36, z0=15.2, z1=16.15)
        pc.streak((-7.0 + 1.75 * i, D + 0.78, 15.3), (1, 0, 0), 0.33, 1.3, 0.28)
    for sx in (-1, 1):
        x0, x1 = (W - 0.4, W) if sx > 0 else (-W, -W + 0.4)
        pc.add(Part().box((x0, -D, TOP - 0.05), (x1, D + 0.42, 15.3)), SAND)
        for yy in (-0.75, 0.75):
            merlon(pc, (sx * (W - 0.2), yy, 0), 90 * sx, 0.9, t=0.38, z0=15.2, z1=16.15, fancy=False)
    pc.add(Part().box((-W, -D, TOP - 0.05), (W, -D + 0.4, 15.3)), SAND)
    for i in range(8):
        merlon(pc, (-6.125 + 1.75 * i, -D + 0.2, 0), 0, 1.1, t=0.38, z0=15.2, z1=16.15, fancy=False)
    # flank doors at wall-walk level
    for sx in (-1, 1):
        plank_door(pc, 0.96, WALL_H - 0.02, WALL_H + 1.3, 0.9, 4, T((sx * (W - 0.32), WALK_Y, 0)) @ Rz(90 * sx))
    return pc


# --------------------------------------------------------------------------
# Ground
# --------------------------------------------------------------------------
CH_X = 0.9      # the gutter runs along Blender -Y (toward the gate) at this x
CH_Y0, CH_Y1 = -4.6, -12.2
KERB = 14.2     # inner edge of the kerb where cobble meets dirt (east and west)


def cobble_h(x, y):
    r = math.hypot(x, y + 1.0)
    h = -0.015 + 0.02 * nz(x * 0.12, y * 0.12, 0.3) + 0.007 * nz(x * 0.5, y * 0.5, 1.7)   # unchanged: props stand on it
    h -= 0.05 * math.exp(-(r / 5.0) ** 2)
    if CH_Y1 - 0.9 < y < CH_Y0 + 0.8:
        d = abs(x - CH_X)
        h -= (0.07 + 0.03 * (-y / 15.0)) * smoothstep(0.27, 0.15, d) * smoothstep(CH_Y0 + 0.8, CH_Y0, y) * smoothstep(CH_Y1 - 0.9, CH_Y1 - 0.3, y)
    h -= 0.25 * smoothstep(KERB + 0.22, KERB + 0.4, abs(x))
    h -= 0.16 * smoothstep(14.5, 15.0, abs(y) + 0.3 * nz(x * 0.4, y * 0.4, 5.0))
    return h


def make_ground():
    pc = Piece("ground_cobble", grime="none", ground=False, seed=51, ao_dist=0.5)
    rng = pc.rng
    xs = sorted(set([round(-15 + 0.6 * i, 3) for i in range(51)] +
                    [CH_X - 0.44, CH_X - 0.27, CH_X - 0.15, CH_X, CH_X + 0.15, CH_X + 0.27, CH_X + 0.44,
                     KERB, KERB + 0.22, -KERB, -KERB - 0.22]))
    ys = sorted(set([round(-15 + 0.6 * j, 3) for j in range(51)] + [CH_Y0 + 0.4, CH_Y1 - 0.6]))
    p = Part()
    grid = [[p.v((x, y, cobble_h(x, y))) for y in ys] for x in xs]
    for i in range(len(xs) - 1):
        for j in range(len(ys) - 1):
            p.f([grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]])
    pc.add(p, COBBLE, keep_normals=True)

    def slab(x0, x1, y0, y1, top, thick=0.14, bevel=0.016, chip=0.2):
        t0 = top + rng.uniform(-0.006, 0.006)
        st = Part().box((x0, y0, t0 - thick), (x1, y1, t0))
        st.chip(rng, chip, 0.03)
        st.bevel(bevel)
        st.rot("X", rng.uniform(-0.5, 0.5), ((x0 + x1) / 2, (y0 + y1) / 2, t0))
        st.rot("Y", rng.uniform(-0.5, 0.5), ((x0 + x1) / 2, (y0 + y1) / 2, t0))
        pc.add(st, DRESS, shift=rs(rng))

    # stone-lined gutter: two rows of edge stones and a bed of flat stones
    y = CH_Y0
    while y > CH_Y1 + 0.05:
        ln = min(rng.uniform(0.45, 0.7), y - CH_Y1)
        ym = y - ln / 2
        for s in (-1, 1):
            xa, xb = CH_X + s * 0.19, CH_X + s * 0.43
            slab(min(xa, xb), max(xa, xb), y - ln + 0.006, y - 0.006, cobble_h(CH_X + s * 0.5, ym) + 0.018)
        y -= ln
    y = CH_Y0 - 0.1
    while y > CH_Y1 + 0.05:
        ln = min(rng.uniform(0.4, 0.6), y - CH_Y1)
        slab(CH_X - 0.185, CH_X + 0.185, y - ln + 0.006, y - 0.006, cobble_h(CH_X, y - ln / 2) + 0.012, thick=0.08, chip=0.1)
        y -= ln
    # drain slab at the foot of the gutter, and a sump stone at its head
    gz = cobble_h(CH_X + 0.6, CH_Y1 - 0.4)
    dr = Part().box((CH_X - 0.5, CH_Y1 - 0.85, gz - 0.16), (CH_X + 0.5, CH_Y1 + 0.03, gz + 0.03))
    slots = Part()
    for i in range(5):
        slots.box((CH_X - 0.3 + 0.13 * i, CH_Y1 - 0.72, gz - 0.4), (CH_X - 0.25 + 0.13 * i, CH_Y1 - 0.12, gz + 0.2))
    dr.cut(slots)
    dr.bevel(0.012)
    pc.add(dr, DRESS, shift=rs(rng))
    sz = cobble_h(CH_X + 0.6, CH_Y0 + 0.4)
    sm = Part().box((CH_X - 0.45, CH_Y0 - 0.02, sz - 0.2), (CH_X + 0.45, CH_Y0 + 0.75, sz + 0.03))
    sm.cut(Part().box((CH_X - 0.27, CH_Y0 - 0.2, sz - 0.07), (CH_X + 0.27, CH_Y0 + 0.55, sz + 0.2)))
    sm.bevel(0.015)
    pc.add(sm, DRESS, shift=rs(rng))
    # kerb stones where the cobbles stop short of the east and west walls
    for s in (-1, 1):
        y = -14.4
        while y < 14.4:
            ln = min(rng.uniform(0.5, 0.85), 14.4 - y)
            xa, xb = s * (KERB + rng.uniform(0.0, 0.02)), s * (KERB + 0.27 + rng.uniform(-0.02, 0.02))
            slab(min(xa, xb), max(xa, xb), y + 0.006, y + ln - 0.006, cobble_h(s * (KERB - 0.1), y + ln / 2) + 0.045, thick=0.3,
                 bevel=0.02, chip=0.3)
            y += ln

    # larger flagstones: the gate threshold (through the passage) and the foot of the keep steps
    def flags(x0, x1, y0, y1, top_fn):
        y = y0
        while y < y1 - 0.05:
            dp = min(rng.uniform(0.6, 0.95), y1 - y)
            if y1 - (y + dp) < 0.35:
                dp = y1 - y
            x = x0
            while x < x1 - 0.05:
                w = min(rng.uniform(0.55, 1.2), x1 - x)
                if x1 - (x + w) < 0.35:
                    w = x1 - x
                slab(x + 0.008, x + w - 0.008, y + 0.008, y + dp - 0.008, top_fn(x + w / 2, y + dp / 2), thick=0.14)
                x += w
            y += dp

    flags(-1.52, 1.52, -17.4, -12.95, lambda x, y: max(cobble_h(x, max(y, -14.4)), -0.03) + 0.03)
    flags(-2.7, 2.7, 8.1, 9.95, lambda x, y: cobble_h(x, y) + 0.028)

    def col(co, n, val, m):
        g = 0.86 + 0.14 * max(-1.0, min(1.0, nz(co.x * 0.22, co.y * 0.22, 9.0)))
        r = math.hypot(co.x, co.y + 1.0)
        dgut = abs(co.x - CH_X)
        if CH_Y1 - 1.0 < co.y < CH_Y0 + 0.9:
            g *= 1.0 - 0.22 * smoothstep(0.75, 0.15, dgut)
        worn = smoothstep(6.5, 1.5, r + 1.2 * nz(co.x * 0.3, co.y * 0.3, 2.0))
        g *= 1.0 - 0.22 * worn
        g *= 1.0 - 0.3 * smoothstep(0.2, 0.75, nz(co.x * 0.11, co.y * 0.11, 4.0))        # damp patches
        g *= 1.0 - 0.35 * smoothstep(KERB - 1.2, KERB + 0.1, abs(co.x))                  # dirt washed up to the kerb
        g *= 1.0 - 0.35 * smoothstep(12.6, 14.2, abs(co.y))                               # and to the wall feet
        if m == DRESS:
            g *= 0.92
        return val * g

    pc.col_fn = col
    return pc


def make_ground_dirt():
    pc = Piece("ground_dirt", grime="none", ground=False, seed=52, ao_dist=0.3)
    xs = sorted(set([-27 + i for i in range(55)] + [KERB + 0.24, KERB + 0.34, -KERB - 0.24, -KERB - 0.34]))
    ys = sorted(set([-24 + j for j in range(49)] + [14.55, 15.05, -14.55, -15.05]))

    def h(x, y):
        inside = (1.0 - smoothstep(KERB + 0.24, KERB + 0.34, abs(x))) * (1.0 - smoothstep(14.55, 15.05, abs(y)))
        return -0.32 * inside + 0.02 * nz(x * 0.15, y * 0.15, 7.0) + 0.012 * nz(x * 0.5, y * 0.5, 1.0) * (1 - inside)

    p = Part()
    grid = [[p.v((x, y, h(x, y))) for y in ys] for x in xs]
    for i in range(len(xs) - 1):
        for j in range(len(ys) - 1):
            p.f([grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]])
    pc.add(p, MUD, keep_normals=True)

    def col(co, n, val, m):
        g = 0.82 + 0.18 * max(-1.0, min(1.0, nz(co.x * 0.2, co.y * 0.2, 4.0)))
        g *= 1.0 - 0.3 * smoothstep(0.2, 0.8, nz(co.x * 0.09, co.y * 0.09, 8.0))
        return g

    pc.col_fn = col
    return pc


# --------------------------------------------------------------------------
# Props
# --------------------------------------------------------------------------
def make_well():
    pc = Piece("well", seed=61, ao_dist=0.9)
    pc.col_floor = {BEAM: 0.3, PLANK: 0.3}
    rng = pc.rng
    for i in range(12):
        a0, a1 = TAU * i / 12 + 0.008, TAU * (i + 1) / 12 - 0.008
        b = Part().sector(0.98, 1.75 + rng.uniform(-0.07, 0.07), a0, a1, -0.15, 0.10 + rng.uniform(-0.015, 0.015), segs=2)
        b.chip(rng, 0.2, 0.04)
        b.bevel(0.02)
        b.jitter(rng, 0.004)
        pc.add(b, DRESS, uv="cyl", radius=1.4, shift=rs(rng))
    for c in range(3):
        z0 = 0.085 + 0.27 * c
        off = (c % 2) * TAU / 20
        for i in range(10):
            a0, a1 = off + TAU * i / 10 + 0.012, off + TAU * (i + 1) / 10 - 0.012
            b = Part().sector(0.72 + rng.uniform(-0.01, 0.01), 1.05 + rng.uniform(-0.02, 0.02), a0, a1,
                              z0 + 0.006, z0 + 0.264, segs=3)
            b.chip(rng, 0.2, 0.045)
            b.bevel(0.02)
            pc.add(b, RUB, uv="cyl", radius=1.05, shift=rs(rng))
    for i in range(8):
        a0, a1 = TAU * i / 8 + 0.01, TAU * (i + 1) / 8 - 0.01
        b = Part().sector(0.68, 1.11 + rng.uniform(-0.012, 0.012), a0, a1, 0.89, 1.0 + rng.uniform(-0.008, 0.008), segs=3)
        b.chip(rng, 0.3, 0.035)
        b.bevel(0.018)
        pc.add(b, DRESS, uv="cyl", radius=1.05, shift=rs(rng))
    sh = Part().lathe([(0, -1.8), (0.74, -1.8), (0.74, -0.9), (0.74, 0.3)], 20, caps=False)
    sh.face_inward((0, 0, -0.5))
    pc.add(sh, RUB, uv="cyl", radius=0.74, keep_normals=True)
    # timber frame, pegged
    PX = 1.34
    for sx in (-1, 1):
        x = sx * PX
        pc.timber((x, 0, -0.15), (x, 0, 2.5), 0.16, 0.16, BEAM)
        pc.timber((x, -0.85, 2.52), (x, 0.85, 2.52), 0.12, 0.12, BEAM)
        for sy in (-1, 1):
            pc.timber((x, sy * 0.85, 2.58), (x, 0, 3.08), 0.09, 0.10, BEAM, up=(1, 0, 0))
            pc.timber((x, sy * 0.05, 1.95), (x, sy * 0.55, 2.47), 0.07, 0.07, BEAM, up=(1, 0, 0))
            peg(pc, (x + sx * 0.05, sy * 0.5, 2.44), (sx, 0, 0))
            peg(pc, (x + sx * 0.05, sy * 0.78, 2.58), (sx, 0, 0))
        peg(pc, (x + sx * 0.075, 0.0, 2.5), (sx, 0, 0))
        peg(pc, (x + sx * 0.075, 0.0, 1.98), (sx, 0, 0))
        stone(pc, (x - 0.22, -0.22, -0.12), (x + 0.22, 0.22, 0.07), DRESS, bevel=0.025, chip=0.3)
        # iron strap round the post where the windlass bears
        pc.block((x - 0.09, -0.09, 1.56), (x + 0.09, 0.09, 1.61), IRON, bevel=0.004)
        pc.block((x - 0.09, -0.09, 1.80), (x + 0.09, 0.09, 1.85), IRON, bevel=0.004)
    pc.timber((-1.62, 0, 3.07), (1.62, 0, 3.07), 0.10, 0.12, BEAM)
    for sy in (-1, 1):
        nrm = Vector((0, sy * 0.5, 0.85)).normalized()
        for i in range(7):
            xc = -1.38 + 0.46 * i
            lo = 0.98 + rng.uniform(-0.05, 0.05)
            pc.timber((xc, sy * lo, 2.56 + rng.uniform(-0.008, 0.008)), (xc, sy * -0.03, 3.155), 0.44, 0.026, PLANK,
                      up=tuple(nrm), bevel=0.004)
        for f in (0.25, 0.8):   # battens across the boards
            y, z = sy * lerp(0.98, 0.0, f), lerp(2.56, 3.155, f) + 0.028
            pc.timber((-1.6, y, z), (1.6, y, z), 0.05, 0.028, BEAM, up=tuple(nrm), bevel=0.005)
    pc.timber((-1.63, 0, 3.2), (1.63, 0, 3.2), 0.14, 0.035, BEAM, bevel=0.006)   # ridge board
    # windlass with iron bands, crank, rope and bucket
    pc.rod((-PX - 0.12, 0, 1.7), (PX + 0.12, 0, 1.7), 0.08, BEAM, segs=10, nlen=5)
    for xx in (-0.42, 0.42, -1.05, 1.05):
        pc.rod((xx - 0.02, 0, 1.7), (xx + 0.02, 0, 1.7), 0.087, IRON, segs=10)
    pc.rod((PX + 0.12, 0, 1.7), (PX + 0.2, 0, 1.7), 0.02, IRON, segs=6)
    pc.rod((PX + 0.2, 0, 1.72), (PX + 0.2, 0, 1.40), 0.018, IRON, segs=6)
    pc.rod((PX + 0.2, 0, 1.41), (PX + 0.48, 0, 1.41), 0.022, IRON, segs=6)
    for i in range(9):   # rope wound on the barrel
        xx = -0.25 + 0.058 * i
        ring = Part().lathe([(0.082, -0.027), (0.106, -0.027), (0.112, 0.0), (0.106, 0.027), (0.082, 0.027)], 10, closed_profile=True)
        ring.xform(T((xx, 0, 1.7)) @ Ry(90))
        pc.add(ring, ROPE)
    pc.rod((0.0, 0.10, 1.7), (0.0, 0.0, 1.44), 0.014, ROPE, segs=5, nlen=2)
    bz = 1.02

    def bucket(c, bz, tilt=None):
        M = T(c) if tilt is None else T(c) @ tilt
        bk = Part().lathe([(0, bz), (0.125, bz), (0.165, bz + 0.3), (0.145, bz + 0.3), (0.112, bz + 0.03), (0, bz + 0.03)], 12)
        pc.add(bk, PLANK, uv="cyl", radius=0.16, xf=M)
        for zz in (0.07, 0.23):
            r = 0.125 + 0.04 * zz / 0.3
            pc.add(Part().lathe([(r - 0.002, bz + zz - 0.015), (r + 0.007, bz + zz - 0.015), (r + 0.009, bz + zz + 0.015),
                                 (r + 0.001, bz + zz + 0.015)], 12, closed_profile=True), IRON, uv="cyl", radius=0.16, xf=M)
        prev = None
        for i in range(9):
            t = math.pi * i / 8
            q = (0.155 * math.cos(t), 0.0, bz + 0.3 + 0.12 * math.sin(t))
            if prev:
                pc.add(Part().cyl(prev, q, 0.007, segs=4), IRON, xf=M)
            prev = q

    bucket((0, 0, 0), bz)
    bucket((1.25, -0.95, 0.105 - 0.0), 0.0)            # a second bucket set down on the paving
    rope_coil(pc, (-1.15, 0.85, 0.125), r=0.21, turns=4)
    pc.rod((PX - 0.1, 0.0, 1.25), (PX - 0.26, 0.0, 1.22), 0.012, IRON, segs=5)   # hook on the post
    pc.rod((PX - 0.26, 0.0, 1.22), (PX - 0.27, 0.0, 1.30), 0.012, IRON, segs=5)

    def col(co, n, val, m):
        if co.z < 0.0 and math.hypot(co.x, co.y) < 0.8:
            return val * smoothstep(-1.5, 0.2, co.z)
        if m in (DRESS, RUB) and math.hypot(co.x, co.y) < 1.2 and co.z > 0.1:   # splash-dark rim
            return val * (0.8 + 0.2 * smoothstep(0.2, 0.9, nz(co.x * 2, co.y * 2, 1.0) + 0.5))
        return val

    pc.col_fn = col
    return pc


def make_cart():
    pc = Piece("cart", grime="wood", seed=71, ao_dist=0.7)
    rng = pc.rng
    AX = 0.662
    pc.default_xf = T((0, 0, AX)) @ Ry(14.0) @ T((0, 0, -AX))
    for sy in (-1, 1):
        pc.timber((-1.35, sy * 0.48, 0.86), (1.3, sy * 0.48, 0.86), 0.09, 0.12, BEAM)
        pc.timber((1.25, sy * 0.48, 0.86), (3.3, sy * 0.36, 0.86), 0.085, 0.10, BEAM, taper=0.75)
        pc.block((-0.13, sy * 0.48 - 0.06, 0.70), (0.13, sy * 0.48 + 0.06, 0.81), BEAM, bevel=0.01)
        pc.block((1.2, sy * 0.48 - 0.055, 0.795), (1.36, sy * 0.48 + 0.055, 0.925), IRON, bevel=0.004)       # scarf strap
        pc.block((3.2, sy * 0.365 - 0.04, 0.82), (3.27, sy * 0.365 + 0.04, 0.9), IRON, bevel=0.004)          # shaft tip band
        for x in (-1.15, -0.4, 0.4, 1.15):
            pc.timber((x, sy * 0.63, 0.90), (x, sy * 0.80, 1.56), 0.05, 0.05, BEAM, up=(1, 0, 0), bevel=0.006)
            peg(pc, (x, sy * 0.80 + sy * 0.02, 1.54), (0, sy, 0), r=0.01, length=0.03)
            peg(pc, (x, sy * 0.715 + sy * 0.02, 1.24), (0, sy, 0), r=0.01, length=0.03)
        pc.timber((-1.32, sy * 0.80, 1.56), (1.32, sy * 0.80, 1.56), 0.05, 0.06, BEAM, bevel=0.006)
        pc.timber((-1.32, sy * 0.715, 1.24), (1.32, sy * 0.715, 1.24), 0.04, 0.05, BEAM, bevel=0.006)
        pc.timber((-1.3, sy * 0.66, 1.07), (1.3, sy * 0.66, 1.07), 0.024, 0.21, PLANK, bevel=0.004)
        studs(pc, [(x, sy * 0.675, 1.07 + dz) for x in (-1.15, -0.4, 0.4, 1.15) for dz in (-0.06, 0.06)], r=0.012,
              out=(0, sy, 0))
    for x in (-1.2, -0.4, 0.4, 1.2):
        pc.timber((x, -0.70, 0.95), (x, 0.70, 0.95), 0.08, 0.06, BEAM)
    for i in range(6):
        y = -0.5 + 0.2 * i
        pc.timber((-1.36 + rng.uniform(-0.04, 0.04), y, 0.995), (1.36 + rng.uniform(-0.04, 0.04), y, 0.995), 0.19, 0.03,
                  PLANK, bevel=0.004)
        studs(pc, [(x, y + dy, 1.011) for x in (-1.2, -0.4, 0.4, 1.2) for dy in (-0.05, 0.05)], r=0.009, out=(0, 0, 1))
    pc.timber((1.33, -0.64, 1.12), (1.33, 0.64, 1.12), 0.025, 0.30, PLANK, bevel=0.004)
    pc.timber((0, -0.74, AX), (0, 0.74, AX), 0.12, 0.12, BEAM)
    pc.timber((2.6, -0.42, 0.90), (2.6, 0.42, 0.90), 0.06, 0.05, BEAM, bevel=0.006)
    # a load: straw and a coil of rope
    straw(pc, -0.45, 0.0, 0.62, 0.34, z=1.0, seed=3, squash=0.8)
    straw(pc, 0.5, 0.12, 0.42, 0.2, z=1.0, seed=8, squash=0.9)
    rope_coil(pc, (0.95, -0.3, 1.035), r=0.17, turns=3, thick=0.018)
    # wheels stay level
    for sy in (-1, 1):
        xf = T((0, sy * 0.86, AX)) @ Rx(90) @ Rz(rng.uniform(0, 36))
        hub = Part().lathe([(0, -0.19), (0.085, -0.19), (0.105, -0.14), (0.125, -0.04), (0.125, 0.04), (0.105, 0.14),
                            (0.085, 0.19), (0, 0.19)], 12)
        pc.add(hub, BEAM, uv="cyl", radius=0.12, xf=xf)
        for zz in (-0.165, 0.135, -0.015):
            rr = 0.097 if abs(zz) > 0.1 else 0.127
            pc.add(Part().lathe([(rr - 0.004, zz), (rr + 0.008, zz), (rr + 0.008, zz + 0.03), (rr - 0.004, zz + 0.03)], 12,
                                closed_profile=True), IRON, uv="cyl", radius=0.12, xf=xf)
        pc.add(Part().cyl((0, 0, -0.26), (0, 0, 0.26), 0.035, segs=6), IRON, uv="grain", axis=(0, 0, 1), xf=xf)
        pc.add(Part().cyl((-0.06, 0, 0.225), (0.06, 0, 0.225), 0.009, segs=4), IRON, xf=xf)   # linchpin
        for i in range(10):
            a = TAU * i / 10
            d = Vector((math.cos(a), math.sin(a), 0))
            sp = Part().beam(d * 0.11, d * 0.575, 0.07, 0.06, up=(0, 0, 1), seg=0, taper=0.72)
            sp.bevel(0.008)
            pc.add(sp, PLANK, uv="grain", axis=tuple(d), xf=xf)
        for i in range(5):   # five felloes, with their joints
            a0, a1 = TAU * i / 5 + 0.012, TAU * (i + 1) / 5 - 0.012
            rim = Part().lathe([(0.56, -0.04), (0.645, -0.04), (0.645, 0.04), (0.56, 0.04)], 4, a0, a1, closed_profile=True)
            rim.bevel(0.006, min_angle=60)
            pc.add(rim, PLANK, uv="cyl", radius=0.6, swap=True, xf=xf, shift=rs(rng))
        pc.add(Part().lathe([(0.643, -0.045), (0.662, -0.045), (0.662, 0.045), (0.643, 0.045)], 20, closed_profile=True),
               IRON, uv="cyl", radius=0.66, xf=xf)
        tyre_nails = [(0.664 * math.cos(TAU * (i + 0.5) / 10), 0.664 * math.sin(TAU * (i + 0.5) / 10), 0.0) for i in range(10)]
        for q in tyre_nails:
            d = Vector(q).normalized()
            pc.add(Part().cyl(Vector(q) - d * 0.004, Vector(q) + d * 0.012, 0.014, 0.008, segs=4), IRON, xf=xf)
    return pc


def make_stable():
    pc = Piece("stable_leanto", grime="wood", seed=91, ao_dist=1.0)
    rng = pc.rng
    XS = (-3.85, -1.93, 0.0, 1.93, 3.85)
    YB, YF = -1.6, 1.55
    ZB, ZF = 3.48, 2.47   # plate centres, back and front
    slope = (ZB - ZF) / (YF - YB)

    def raf_top(y):
        return ZB + 0.08 + 0.13 - slope * (y - YB)

    for x in XS:
        pc.timber((x, YF, -0.15), (x, YF, ZF - 0.08), 0.18, 0.18, BEAM)
        pc.timber((x, YB, -0.15), (x, YB, ZB - 0.07), 0.16, 0.16, BEAM)
        pc.timber((x, YB, 2.28), (x, YF, 2.28), 0.12, 0.14, BEAM)
        stone(pc, (x - 0.2, YF - 0.2, -0.12), (x + 0.2, YF + 0.2, 0.09), DRESS, bevel=0.025, chip=0.3)
        peg(pc, (x, YF + 0.09, 2.28), (0, 1, 0))
        peg(pc, (x, YF + 0.09, ZF - 0.02), (0, 1, 0))
        for d in (-1, 1):
            if -3.9 < x + d * 0.6 < 3.9:
                pc.timber((x + d * 0.09, YF, 1.72), (x + d * 0.62, YF, ZF - 0.07), 0.08, 0.08, BEAM, up=(0, 1, 0))
                peg(pc, (x + d * 0.5, YF + 0.04, ZF - 0.19), (0, 1, 0), r=0.011)
    pc.timber((-4.08, YF, ZF), (4.08, YF, ZF), 0.18, 0.18, BEAM)
    pc.timber((-4.08, YB, ZB), (4.08, YB, ZB), 0.16, 0.16, BEAM)
    for i in range(9):   # rafters, their feet showing under the eave
        x = -4.0 + i
        y0, y1 = -1.76, 2.2
        pc.timber((x, y0, raf_top(y0) - 0.065), (x, y1, raf_top(y1) - 0.065), 0.09, 0.13, BEAM, up=(0, slope, 1))
    for y in (-1.2, -0.2, 0.8, 1.8):   # tiling battens
        pc.timber((-4.2, y, raf_top(y) + 0.015), (4.2, y, raf_top(y) + 0.015), 0.06, 0.03, BEAM, up=(0, slope, 1), bevel=0)
    tiled_pitch(pc, -4.22, 4.22, raf_top(-1.80) + 0.03, -1.80, 2.26, slope)
    # stall partitions and end boards, nailed
    for x, ya, yb in ((-1.93, YB + 0.05, 0.9), (1.93, YB + 0.05, 0.9), (-3.85, YB + 0.05, YF), (3.85, YB + 0.05, YF)):
        for k in range(5):
            z = 0.2 + 0.265 * k
            pc.timber((x, ya, z), (x, yb + rng.uniform(-0.03, 0.03), z + rng.uniform(-0.01, 0.01)), 0.03, 0.24, PLANK, bevel=0.004)
            studs(pc, [(x + 0.017, yy, z + dz) for yy in (ya + 0.06, yb - 0.1) for dz in (-0.07, 0.07)], r=0.01, out=(1, 0, 0))
        if yb < 1.0:
            pc.timber((x, yb - 0.03, -0.1), (x, yb - 0.03, 1.45), 0.10, 0.10, BEAM)
    # hay racks in the end stalls, filled
    for xa, xb in ((-3.72, -2.05), (2.05, 3.72)):
        pc.timber((xa, -1.48, 1.35), (xb, -1.48, 1.35), 0.07, 0.07, BEAM)
        pc.timber((xa, -1.02, 2.05), (xb, -1.02, 2.05), 0.07, 0.07, BEAM)
        x = xa + 0.1
        while x < xb - 0.05:
            pc.rod((x, -1.48, 1.35), (x, -1.02, 2.05), 0.018, PLANK, segs=5)
            x += 0.14
        hay = Part()
        NX = 8
        rows = []
        for i in range(NX + 1):
            x = lerp(xa + 0.05, xb - 0.05, i / NX)
            b = 0.06 * nz(x * 3.0, 1.0, 2.0)
            rows.append([(x, -1.56, 1.42), (x, -1.44 + b * 0.3, 1.44), (x, -1.12 + b, 1.95 + b), (x, -1.2 + b, 2.22 + 0.1 * nz(x * 5, 3, 1)),
                         (x, -1.56, 2.18)])
        hay.loft(rows)
        pc.add(hay, ROPE, shift=rs(rng))
    # straw on the stall floors
    straw(pc, -2.9, -0.4, 0.95, 0.16, z=-0.02, seed=1, squash=1.15)
    straw(pc, 2.85, -0.5, 1.0, 0.18, z=-0.02, seed=5, squash=1.1)
    straw(pc, 0.9, -0.9, 0.75, 0.42, z=-0.02, seed=9)
    # water trough in the middle bay, iron-banded
    tr = Part().box((-1.65, -1.45, 0.40), (-0.25, -0.93, 0.78))
    tr.cut(Part().box((-1.59, -1.39, 0.47), (-0.31, -0.99, 0.9)))
    tr.bevel(0.012)
    pc.add(tr, PLANK, uv="grain", axis=(1, 0, 0))
    for x in (-1.45, -0.45):
        pc.block((x - 0.08, -1.42, -0.05), (x + 0.08, -0.96, 0.41), BEAM, bevel=0.012)
        pc.block((x - 0.025, -1.458, 0.39), (x + 0.025, -0.922, 0.79), IRON, bevel=0.003)
    # tie rings, a pitchfork and a bucket hook
    for x in (-1.93, 1.93):
        ring = Part().lathe([(0.05, -0.008), (0.068, -0.008), (0.068, 0.008), (0.05, 0.008)], 10, closed_profile=True)
        ring.xform(T((x, YF + 0.105, 1.25)) @ Rx(90))
        pc.add(ring, IRON)
        pc.rod((x, YF + 0.08, 1.33), (x, YF + 0.11, 1.33), 0.014, IRON, segs=5)
    pc.rod((0.22, YB + 0.12, 0.0), (0.45, YB + 0.02, 1.75), 0.02, PLANK, segs=6)     # pitchfork leaning in the corner
    for dx in (-0.06, 0.0, 0.06):
        pc.rod((0.45 + dx, YB + 0.02, 1.75), (0.48 + dx * 1.4, YB - 0.0, 2.02), 0.008, IRON, segs=4)
    pc.col_floor = {ROPE: 0.45}
    return pc


def make_sconce():
    """Iron cresset: a forged bracket carrying a basket of pitch-soaked rag. Origin is the fixing
    point on the wall face; the bracket stands out toward +Y."""
    pc = Piece("torch_sconce", grime="none", ground=False, seed=81, ao_dist=0.25)
    rng = pc.rng
    pc.block((-0.05, 0.0, -0.2), (0.05, 0.012, 0.2), IRON, bevel=0.004)
    studs(pc, [(0, 0.012, 0.15), (0, 0.012, -0.15)], r=0.014, out=(0, 1, 0))
    C0 = Vector((0, 0.30, 0.0))           # foot of the basket
    pc.add(Part().beam((0, 0.01, 0.07), (0, 0.30, 0.02), 0.026, 0.02, seg=0), IRON)     # arm
    prev = None
    for i in range(7):                      # scrolled brace under the arm
        t = i / 6
        q = (0.0, 0.012 + 0.2 * t, -0.16 + 0.15 * math.sin(t * math.pi * 0.5) + 0.0)
        if prev:
            pc.add(Part().beam(prev, q, 0.02, 0.012, seg=0), IRON)
        prev = q
    for i in range(6):
        t = i / 5 * 4.2
        q = (0.0, 0.212 + 0.03 * math.cos(t - 1.2) * (1 - i / 9), -0.045 + 0.03 * math.sin(t - 1.2) * (1 - i / 9))
        if i:
            pc.add(Part().beam(prev, q, 0.02, 0.01, seg=0), IRON)
        prev = q
    pc.rod(tuple(C0 + Vector((0, 0, -0.04))), tuple(C0 + Vector((0, 0, 0.05))), 0.02, IRON, segs=6)   # stem
    zb, zt, rb, rt = 0.05, 0.27, 0.05, 0.1
    for (z, r) in ((zb, rb), (zb + 0.11, (rb + rt) / 2 + 0.008), (zt, rt)):
        ring = Part().lathe([(r - 0.006, z - 0.008), (r + 0.006, z - 0.008), (r + 0.006, z + 0.008), (r - 0.006, z + 0.008)], 10,
                            closed_profile=True, center=(C0.x, C0.y))
        pc.add(ring, IRON)
    pc.add(Part().cyl(C0 + Vector((0, 0, zb - 0.006)), C0 + Vector((0, 0, zb + 0.004)), rb, segs=10), IRON)
    for i in range(8):
        a = TAU * i / 8
        d = Vector((math.cos(a), math.sin(a), 0))
        pc.add(Part().beam(C0 + d * rb + Vector((0, 0, zb)), C0 + d * rt + Vector((0, 0, zt + 0.03)), 0.012, 0.008,
                           up=tuple(d), seg=0), IRON)
    # the fuel: a lumpy bundle of rag, and a few billets of wood standing in it
    rings = []
    for f, r in ((0.0, 0.035), (0.05, 0.055), (0.12, 0.072), (0.19, 0.08), (0.25, 0.07), (0.3, 0.045), (0.33, 0.012)):
        rings.append([tuple(C0 + Vector((math.cos(TAU * i / 9) * r * rng.uniform(0.85, 1.12),
                                         math.sin(TAU * i / 9) * r * rng.uniform(0.85, 1.12), zb + 0.01 + f))) for i in range(9)])
    pc.add(Part().loft(rings), ROPE, uv="cyl", center=(C0.x, C0.y), radius=0.08)
    for a, tl in ((0.4, 0.2), (2.6, 0.17), (4.4, 0.19)):
        d = Vector((math.cos(a), math.sin(a), 0))
        pc.rod(tuple(C0 + d * 0.025 + Vector((0, 0, zb + 0.06))), tuple(C0 + d * 0.065 + Vector((0, 0, zb + 0.06 + tl + 0.1))), 0.014,
               BEAM, segs=5)
    pc.empties.append(("flame", tuple(C0 + Vector((0, 0, zt + 0.16)))))
    return pc


def make_banner():
    """Origin is on the wall face at pole height; the cloth hangs down toward -Z."""
    pc = Piece("banner", grime="none", ground=False, seed=82, ao_dist=0.3)
    PY = 0.30
    for sx in (-1, 1):
        x = sx * 0.66
        pc.block((x - 0.035, 0.0, -0.13), (x + 0.035, 0.012, 0.09), IRON, bevel=0.004)
        pc.add(Part().beam((x, 0.008, 0.0), (x, PY + 0.03, 0.0), 0.022, 0.035, seg=0), IRON)
        pc.add(Part().beam((x, 0.008, -0.11), (x, PY - 0.04, -0.02), 0.018, 0.012, seg=0), IRON)
        pc.rod((sx * 0.80, PY, 0.0), (sx * 0.93, PY, 0.0), 0.034, IRON, segs=6, r1=0.004)
    pc.rod((-0.80, PY, 0.0), (0.80, PY, 0.0), 0.024, BEAM, segs=8, nlen=3)
    Wd = 1.1
    NX, NZ = 12, 34
    p = Part()

    def cloth(i, j):
        x = -Wd / 2 + Wd * i / NX
        t = j / NZ
        length = 3.85 + 0.6 * abs(x) / (Wd / 2)
        top = -0.035 - 0.035 * abs(math.sin(math.pi * (x + Wd / 2) / (Wd / 4)))
        z = top - t * length
        y = PY + 0.06 * math.sqrt(t) * math.cos(TAU * x / 0.43 + 0.6) * (0.35 + 0.65 * t)
        y += 0.09 * math.sin(math.pi * min(1.0, t * 1.1)) * (0.6 + 0.4 * nz(x * 1.2, z * 0.4, 2.0))
        y += 0.02 * nz(x * 3.0, z * 1.5, 0.0) * t
        return (x, y, z)

    g = [[p.v(cloth(i, j)) for j in range(NZ + 1)] for i in range(NX + 1)]
    for i in range(NX):
        for j in range(NZ):
            p.f([g[i][j], g[i][j + 1], g[i + 1][j + 1], g[i + 1][j]])
    pc.add(p, LINEN, uv="planar", axes=((1, 0, 0), (0, 0, 1)), keep_normals=True)
    for k in range(5):
        x = -Wd / 2 + Wd * k / 4
        x = max(-Wd / 2 + 0.045, min(Wd / 2 - 0.045, x))
        tab = Part().lathe([(0.026, -0.045), (0.034, -0.045), (0.034, 0.045), (0.026, 0.045)], 8, closed_profile=True)
        tab.xform(T((x, PY, 0.0)) @ Ry(90))
        pc.add(tab, LINEN)
        pc.add(Part().box((x - 0.045, PY - 0.006, -0.075), (x + 0.045, PY + 0.006, -0.02)), LINEN)
    pc.smooth_deg = 70.0
    return pc


def make_hoarding():
    """Six metres of timber hoarding: a covered fighting gallery hung outside the parapet,
    roofed back over the wall-walk. Same origin and footprint as a wall section."""
    pc = Piece("hoarding", grime="wood", ground=False, seed=95, ao_dist=1.0)
    pc.col_floor = {BEAM: 0.25, PLANK: 0.3}
    rng = pc.rng
    FZ = WALL_H + 0.17            # gallery floor
    YO = -HT - 1.32               # outer post line
    YI = HT + OVER - 0.14         # inner post line, on the edge of the wall-walk
    ZI, ZO = 12.7, 11.02          # roof plate heights, inner and outer
    slope = (ZI - ZO) / (YI - YO)
    for x in (-2.5, -1.5, -0.5, 0.5, 1.5, 2.5):   # floor beams through the foot of the parapet, on braces
        pc.timber((x, YO - 0.08, WALL_H + 0.07), (x, 0.05 + rng.uniform(-0.1, 0.25), WALL_H + 0.07), 0.14, 0.15, BEAM)
        pc.timber((x, -HT - 0.02, WALL_H - 1.15), (x, YO + 0.12, WALL_H - 0.02), 0.11, 0.11, BEAM, up=(1, 0, 0))
        pc.timber((x, -HT - 0.05, WALL_H - 1.35), (x, -HT - 0.05, WALL_H - 0.1), 0.12, 0.07, BEAM)
        peg(pc, (x + 0.06, YO + 0.35, WALL_H - 0.22), (1, 0, 0))
    for i in range(5):                              # floor boards
        y = -HT - 0.14 - 0.25 * i
        pc.timber((-3.0, y, FZ), (3.0, y, FZ), 0.24, 0.045, PLANK, bevel=0.004, wob=0.002)
    for x in (-2.0, 0.0, 2.0):                      # posts
        pc.timber((x, YO, WALL_H + 0.1), (x, YO, ZO), 0.13, 0.13, BEAM)
        pc.timber((x, YI, WALL_H - 0.02), (x, YI, ZI), 0.14, 0.14, BEAM)
        pc.timber((x - 0.07, YI, ZI - 0.75), (x - 0.6, YI, ZI - 0.07), 0.08, 0.08, BEAM, up=(0, 1, 0))
        pc.timber((x + 0.07, YI, ZI - 0.75), (x + 0.6, YI, ZI - 0.07), 0.08, 0.08, BEAM, up=(0, 1, 0))
        peg(pc, (x, YI + 0.07, ZI - 0.05), (0, 1, 0))
    pc.timber((-3.0, YO, ZO), (3.0, YO, ZO), 0.13, 0.13, BEAM, wob=0.002)
    pc.timber((-3.0, YI, ZI), (3.0, YI, ZI), 0.14, 0.14, BEAM, wob=0.002)
    pc.timber((-3.0, YO, FZ + 0.1), (3.0, YO, FZ + 0.1), 0.1, 0.12, BEAM, wob=0.002)
    pc.timber((-3.0, YO + 0.02, WALL_H + 1.25), (3.0, YO + 0.02, WALL_H + 1.25), 0.07, 0.09, BEAM, wob=0.002)
    # boarded outer face with arrow slots and hatches
    n = 24
    for i in range(n):
        x = -3.0 + 6.0 * (i + 0.5) / n
        zt = ZO - 0.1 + rng.uniform(-0.03, 0.02)
        zb = FZ - 0.32 + rng.uniform(-0.06, 0.04)
        if i % 4 == 2:        # an arrow slot: the board is cut short above and below it
            pc.timber((x, YO - 0.075, zb), (x, YO - 0.075, WALL_H + 0.95), 0.245, 0.03, PLANK, up=(0, 1, 0), bevel=0.004)
            pc.timber((x, YO - 0.075, WALL_H + 1.5), (x, YO - 0.075, zt), 0.245, 0.03, PLANK, up=(0, 1, 0), bevel=0.004)
            pc.timber((x - 0.09, YO - 0.075, WALL_H + 0.95), (x - 0.09, YO - 0.075, WALL_H + 1.5), 0.06, 0.03, PLANK, up=(0, 1, 0), bevel=0)
            pc.timber((x + 0.09, YO - 0.075, WALL_H + 0.95), (x + 0.09, YO - 0.075, WALL_H + 1.5), 0.06, 0.03, PLANK, up=(0, 1, 0), bevel=0)
        else:
            pc.timber((x, YO - 0.075, zb), (x, YO - 0.075, zt), 0.245, 0.03, PLANK, up=(0, 1, 0), bevel=0.004)
        studs(pc, [(x, YO - 0.092, FZ + 0.1), (x, YO - 0.092, ZO - 0.2)], r=0.011, out=(0, -1, 0))
    # roof: rafters and boards with cover battens, falling outward
    def rz(y):
        return ZI + 0.09 + 0.07 - slope * (YI - y)

    for i in range(7):
        x = -3.0 + i
        if abs(abs(x) - 3.0) < 1e-6:
            x *= 0.985
        y0, y1 = YI + 0.3, YO - 0.42
        pc.timber((x, y0, rz(y0) - 0.06), (x, y1, rz(y1) - 0.06), 0.09, 0.12, BEAM, up=(0, -slope, 1))
    nrm = Vector((0, -slope, 1)).normalized()
    nb = 20
    for i in range(nb):
        x = -3.0 + 6.0 * (i + 0.5) / nb
        y0, y1 = YI + 0.34 + rng.uniform(-0.03, 0.03), YO - 0.5 + rng.uniform(-0.08, 0.05)
        pc.timber((x, y0, rz(y0) + 0.016), (x, y1, rz(y1) + 0.016), 6.0 / nb - 0.012, 0.03, PLANK, up=tuple(nrm), bevel=0.004)
        if i % 2 == 0:
            xs_ = x + 3.0 / nb
            pc.timber((xs_, y0 - 0.02, rz(y0) + 0.045), (xs_, y1 + 0.05, rz(y1) + 0.045), 0.055, 0.025, BEAM, up=tuple(nrm), bevel=0)
    return pc


# --------------------------------------------------------------------------
# Catalogue: how the pieces connect (Godot axes: +Y up, Blender X = Godot X,
# Blender -Y = Godot +Z)
# --------------------------------------------------------------------------
WALL_NOTE = ("Curtain wall centred on local Z=0. Wall-walk surface at Y=9.0; parapet sill 9.95, merlon tops 11.2. "
             "Wall-walk 1.8 m wide (Z -1.32..+0.5), open on the courtyard side, carried on corbels. Masonry continues "
             "0.25 m below Y=0. The battered base steps out to Z=+1.55 at ground level; water spouts reach Z=+1.52. "
             "Lower 3 m of both faces is modelled bossed blocks; blocks that straddle a section joint are split "
             "between neighbours on shared course lines, so any variant may follow any other.")
WALL_META = {"length_axis": "X", "length": 6.0, "outside_face": "+Z", "courtyard_face": "-Z",
             "connects": "Tile end to end every 6 m along local X (ends at X=-3 and X=+3). Crenels fall on the joints. "
                         "Ends may be buried in tower_round, gatehouse or keep_front. All wall_straight variants are "
                         "interchangeable."}
SURF = ("large_sandstone_blocks_01 = wall faces and bossed blocks; medieval_blocks_03 = dressed stone (quoins, arch "
        "and slit surrounds, string courses, copings, corbels, paving, steps); medieval_blocks_05 = rubble infill.")
PIECES = {
    "wall_straight": (make_wall(""), dict(WALL_META, notes=WALL_NOTE + " Plain variant: one arrow loop at X=0.")),
    "wall_straight_a": (make_wall("_a"), dict(WALL_META, notes=WALL_NOTE + " Variant a: two ground-level arrow loops "
                                              "in arched embrasures at X=-1.5 and X=+1.5.")),
    "wall_straight_b": (make_wall("_b"), dict(WALL_META, notes=WALL_NOTE + " Variant b: a blocked-up arch on the "
                                              "courtyard face, a second row of putlog holes outside, stones missing.")),
    "wall_straight_c": (make_wall("_c"), dict(WALL_META, notes=WALL_NOTE + " Variant c: one arrow loop at X=+1.25, a "
                                              "rubble repair and a timber hoist beam on the courtyard face, beam stubs "
                                              "outside, heavier damp on the courtyard face (use it where that face "
                                              "looks north).")),
    "wall_stair": (make_wall_stair, {
        "length_axis": "X", "length": 12.0, "outside_face": "+Z", "courtyard_face": "-Z",
        "connects": "Takes the place of TWO wall sections (ends at X=-6 and X=+6). Same end profile as wall_straight.",
        "notes": WALL_NOTE + " One straight stone flight on the courtyard side: foot at X=+5.55, climbing toward -X, "
                 "40 risers of 0.225 m, treads 0.28 m, flight 1.5 m wide (Z from -0.92 to -2.45), "
                 "top landing X=-6..-5.37 level with the wall-walk. Timber rail on the open side."}),
    "wall_corner": (make_wall_corner, {
        "length_axis": "none", "outside_face": "-X and +Z (the outer angle)", "courtyard_face": "toward +X,-Z",
        "connects": "Place at the point where two wall centre lines cross. One wall leaves along local +X, the other "
                    "along local -Z; both wall ends stop AT the origin. Rotations for a ward with north = -Z: "
                    "SW corner 0, SE 90, NE 180, NW 270.",
        "notes": "A closed solid filling the outer quadrant (the wall bodies overlap on the inside): batter with "
                 "battered quoins, quoins to the parapet, an L-shaped merlon, raised paving over the wall-walk crossing."}),
    "tower_round": (make_tower, {
        "length_axis": "none", "outside_face": "-X and +Z (the outer angle)", "courtyard_face": "toward +X,-Z",
        "connects": "Corner tower, same placement and rotations as wall_corner: wall ends run to the tower centre and "
                    "are swallowed by it. Doors onto the wall-walks face local +X and local -Z at Y=9.0; the ground "
                    "door (in a small porch) faces the courtyard diagonal (+X,-Z).",
        "notes": "7 m diameter shaft, battered to 8.1 m at the ground, bossed base. Masonry top (merlons) at Y=13.1, "
                 "conical tile roof apex Y=14.45, finial to 14.9. Solid: the doors do not open."}),
    "gatehouse": (make_gatehouse, {
        "length_axis": "X", "length": 12.0, "outside_face": "+Z", "courtyard_face": "-Z",
        "connects": "Takes the place of TWO wall sections (ends at X=-6 and X=+6); wall ends butt against its flanks, "
                    "where plank doors open onto the wall-walk at Y=9.0. Timber galleries at Y=9.0 run from each "
                    "wall-walk round the courtyard angle to a door in the courtyard face; they overhang to X=+-7.1 "
                    "and Z=-3.3, beside the neighbouring wall-walks.",
        "notes": "Block 4 m deep (Z -2..+2), roof walk at Y=11.5. Passage 3.0 m wide, 4.9 m to the point of the arch, "
                 "open right through along Z, with murder holes in the vault and drawbar sockets. Portcullis raised in "
                 "its slot at Z=+1.25..1.5 with its foot at Y=3.2. Gate leaves stand open against the passage walls. "
                 "Guard-room door at X=-4, barred window at X=+4 on the courtyard face. "
                 "Flanking drum towers 4 m diameter centred X=+-3.9, Z=+2, merlon tops Y=14.6, roof finials Y=15.4."}),
    "keep_front": (make_keep, {
        "length_axis": "X", "length": 14.0, "outside_face": "+Z (the blank back)", "courtyard_face": "-Z (the facade)",
        "connects": "Stands across the wall line. Put its origin 0.3 m to the courtyard side of the wall centre line; "
                    "curtain walls stop 1 m inside each flank (flanks at X=+-7). Flank doors meet the wall-walk at Y=9.0.",
        "notes": "Facade only: 14 wide, 3.0 deep, merlon tops Y=16.35. Door sill at Y=1.4 up seven steps; the steps "
                 "reach 3.4 m out from the facade. Corbelled machicolations, carved shield over the door."}),
    "ground_cobble": (make_ground, {
        "length_axis": "none", "outside_face": "n/a", "courtyard_face": "n/a",
        "connects": "30 x 30 m, centred, plus flagstones that run on through the gate passage to Z=+17.4. A stone-lined "
                    "gutter runs along +Z (toward the gate) at X=+0.9 from Z=+4.6 to a drain slab at Z=+12.2..13. "
                    "Kerb stones edge the cobbles at X=+-14.2..14.5; beyond them ground_dirt shows.",
        "notes": "Surface lies between about Y=-0.10 and Y=+0.04. The worn middle is a 5 cm hollow, darkened in the "
                 "vertex colour. Flagstones lie at the foot of the keep steps (Z=-8.1..-9.95)."}),
    "ground_dirt": (make_ground_dirt, {
        "length_axis": "none", "outside_face": "n/a", "courtyard_face": "n/a",
        "connects": "54 x 48 m apron placed at the same origin as ground_cobble; sits 0.3 m under the cobbles and comes "
                    "up to Y=0 outside the kerbs and outside the walls.",
        "notes": ""}),
    "well": (make_well, {
        "length_axis": "X (the windlass axle)", "outside_face": "n/a", "courtyard_face": "n/a",
        "connects": "Free-standing. Footprint radius 1.8 m.", "notes": "Shaft is modelled 1.8 m deep and darkened."}),
    "cart": (make_cart, {
        "length_axis": "X (shafts toward +X)", "outside_face": "n/a", "courtyard_face": "n/a",
        "connects": "Free-standing, tipped forward onto its shafts. Origin under the axle.", "notes": ""}),
    "stable_leanto": (make_stable, {
        "length_axis": "X", "length": 8.4, "outside_face": "+Z (the high back, against the wall)",
        "courtyard_face": "-Z (open front)",
        "connects": "Back edge of the roof is at local Z=+1.80; put that against the wall's courtyard face "
                    "(1.0 m from the wall centre line).",
        "notes": "Roof 8.44 x 4.0 m in plan, back posts at Z=+1.6, front posts at Z=-1.55. Straw and hay use the "
                 "`rope` slot."}),
    "torch_sconce": (make_sconce, {
        "length_axis": "none", "outside_face": "+Z (the wall it is fixed to)", "courtyard_face": "-Z (bracket stands out)",
        "connects": "Origin is the fixing point ON the wall face, not on the ground. Child node `flame` marks the flame.",
        "notes": "Iron cresset basket. Give it a height of about 2.6 m in the layout."}),
    "banner": (make_banner, {
        "length_axis": "X (the pole)", "outside_face": "+Z (the wall it is fixed to)", "courtyard_face": "-Z",
        "connects": "Origin is ON the wall face at pole height; the cloth hangs 4.5 m down from there.",
        "notes": "Cloth is a single sheet: draw it double-sided."}),
    "hoarding": (make_hoarding, {
        "length_axis": "X", "length": 6.0, "outside_face": "+Z", "courtyard_face": "-Z",
        "connects": "Timber fighting gallery for a wall top. Give it the SAME position and rotation as the wall section "
                    "it sits on; sections tile end to end every 6 m. Not solid ground: floor at Y=9.17 outside the "
                    "parapet (Z=+1.1..+2.4), roof plate posts stand on the courtyard edge of the wall-walk.",
        "notes": "Has no geometry below Y=7.6."}),
}


def godot_box(lo, hi):
    return {"min": [round(lo[0], 3), round(lo[2], 3), round(-hi[1], 3)],
            "max": [round(hi[0], 3), round(hi[2], 3), round(-lo[1], 3)]}


def layout():
    """Placement list in Godot axes (+Y up, north = -Z, east = +X), metres and degrees about Y."""
    L = []

    def put(piece, x, y, z, rot=0.0, note=None):
        e = {"piece": piece, "position": [round(x, 3), round(y, 3), round(z, 3)], "rotation_y_deg": rot}
        if note:
            e["note"] = note
        L.append(e)

    put("ground_dirt", 0, 0, 0)
    put("ground_cobble", 0, 0, 0)
    for x, v in ((-15, "a"), (-9, "c"), (9, "b"), (15, "c")):
        put("wall_straight_" + v, x, 0, 15, 0, "south curtain")
    put("gatehouse", 0, 0, 15, 0, "south gate")
    for x, v in ((-15, "b"), (-9, "a"), (9, "b"), (15, "a")):
        put("wall_straight_" + v, x, 0, -15, 180, "north curtain")
    put("keep_front", 0, 0, -14.7, 180, "keep facade, north side")
    for z, v in ((-12, "a"), (-6, "c")):
        put("wall_straight_" + v, -18, 0, z, 270, "west curtain")
    put("wall_stair", -18, 0, 3, 270, "west curtain, stair foot at the south end")
    put("wall_straight_b", -18, 0, 12, 270, "west curtain")
    for z, v in ((-12, "c"), (-6, "a"), (0, "b"), (6, "a"), (12, "b")):
        put("wall_straight_" + v, 18, 0, z, 90, "east curtain")
    put("tower_round", -18, 0, -15, 270, "north-west tower")
    put("tower_round", 18, 0, -15, 180, "north-east tower")
    put("wall_corner", -18, 0, 15, 0, "south-west angle")
    put("wall_corner", 18, 0, 15, 90, "south-east angle")
    put("stable_leanto", 17.0 - 1.82, 0, -4.5, 90, "against the east wall")
    put("well", -6.5, 0, -3.5, 20)
    put("cart", 7.0, 0, 6.5, 200)
    H = 2.7
    put("torch_sconce", -1.75, 3.7, -13.2, 180, "keep door")
    put("torch_sconce", 1.75, 3.7, -13.2, 180, "keep door")
    put("torch_sconce", -2.6, H, 13.0, 0, "gate, courtyard side")
    put("torch_sconce", 2.6, H, 13.0, 0, "gate, courtyard side")
    put("torch_sconce", -17.0, H, -9.0, 270, "west wall")
    put("torch_sconce", -17.0, H, 10.0, 270, "west wall, by the stair foot")
    put("torch_sconce", 17.0, H, 3.0, 90, "east wall")
    put("torch_sconce", 17.0, H, 9.0, 90, "east wall")
    put("torch_sconce", -11.5, H, -14.0, 180, "north wall, by the tower door")
    put("torch_sconce", 11.5, H, -14.0, 180, "north wall, by the tower door")
    put("torch_sconce", -12.0, H, 14.0, 0, "south wall")
    put("torch_sconce", 12.0, H, 14.0, 0, "south wall")
    put("banner", -2.6, 12.6, -12.88, 180, "on a keep buttress")
    put("banner", 2.6, 12.6, -12.88, 180, "on a keep buttress")
    put("banner", -2.2, 10.4, 13.0, 0, "gatehouse, courtyard side")
    put("banner", 2.2, 10.4, 13.0, 0, "gatehouse, courtyard side")
    # new in the quality pass (nothing above this line moved)
    put("hoarding", 18, 0, 6, 90, "timber hoarding on the east curtain")
    put("hoarding", 18, 0, 12, 90, "timber hoarding on the east curtain")
    return {
        "axes": "Godot: +Y up, +X east, +Z south (so north is -Z). Metres. rotation_y_deg is about +Y.",
        "ward": {"wall_centre_lines": {"x": [-18, 18], "z": [-15, 15]}, "size": [36, 30]},
        "spawn": {"position": [0.0, 0.05, 11.0], "rotation_y_deg": 0.0,
                  "note": "just inside the gate, facing north (-Z) toward the keep"},
        "placements": L,
    }


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = None
    if "--only" in argv:
        only = argv[argv.index("--only") + 1].split(",")
    os.makedirs(OUT, exist_ok=True)
    kit_path = os.path.join(OUT, "kit.json")
    kit = {}
    if only and os.path.exists(kit_path):
        with open(kit_path) as fh:
            kit = json.load(fh).get("pieces", {})
    for name, (fn, meta) in PIECES.items():
        if only and name not in only:
            continue
        t0 = time.time()
        C.clear_scene()
        pc = fn()
        ob, extra = pc.finish()
        st = C.mesh_stats(ob)
        C.export_glb(ob, extra, os.path.join(OUT, name + ".glb"))
        box = godot_box(st["lo"], st["hi"])
        entry = {"file": name + ".glb", "triangles": st["tris"], "material_slots": st["slots"],
                 "bbox": box, "size": [round(box["max"][i] - box["min"][i], 3) for i in range(3)]}
        entry.update(meta)
        if extra:
            entry["child_nodes"] = {e.name: [round(e.location.x, 3), round(e.location.z, 3), round(-e.location.y, 3)]
                                    for e in extra}
        kit[name] = entry
        print("BUILT %-16s %6d tris  col mean %.3f  %.1fs" % (name, st["tris"], st["col_mean"], time.time() - t0),
              flush=True)
    lay = layout()
    total = sum(kit[e["piece"]]["triangles"] for e in lay["placements"] if e["piece"] in kit)
    doc = {
        "axes": "Godot axes after export: +Y up. A piece's length runs along X; a wall's outside (enemy) face points "
                "+Z and its courtyard face -Z. (In Blender these were -Y and +Y.) Origins are at ground level in the "
                "middle of the footprint unless a piece says otherwise.",
        "uv": "Projected so 1 UV unit = 2 m. No textures are embedded: bind them by material slot name. Tangents exported.",
        "surfaces": SURF,
        "vertex_colour": "COLOR_0 (`Col`): baked ambient occlusion x grime, linear, white = clean. Multiply albedo by it.",
        "assembled_triangles": total,
        "pieces": {k: kit[k] for k in PIECES if k in kit},
    }
    with open(kit_path, "w") as fh:
        json.dump(doc, fh, indent=1)
    with open(os.path.join(OUT, "layout.json"), "w") as fh:
        json.dump(lay, fh, indent=1)
    print("\n%-17s %9s  %s" % ("piece", "triangles", "material slots"))
    for name in PIECES:
        if name in kit:
            print("%-17s %9d  %s" % (name, kit[name]["triangles"], ", ".join(kit[name]["material_slots"])))
    print("assembled ward (layout.json): %d triangles" % total)


main()
