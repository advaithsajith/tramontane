"""Mesh toolkit for make_knight.py: lofted surfaces with metric UVs, skin weights written as
functions of the rest position, mirrored halves, and a shelf packer for the two texture atlases.

Axes (Blender): +X is the character's left, -Y is forward, +Z is up. Metres.
"""
import math

import bmesh
import bpy
from mathutils import Vector

BONE_IDX = {}       # bone name -> vertex group index, filled by set_bones()
ISLANDS = {}        # island id -> {"atlas": "M"|"C", "dens": float}
MAT_ATLAS = {}      # bake material name -> atlas, filled by make_knight
_next_island = [1]
ATLASES = ("M", "C", "L")   # metal and mail; cloth; leather and hands

# Skirt cloth bones for the game's spring-bone simulation: three chains per side (front, side, back) hanging
# from DEF-hips, three bones each, named cloth_skirt_<f|s|b><l|r>_<1|2|3>.
SK_NAMES, SK_ANG, SK_Z = ("f", "s", "b"), (25.0, 90.0, 155.0), (1.0, 0.78, 0.56, 0.33)
MIRROR = {}
for _n in SK_NAMES:
    for _i in (1, 2, 3):
        MIRROR["cloth_skirt_%sl_%d" % (_n, _i)] = "cloth_skirt_%sr_%d" % (_n, _i)
        MIRROR["cloth_skirt_%sr_%d" % (_n, _i)] = "cloth_skirt_%sl_%d" % (_n, _i)


def set_bones(names):
    BONE_IDX.clear()
    for i, n in enumerate(names):
        BONE_IDX[n] = i


def new_island(mat, dens=1.0):
    i = _next_island[0]
    _next_island[0] += 1
    ISLANDS[i] = {"atlas": MAT_ATLAS[mat], "dens": dens}
    return i


def clamp(x, a=0.0, b=1.0):
    return a if x < a else b if x > b else x


