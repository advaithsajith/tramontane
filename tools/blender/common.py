"""Shared helpers for Tramontane's headless Blender kit scripts (Blender 5.3).

Part   : a scratch bmesh with primitive builders, bevels, booleans.
Piece  : collects Parts into one mesh with named material slots, projected
         UVs (1 UV unit = 2 m), weighted normals and a baked `Col` attribute
         (ambient occlusion x grime).
"""
import math
import random

import bmesh
import bpy
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

TAU = math.tau
UV_PER_M = 0.5  # 1 UV unit = 2 m

# texture id -> flat stand-in colour used in the exported .glb (the game binds
# the real textures by slot name)
MATERIALS = {
    "castle_wall_slates": (0.45, 0.43, 0.38),
    "old_stone_wall": (0.42, 0.38, 0.32),
    "castle_wall_varriation": (0.40, 0.39, 0.36),
    "large_sandstone_blocks_01": (0.62, 0.55, 0.40),
    "medieval_blocks_03": (0.45, 0.41, 0.34),
    "medieval_blocks_05": (0.62, 0.52, 0.36),
    "cobblestone_floor_04": (0.40, 0.38, 0.35),
    "worn_cracked_plaster": (0.72, 0.68, 0.58),
    "pine_bark": (0.35, 0.22, 0.16),
    "rock_3": (0.5, 0.47, 0.42),
    "brown_mud_dry": (0.30, 0.22, 0.15),
    "clay_roof_tiles_02": (0.55, 0.25, 0.12),
    "old_planks_02": (0.26, 0.23, 0.20),
    "medieval_wood": (0.33, 0.28, 0.24),
    "dark_wooden_planks": (0.16, 0.13, 0.11),
    "rough_linen": (0.45, 0.55, 0.75),
    "iron": (0.08, 0.08, 0.085),
    "rope": (0.45, 0.36, 0.22),
}
# which texture axis the wood grain runs along
GRAIN = {"old_planks_02": "v", "medieval_wood": "v", "dark_wooden_planks": "u"}
DOUBLE_SIDED = {"rough_linen"}


def smoothstep(a, b, x):
    if a == b:
        return 0.0 if x < a else 1.0
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def nz(x, y, z):
    """Perlin noise, roughly -1..1."""
    return noise.noise(Vector((x, y, z))) * 1.6


def subdiv_poly(poly, max_edge, closed=True):
    """Insert points so no edge of the 2D polyline is longer than max_edge."""
    out = []
    n = len(poly)
    last = n if closed else n - 1
    for i in range(last):
        a = poly[i]
        b = poly[(i + 1) % n]
        d = math.hypot(b[0] - a[0], b[1] - a[1])
        k = max(1, math.ceil(d / max_edge - 1e-6))
        for j in range(k):
            t = j / k
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    if not closed:
        out.append(poly[-1])
    return out


def pointed_arch(w, base, spring, k=0.9, n=6, cx=0.0):
    """Two-centred pointed arch outline as (x, z) points, starting bottom-left,
    going bottom-right, up the right side over the apex and down the left.
    Arc radius is k*w. Returns (points, apex_z)."""
    half = w / 2.0
    R = k * w
    c = R - half
    a_end = math.acos(c / R)
    right = [(-c + R * math.cos(a_end * i / n), spring + R * math.sin(a_end * i / n)) for i in range(n + 1)]
    pts = [(-half, base), (half, base)] + right
    pts += [(-x, z) for (x, z) in reversed(right[:-1])]
    apex = spring + R * math.sin(a_end)
    return [(x + cx, z) for (x, z) in pts], apex


