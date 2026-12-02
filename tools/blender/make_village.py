"""Build the village kit (houses, workshop, oven, well, field wall, fence) and export one .glb each.

  blender -b --factory-startup --python tools/blender/make_village.py [-- --only a,b]

Same conventions as make_courtyard.py: Blender X = length, front (door) face toward -Y
(Godot +Z after export), Z up, origin at ground centre, 1 UV unit = 2 m, materials named by
texture id, `Col` vertex colours. Buildings stand on a stone plinth that goes 1.5 m below the
origin so they can sit on sloping ground. Writes game/assets/village/village_kit.json.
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
from common import TAU, Part, Piece, lerp, nz, pointed_arch, smoothstep  # noqa: E402
from courtyard_parts import (BEAM, DRESS, IRON, PLANK, ROPE, RUB, STUD, TILE, Rx, Ry, Rz, T, peg, rs,  # noqa: E402
                             step_slab, stone, strap_hinge, straw, studs, tile_run, tiled_pitch)

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "village")
PLASTER = "worn_cracked_plaster"
FIELD = "rock_3"
PLINTH = 1.5


def wob(amp=0.022, f=0.45, seed=0.0):
    def fn(co):
        return (amp * nz(co.y * f + seed, co.z * f, co.x * 0.2), amp * nz(co.x * f, co.z * f + seed, co.y * 0.2 + 5.0), 0.0)
    return fn


def render_mat(seed, z0=0.0, bare=0.3):
    """Lime render that has fallen away in patches (more near the ground and at the corners)."""
    def fn(c, n):
        if abs(n.z) > 0.7:
            return RUB
        f = nz(c.x * 0.55 + seed, c.y * 0.55, c.z * 0.6) + 0.5 * nz(c.x * 1.6, c.y * 1.6 + seed, c.z * 1.7)
        f += 0.9 * smoothstep(1.0, 0.0, c.z - z0)
        return RUB if f > 1.25 - bare else PLASTER
    return fn


def plinth(pc, x0, x1, y0, y1, top=0.28, grow=0.1):
    p = Part().gbox((x0 - grow, y0 - grow, -PLINTH), (x1 + grow, y1 + grow, top), 0.6)
    p.displace(wob(0.03, 0.6, 3.0))
    p.delete_faces(lambda c, n: n.z < -0.9)
    pc.add(p, RUB, shift=rs(pc.rng))


def wall_xf(side, W, D, yc=0.0):
    """Canonical wall: face at y=0 looking -Y, x along it. Returns its placement and length."""
    if side == "f":
        return T((0, yc - D / 2, 0)), W
    if side == "b":
        return T((0, yc + D / 2, 0)) @ Rz(180), W
    if side == "l":
        return T((-W / 2, yc, 0)) @ Rz(-90), D
    return T((W / 2, yc, 0)) @ Rz(90), D


def box_shell(pc, W, D, z0, z1, openings, mat, yc=0.0, seed=0.0, cell=0.4):
    """A solid storey with door and window recesses cut into it, then dressed.
    openings: (side, kind, u, zb, w, h) with kind door|stable|window|slit."""
    rng = pc.rng
    body = Part().gbox((-W / 2, yc - D / 2, z0), (W / 2, yc + D / 2, z1), cell)
    cut = Part()
    for side, kind, u, zb, w, h in openings:
        M, _ = wall_xf(side, W, D, yc)
        c = Part().box((u - w / 2, -0.3, zb), (u + w / 2, 0.36 if kind != "slit" else 0.5, zb + h))
        c.xform(M)
        cut.join(c)
    if openings:
        body.cut(cut)
        body.tri_ngons()
    body.displace(wob(seed=seed))
    body.delete_faces(lambda c, n: n.z < -0.9 and c.z < z0 + 0.02)
    pc.add(body, mat, shift=rs(rng))
    for side, kind, u, zb, w, h in openings:
        M, _ = wall_xf(side, W, D, yc)
        dress_opening(pc, M, kind, u, zb, w, h)


def dress_opening(pc, M, kind, u, zb, w, h):
    rng = pc.rng
    # timber lintel, a little crooked
    pc.default_xf = M @ T((u, 0, zb + h)) @ Ry(rng.uniform(-1.2, 1.2))
    pc.timber((-w / 2 - 0.28, 0.06, 0.09), (w / 2 + 0.28, 0.06, 0.09), 0.26, 0.19, BEAM)
    pc.default_xf = M
    if kind in ("door", "stable"):
        leaves = [(u - w / 2, u + w / 2)] if kind == "door" else [(u - w / 2, u - 0.01), (u + 0.01, u + w / 2)]
        for i, (a, b) in enumerate(leaves):
            pc.add(Part().box((a + 0.02, 0.2, zb + 0.02), (b - 0.02, 0.27, zb + h - 0.02)), STUD, xf=M)
            for f in (0.22, 0.75):
                sgn = 1 if i == 0 else -1
                strap_hinge(pc, (a + 0.04 if sgn > 0 else b - 0.04, 0.2, zb + h * f), (b - a) * 0.7, xf=M, along=(sgn, 0, 0),
                            width=0.06)
            studs(pc, [(lerp(a, b, t), 0.2, zb + h * f) for t in (0.2, 0.5, 0.8) for f in (0.1, 0.48, 0.9)], xf=M, r=0.016)
        pc.rod((u + (w / 2 - 0.16 if kind == "door" else 0.1), 0.19, zb + h * 0.5), (u + (w / 2 - 0.16 if kind == "door" else 0.1), 0.15, zb + h * 0.5), 0.03, IRON, segs=6)
        # worn stone sill
        step_slab(pc, w + 0.3, 0.42, 0.3, M @ T((u, 0.12, zb + 0.02)) @ Rz(180), wear=0.045)
        for s in (-1, 1):   # chamfered jamb stones
            z = zb + 0.05
            j = 0
            while z < zb + h - 0.1:
                hh = min(rng.uniform(0.3, 0.45), zb + h - z)
                wd = 0.3 if j % 2 else 0.2
                xa, xb = u + s * w / 2, u + s * (w / 2 + wd)
                stone(pc, (min(xa, xb), -0.03, z), (max(xa, xb), 0.2, z + hh - 0.012), DRESS, bevel=0.02, xf=M)
                z += hh
                j += 1
    elif kind == "window":
        pc.add(Part().box((u - w / 2 + 0.02, 0.26, zb + 0.02), (u + w / 2 - 0.02, 0.3, zb + h - 0.02)), BEAM, xf=M)   # dark inner board
        pc.rod((u, 0.12, zb), (u, 0.12, zb + h), 0.016, IRON, segs=5)
        stone(pc, (u - w / 2 - 0.16, -0.07, zb - 0.16), (u + w / 2 + 0.16, 0.22, zb), DRESS, bevel=0.02, xf=M)
        for s in (-1, 1):   # shutters folded back against the wall
            xa, xb = u + s * (w / 2 + 0.03), u + s * (w / 2 + 0.03 + w / 2)
            sh = Part().box((min(xa, xb), -0.045, zb + 0.01), (max(xa, xb), -0.012, zb + h - 0.01))
            sh.rot("Z", s * rng.uniform(2, 14), (xa, -0.03, zb))
            pc.add(sh, PLANK, xf=M, shift=rs(rng))
            pc.block((min(xa, xb), -0.055, zb + h * 0.25), (max(xa, xb), -0.045, zb + h * 0.25 + 0.04), IRON, bevel=0, xf=M)
        pc.streak(M @ Vector((u, 0, zb - 0.1)), tuple((M.to_3x3() @ Vector((1, 0, 0)))), w / 2 + 0.15, 1.6, 0.25)
    pc.default_xf = None


def quoins(pc, W, D, z0, z1, yc=0.0, back=True):
    rng = pc.rng
    for sx in (-1, 1):
        for sy in ((-1, 1) if back else (-1,)):
            z = z0
            j = 0
            while z < z1 - 0.15:
                h = min(rng.uniform(0.4, 0.58), z1 - z)
                la, lb = (0.55, 0.3) if j % 2 == 0 else (0.3, 0.55)
                pr = 0.03 + rng.uniform(0, 0.02)
                xa, xb = sx * (W / 2 + pr), sx * (W / 2 - la)
                ya, yb = yc + sy * (D / 2 + pr), yc + sy * (D / 2 - lb)
                stone(pc, (min(xa, xb), min(ya, yb), z), (max(xa, xb), max(ya, yb), z + h - 0.012), DRESS, bevel=0.03, chip=0)
                z += h
                j += 1


def gable_roof(pc, W, D, H, s=0.42, yc=0.0, mat=None, over=0.45, step=0.38, chimney=None):
    """Low-pitched Roman-tile roof, ridge along X, with gable walls, rafter feet and ridge tiles."""
    rng = pc.rng
    rise = s * D / 2
    for sx in (-1, 1):
        xa, xb = sx * W / 2, sx * (W / 2 - 0.4)
        g = Part().prism([(yc - D / 2, H - 0.02), (yc + D / 2, H - 0.02), (yc, H + rise)], "x", min(xa, xb), max(xa, xb))
        g.displace(wob())
        pc.add(g, mat or RUB, shift=rs(rng))
    for rot in (0, 180):
        pc.default_xf = T((0, yc, 0)) @ Rz(rot)
        tiled_pitch(pc, -W / 2 - 0.32, W / 2 + 0.32, H + rise + 0.05, -0.02, D / 2 + over, s, step=step, tile=0.62, cell=0.8)
        x = -W / 2 - 0.2
        while x < W / 2 + 0.21:
            y0, y1 = D / 2 - 0.3, D / 2 + over - 0.06
            pc.timber((x, y0, H + s * (D / 2 - y0) + 0.0), (x, y1, H + s * (D / 2 - y1) + 0.0), 0.08, 0.1, BEAM, bevel=0, seg=0)
            x += 0.85
    pc.default_xf = None
    ridge = Part()
    x = -W / 2 - 0.34
    while x < W / 2 + 0.3:
        ln = min(0.46, W / 2 + 0.34 - x)
        sag = -0.07 * math.sin(math.pi * (x + W / 2) / W) + rng.uniform(-0.01, 0.01)
        tile_run(ridge, rng, (x, yc, H + rise + 0.12 + sag), (1, 0, 0), (0, 0, 1), ln, r=0.13, tile=0.46)
        x += 0.44
    pc.add(ridge, TILE, uv="slope", keep_normals=True)
    if chimney:
        cx, cy = chimney
        zt = H + rise + 0.9
        stone(pc, (cx - 0.32, yc + cy - 0.3, H - 0.3), (cx + 0.32, yc + cy + 0.3, zt), RUB, bevel=0.03, chip=0.3)
        stone(pc, (cx - 0.4, yc + cy - 0.38, zt), (cx + 0.4, yc + cy + 0.38, zt + 0.1), DRESS, bevel=0.02)


# --------------------------------------------------------------------------
def make_house_small():
    pc = Piece("house_small", seed=301, ao_dist=1.2)
    pc.col_floor = {STUD: 0.4, BEAM: 0.3}
    W, D, H = 6.0, 5.0, 2.9
    plinth(pc, -W / 2, W / 2, -D / 2, D / 2)
    ops = [("f", "door", -1.2, 0.3, 0.95, 1.85), ("f", "window", 1.4, 1.35, 0.6, 0.7), ("r", "window", 0.3, 1.4, 0.55, 0.65),
           ("l", "slit", 0.0, 3.3, 0.25, 0.5), ("b", "window", -1.0, 1.5, 0.5, 0.6)]
    box_shell(pc, W, D, 0.2, H, ops, render_mat(1.0, 0.2), seed=1.0)
    quoins(pc, W, D, 0.3, H - 0.05)
    gable_roof(pc, W, D, H, mat=render_mat(1.0, 0.2), chimney=(2.0, 0.9))
    return pc


def make_house_two_storey():
    pc = Piece("house_two_storey", seed=302, ao_dist=1.4)
    pc.col_floor = {STUD: 0.4, BEAM: 0.3}
    rng = pc.rng
    W, D, H = 8.0, 6.0, 5.3
    UP = 2.75    # upper floor level
    plinth(pc, -W / 2, W / 2, -D / 2 - 1.15, D / 2)
    ops = [("f", "stable", 2.6, 0.3, 1.5, 1.95), ("f", "door", 0.4, UP, 0.9, 1.8), ("f", "window", -2.6, UP + 0.9, 0.6, 0.75),
           ("f", "window", 2.7, UP + 0.9, 0.6, 0.75), ("r", "window", 0.0, UP + 0.9, 0.6, 0.75),
           ("l", "window", 0.5, UP + 0.9, 0.6, 0.75)]
    box_shell(pc, W, D, 0.2, H, ops, render_mat(2.0, 0.2, bare=0.36), seed=2.0, cell=0.9)
    quoins(pc, W, D, 0.3, H - 0.05, back=False)
    gable_roof(pc, W, D, H, mat=render_mat(2.0, 0.2), chimney=(-2.8, 1.0))
    # outside stone stair up to the upper door: a solid flight along the front wall
    NR = 11
    RISE = (UP - 0.28) / NR
    GO = 0.3
    XS = -3.6                # foot; climbs toward +X
    XT = XS + (NR - 1) * GO  # landing starts
    Y0, Y1 = -D / 2 - 1.05, -D / 2 + 0.03
    rings = []
    for i in range(NR + 3):
        x = lerp(XS, 1.15, i / (NR + 2))
        top = min(UP - 0.06, 0.28 + max(0.0, (x - XS)) / GO * RISE - 0.05)
        zs = [lerp(-PLINTH, max(top, -1.0), k / 5) for k in range(6)]
        rings.append([(x, Y0 + 0.03, z) for z in zs] + [(x, Y1, z) for z in reversed(zs)])
    mass = Part().loft(rings)
    mass.displace(wob(0.02))
    pc.add(mass, RUB, shift=rs(rng))
    for i in range(NR - 1):
        xb = XS + (i + 1) * GO
        step_slab(pc, Y1 - Y0, GO, RISE + 0.08, T((xb, (Y0 + Y1) / 2, 0.28 + (i + 1) * RISE)) @ Rz(90), wear=0.04, ns=5)
    step_slab(pc, Y1 - Y0, 1.15 - XT + 0.04, 0.16, T((1.17, (Y0 + Y1) / 2, UP)) @ Rz(90), wear=0.02)
    # timber rail on the landing
    for x in (XT + 0.1, 1.08):
        pc.timber((x, Y0 + 0.07, UP - 0.05), (x, Y0 + 0.07, UP + 0.95), 0.08, 0.08, BEAM)
    pc.timber((XT + 0.1, Y0 + 0.07, UP + 0.92), (1.08, Y0 + 0.07, UP + 0.92), 0.07, 0.07, BEAM)
    pc.timber((1.08, Y0 + 0.07, UP + 0.92), (1.08, Y1 - 0.05, UP + 0.92), 0.07, 0.07, BEAM)
    return pc


def make_house_timber():
    pc = Piece("house_timber", seed=303, ao_dist=1.4)
    pc.col_floor = {STUD: 0.4, BEAM: 0.32}
    rng = pc.rng
    W, D, H1 = 7.0, 6.0, 2.75
    JET = 0.45
    H2 = 5.2
    plinth(pc, -W / 2, W / 2, -D / 2, D / 2)
    ops = [("f", "door", 1.6, 0.3, 1.0, 1.9), ("f", "window", -1.5, 1.3, 0.7, 0.75), ("l", "window", 0.4, 1.35, 0.55, 0.65),
           ("r", "window", -0.5, 1.35, 0.55, 0.65), ("b", "door", -1.8, 0.3, 0.9, 1.85)]
    box_shell(pc, W, D, 0.2, H1, ops, RUB, seed=3.0, cell=0.75)
    quoins(pc, W, D, 0.3, H1 - 0.05, back=False)
    # jettied upper floor: wattle and daub panels in a pegged oak frame
    D2 = D + JET
    yc = -JET / 2
    ops2 = [("f", "window", -1.75, H1 + 1.0, 0.7, 0.8), ("f", "window", 1.75, H1 + 1.0, 0.7, 0.8), ("l", "window", 0.0, H1 + 1.0, 0.6, 0.7),
            ("r", "window", 0.0, H1 + 1.0, 0.6, 0.7)]
    up = Part().gbox((-W / 2 - 0.05, yc - D2 / 2, H1 + 0.12), (W / 2 + 0.05, yc + D2 / 2, H2), 0.6)
    cut = Part()
    for side, kind, u, zb, w, h in ops2:
        M, _ = wall_xf(side, W + 0.1, D2, yc)
        c = Part().box((u - w / 2, -0.3, zb), (u + w / 2, 0.36, zb + h))
        c.xform(M)
        cut.join(c)
    up.cut(cut)
    up.tri_ngons()
    up.displace(wob(0.015, seed=7.0))
    pc.add(up, PLASTER, shift=rs(rng))
    x = -W / 2 + 0.2
    while x < W / 2:   # joist ends carrying the jetty
        pc.timber((x, -D / 2 + 0.3, H1 + 0.03), (x, yc - D2 / 2 - 0.06, H1 + 0.03), 0.14, 0.17, BEAM, seg=0, bevel=0)
        x += 0.6
    for side in ("f", "l", "r", "b"):
        M, L = wall_xf(side, W + 0.1, D2, yc)
        pc.default_xf = M
        y = -0.035
        zs, zt = H1 + 0.2, H2 - 0.08
        pc.timber((-L / 2 - 0.05, y, zs), (L / 2 + 0.05, y, zs), 0.09, 0.2, BEAM, up=(0, 0, 1), bevel=0, seg=2.5)
        pc.timber((-L / 2 - 0.05, y, zt), (L / 2 + 0.05, y, zt), 0.09, 0.18, BEAM, up=(0, 0, 1), bevel=0, seg=2.5)
        pc.timber((-L / 2 - 0.05, y, (zs + zt) / 2 + 0.55), (L / 2 + 0.05, y, (zs + zt) / 2 + 0.55), 0.08, 0.13, BEAM, up=(0, 0, 1), bevel=0, seg=2.5)
        n = max(4, round(L / 0.9))
        for i in range(n + 1):
            x = lerp(-L / 2 + 0.07, L / 2 - 0.07, i / n) + (rng.uniform(-0.03, 0.03) if 0 < i < n else 0)
            pc.timber((x, y, zs), (x, y, zt), 0.16 if i in (0, n) else 0.12, 0.08, BEAM, up=(0, 1, 0), bevel=0, seg=0)
            if side == "f":
                peg(pc, (x, y - 0.04, zs + 0.03), (0, -1, 0), r=0.012, length=0.03)
        for s in (-1, 1):   # corner braces
            pc.timber((s * (L / 2 - 0.1), y - 0.004, zs + 1.25), (s * (L / 2 - 1.0), y - 0.004, zs + 0.1), 0.07, 0.12, BEAM, up=(0, 1, 0), bevel=0, seg=0)
        pc.default_xf = None
    for side, kind, u, zb, w, h in ops2:
        M, _ = wall_xf(side, W + 0.1, D2, yc)
        dress_opening(pc, M, kind, u, zb, w, h)
    gable_roof(pc, W + 0.1, D2, H2, yc=yc, mat=PLASTER, chimney=(-2.3, 1.2))
    return pc


def make_workshop():
    pc = Piece("workshop", seed=304, ao_dist=1.2, grime="stone")
    pc.col_floor = {BEAM: 0.3, PLANK: 0.3}
    rng = pc.rng
    W, D, H = 7.0, 5.0, 2.7
    # stone floor on its plinth, a stone back wall and one end wall; the front stands open on posts
    fl = Part().gbox((-W / 2, -D / 2, -PLINTH), (W / 2, D / 2, 0.1), 0.6)
    fl.displace(wob(0.02))
    fl.delete_faces(lambda c, n: n.z < -0.9)
    pc.add(fl, lambda c, n: DRESS if n.z > 0.7 else RUB)
    for lo, hi in (((-W / 2, D / 2 - 0.45, 0.05), (W / 2, D / 2, H)), ((-W / 2, -D / 2 + 1.6, 0.05), (-W / 2 + 0.45, D / 2 - 0.4, H))):
        w_ = Part().gbox(lo, hi, 0.45)
        w_.displace(wob(0.025, seed=4.0))
        pc.add(w_, RUB, shift=rs(rng))
    posts = [(-W / 2 + 0.2, -D / 2 + 0.2), (0.0, -D / 2 + 0.2), (W / 2 - 0.2, -D / 2 + 0.2), (W / 2 - 0.2, D / 2 - 0.6)]
    for (x, y) in posts:
        stone(pc, (x - 0.24, y - 0.24, 0.05), (x + 0.24, y + 0.24, 0.3), DRESS, bevel=0.03)
        pc.timber((x, y, 0.28), (x, y, H), 0.2, 0.2, BEAM)
    pc.timber((-W / 2 - 0.1, -D / 2 + 0.2, H + 0.09), (W / 2 + 0.1, -D / 2 + 0.2, H + 0.09), 0.2, 0.2, BEAM)
    for x in (-W / 2 + 0.2, 0.0, W / 2 - 0.2):
        pc.timber((x, -D / 2 + 0.1, H + 0.28), (x, D / 2 - 0.1, H + 0.28), 0.16, 0.18, BEAM)
        pc.timber((x, 0, H + 0.3), (x, 0, H + 0.42 * D / 2), 0.13, 0.13, BEAM)
        if abs(x) < W / 2 - 0.3 or True:
            for d in (-1, 1):
                if abs(x + d * 0.7) < W / 2:
                    pc.timber((x + d * 0.1, -D / 2 + 0.2, H - 0.75), (x + d * 0.75, -D / 2 + 0.2, H - 0.02), 0.09, 0.09, BEAM, up=(0, 1, 0))
    gable_roof(pc, W, D, H + 0.3, mat=PLANK, step=0.29)
    # forge with its hood against the back wall, anvil on a stump, bench, quench trough
    stone(pc, (0.6, D / 2 - 1.5, 0.08), (2.2, D / 2 - 0.42, 0.95), RUB, bevel=0.03, chip=0.3)
    stone(pc, (0.8, D / 2 - 1.3, 0.95), (2.0, D / 2 - 0.5, 1.0), BEAM, bevel=0.01, chip=0)      # charcoal bed
    hood = Part().loft([[(0.55, D / 2 - 1.55, 1.9), (2.25, D / 2 - 1.55, 1.9), (2.25, D / 2 - 0.42, 1.9), (0.55, D / 2 - 0.42, 1.9)],
                        [(1.05, D / 2 - 1.0, 2.9), (1.75, D / 2 - 1.0, 2.9), (1.75, D / 2 - 0.42, 2.9), (1.05, D / 2 - 0.42, 2.9)],
                        [(1.1, D / 2 - 0.95, 4.3), (1.7, D / 2 - 0.95, 4.3), (1.7, D / 2 - 0.42, 4.3), (1.1, D / 2 - 0.42, 4.3)]])
    hood.bevel(0.025)
    pc.add(hood, RUB, shift=rs(rng))
    pc.add(Part().cyl((-0.3, 0.3, 0.08), (-0.3, 0.3, 0.62), 0.27, 0.24, segs=10), BEAM, uv="grain", axis=(0, 0, 1))
    an = Part().box((-0.62, 0.2, 0.74), (0.02, 0.4, 0.9))
    an.hexa([(-0.45, 0.22, 0.62), (-0.15, 0.22, 0.62), (-0.15, 0.38, 0.62), (-0.45, 0.38, 0.62),
             (-0.4, 0.24, 0.74), (-0.2, 0.24, 0.74), (-0.2, 0.36, 0.74), (-0.4, 0.36, 0.74)])
    an.hexa([(0.02, 0.24, 0.8), (0.3, 0.29, 0.86), (0.3, 0.31, 0.86), (0.02, 0.36, 0.8),
             (0.02, 0.24, 0.9), (0.3, 0.29, 0.9), (0.3, 0.31, 0.9), (0.02, 0.36, 0.9)])
    pc.add(an, IRON)
    for x in (-2.9, -1.5):
        for y in (0.6, 1.3):
            pc.timber((x, y, 0.08), (x, y, 0.85), 0.09, 0.09, BEAM, seg=0)
    for i in range(3):
        pc.timber((-3.0, 0.62 + 0.27 * i, 0.88), (-1.4, 0.62 + 0.27 * i, 0.88), 0.26, 0.05, PLANK, bevel=0.005)
    tr = Part().box((2.3, -0.6, 0.1), (3.0, 0.6, 0.55))
    tr.cut(Part().box((2.36, -0.54, 0.18), (2.94, 0.54, 0.7)))
    tr.bevel(0.012)
    pc.add(tr, PLANK, uv="grain", axis=(0, 1, 0))
    return pc


def make_bread_oven():
    pc = Piece("bread_oven", seed=305, ao_dist=0.9)
    pc.col_floor = {BEAM: 0.3}
    rng = pc.rng
    plinth(pc, -1.5, 1.5, -1.5, 1.5, top=0.12, grow=0.0)
    base = Part().gbox((-1.15, -1.1, 0.1), (1.15, 1.2, 0.95), 0.4)
    base.displace(wob(0.02))
    pc.add(base, RUB, shift=rs(rng))
    stone(pc, (-1.25, -1.25, 0.93), (1.25, -0.6, 1.04), DRESS, bevel=0.02)       # hearth slab at the mouth
    prof = [(0.0, 0.95)] + [(1.05 * math.cos(math.pi / 2 * i / 6), 0.98 + 0.9 * math.sin(math.pi / 2 * i / 6)) for i in range(6)]
    dome = Part().lathe(prof + [(0.0, 1.88)], 18, center=(0.0, 0.1))
    mouth, _ = pointed_arch(0.55, 0.9, 1.22, 0.62, 4)
    dome.cut(Part().prism(mouth, "y", -1.6, -0.35))
    dome.tri_ngons()
    dome.displace(wob(0.02, 0.9, 2.0))
    pc.add(dome, lambda c, n: PLASTER if nz(c.x * 1.3, c.y * 1.3, c.z * 1.3) < 0.45 else RUB, shift=rs(rng))
    for i in range(7):   # stones round the mouth
        a = math.pi * i / 6
        stone(pc, (-0.09, -1.02, -0.07), (0.09, -0.8, 0.07), DRESS, bevel=0.015,
              xf=T((0.36 * math.cos(a), 0.0, 1.2 + 0.34 * math.sin(a))) @ Ry(-math.degrees(a) + 90))
    pc.add(Part().box((-0.27, -0.93, 1.04), (0.27, -0.9, 1.5)), BEAM)             # soot-black mouth
    stone(pc, (-0.2, 0.55, 1.6), (0.2, 0.95, 2.25), RUB, bevel=0.03)              # flue
    for (x, y) in ((-1.35, -1.35), (1.35, -1.35), (-1.35, 1.35), (1.35, 1.35)):
        pc.timber((x, y, 0.1), (x, y, 2.45 + (0.0 if y < 0 else -0.55)), 0.15, 0.15, BEAM)
    for y, z in ((-1.35, 2.5), (1.35, 1.95)):
        pc.timber((-1.6, y, z), (1.6, y, z), 0.13, 0.13, BEAM)
    for x in (-1.35, 0.0, 1.35):
        pc.timber((x, -1.7, 2.65), (x, 1.75, 1.94), 0.09, 0.11, BEAM, seg=0)
    tiled_pitch(pc, -1.75, 1.75, 2.72, -1.75, 1.85, 0.205, step=0.27)
    # peel leaning on a post, and a faggot of firewood
    pc.rod((1.25, -1.5, 0.12), (1.3, -1.42, 2.0), 0.018, PLANK, segs=5)
    pc.block((1.18, -1.52, 0.1), (1.42, -1.49, 0.45), PLANK, bevel=0.004)
    for i in range(7):
        pc.rod((-1.0 + 0.09 * (i % 4), 1.25 + 0.02 * i, 0.18 + 0.08 * (i // 4)), (-0.2 + 0.09 * (i % 4), 1.3, 0.18 + 0.08 * (i // 4)), 0.04, BEAM, segs=5)
    return pc


def make_well_village():
    pc = Piece("well_village", seed=306, ao_dist=0.8)
    pc.col_floor = {BEAM: 0.3}
    rng = pc.rng
    base = Part().lathe([(0, -PLINTH), (1.35, -PLINTH), (1.3, 0.06), (0.0, 0.06)], 16)
    base.delete_faces(lambda c, n: n.z < -0.9)
    pc.add(base, lambda c, n: DRESS if n.z > 0.7 else RUB, uv="cyl", radius=1.3)
    for c in range(3):
        z0 = 0.06 + 0.26 * c
        off = (c % 2) * TAU / 18
        for i in range(9):
            a0, a1 = off + TAU * i / 9 + 0.014, off + TAU * (i + 1) / 9 - 0.014
            b = Part().sector(0.55 + rng.uniform(-0.01, 0.01), 0.86 + rng.uniform(-0.03, 0.03), a0, a1, z0 + 0.006, z0 + 0.254, segs=2)
            b.chip(rng, 0.3, 0.05)
            b.bevel(0.022)
            pc.add(b, RUB, uv="cyl", radius=0.86, shift=rs(rng))
    sh = Part().lathe([(0, -1.4), (0.57, -1.4), (0.57, 0.3)], 14, caps=False)
    sh.face_inward((0, 0, -0.5))
    pc.add(sh, RUB, uv="cyl", radius=0.57, keep_normals=True)
    # pulley post: a forked post, an arm over the shaft, pulley, rope and bucket
    pc.timber((1.12, 0, -0.3), (1.2, 0, 2.5), 0.17, 0.17, BEAM)
    pc.timber((1.3, 0, 2.38), (-0.25, 0, 2.62), 0.13, 0.15, BEAM)
    pc.timber((1.15, 0, 1.75), (0.45, 0, 2.47), 0.09, 0.09, BEAM, up=(0, 1, 0))
    peg(pc, (1.0, 0.07, 1.93), (0, 1, 0))
    wheel = Part().lathe([(0.03, -0.03), (0.13, -0.03), (0.11, 0.0), (0.13, 0.03), (0.03, 0.03)], 10, closed_profile=True)
    wheel.xform(T((0.0, 0.0, 2.38)) @ Rx(90))
    pc.add(wheel, BEAM)
    pc.rod((0.0, -0.06, 2.38), (0.0, 0.06, 2.38), 0.015, IRON, segs=5)
    pc.rod((0.0, 0.0, 2.56), (0.0, 0.0, 2.44), 0.012, IRON, segs=4)
    pc.rod((-0.12, 0, 2.38), (-0.12, 0, 1.22), 0.012, ROPE, segs=5, nlen=2)
    pc.rod((0.12, 0, 2.38), (1.05, 0.1, 1.1), 0.012, ROPE, segs=5, nlen=2)
    bk = Part().lathe([(0, 0.9), (0.12, 0.9), (0.155, 1.18), (0.137, 1.18), (0.107, 0.93), (0, 0.93)], 10, center=(-0.12, 0.0))
    pc.add(bk, PLANK, uv="cyl", center=(-0.12, 0.0), radius=0.15)
    pc.add(Part().lathe([(0.128, 0.97), (0.14, 0.97), (0.143, 1.0), (0.131, 1.0)], 10, closed_profile=True, center=(-0.12, 0.0)), IRON)

    def col(co, n, val, m):
        if co.z < 0.05 and math.hypot(co.x, co.y) < 0.6:
            return val * smoothstep(-1.2, 0.2, co.z)
        return val

    pc.col_fn = col
    return pc


def make_field_wall():
    """Six metres of dry-stone wall; stones are cut at X=+-3 so sections butt together."""
    pc = Piece("field_wall", seed=307, ao_dist=0.6)
    rng = pc.rng
    core = Part().gbox((-3.0, -0.2, -1.0), (3.0, 0.2, 0.85), 0.5)
    core.delete_faces(lambda c, n: abs(n.x) > 0.9 or n.z < -0.9)
    pc.add(core, FIELD)
    z = -0.05
    k = 0
    while z < 0.82:
        h = rng.uniform(0.19, 0.3)
        half = 0.3 - 0.07 * (z / 0.9)
        x = -3.0
        while x < 3.0 - 1e-6:
            w = min(rng.uniform(0.4, 0.85), 3.0 - x)
            if 3.0 - (x + w) < 0.2:
                w = 3.0 - x
            for s in (-1, 1):
                ya, yb = s * 0.05, s * (half + rng.uniform(-0.03, 0.04))
                st = Part().box((x + 0.004, min(ya, yb), z), (x + w - 0.004, max(ya, yb), z + h - 0.006))
                st.bevel(0.035, skip=lambda e: all(abs(abs(v.co.x) - 3.0) < 0.006 for v in e.verts))
                for v in st.bm.verts:
                    if abs(abs(v.co.x) - 3.0) > 0.01:
                        v.co += Vector((rng.uniform(-0.012, 0.012), rng.uniform(-0.012, 0.012), rng.uniform(-0.01, 0.01)))
                pc.add(st, FIELD, shift=rs(rng))
            x += w
        z += h
        k += 1
    x = -3.0
    while x < 3.0 - 1e-6:    # cope stones set on edge
        w = min(rng.uniform(0.12, 0.22), 3.0 - x)
        hh = rng.uniform(0.2, 0.32)
        st = Part().box((x + 0.003, -0.2, 0.8), (x + w - 0.003, 0.2, 0.8 + hh))
        st.bevel(0.03, skip=lambda e: all(abs(abs(v.co.x) - 3.0) < 0.006 for v in e.verts))
        if x > -2.99 and x + w < 2.99:
            st.rot("Y", rng.uniform(-9, 9), (x, 0, 0.8))
        pc.add(st, FIELD, shift=rs(rng))
        x += w
    return pc


def make_fence():
    """Four metres of wattle fence: stakes with withies woven between them."""
    pc = Piece("fence", seed=308, ao_dist=0.4, grime="wood")
    rng = pc.rng
    xs = [-2.0 + 0.5 * i for i in range(9)]
    for i, x in enumerate(xs):
        pc.add(Part().cyl((x, 0, -0.8), (x + rng.uniform(-0.03, 0.03), rng.uniform(-0.02, 0.02), 1.15 + rng.uniform(-0.06, 0.08)),
                          0.04, 0.03, segs=6, nlen=2), BEAM, uv="grain", axis=(0, 0, 1))
    row = 0
    z = 0.1
    while z < 1.02:
        pts = []
        for i, x in enumerate(xs):
            side = 1 if (i + row) % 2 == 0 else -1
            pts.append((x, side * 0.05, z + rng.uniform(-0.012, 0.012)))
            if i < len(xs) - 1:
                pts.append((x + 0.25, 0.0, z + rng.uniform(-0.015, 0.015)))
        r = rng.uniform(0.012, 0.02)
        for a, b in zip(pts[:-1], pts[1:]):
            pc.add(Part().cyl(a, b, r, segs=4, caps=False), PLANK, uv="grain", axis=(1, 0, 0))
        z += rng.uniform(0.045, 0.06)
        row += 1
    return pc


META = {
    "house_small": (make_house_small, "One storey and a loft. Door and one window on the front, windows on the back and right end."),
    "house_two_storey": (make_house_two_storey, "Outside stone stair along the front (foot at X=-3.6, landing X=-0.6..+1.2) to the upper door; "
                         "stable door at X=+2.6. The stair adds 1.05 m in front of the wall."),
    "house_timber": (make_house_timber, "Stone ground floor, timber-framed upper floor jettied 0.45 m over the front. Back door too."),
    "workshop": (make_workshop, "Open front on posts; stone back wall and left end wall; forge, anvil, bench and trough inside."),
    "bread_oven": (make_bread_oven, "Domed oven on a stone base under a tiled shelter; the oven mouth faces the front."),
    "well_village": (make_well_village, "Stone ring 0.86 m radius with a pulley post on the +X side. Shaft modelled 1.4 m deep."),
    "field_wall": (make_field_wall, "Dry-stone wall, 6 m, ends at X=+-3 butt together; 1.0-1.1 m high, footing to Y=-1.0."),
    "fence": (make_fence, "Wattle fence, 4 m, stakes at X=+-2 shared with the next section; stakes go 0.8 m into the ground."),
}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    os.makedirs(OUT, exist_ok=True)
    kit_path = os.path.join(OUT, "village_kit.json")
    doc = {}
    if os.path.exists(kit_path):
        with open(kit_path) as fh:
            doc = json.load(fh)
    pieces = doc.get("pieces", {})
    for name, (fn, note) in META.items():
        if only and name not in only:
            continue
        t0 = time.time()
        C.clear_scene()
        ob, extra = fn().finish()
        st = C.mesh_stats(ob)
        C.export_glb(ob, extra, os.path.join(OUT, name + ".glb"))
        lo, hi = st["lo"], st["hi"]
        pieces[name] = {
            "file": name + ".glb", "triangles": st["tris"], "material_slots": st["slots"],
            "bbox": {"min": [round(lo[0], 2), round(lo[2], 2), round(-hi[1], 2)], "max": [round(hi[0], 2), round(hi[2], 2), round(-lo[1], 2)]},
            "footprint_xz": [round(hi[0] - lo[0], 2), round(hi[1] - lo[1], 2)],
            "door_faces": "+Z" if name.startswith(("house", "workshop", "bread")) else "n/a",
            "plinth_below_origin": round(-lo[2], 2), "notes": note}
        print("BUILT %-17s %6d tris  %.1fs  %s" % (name, st["tris"], time.time() - t0, ", ".join(st["slots"])), flush=True)
    doc.update({
        "axes": "Godot axes after export: +Y up, length along X, the front (door) faces +Z. Origin at ground level in the "
                "middle of the footprint; masonry continues below the origin (plinth_below_origin) for sloping ground.",
        "uv": "1 UV unit = 2 m; bind textures by material slot name; COLOR_0 is baked AO x grime (multiply into albedo).",
        "pieces": pieces})
    with open(kit_path, "w") as fh:
        json.dump(doc, fh, indent=1)


main()
