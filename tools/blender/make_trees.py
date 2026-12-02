"""Build the four Mediterranean trees and their distance LODs.

  blender -b --factory-startup --python tools/blender/make_trees.py [-- --only stone_pine,...]

Output: game/assets/village/trees/<tree>.glb and <tree>_far.glb, origin at the trunk base.
Bark uses the `pine_bark` slot (bound by name in the game). Leaves are alpha-cut cards; their
textures are drawn here procedurally (no downloaded atlas is used) and embedded in the .glb as
materials named leaves_<tree> with alpha mode MASK. `Col` holds a canopy shading gradient.
"""
import json
import math
import os
import random
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402

import common as C  # noqa: E402
from common import TAU, Part, Piece, lerp, nz, smoothstep  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "village", "trees")
BARK = "pine_bark"


# --------------------------------------------------------------------------
# Leaf textures
# --------------------------------------------------------------------------
def leaf_image(kind, n=256):
    rng = random.Random(hash(kind) % 1000 if False else {"stone_pine": 1, "holm_oak": 2, "cypress": 3, "olive": 4}[kind])
    base = {"stone_pine": (0.16, 0.27, 0.10), "holm_oak": (0.10, 0.17, 0.07), "cypress": (0.09, 0.19, 0.09),
            "olive": (0.36, 0.44, 0.32)}[kind]
    img = np.zeros((n, n, 4), dtype=np.float32)
    img[:, :, 0], img[:, :, 1], img[:, :, 2] = base
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)

    def blade(cx, cy, ang, L, Wd, col):
        ca, sa = math.cos(ang), math.sin(ang)
        dx, dy = xx - cx, yy - cy
        u = dx * ca + dy * sa
        v = -dx * sa + dy * ca
        m = ((u / L) ** 2 + (v / Wd) ** 2) < 1.0
        k = rng.uniform(0.75, 1.25)
        for c in range(3):
            img[:, :, c][m] = min(1.0, col[c] * k)
        img[:, :, 3][m] = 1.0

    def twig(x0, y0, x1, y1, wd=1.6):
        L = math.hypot(x1 - x0, y1 - y0) / 2
        blade((x0 + x1) / 2, (y0 + y1) / 2, math.atan2(y1 - y0, x1 - x0), L, wd, (0.2, 0.14, 0.09))

    if kind == "stone_pine":
        for t in range(4):
            x0, y0 = n * 0.5, n * 0.5
            a = TAU * t / 4 + 0.5
            x1, y1 = x0 + math.cos(a) * n * 0.3, y0 + math.sin(a) * n * 0.3
            twig(x0, y0, x1, y1, 2.0)
            for f in (0.35, 0.7, 1.0):
                cx, cy = lerp(x0, x1, f), lerp(y0, y1, f)
                for i in range(24):
                    aa = a + rng.uniform(-1.3, 1.3)
                    L = rng.uniform(22, 38)
                    blade(cx + math.cos(aa) * L, cy + math.sin(aa) * L, aa, L, 1.5, (0.17, 0.30, 0.10))
    elif kind == "cypress":
        for s in range(7):
            x = n * (0.12 + 0.127 * s)
            twig(x, n * 0.05, x + rng.uniform(-8, 8), n * 0.95, 1.5)
            for i in range(46):
                y = n * rng.uniform(0.04, 0.96)
                aa = math.pi / 2 + rng.choice((-1, 1)) * rng.uniform(0.3, 0.9)
                blade(x + math.cos(aa) * 8, y + math.sin(aa) * 8 - 6, aa, rng.uniform(8, 14), rng.uniform(3, 4.5), (0.09, 0.2, 0.09))
    else:
        L0, W0, col = ((15, 8, (0.10, 0.18, 0.07)) if kind == "holm_oak" else (19, 4.5, (0.40, 0.47, 0.35)))
        for t in range(5):
            a = TAU * t / 5 + 0.3
            x0, y0 = n * 0.5, n * 0.5
            x1, y1 = x0 + math.cos(a) * n * 0.42, y0 + math.sin(a) * n * 0.42
            twig(x0, y0, x1, y1)
            for i in range(15 if kind == "holm_oak" else 18):
                f = rng.uniform(0.15, 1.0)
                aa = a + rng.choice((-1, 1)) * rng.uniform(0.5, 1.2)
                L = L0 * rng.uniform(0.8, 1.2)
                c2 = col if rng.random() < 0.75 else (col[0] * 0.6, col[1] * 0.7, col[2] * 0.55)
                blade(lerp(x0, x1, f) + math.cos(aa) * L, lerp(y0, y1, f) + math.sin(aa) * L, aa, L, W0, c2)
    im = bpy.data.images.new("leaves_" + kind, n, n, alpha=True)
    im.pixels.foreach_set(img[::-1].ravel())
    im.filepath_raw = os.path.join(bpy.app.tempdir, "leaves_%s.png" % kind)
    im.file_format = "PNG"
    im.save()
    return im