class Part:
    """A scratch bmesh with builders. Everything is in metres, Z up."""

    def __init__(self):
        self.bm = bmesh.new()

    # ---- primitives -----------------------------------------------------
    def v(self, co):
        return self.bm.verts.new(co)

    def f(self, vs):
        seen = []
        for x in vs:
            if x not in seen:
                seen.append(x)
        if len(seen) < 3:
            return None
        try:
            return self.bm.faces.new(seen)
        except ValueError:
            return None

    def hexa(self, p):
        """8 points: bottom ring 0-3 counter-clockwise from above, top ring 4-7."""
        v = [self.v(c) for c in p]
        for idx in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            self.f([v[i] for i in idx])
        return self

    def box(self, lo, hi):
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        return self.hexa([(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                          (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)])

    def gbox(self, lo, hi, cell):
        """Box whose faces are grids of about `cell` metres (for vertex colour)."""
        n = [max(1, round((hi[a] - lo[a]) / cell)) for a in range(3)]
        cache = {}

        def V(i, j, k):
            key = (i, j, k)
            if key not in cache:
                cache[key] = self.v((lerp(lo[0], hi[0], i / n[0]), lerp(lo[1], hi[1], j / n[1]),
                                     lerp(lo[2], hi[2], k / n[2])))
            return cache[key]

        for i in range(n[0]):
            for j in range(n[1]):
                self.f([V(i, j, 0), V(i, j + 1, 0), V(i + 1, j + 1, 0), V(i + 1, j, 0)])
                self.f([V(i, j, n[2]), V(i + 1, j, n[2]), V(i + 1, j + 1, n[2]), V(i, j + 1, n[2])])
        for i in range(n[0]):
            for k in range(n[2]):
                self.f([V(i, 0, k), V(i + 1, 0, k), V(i + 1, 0, k + 1), V(i, 0, k + 1)])
                self.f([V(i, n[1], k), V(i, n[1], k + 1), V(i + 1, n[1], k + 1), V(i + 1, n[1], k)])
        for j in range(n[1]):
            for k in range(n[2]):
                self.f([V(0, j, k), V(0, j, k + 1), V(0, j + 1, k + 1), V(0, j + 1, k)])
                self.f([V(n[0], j, k), V(n[0], j + 1, k), V(n[0], j + 1, k + 1), V(n[0], j, k + 1)])
        return self

    def loft(self, rings, caps=True, closed=True):
        """Skin a list of point rings (equal counts). closed: rings are loops."""
        vr = [[self.v(c) for c in r] for r in rings]
        m = len(rings[0])
        last = m if closed else m - 1
        for a, b in zip(vr[:-1], vr[1:]):
            for i in range(last):
                j = (i + 1) % m
                self.f([a[i], a[j], b[j], b[i]])
        if caps and closed:
            self.f(list(reversed(vr[0])))
            self.f(vr[-1])
        return self

    def prism(self, poly, axis, a0, a1, n=1, max_edge=None, caps=True):
        """Extrude a 2D polygon along an axis. axis 'x': (a,u,v), 'y': (u,a,v), 'z': (u,v,a)."""
        if max_edge:
            poly = subdiv_poly(poly, max_edge)
        rings = []
        for s in range(n + 1):
            a = lerp(a0, a1, s / n)
            if axis == "x":
                rings.append([(a, u, w) for (u, w) in poly])
            elif axis == "y":
                rings.append([(u, a, w) for (u, w) in poly])
            else:
                rings.append([(u, w, a) for (u, w) in poly])
        return self.loft(rings, caps=caps)

    def lathe(self, profile, segs, a0=0.0, a1=TAU, closed_profile=False, caps=True, center=(0.0, 0.0),
              max_edge=None):
        """Revolve an (r, z) profile about the vertical axis through `center`."""
        if max_edge:
            profile = subdiv_poly(profile, max_edge, closed=closed_profile)
        full = abs((a1 - a0) - TAU) < 1e-6
        nring = segs if full else segs + 1
        poles = {}
        rings = []
        for j in range(nring):
            a = a0 + (a1 - a0) * j / segs
            ca, sa = math.cos(a), math.sin(a)
            ring = []
            for i, (r, z) in enumerate(profile):
                if abs(r) < 1e-9:
                    if i not in poles:
                        poles[i] = self.v((center[0], center[1], z))
                    ring.append(poles[i])
                else:
                    ring.append(self.v((center[0] + r * ca, center[1] + r * sa, z)))
            rings.append(ring)
        m = len(profile)
        last = m if closed_profile else m - 1
        for j in range(segs):
            a = rings[j]
            b = rings[(j + 1) % nring]
            for i in range(last):
                k = (i + 1) % m
                self.f([a[i], b[i], b[k], a[k]])
        if caps and not full:
            self.f(rings[0])
            self.f(list(reversed(rings[-1])))
        return self

    def sector(self, r0, r1, a0, a1, z0, z1, segs=2, center=(0.0, 0.0)):
        """Annular sector block (angles in radians)."""
        return self.lathe([(r0, z0), (r1, z0), (r1, z1), (r0, z1)], segs, a0, a1, closed_profile=True,
                          center=center)

    def cyl(self, p0, p1, r0, r1=None, segs=8, caps=True, nlen=1):
        """Cylinder or cone frustum between two points."""
        p0 = Vector(p0)
        p1 = Vector(p1)
        r1 = r0 if r1 is None else r1
        ax = (p1 - p0).normalized()
        s = ax.orthogonal().normalized()
        t = ax.cross(s)
        rings = []
        for k in range(nlen + 1):
            f = k / nlen
            c = p0.lerp(p1, f)
            r = lerp(r0, r1, f)
            rings.append([tuple(c + (s * math.cos(TAU * i / segs) + t * math.sin(TAU * i / segs)) * r)
                          for i in range(segs)])
        return self.loft(rings, caps=caps)

    def beam(self, p0, p1, w, h, up=(0, 0, 1), seg=0.6, taper=1.0):
        """Rectangular timber between two points; w across, h along `up`."""
        p0 = Vector(p0)
        p1 = Vector(p1)
        ax = (p1 - p0)
        length = ax.length
        ax.normalize()
        s = ax.cross(Vector(up))
        if s.length < 1e-4:
            s = ax.cross(Vector((1, 0, 0)))
        s.normalize()
        u = s.cross(ax)
        n = max(1, round(length / seg)) if seg else 1
        rings = []
        for k in range(n + 1):
            f = k / n
            c = p0.lerp(p1, f)
            ww = w * lerp(1.0, taper, f) / 2
            hh = h * lerp(1.0, taper, f) / 2
            rings.append([tuple(c - s * ww - u * hh), tuple(c + s * ww - u * hh),
                          tuple(c + s * ww + u * hh), tuple(c - s * ww + u * hh)])
        return self.loft(rings)

    # ---- operations -----------------------------------------------------
    def weld(self, d=1e-4):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts[:], dist=d)
        return self

    def normals(self):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        return self

    def flip(self):
        bmesh.ops.reverse_faces(self.bm, faces=self.bm.faces[:])
        return self

    def face_inward(self, center):
        """Orient an open shell so its faces look toward `center` (wells, vaults)."""
        self.normals()
        self.bm.normal_update()
        c = Vector(center)
        s = sum(f.normal.dot(c - f.calc_center_median()) * f.calc_area() for f in self.bm.faces)
        if s < 0:
            self.flip()
        return self

    def bevel(self, w, seg=1, min_angle=30.0, within=None, skip=None):
        """Chamfer sharp edges. within: list of (lo, hi) boxes; skip: fn(edge)->bool."""
        bm = self.bm
        bm.normal_update()
        lim = math.radians(min_angle)
        edges = []
        for e in bm.edges:
            if len(e.link_faces) != 2:
                continue
            try:
                if e.calc_face_angle() < lim:
                    continue
            except ValueError:
                continue
            if within is not None:
                ok = False
                for lo, hi in within:
                    if all(lo[a] - 1e-4 <= vv.co[a] <= hi[a] + 1e-4 for vv in e.verts for a in range(3)):
                        ok = True
                        break
                if not ok:
                    continue
            if skip is not None and skip(e):
                continue
            edges.append(e)
        if edges:
            bmesh.ops.bevel(bm, geom=edges, offset=w, offset_type="OFFSET", segments=seg, profile=0.5,
                            affect="EDGES", clamp_overlap=True)
        return self

    def chip(self, rng, prob=0.25, size=0.04):
        """Knock random corners off (vertex bevel)."""
        bm = self.bm
        vs = [vv for vv in bm.verts if len(vv.link_edges) == 3 and rng.random() < prob]
        for vv in vs:
            if vv.is_valid:
                bmesh.ops.bevel(bm, geom=[vv], offset=size * rng.uniform(0.5, 1.3), offset_type="OFFSET",
                                segments=1, profile=0.5, affect="VERTICES", clamp_overlap=True)
        return self

    def jitter(self, rng, amt):
        for vv in self.bm.verts:
            vv.co += Vector((rng.uniform(-amt, amt), rng.uniform(-amt, amt), rng.uniform(-amt, amt)))
        return self

    def displace(self, fn):
        for vv in self.bm.verts:
            vv.co += Vector(fn(vv.co))
        return self

    def xform(self, M):
        bmesh.ops.transform(self.bm, matrix=M, verts=self.bm.verts[:])
        return self

    def move(self, d):
        return self.xform(Matrix.Translation(Vector(d)))

    def rot(self, axis, deg, center=(0, 0, 0)):
        c = Vector(center)
        M = Matrix.Translation(c) @ Matrix.Rotation(math.radians(deg), 4, axis) @ Matrix.Translation(-c)
        return self.xform(M)

    def scale(self, s, center=(0, 0, 0)):
        c = Vector(center)
        S = Matrix.Diagonal((s[0], s[1], s[2], 1.0))
        return self.xform(Matrix.Translation(c) @ S @ Matrix.Translation(-c))

    def join(self, other):
        me = bpy.data.meshes.new("_join")
        other.bm.to_mesh(me)
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        return self

    def delete_faces(self, pred):
        self.bm.normal_update()
        fs = [f for f in self.bm.faces if pred(f.calc_center_median(), f.normal)]
        if fs:
            bmesh.ops.delete(self.bm, geom=fs, context="FACES")
        return self

    def tri_ngons(self):
        fs = [f for f in self.bm.faces if len(f.verts) > 4]
        if fs:
            bmesh.ops.triangulate(self.bm, faces=fs)
        return self

    def cut(self, other, op="DIFFERENCE"):
        """Boolean this part with another (both must be closed solids)."""
        self.normals()
        other.normals()
        col = bpy.context.scene.collection
        objs = []
        for bm, nm in ((self.bm, "_ba"), (other.bm, "_bb")):
            me = bpy.data.meshes.new(nm)
            bm.to_mesh(me)
            ob = bpy.data.objects.new(nm, me)
            col.objects.link(ob)
            objs.append(ob)
        a, b = objs
        m = a.modifiers.new("b", "BOOLEAN")
        m.operation = op
        m.object = b
        m.solver = "EXACT"
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        res = bpy.data.meshes.new_from_object(a.evaluated_get(dg))
        self.bm.free()
        self.bm = bmesh.new()
        self.bm.from_mesh(res)
        bpy.data.meshes.remove(res)
        for ob in objs:
            me = ob.data
            bpy.data.objects.remove(ob)
            bpy.data.meshes.remove(me)
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts[:], dist=1e-5)
        return self

    def tris(self):
        return sum(len(f.verts) - 2 for f in self.bm.faces)