def ss(a, b, x):
    """Smoothstep from a to b (a may be greater than b)."""
    if a == b:
        return 1.0 if x >= b else 0.0
    t = clamp((x - a) / (b - a))
    return t * t * (3 - 2 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def sp(v, e):
    return math.copysign(abs(v) ** e, v)


def spline(table, x):
    """Catmull-Rom through rows of (x, v1, v2, ...) sorted by x; returns the list of values at x."""
    n = len(table)
    if x <= table[0][0]:
        return list(table[0][1:])
    if x >= table[-1][0]:
        return list(table[-1][1:])
    k = 0
    while table[k + 1][0] < x:
        k += 1
    p1, p2 = table[k], table[k + 1]
    p0 = table[k - 1] if k > 0 else p1
    p3 = table[k + 2] if k + 2 < n else p2
    t = (x - p1[0]) / (p2[0] - p1[0])
    out = []
    for c in range(1, len(p1)):
        m1 = (p2[c] - p0[c]) / max(p2[0] - p0[0], 1e-9) * (p2[0] - p1[0])
        m2 = (p3[c] - p1[c]) / max(p3[0] - p1[0], 1e-9) * (p2[0] - p1[0])
        t2, t3 = t * t, t * t * t
        out.append((2 * t3 - 3 * t2 + 1) * p1[c] + (t3 - 2 * t2 + t) * m1 + (-2 * t3 + 3 * t2) * p2[c] + (t3 - t2) * m2)
    return out


def smooth_path(pts, sub=4):
    """Catmull-Rom resample of a polyline of Vectors."""
    out = []
    n = len(pts)
    for i in range(n - 1):
        p0 = pts[max(i - 1, 0)]
        p1, p2 = pts[i], pts[i + 1]
        p3 = pts[min(i + 2, n - 1)]
        for s in range(sub):
            t = s / sub
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(pts[-1].copy())
    return out


# ---------------------------------------------------------------- skin weights as functions of rest position

def chain(p):
    """Spine chain by height. Neck and head only take points close to the neck axis."""
    z = p.z
    names = ["DEF-hips", "DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-neck", "DEF-head"]
    joints = [(1.051, 0.05), (1.174, 0.05), (1.315, 0.05), (1.492, 0.03), (1.572, 0.025)]
    w = {}
    prev = 1.0
    for i, nm in enumerate(names):
        up = ss(joints[i][0] - joints[i][1], joints[i][0] + joints[i][1], z) if i < 5 else 0.0
        w[nm] = prev * (1 - up)
        prev *= up
    r = math.hypot(p.x, p.y)
    far = ss(0.10, 0.15, r)
    moved = (w["DEF-neck"] + w["DEF-head"]) * far
    w["DEF-neck"] *= 1 - far
    w["DEF-head"] *= 1 - far
    w["DEF-spine.003"] += moved
    return w


def w_upper(p):
    """Torso, shoulders and arms. Every layer worn on the upper body uses this one function, so
    layers move together and cannot pass through each other."""
    ax = abs(p.x)
    S = ".L" if p.x >= 0 else ".R"
    g = ss(1.33, 1.39, p.z)
    a = ss(0.14, 0.25, ax) * max(g, ss(0.24, 0.28, ax))
    w = {}
    if a < 1:
        t = chain(p)
        k = ss(0.06, 0.16, ax) * ss(1.34, 1.43, p.z) * 0.6
        for n_, v in t.items():
            w[n_] = v * (1 - k) * (1 - a)
        w["DEF-shoulder" + S] = k * (1 - a)
    if a > 0:
        e = ss(0.416, 0.516, ax)
        h = ss(0.715, 0.765, ax)
        w["DEF-upper_arm" + S] = a * (1 - e)
        w["DEF-forearm" + S] = a * e * (1 - h)
        w["DEF-hand" + S] = a * e * h
    return w


def w_leg(p):
    S = ".L" if p.x >= 0 else ".R"
    z = p.z
    hip = ss(1.02, 0.88, z)
    k = ss(0.592, 0.472, z)
    f = ss(0.15, 0.07, z)
    toe = ss(-0.085, -0.135, p.y) * ss(0.13, 0.09, z)
    return {"DEF-hips": 1 - hip, "DEF-thigh" + S: hip * (1 - k), "DEF-shin" + S: hip * k * (1 - f),
            "DEF-foot" + S: hip * k * f * (1 - toe), "DEF-toe" + S: hip * k * f * toe}


def w_skirt(p):
    """Skirt layers below the hip line hang from the cloth chains: blended between the two nearest chains
    by angle round the body, and between a chain's bones by height. Every skirt layer uses this, so the
    layers swing as one."""
    S = "l" if p.x >= 0 else "r"
    a = math.degrees(math.atan2(abs(p.x), -p.y))
    if a <= SK_ANG[0]:
        ch = [(0, 1.0)]
    elif a >= SK_ANG[-1]:
        ch = [(len(SK_ANG) - 1, 1.0)]
    else:
        k = 0
        while SK_ANG[k + 1] < a:
            k += 1
        t = ss(SK_ANG[k], SK_ANG[k + 1], a)
        ch = [(k, 1 - t), (k + 1, t)]
    h = ss(0.90, 1.0, p.z)
    j1 = ss(0.85, 0.71, p.z)
    j2 = ss(0.63, 0.49, p.z)
    vb = ((1 - h) * (1 - j1), (1 - h) * j1 * (1 - j2), (1 - h) * j1 * j2)
    w = {"DEF-hips": h}
    for k, wa in ch:
        for n in range(3):
            w["cloth_skirt_%s%s_%d" % (SK_NAMES[k], S, n + 1)] = wa * vb[n]
    return w


def w_cloth(p):
    return w_upper(p) if p.z >= 1.0 else w_skirt(p)


def w_bone(name):
    d = {name: 1.0}
    return lambda p: d


# ---------------------------------------------------------------- ring makers

def hring(z, hw, yf, yb, n, cy=0.0, p=2.3, zf=None, fold=None, th=None, gap=0.0):
    """Left half of a body ring: n+1 points from front centre (-Y) round the left side to back centre."""
    pts = []
    for j in range(n + 1):
        t = th[j] if th else math.pi * j / n
        c, s_ = math.cos(t), math.sin(t)
        ry = yf if c > 0 else yb
        k = 1.0 + (fold(t) if fold else 0.0)
        x = hw * sp(s_, 2 / p) * k
        if j == 0 or j == n:
            x = gap
        else:
            x = max(x, gap)
        y = cy - ry * sp(c, 2 / p) * k
        pts.append(Vector((x, y, z + (zf(t) if zf else 0.0))))
    return pts


def ring(c, U, V, ru, rv, n, p=2.0, rv2=None, p2=None):
    """Closed ring of n points round centre c in the plane of U and V. rv2/p2 apply on the -V side."""
    pts = []
    for j in range(n):
        a = 2 * math.pi * j / n
        s_ = math.sin(a)
        e = p if (s_ >= 0 or p2 is None) else p2
        r2 = rv if (s_ >= 0 or rv2 is None) else rv2
        pts.append(c + U * (ru * sp(math.cos(a), 2 / e)) + V * (r2 * sp(s_, 2 / e)))
    return pts


def tube_rings(path, ra, rb, n, axis_a, p=2.0, closed=False, normals=None):
    """Rings along a polyline. axis_a gives the direction of the 'a' radius (made square to the path);
    with normals (one per point) the 'b' radius points along the normal instead."""
    m = len(path)
    rings = []
    for i in range(m):
        if closed:
            T = (path[(i + 1) % m] - path[i - 1]).normalized()
        else:
            T = (path[min(i + 1, m - 1)] - path[max(i - 1, 0)]).normalized()
        if normals is not None:
            B = normals[i] - T * normals[i].dot(T)
            B.normalize()
            A = B.cross(T).normalized()
        else:
            aa = axis_a[i] if isinstance(axis_a, list) else axis_a
            A = aa - T * aa.dot(T)
            A.normalize()
            B = T.cross(A).normalized()
        a_ = ra[i] if isinstance(ra, (list, tuple)) else ra
        b_ = rb[i] if isinstance(rb, (list, tuple)) else rb
        rings.append(ring(path[i], A, B, a_, b_, n, p))
    return rings


# ---------------------------------------------------------------- builder

class B:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.uvm = self.bm.loops.layers.uv.new("UVm")
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.fisl = self.bm.faces.layers.int.new("isl")
        self.fnb = self.bm.faces.layers.int.new("nobake")
        self.dl = self.bm.verts.layers.deform.verify()
        self.mats = []

    def mi(self, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        return self.mats.index(mat)

    def setw(self, v, wd):
        items = sorted(((k, x) for k, x in wd.items() if x > 1e-4), key=lambda t: -t[1])[:4]
        tot = sum(x for _, x in items)
        d = v[self.dl]
        d.clear()
        for k, x in items:
            d[BONE_IDX[k]] = x / tot

    def getw(self, v):
        inv = getattr(self, "_inv", None)
        if inv is None:
            inv = self._inv = {i: n for n, i in BONE_IDX.items()}
        return {inv[i]: x for i, x in v[self.dl].items()}

    def vert(self, p, w):
        v = self.bm.verts.new(p)
        self.setw(v, w(Vector(p)))
        return v

    def _orient(self, faces, inside):
        if not faces:
            return
        if inside is None:
            vs = {v for f in faces for v in f.verts}
            inside = sum((v.co for v in vs), Vector()) / len(vs)
        s = 0.0
        for f in faces:
            f.normal_update()
            s += f.normal.dot(f.calc_center_median() - inside) * f.calc_area()
        if s < 0:
            for f in faces:
                f.normal_flip()

    def loft(self, rings, mat, w, closed=False, loop=False, isl=None, dens=1.0, inside=None, anchor=0.5,
             skip=None, flip=False, smooth=True):
        """Quads between consecutive rings. closed joins each ring's last point to its first; loop joins
        the last ring to the first. Metric UVs: u is arc length round the ring, v is length along."""
        m = self.mi(mat)
        n = len(rings[0])
        R = len(rings)
        grid = [[self.vert(p, w) for p in rg] for rg in rings]
        us = []
        for rg in rings:
            acc = [0.0]
            for j in range(1, n + (1 if closed else 0)):
                acc.append(acc[-1] + (rg[j % n] - rg[j - 1]).length)
            off = acc[-1] * anchor
            us.append([a - off for a in acc])
        vs = [0.0]
        rows = R if loop else R - 1
        for i in range(1, R + (1 if loop else 0)):
            d = sum((rings[i % R][j] - rings[i - 1][j]).length for j in range(n)) / n
            vs.append(vs[-1] + d)
        if isl is None:
            isl = new_island(mat, dens)
        faces = []
        cols = n if closed else n - 1
        for i in range(rows):
            i2 = (i + 1) % R
            for j in range(cols):
                if skip and skip(i, j):
                    continue
                j2 = (j + 1) % n
                quad = [grid[i][j], grid[i][j2], grid[i2][j2], grid[i2][j]]
                try:
                    f = self.bm.faces.new(quad)
                except ValueError:
                    continue
                f.material_index = m
                f[self.fisl] = isl
                f.smooth = smooth
                uvq = [(us[i][j], vs[i]), (us[i][j + 1], vs[i]), (us[i2][j + 1], vs[i + 1]), (us[i2][j], vs[i + 1])]
                for lp, uvc in zip(f.loops, uvq):
                    lp[self.uvm].uv = uvc
                faces.append(f)
        self._orient(faces, inside)
        if flip:
            for f in faces:
                f.normal_flip()
        return grid, faces, isl

    def cap(self, verts, apex, mat, w, isl=None, dens=1.0, inside=None, smooth=True, wrap=True):
        """Triangle fan from a closed ring of existing verts to a new apex point; planar metric UVs."""
        m = self.mi(mat)
        c = self.vert(apex, w)
        cen = sum((v.co for v in verts), Vector()) / len(verts)
        nrm = (apex - inside) if inside is not None else (verts[1].co - verts[0].co).cross(verts[2].co - verts[0].co)
        if nrm.length < 1e-9:
            nrm = Vector((0, 0, 1))
        nrm.normalize()
        U = (verts[0].co - cen)
        U = (U - nrm * U.dot(nrm)).normalized()
        V = nrm.cross(U)
        if isl is None:
            isl = new_island(mat, dens)
        faces = []
        n = len(verts)
        for j in range(n if wrap else n - 1):
            try:
                f = self.bm.faces.new([verts[j], verts[(j + 1) % n], c])
            except ValueError:
                continue
            f.material_index = m
            f[self.fisl] = isl
            f.smooth = smooth
            for lp in f.loops:
                d = lp.vert.co - cen
                lp[self.uvm].uv = (d.dot(U), d.dot(V))
            faces.append(f)
        self._orient(faces, inside if inside is not None else cen - nrm)
        return faces

    def lip(self, faces, depth, only=None):
        """Give an open edge thickness: extrude the boundary of these faces inward along the vertex normals."""
        self.bm.normal_update()
        fs = set(faces)
        made = {}
        out = []
        for f in faces:
            for lp in f.loops:
                e = lp.edge
                if len([x for x in e.link_faces]) != 1:
                    continue
                v1, v2 = lp.vert, lp.link_loop_next.vert
                if abs(v1.co.x) < 1e-6 and abs(v2.co.x) < 1e-6:
                    continue        # an edge on the centre plane is a weld line for mirror(), not an open edge
                if only and not (only(v1.co) and only(v2.co)):
                    continue
                uv1, uv2 = lp[self.uvm].uv.copy(), lp.link_loop_next[self.uvm].uv.copy()
                cuv = sum((l[self.uvm].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
                ins = cuv - (uv1 + uv2) / 2
                ins = ins.normalized() * depth if ins.length > 1e-9 else Vector((0, depth))
                nv = []
                for v in (v1, v2):
                    if v not in made:
                        q = self.bm.verts.new(v.co - v.normal * depth)
                        if abs(v.co.x) < 1e-6:
                            q.co.x = 0.0
                        q[self.dl].clear()
                        for k, x in v[self.dl].items():
                            q[self.dl][k] = x
                        made[v] = q
                    nv.append(made[v])
                try:
                    g = self.bm.faces.new([v2, v1, nv[0], nv[1]])
                except ValueError:
                    continue
                g.material_index = f.material_index
                g[self.fisl] = f[self.fisl]
                g.smooth = True
                for l2, uvc in zip(g.loops, [uv2, uv1, uv1 + ins, uv2 + ins]):
                    l2[self.uvm].uv = uvc
                out.append(g)
        return out

    def mirror(self):
        """Mirror everything built so far across X. Copies share the originals' UVs and are flagged so the
        bake writes each texel once. Side bones swap; verts on the centre plane are welded."""
        bm = self.bm
        inv = {i: n for n, i in BONE_IDX.items()}

        def other(nm):
            if nm in MIRROR:
                return MIRROR[nm]
            if nm.endswith(".L"):
                return nm[:-2] + ".R"
            if nm.endswith(".R"):
                return nm[:-2] + ".L"
            return nm

        for v in bm.verts:
            if abs(v.co.x) < 1e-6:
                v.co.x = 0.0
                d = dict(v[self.dl].items())
                sym = {}
                for k, x in d.items():
                    nm = inv[k]
                    sym[nm] = sym.get(nm, 0) + x / 2
                    sym[other(nm)] = sym.get(other(nm), 0) + x / 2
                self.setw(v, sym)
        geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
        ret = bmesh.ops.duplicate(bm, geom=geom)
        nv = [g for g in ret["geom"] if isinstance(g, bmesh.types.BMVert)]
        nf = [g for g in ret["geom"] if isinstance(g, bmesh.types.BMFace)]
        for v in nv:
            v.co.x = -v.co.x
            d = dict(v[self.dl].items())
            v[self.dl].clear()
            for k, x in d.items():
                v[self.dl][BONE_IDX[other(inv[k])]] = x
        for f in nf:
            f.normal_flip()
            f[self.fnb] = 1
        centre = [v for v in bm.verts if abs(v.co.x) < 1e-6]
        bmesh.ops.remove_doubles(bm, verts=centre, dist=1e-5)

    def finish(self, rig, sharp_deg=50.0):
        bm = self.bm
        loose = [v for v in bm.verts if not v.link_faces]
        if loose:
            bmesh.ops.delete(bm, geom=loose, context="VERTS")
        bm.normal_update()
        me = bpy.data.meshes.new(self.name)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        for n_, _ in sorted(BONE_IDX.items(), key=lambda t: t[1]):
            ob.vertex_groups.new(name=n_)
        for m in self.mats:
            me.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
        try:
            me.set_sharp_from_angle(angle=math.radians(sharp_deg))
        except Exception as ex:
            print("sharp:", ex)
        ob.parent = rig
        md = ob.modifiers.new("Armature", "ARMATURE")
        md.object = rig
        return ob


# ---------------------------------------------------------------- atlas packing

def pack_atlases(objs, pad_px=6, size=2048):
    """Shelf-pack every island's metric UV bounding box into its atlas and write the UVMap layer.
    Returns {atlas: metres across the atlas}."""
    box = {}
    for ob in objs:
        me = ob.data
        isl = me.attributes["isl"].data
        uvm = me.uv_layers["UVm"].data
        for poly in me.polygons:
            i = isl[poly.index].value
            b = box.setdefault(i, [1e9, 1e9, -1e9, -1e9])
            for li in poly.loop_indices:
                u, v = uvm[li].uv
                b[0] = min(b[0], u)
                b[1] = min(b[1], v)
                b[2] = max(b[2], u)
                b[3] = max(b[3], v)
    place = {}
    scales = {}
    for atlas in ATLASES:
        items = []
        for i, b in box.items():
            if ISLANDS[i]["atlas"] != atlas:
                continue
            d = ISLANDS[i]["dens"]
            w, h = (b[2] - b[0]) * d, (b[3] - b[1]) * d
            rot = h > w
            if rot:
                w, h = h, w
            items.append((i, w, h, rot))
        print('[pack] %s widest:' % atlas, ['%.2fx%.2f' % (t[1], t[2]) for t in sorted(items, key=lambda t: -t[1])[:4]], 'area %.2f' % sum(t[1] * t[2] for t in items))
        orders = [lambda t: (-t[2], -t[1]), lambda t: (-t[1] * t[2],), lambda t: (-t[1], -t[2]), lambda t: (-(t[1] + t[2]),)]

        def try_pack(S):
            """Skyline bottom-left packing of the padded boxes into a square of side S."""
            pad = pad_px / size * S
            sky = [(0.0, S, 0.0)]
            out = {}
            for i, w, h, rot in items:
                ww, hh = w + pad, h + pad
                best = None
                for k, (sx, sw, sy) in enumerate(sky):
                    if sx + ww > S + 1e-9:
                        continue
                    y, j = 0.0, k
                    while j < len(sky) and sky[j][0] < sx + ww - 1e-12:
                        y = max(y, sky[j][2])
                        j += 1
                    if y + hh > S:
                        continue
                    if best is None or y < best[0] - 1e-12:
                        best = (y, sx)
                if best is None:
                    return None
                y, x = best
                out[i] = (x + pad / 2, y + pad / 2, rot)
                new = []
                for sx, sw, sy in sky:
                    ex = sx + sw
                    if ex <= x + 1e-12 or sx >= x + ww - 1e-12:
                        new.append((sx, sw, sy))
                        continue
                    if sx < x:
                        new.append((sx, x - sx, sy))
                    if ex > x + ww:
                        new.append((x + ww, ex - x - ww, sy))
                new.append((x, ww, y + hh))
                new.sort()
                sky = new
            return out

        best_S, res = None, None
        for key in orders:
            items.sort(key=key)
            lo, hi = 0.05, 20.0
            for _ in range(36):
                mid = (lo + hi) / 2
                if try_pack(mid):
                    hi = mid
                else:
                    lo = mid
            if best_S is None or hi < best_S:
                best_S, res = hi, try_pack(hi)
        S = best_S
        scales[atlas] = S
        for i, (x, y, rot) in res.items():
            place[i] = (x, y, rot, S)
    for ob in objs:
        me = ob.data
        isl = me.attributes["isl"].data
        uvm = me.uv_layers["UVm"].data
        uv = me.uv_layers["UVMap"].data
        for poly in me.polygons:
            i = isl[poly.index].value
            x, y, rot, S = place[i]
            b = box[i]
            d = ISLANDS[i]["dens"]
            for li in poly.loop_indices:
                u, v = uvm[li].uv
                u, v = (u - b[0]) * d, (v - b[1]) * d
                if rot:
                    u, v = v, (b[2] - b[0]) * d - u
                uv[li].uv = ((x + u) / S, (y + v) / S)
    return scales


def shift_nobake(objs, du):
    """Move the UVs of mirrored copies one tile sideways (du=1) for the bake, and back (du=-1) after."""
    for ob in objs:
        me = ob.data
        nb = me.attributes["nobake"].data
        uv = me.uv_layers["UVMap"].data
        for poly in me.polygons:
            if nb[poly.index].value:
                for li in poly.loop_indices:
                    uv[li].uv[0] += du