def leaf_material(kind):
    mat = bpy.data.materials.new("leaves_" + kind)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = leaf_image(kind)
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    bsdf.inputs["Roughness"].default_value = 0.8
    mat.use_backface_culling = False
    return mat


def patch_glb_alpha(path):
    """Force alpha-scissor on the leaf materials (alphaMode MASK, double sided)."""
    with open(path, "rb") as fh:
        data = fh.read()
    jlen = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + jlen].decode("utf-8"))
    for m in doc.get("materials", []):
        if m.get("name", "").startswith("leaves_"):
            m["alphaMode"] = "MASK"
            m["alphaCutoff"] = 0.45
            m["doubleSided"] = True
    js = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    js += b" " * ((4 - len(js) % 4) % 4)
    rest = data[20 + jlen:]
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + len(rest)) + struct.pack("<II", len(js), 0x4E4F534A) + js + rest
    with open(path, "wb") as fh:
        fh.write(out)


# --------------------------------------------------------------------------
# Geometry
# --------------------------------------------------------------------------
class Tree:
    def __init__(self, name, far, seed):
        self.far = far
        self.pc = Piece(name + ("_far" if far else ""), grime="none", ground=False, ao_dist=0.6, seed=seed)
        self.rng = self.pc.rng
        self.wood = Part()
        self.leaf = Part()
        self.uv = {}
        self.kind = name

    def limb(self, pts, segs=8):
        """Tapered tube through (position, radius) points."""
        if self.far:
            segs = 4
            pts = [pts[0], pts[len(pts) // 2], pts[-1]] if len(pts) > 3 else pts
        p = self.wood
        rings = []
        dist = 0.0
        prev = None
        for k, (c, r) in enumerate(pts):
            c = Vector(c)
            ax = (Vector(pts[min(k + 1, len(pts) - 1)][0]) - Vector(pts[max(k - 1, 0)][0])).normalized()
            s = ax.cross(Vector((0.3, 1.0, 0.1))).normalized()
            t = ax.cross(s)
            if prev is not None:
                dist += (c - prev).length
            prev = c
            N = max(1, round(TAU * pts[0][1] * 0.5))
            ring = []
            for i in range(segs + 1):
                a = TAU * i / segs
                rr = r * (1.0 + 0.12 * nz(math.cos(a) * 1.5 + k, math.sin(a) * 1.5, dist))
                v = p.v(c + (s * math.cos(a) + t * math.sin(a)) * rr)
                self.uv[v] = (i / segs * N, dist * 0.5)
                ring.append(v)
            rings.append(ring)
        for a, b in zip(rings[:-1], rings[1:]):
            for i in range(segs):
                p.f([a[i], a[i + 1], b[i + 1], b[i]])
        tip = p.v(Vector(pts[-1][0]))
        self.uv[tip] = (0.5, dist * 0.5 + 0.05)
        for i in range(segs):
            p.f([rings[-1][i], rings[-1][i + 1], tip])

    def card(self, c, right, up, size):
        p = self.leaf
        c, right, up = Vector(c), Vector(right).normalized() * size / 2, Vector(up).normalized() * size / 2
        vs = [p.v(c - right - up), p.v(c + right - up), p.v(c + right + up), p.v(c - right + up)]
        for v, t in zip(vs, ((0, 0), (1, 0), (1, 1), (0, 1))):
            self.uv[v] = t
        p.f(vs)

    def cluster(self, c, n, size, flat=0.0):
        """Three cards: one facing outward along n, two crossed through it."""
        rng = self.rng
        n = Vector(n).normalized()
        if flat:
            n = (n * (1 - flat) + Vector((0, 0, 1)) * flat).normalized()
        a = n.cross(Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))).normalized()
        b = n.cross(a)
        size *= rng.uniform(0.8, 1.25)
        self.card(c, a, b, size)
        self.card(c, a, n, size)
        if not self.far or rng.random() < 0.5:
            self.card(c, b, n, size)

    def finish(self, center, radius):
        pc = self.pc
        fn = lambda f, pts: [self.uv[l.vert] for l in f.loops]   # noqa: E731
        pc.add(self.wood, BARK, uv="custom", fn=fn, keep_normals=True)
        leaf_material(self.kind)
        pc.add(self.leaf, "leaves_" + self.kind, uv="custom", fn=fn, keep_normals=True)
        cen = Vector(center)

        def col(co, n, val, m):
            if m.startswith("leaves_"):
                d = (co - cen)
                t = smoothstep(0.2, 1.05, math.sqrt((d.x / radius[0]) ** 2 + (d.y / radius[0]) ** 2 + (d.z / radius[1]) ** 2))
                return (0.42 + 0.58 * t) * (0.8 + 0.2 * smoothstep(-0.5, 0.6, d.z / radius[1]))
            return val * (0.6 + 0.4 * smoothstep(0.0, 1.0, co.z))

        pc.col_fn = col
        pc.smooth_deg = 80.0
        return pc