def get_material(name):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        col = MATERIALS.get(name, (0.5, 0.5, 0.5))
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (col[0], col[1], col[2], 1.0)
            bsdf.inputs["Roughness"].default_value = 0.5 if name == "iron" else 0.9
            bsdf.inputs["Metallic"].default_value = 1.0 if name == "iron" else 0.0
        mat.use_backface_culling = name not in DOUBLE_SIDED
    return mat


class Piece:
    """One kit piece: a single mesh with named material slots."""

    def __init__(self, name, grime="stone", ground=True, ao_dist=1.6, smooth_deg=50.0, seed=1):
        self.name = name
        self.bm = bmesh.new()
        self.uvl = self.bm.loops.layers.uv.new("UVMap")
        self.slots = []
        self.streaks = []  # (point, tangent, half_width, length, strength)
        self.empties = []  # (name, location)
        self.grime = grime
        self.ground = ground
        self.ao_dist = ao_dist
        self.smooth_deg = smooth_deg
        self.rng = random.Random(seed)
        self.col_fn = None  # optional fn(co, normal, value, material) -> value
        self.col_floor = {}     # material -> minimum Col (keeps doors in deep niches readable)
        self.period_x = None    # grime noise repeats every this many metres along X (tiling walls)
        self.grime_map = None   # optional fn(co) -> position used for the grime noise
        self.default_xf = None  # transform applied to parts added without their own

    def slot(self, name):
        if name not in self.slots:
            self.slots.append(name)
        return self.slots.index(name)

    def streak(self, p, tangent=(1, 0, 0), half_width=0.4, length=2.5, strength=0.25):
        self.streaks.append((Vector(p), Vector(tangent).normalized(), half_width, length, strength))

    # ---- UV projection --------------------------------------------------
    def _uv(self, f, mode, kw, matname):
        n = f.normal
        pts = [l.vert.co for l in f.loops]
        s = UV_PER_M
        if mode == "custom":
            return kw["fn"](f, pts)
        if mode == "cyl":
            c = kw.get("center", (0.0, 0.0))
            R = kw.get("radius", 1.0)
            if abs(n.z) < 0.75 or kw.get("force"):
                fc = f.calc_center_median()
                rx, ry = fc.x - c[0], fc.y - c[1]
                rl = math.hypot(rx, ry)
                nl = math.hypot(n.x, n.y)
                if kw.get("force") or (rl > 1e-6 and nl > 1e-6 and abs(n.x * rx + n.y * ry) / (rl * nl) > 0.6):
                    mult = kw.get("mult", 1)   # 3: whole repeats in threes, so a 3 m texture also wraps
                    N = mult * max(1, round(TAU * R * s / mult))
                    a0 = math.atan2(ry, rx)
                    out = []
                    for p in pts:
                        a = math.atan2(p.y - c[1], p.x - c[0])
                        while a - a0 > math.pi:
                            a -= TAU
                        while a - a0 < -math.pi:
                            a += TAU
                        out.append((a / TAU * N, p.z * s))
                    if kw.get("swap"):
                        out = [(b, a) for (a, b) in out]
                    return out
            mode = "box"
        if mode == "box":
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            if az >= ax and az >= ay:
                return [(p.x * s, p.y * s) for p in pts]
            if ax >= ay:
                return [(p.y * s, p.z * s) for p in pts]
            return [(p.x * s, p.z * s) for p in pts]
        if mode == "slope":
            down = Vector((0, 0, -1))
            d = down - n * down.dot(n)
            if d.length < 1e-4:
                d = Vector((0, -1, 0))
            d.normalize()
            a = n.cross(d)
            return [(p.dot(a) * s, p.dot(d) * s) for p in pts]
        if mode == "planar":
            U, V = kw["axes"]
            U = Vector(U)
            V = Vector(V)
            return [(p.dot(U) * s, p.dot(V) * s) for p in pts]
        if mode == "grain":
            A = Vector(kw["axis"]).normalized()
            B = n.cross(A)
            if B.length < 0.3:
                B = A.orthogonal().normalized()
                C = A.cross(B)
                return [(p.dot(B) * s, p.dot(C) * s) for p in pts]
            B.normalize()
            # offset each face a little so parallel boards do not show the same strip of texture
            off = kw.get("uv_off", 0.0)
            if GRAIN.get(matname, "u") == "u":
                return [(p.dot(A) * s + off, p.dot(B) * s + off) for p in pts]
            return [(p.dot(B) * s + off, p.dot(A) * s + off) for p in pts]
        raise ValueError(mode)

    def add(self, part, mat, uv="box", xf=None, keep_normals=False, **kw):
        """Copy a Part in, assigning material (name or fn(center, normal)) and UVs."""
        if not keep_normals:
            part.normals()
        bm = part.bm
        bm.normal_update()
        if uv == "grain" and "axis" not in kw:
            # default grain: longest bounding-box axis
            xs = [vv.co for vv in bm.verts]
            ext = [max(c[a] for c in xs) - min(c[a] for c in xs) for a in range(3)]
            ax = ext.index(max(ext))
            kw["axis"] = tuple(1.0 if a == ax else 0.0 for a in range(3))
        if uv == "grain" and "uv_off" not in kw:
            kw["uv_off"] = self.rng.random()
        shift = kw.pop("shift", None)
        if xf is None:
            xf = self.default_xf
        vmap = {}
        for f in bm.faces:
            vs = []
            for vv in f.verts:
                nv = vmap.get(vv)
                if nv is None:
                    co = vv.co if xf is None else xf @ vv.co
                    nv = self.bm.verts.new(co)
                    vmap[vv] = nv
                vs.append(nv)
            try:
                nf = self.bm.faces.new(vs)
            except ValueError:
                continue
            m = mat(f.calc_center_median(), f.normal) if callable(mat) else mat
            nf.material_index = self.slot(m)
            nf.smooth = True
            uvs = self._uv(f, uv, kw, m)
            if shift:
                uvs = [(t[0] + shift[0], t[1] + shift[1]) for t in uvs]
            for l, t in zip(nf.loops, uvs):
                l[self.uvl].uv = t
        bm.free()
        return self

    # ---- shorthand builders --------------------------------------------
    def block(self, lo, hi, mat, bevel=0.02, chip=0.0, jitter=0.0, uv="box", **kw):
        p = Part().box(lo, hi)
        if chip:
            p.chip(self.rng, chip, min(0.06, bevel * 2.5))
        if bevel:
            p.bevel(bevel)
        if jitter:
            p.jitter(self.rng, jitter)
        return self.add(p, mat, uv=uv, **kw)

    def timber(self, p0, p1, w, h, mat="dark_wooden_planks", up=(0, 0, 1), bevel=0.012, taper=1.0, wob=0.006, seg=0.6):
        p = Part().beam(p0, p1, w, h, up=up, taper=taper, seg=seg)
        if bevel:
            p.bevel(bevel)
        if wob:
            p.jitter(self.rng, wob)
        ax = (Vector(p1) - Vector(p0)).normalized()
        return self.add(p, mat, uv="grain", axis=tuple(ax))

    def rod(self, p0, p1, r, mat="iron", segs=6, r1=None, nlen=1):
        p = Part().cyl(p0, p1, r, r1, segs=segs, nlen=nlen)
        ax = (Vector(p1) - Vector(p0)).normalized()
        return self.add(p, mat, uv="grain", axis=tuple(ax))

    # ---- finish ---------------------------------------------------------
    def finish(self):
        bm = self.bm
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges[:], dist=1e-5)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        me = bpy.data.meshes.new(self.name)
        bm.to_mesh(me)
        bm.free()
        for s in self.slots:
            me.materials.append(get_material(s))
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        set_weighted_normals(me, self.smooth_deg)
        bake_col(self, me)
        extra = []
        for nm, loc in self.empties:
            e = bpy.data.objects.new(nm, None)
            e.empty_display_size = 0.1
            e.location = loc
            e.parent = ob
            bpy.context.scene.collection.objects.link(e)
            extra.append(e)
        return ob, extra


def set_weighted_normals(me, deg):
    """Area-weighted corner normals, smoothing across faces within `deg`."""
    npoly = len(me.polygons)
    pn = [p.normal.copy() for p in me.polygons]
    pa = [p.area for p in me.polygons]
    vfaces = [[] for _ in me.vertices]
    for p in me.polygons:
        for vi in p.vertices:
            vfaces[vi].append(p.index)
    cos_t = math.cos(math.radians(deg))
    out = [None] * len(me.loops)
    for p in me.polygons:
        n0 = pn[p.index]
        for li, vi in zip(p.loop_indices, p.vertices):
            acc = Vector((0.0, 0.0, 0.0))
            for q in vfaces[vi]:
                if pn[q].dot(n0) >= cos_t:
                    acc += pn[q] * pa[q]
            out[li] = tuple(acc.normalized()) if acc.length > 1e-12 else tuple(n0)
    me.polygons.foreach_set("use_smooth", [True] * npoly)
    me.normals_split_custom_set(out)
    me.update()


def _hemi_dirs(n, seed=7):
    rng = random.Random(seed)
    dirs = []
    k = int(math.sqrt(n))
    for i in range(k):
        for j in range(k):
            u = (i + rng.random()) / k
            w = (j + rng.random()) / k
            r = math.sqrt(u)
            a = TAU * w
            dirs.append((r * math.cos(a), r * math.sin(a), math.sqrt(max(0.0, 1.0 - u))))
    return dirs