def canopy(t, cen, rx, rz, count, size, flat=0.0, upper=-0.35, inner=0.25):
    rng = t.rng
    if t.far:
        count, size = max(10, count // 13), size * 3.0
    cen = Vector(cen)
    for i in range(count):
        while True:
            d = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
            if d.z > upper:
                break
        f = 1.0 if rng.random() > inner else rng.uniform(0.45, 0.9)
        k = 1.0 + 0.16 * nz(d.x * 2.2, d.y * 2.2, d.z * 2.2 + cen.z)
        p = cen + Vector((d.x * rx, d.y * rx, d.z * rz)) * (f * k)
        n = Vector((d.x / rx, d.y / rx, d.z / rz))
        t.cluster(p, n, size, flat)


def make_stone_pine(far):
    t = Tree("stone_pine", far, 11)
    H = 8.6
    path = [((0.9 * (max(0.0, z) / H) ** 1.6 + 0.12 * math.sin(z * 0.9), 0.35 * (z / H), z), lerp(0.36, 0.2, z / H) * (1.25 if z < 0.4 else 1.0))
            for z in (-0.3, 0.3, 1.5, 3.0, 4.5, 6.0, 7.4, H)]
    t.limb(path)
    top = Vector(path[-1][0])
    cen = top + Vector((0.2, 0.0, 2.1))
    for i in range(7):
        a = TAU * i / 7 + 0.4
        tip = cen + Vector((math.cos(a) * 3.3, math.sin(a) * 3.3, -0.5 + 0.3 * math.sin(i * 2.1)))
        st = top - Vector((0, 0, 1.2 + 0.25 * (i % 3)))
        mid = st.lerp(tip, 0.5) + Vector((0, 0, 0.7))
        t.limb([(tuple(st), 0.14), (tuple(mid), 0.09), (tuple(tip), 0.04)], segs=5)
    canopy(t, cen, 4.5, 1.25, 330, 1.55, flat=0.45, upper=-0.15, inner=0.3)
    return t.finish(cen, (4.6, 1.4))


def make_holm_oak(far):
    t = Tree("holm_oak", far, 12)
    t.limb([((0, 0, -0.3), 0.42), ((0.05, 0.0, 0.4), 0.33), ((0.12, 0.05, 1.4), 0.3), ((0.05, 0.1, 2.3), 0.27), ((0.0, 0.1, 3.0), 0.16)])
    cen = Vector((0.1, 0.1, 4.7))
    for i in range(6):
        a = TAU * i / 6 + 0.2
        tip = cen + Vector((math.cos(a) * 2.3, math.sin(a) * 2.3, 0.3 * math.sin(i * 1.7)))
        st = Vector((0.08, 0.08, 1.9 + 0.2 * (i % 3)))
        t.limb([(tuple(st), 0.15), (tuple(st.lerp(tip, 0.5) + Vector((0, 0, 0.5))), 0.1), (tuple(tip), 0.04)], segs=5)
    canopy(t, cen, 3.3, 2.7, 420, 1.35, upper=-0.55, inner=0.3)
    return t.finish(cen, (3.4, 2.8))


def make_cypress(far):
    t = Tree("cypress", far, 13)
    H = 10.5
    t.limb([((0.05 * math.sin(z), 0.03 * z / H, z), lerp(0.26, 0.05, max(0, z) / H)) for z in (-0.3, 0.5, 2.0, 4.0, 6.5, 9.0, H)], segs=6)
    rng = t.rng
    count, size = (360, 1.15) if not far else (30, 2.6)
    for i in range(count):
        z = 0.9 + (H + 0.6 - 0.9) * (rng.random() ** 0.85)
        f = (z - 0.9) / (H - 0.3)
        r = (0.95 * math.sin(math.pi * min(1.0, f) ** 0.62) + 0.12) * (1.0 + 0.12 * nz(z * 0.8, 1.0, 2.0)) * (1.0 if rng.random() > 0.2 else 0.6)
        a = rng.uniform(0, TAU)
        p = Vector((math.cos(a) * r, math.sin(a) * r, z))
        t.cluster(p, Vector((math.cos(a), math.sin(a), 0.9)), size * (0.75 + 0.5 * (1 - f)))
    return t.finish((0, 0, 5.5), (1.15, 5.6))


def make_olive(far):
    t = Tree("olive", far, 14)
    t.limb([((0, 0, -0.3), 0.5), ((0.1, -0.05, 0.25), 0.4), ((-0.12, 0.1, 0.8), 0.34), ((0.15, 0.12, 1.3), 0.3), ((0.05, -0.1, 1.8), 0.27),
            ((0.1, 0.0, 2.2), 0.18)])
    cen = Vector((0.2, 0.0, 3.7))
    for i in range(5):
        a = TAU * i / 5 + 0.9
        tip = cen + Vector((math.cos(a) * 1.7, math.sin(a) * 1.7, 0.3 * math.sin(i * 2.3)))
        st = Vector((0.08, 0.0, 1.6 + 0.12 * i))
        m1 = st.lerp(tip, 0.35) + Vector((0.2 * math.sin(i), 0.2 * math.cos(i), 0.45))
        m2 = st.lerp(tip, 0.7) + Vector((-0.15 * math.sin(i), 0.1, 0.3))
        t.limb([(tuple(st), 0.16), (tuple(m1), 0.12), (tuple(m2), 0.08), (tuple(tip), 0.035)], segs=5)
    canopy(t, cen, 2.5, 1.6, 300, 1.0, upper=-0.5, inner=0.35)
    return t.finish(cen, (2.6, 1.7))


TREES = {"stone_pine": make_stone_pine, "holm_oak": make_holm_oak, "cypress": make_cypress, "olive": make_olive}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    os.makedirs(OUT, exist_ok=True)
    kit_path = os.path.join(ROOT, "game", "assets", "village", "village_kit.json")
    doc = {}
    if os.path.exists(kit_path):
        with open(kit_path) as fh:
            doc = json.load(fh)
    trees = doc.get("trees", {})
    for name, fn in TREES.items():
        if only and name not in only:
            continue
        entry = {}
        for far in (False, True):
            C.clear_scene()
            ob, extra = fn(far).finish()
            st = C.mesh_stats(ob)
            path = os.path.join(OUT, ob.name + ".glb")
            C.export_glb(ob, extra, path, images="AUTO")
            patch_glb_alpha(path)
            key = "far" if far else "full"
            entry[key] = {"file": "trees/" + ob.name + ".glb", "triangles": st["tris"]}
            entry["height"] = round(st["hi"][2], 2)
            entry["canopy_radius"] = round(max(st["hi"][0] - st["lo"][0], st["hi"][1] - st["lo"][1]) / 2, 2)
            print("BUILT %-16s %5d tris  height %.1f" % (ob.name, st["tris"], st["hi"][2]), flush=True)
        entry["material_slots"] = [BARK, "leaves_" + name]
        entry["notes"] = "Origin at the trunk base (trunk continues 0.3 m below). Leaf texture drawn in make_trees.py, embedded, alpha MASK 0.45, double sided."
        trees[name] = entry
    doc["trees"] = trees
    with open(kit_path, "w") as fh:
        json.dump(doc, fh, indent=1)


main()