def bake_col(piece, me):
    """Write the `Col` corner attribute: ambient occlusion x grime, white = clean."""
    verts = [v.co.copy() for v in me.vertices]
    polys = [tuple(p.vertices) for p in me.polygons]
    bvh = BVHTree.FromPolygons(verts, polys, epsilon=0.0)
    dirs = _hemi_dirs(25)
    dist = piece.ao_dist
    ground = piece.ground
    grime = piece.grime
    streaks = piece.streaks
    strength = 0.9
    cn = me.corner_normals
    mat_names = [m.name for m in me.materials]

    def ao(o, n):
        t = n.orthogonal().normalized()
        b = n.cross(t)
        org = o + n * 0.02
        occ = 0.0
        inside = 0
        for dx, dy, dz in dirs:
            d = t * dx + b * dy + n * dz
            loc, hn, idx, hd = bvh.ray_cast(org, d, dist)
            w = 0.0
            if loc is not None:
                if hn.dot(d) > 0.0:
                    inside += 1
                w = 1.0 - hd / dist
            if ground and d.z < -1e-3 and org.z > 0.0:
                tg = org.z / -d.z
                if tg < dist:
                    w = max(w, (1.0 - tg / dist) * 0.85)
            occ += w
        if inside > len(dirs) * 0.45:
            return 0.5  # buried inside another solid: treat as a contact shadow
        a = (1.0 - occ / len(dirs)) ** 1.6   # some contrast, so creases read once multiplied into albedo
        return max(0.06, 1.0 - strength * (1.0 - a))

    P = piece.period_x
    gmap = piece.grime_map

    def N(q, f, zf, off):
        """Noise at frequency f; repeats every P metres along X when the piece tiles."""
        if P:
            th = q.x / P * TAU
            R = P * f / TAU
            return nz(math.cos(th) * R + off, math.sin(th) * R, q.z * zf + q.y * f)
        return nz(q.x * f, q.y * f, q.z * zf + off)

    def dirt(co, n, matname):
        g = 1.0
        q = gmap(co) if gmap else co
        if grime == "stone":
            g *= 0.36 + 0.64 * smoothstep(-0.25, 2.5, co.z + 0.55 * N(q, 0.9, 0.0, 3.3))
            g *= 1.0 - 0.26 * smoothstep(-0.1, 0.8, N(q, 0.35, 0.5, 0.0))
            for p, tan, hw, length, st in streaks:
                dz = p.z - co.z
                if 0.0 <= dz < length:
                    rel = co - p
                    lat = abs(rel.x * tan.x + rel.y * tan.y)
                    dep = abs(-rel.x * tan.y + rel.y * tan.x)
                    if lat < hw and dep < 0.9:
                        k = (1.0 - dz / length) * smoothstep(hw, hw * 0.35, lat)
                        k *= 0.65 + 0.35 * N(q, 4.0, 0.6, 7.0)
                        g *= 1.0 - min(0.7, st * 2.4) * max(0.0, k)
        elif grime == "wood":
            g *= 0.62 + 0.38 * smoothstep(-0.05, 0.9, co.z)
            g *= 1.0 - 0.18 * smoothstep(-0.1, 0.8, nz(co.x * 1.3, co.y * 1.3, co.z * 1.3))
        return g

    data = [0.0] * (len(me.loops) * 4)
    cache = {}
    for p in me.polygons:
        mname = mat_names[p.material_index] if mat_names else ""
        for li, vi in zip(p.loop_indices, p.vertices):
            n = cn[li].vector
            key = (vi, round(n.x * 6), round(n.y * 6), round(n.z * 6))
            val = cache.get(key)
            if val is None:
                co = verts[vi]
                val = ao(co, n) * dirt(co, n, mname)
                if piece.col_fn:
                    val = piece.col_fn(co, n, val, mname)
                val = max(piece.col_floor.get(mname, 0.0), min(1.0, val))
                cache[key] = val
            data[li * 4:li * 4 + 4] = (val, val, val, 1.0)
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    col.data.foreach_set("color", data)
    me.color_attributes.active_color = col
    try:
        me.color_attributes.render_color_index = 0
    except Exception:
        pass


def export_glb(ob, extra, path, images="NONE"):
    for o in bpy.data.objects:
        o.select_set(False)
    ob.select_set(True)
    for e in extra:
        e.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_apply=True,
        export_normals=True, export_tangents=True, export_materials="EXPORT", export_image_format=images,
        export_vertex_color="ACTIVE", export_all_vertex_colors=False,
        export_active_vertex_color_when_no_material=True, export_animations=False, export_cameras=False,
        export_lights=False, export_extras=False)


def mesh_stats(ob):
    me = ob.data
    xs = [v.co for v in me.vertices]
    lo = [min(c[a] for c in xs) for a in range(3)]
    hi = [max(c[a] for c in xs) for a in range(3)]
    vals = [d.color[0] for d in me.color_attributes["Col"].data]
    return {"tris": len(me.polygons), "lo": lo, "hi": hi, "slots": [m.name for m in me.materials],
            "col_mean": sum(vals) / len(vals)}


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
