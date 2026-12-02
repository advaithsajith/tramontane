"""Textures for the knight: small tileable patterns made with numpy, procedural bake materials built
from them, a Cycles bake into two atlases (M = metal and mail, C = cloth and leather), and the two
final glTF materials (base colour, normal, occlusion-roughness-metallic).
"""
import math
import os

import bpy
import numpy as np

import knight_lib as K

# ------------------------------------------------------------------ numpy helpers (row 0 is v = 0, the bottom)


def fbm(n, beta=2.0, au=1.0, av=1.0, seed=0, lo=0.0):
    """Tileable noise by spectral synthesis, 0..1. au/av stretch it along u or v; lo cuts the lowest frequencies."""
    rng = np.random.default_rng(seed)
    fu = np.fft.fftfreq(n)[None, :] * n * au
    fv = np.fft.fftfreq(n)[:, None] * n * av
    f = np.sqrt(fu * fu + fv * fv)
    f[0, 0] = 1.0
    amp = 1.0 / f ** beta
    amp[f < lo] = 0.0
    amp[0, 0] = 0.0
    spec = amp * np.exp(2j * np.pi * rng.random((n, n)))
    x = np.real(np.fft.ifft2(spec))
    x = (x - x.min()) / (x.max() - x.min())
    return x.astype(np.float32)


def normal_from_height(h, strength):
    """Tangent-space normal map (OpenGL, +v up) from a tileable height field; strength scales the slope."""
    n = h.shape[1]
    du = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * n
    dv = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * h.shape[0]
    nx, ny, nz = -du * strength, -dv * strength, np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5, nz / ln * 0.5 + 0.5], -1).astype(np.float32)


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def to_image(name, arr, colorspace="Non-Color"):
    h, w = arr.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False)
    img.colorspace_settings.name = colorspace
    rgba = np.ones((h, w, 4), np.float32)
    if arr.ndim == 2:
        rgba[..., 0] = rgba[..., 1] = rgba[..., 2] = arr
    else:
        rgba[..., :arr.shape[2]] = arr
    img.pixels.foreach_set(np.clip(rgba, 0, 1).ravel())
    img.pack()
    return img


def tile_set(name, alb, nrm, cav, rough, metal):
    """Three images for one tile: albedo multiplier (1 = the tint), normal, and cavity/roughness/metal."""
    if alb.ndim == 2:
        alb = np.stack([alb] * 3, -1)
    return {"a": to_image(name + "_a", alb), "n": to_image(name + "_n", nrm),
            "o": to_image(name + "_o", np.stack([cav, rough, metal], -1))}


def mail_tile(n=256):
    """Riveted mail as seen flat: rows of overlapping rings, alternate rows leaning the other way.
    The tile is 4 rings wide and 8 rows high (rows are half a ring pitch apart). Kept low in contrast
    and fairly rough so it reads as dark oiled mail at a distance and does not sparkle."""
    u = (np.arange(n) + 0.5) / n * 4.0
    U, Vv = np.meshgrid(u, u)
    H = np.zeros((n, n), np.float32)
    a, b, wr = 0.56, 0.40, 0.125
    for r in range(-2, 10):
        cy = (r + 0.5) * 0.5
        lean = 1.0 if r % 2 == 0 else -1.0
        for i in range(-1, 6):
            cx = i + (0.5 if r % 2 else 0.0)
            dx, dy = U - cx, Vv - cy
            rho = np.sqrt((dx / a) ** 2 + (dy / b) ** 2)
            phi = np.arctan2(dy / b, dx / a)
            rloc = a * b / np.sqrt((b * np.cos(phi)) ** 2 + (a * np.sin(phi)) ** 2 + 1e-9)
            d = np.abs(rho - 1.0) * rloc
            wire = np.sqrt(np.clip(1.0 - (d / wr) ** 2, 0, 1))
            hh = np.where(d < wr, 0.42 + 0.30 * lean * (dy / b) + 0.28 * wire, 0.0)
            H = np.maximum(H, hh.astype(np.float32))
    H = np.clip(H, 0, 1)
    on = sstep(0.02, 0.2, H)
    alb = 0.22 + on * (0.48 + 0.30 * H)
    cav = 0.35 + 0.65 * sstep(0.1, 0.75, H)
    rough = 0.90 - on * (0.24 + 0.12 * H)
    metal = 0.35 + 0.65 * on
    return tile_set("t_mail", alb, normal_from_height(H, 0.24 / 4.0), cav, rough, metal)


def steel_tile(n=512):
    """Hammered, oiled iron: soft planishing marks, brushed streaks, fine pits and a scatter of scratches."""
    rng = np.random.default_rng(7)
    streak = fbm(n, 1.3, au=0.12, av=1.0, seed=3, lo=6)
    blotch = fbm(n, 2.2, seed=4)
    hammer = fbm(n, 2.6, seed=5, lo=3)
    pits = sstep(0.80, 0.93, fbm(n, 1.1, seed=6, lo=24))
    scr = np.zeros((n, n), np.float32)
    for _ in range(170):
        x0, y0 = rng.random(2) * n
        ang = rng.normal(0.5, 0.7)
        ln = rng.uniform(25, 190)
        m = int(ln * 1.5)
        tt = np.linspace(0, ln, m)
        xi = ((x0 + np.cos(ang) * tt + rng.normal(0, 0.3)).astype(int)) % n
        yi = ((y0 + np.sin(ang) * tt).astype(int)) % n
        scr[yi, xi] = np.maximum(scr[yi, xi], rng.uniform(0.35, 1.0) * np.sin(np.pi * tt / ln) ** 0.5)
    scr = 0.5 * scr + 0.25 * (np.roll(scr, 1, 0) + np.roll(scr, -1, 0))
    alb = np.clip(0.74 + 0.14 * (streak - 0.5) + 0.30 * (blotch - 0.5) - 0.30 * pits + 0.22 * scr, 0, 1)
    rough = np.clip(0.36 + 0.26 * (blotch - 0.5) + 0.14 * (streak - 0.5) + 0.4 * pits - 0.14 * scr, 0, 1)
    h = hammer * 1.0 + streak * 0.012 - pits * 0.03 - scr * 0.012
    cav = 1.0 - 0.5 * pits
    return tile_set("t_steel", alb, normal_from_height(h, 0.016), cav, rough, np.ones_like(h))


def weave_tile(n=256, threads=16):
    """Plain weave with uneven hand-spun threads."""
    rng = np.random.default_rng(11)
    u = (np.arange(n) + 0.5) / n * threads
    U, Vv = np.meshgrid(u, u)
    iu, iv = np.floor(U).astype(int), np.floor(Vv).astype(int)
    fu, fv = U - iu, Vv - iv
    over = ((iu + iv) % 2).astype(np.float32)
    tw = 0.8 + 0.4 * rng.random(threads)[iu % threads]
    tf = 0.8 + 0.4 * rng.random(threads)[iv % threads]
    warp = np.sin(np.pi * fu) ** 0.7 * (0.45 + 0.55 * over * np.sin(np.pi * fv)) * tw
    weft = np.sin(np.pi * fv) ** 0.7 * (0.45 + 0.55 * (1 - over) * np.sin(np.pi * fu)) * tf
    H = np.maximum(warp, weft).astype(np.float32)
    H = H / H.max()
    fuzz = fbm(n, 0.8, seed=12, lo=20)
    slub = 0.5 * (rng.random(threads)[iu % threads] + rng.random(threads)[iv % threads])
    alb = np.clip(0.70 + 0.22 * H + 0.10 * (slub - 0.5) + 0.10 * (fuzz - 0.5), 0, 1)
    cav = 0.62 + 0.38 * H
    rough = np.clip(0.95 - 0.08 * H, 0, 1)
    return tile_set("t_weave", alb, normal_from_height(H + 0.15 * fuzz, 0.14 / threads), cav, rough, np.zeros_like(H))


def quilt_tile(n=512, channels=4):
    """Padded gambeson: vertical stuffed channels with stitched seams, on a linen ground."""
    u = (np.arange(n) + 0.5) / n
    U, Vv = np.meshgrid(u, u)
    c = np.abs(np.sin(np.pi * U * channels))
    puff = c ** 0.45
    seam = 1 - sstep(0.0, 0.10, c)
    stitch = seam * (0.5 + 0.5 * np.sin(2 * np.pi * Vv * 32))
    lin = fbm(n, 0.9, au=1.0, av=0.25, seed=21, lo=30) * 0.5 + fbm(n, 0.9, au=0.25, av=1.0, seed=22, lo=30) * 0.5
    wr = fbm(n, 2.0, au=0.5, av=1.0, seed=23, lo=2)
    H = puff + 0.05 * stitch + 0.03 * lin + 0.10 * wr
    alb = np.clip(0.80 + 0.16 * (lin - 0.5) - 0.30 * seam + 0.10 * (wr - 0.5) + 0.06 * puff, 0, 1)
    cav = np.clip(0.45 + 0.55 * puff, 0, 1)
    rough = np.full_like(H, 0.93)
    return tile_set("t_quilt", alb, normal_from_height(H.astype(np.float32), 0.085 / channels), cav, rough, np.zeros_like(H))


def wrap_tile(n=128, turns=6):
    u = (np.arange(n) + 0.5) / n
    U, Vv = np.meshgrid(u, u)
    c = np.abs(np.sin(np.pi * (Vv * turns + U * 1.0)))
    H = (c ** 0.5).astype(np.float32)
    alb = np.clip(0.65 + 0.35 * H, 0, 1)
    return tile_set("t_wrap", alb, normal_from_height(H, 0.5 / turns), 0.5 + 0.5 * H, np.full_like(H, 0.62), np.zeros_like(H))


def load_np(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    bpy.data.images.remove(img)
    return a.reshape(h, w, 4)


def leather_tile(texdir):
    """Tile-sampled from the CC0 Poly Haven brown_leather set already in the project."""
    d = os.path.join(texdir, "brown_leather")
    alb = load_np(os.path.join(d, "albedo.jpg"))[..., :3]
    lum = alb.mean(-1)
    lum = np.clip(lum / lum.mean() * 0.78, 0, 1)
    nrm = load_np(os.path.join(d, "normal.jpg"))[..., :3]
    # strengthen the fine grain a little so it survives the atlas resolution
    xy = (nrm[..., :2] - 0.5) * 2.2
    z = np.sqrt(np.clip(1 - (xy ** 2).sum(-1), 0.05, 1))
    nrm = np.concatenate([xy * 0.5 + 0.5, z[..., None] * 0.5 + 0.5], -1)
    orm = load_np(os.path.join(d, "orm.jpg"))
    crease = fbm(lum.shape[0], 1.6, seed=31, lo=3)
    crease = 1 - sstep(0.0, 0.06, np.abs(crease - 0.5))
    lum = np.clip(lum * (1 - 0.25 * crease[:lum.shape[0], :lum.shape[1]]), 0, 1)
    return tile_set("t_leather", lum, nrm, np.clip(orm[..., 0] * (1 - 0.3 * crease), 0, 1),
                    np.clip(orm[..., 1] * 0.9, 0, 1), np.zeros_like(lum))


def charge_image(n=512):
    """The invented arms: a chevron with a roundel beneath it. Returns an RGBA image (white on clear)."""
    m = n * 2
    x = (np.arange(m) + 0.5) / m
    X, Yv = np.meshgrid(x, x)
    xa = np.abs(X - 0.5)
    slope = 1.05
    centre = 0.80 - slope * xa
    dist = np.abs(Yv - centre) / math.sqrt(1 + slope * slope)
    chev = (dist < 0.075) & (xa < 0.40)
    rnd = (X - 0.5) ** 2 + (Yv - 0.24) ** 2 < 0.115 ** 2
    a = (chev | rnd).astype(np.float32)
    a = a.reshape(n, 2, n, 2).mean((1, 3))
    rgba = np.zeros((n, n, 4), np.float32)
    rgba[..., 0], rgba[..., 1], rgba[..., 2] = 0.80, 0.76, 0.64
    rgba[..., 3] = a
    img = bpy.data.images.new("t_charge", n, n, alpha=True)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(rgba.ravel())
    img.pack()
    return img


# ------------------------------------------------------------------ bake materials

class NT:
    def __init__(self, mat):
        self.nt = mat.node_tree
        self.nt.nodes.clear()

    def n(self, typ, **kw):
        nd = self.nt.nodes.new(typ)
        for k, v in kw.items():
            setattr(nd, k, v)
        return nd

    def set(self, sock, val):
        if isinstance(val, bpy.types.NodeSocket):
            self.nt.links.new(val, sock)
        elif isinstance(val, (tuple, list)) and len(val) == 3 and sock.type == "RGBA":
            sock.default_value = (*val, 1)
        else:
            sock.default_value = val

    def math(self, op, a, b=None, c=None, clamp=False):
        nd = self.n("ShaderNodeMath", operation=op, use_clamp=clamp)
        self.set(nd.inputs[0], a)
        if b is not None:
            self.set(nd.inputs[1], b)
        if c is not None:
            self.set(nd.inputs[2], c)
        return nd.outputs[0]

    def mix(self, fac, a, b, blend="MIX"):
        nd = self.n("ShaderNodeMix", data_type="RGBA", blend_type=blend)
        nd.clamp_result = True
        self.set(nd.inputs[0], fac)
        self.set(nd.inputs[6], a)
        self.set(nd.inputs[7], b)
        return nd.outputs[2]

    def lerpf(self, fac, a, b):
        nd = self.n("ShaderNodeMix", data_type="FLOAT")
        self.set(nd.inputs[0], fac)
        self.set(nd.inputs[2], a)
        self.set(nd.inputs[3], b)
        return nd.outputs[0]

    def sstep(self, a, b, x):
        nd = self.n("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
        self.set(nd.inputs[0], x)
        nd.inputs[1].default_value, nd.inputs[2].default_value = a, b
        nd.inputs[3].default_value, nd.inputs[4].default_value = 0.0, 1.0
        return nd.outputs[0]

    def noise(self, vec, scale, detail=4.0, rough=0.55, stretch=None):
        if stretch:
            mp = self.n("ShaderNodeMapping")
            self.set(mp.inputs[0], vec)
            mp.inputs["Scale"].default_value = stretch
            vec = mp.outputs[0]
        nd = self.n("ShaderNodeTexNoise")
        self.set(nd.inputs["Vector"], vec)
        nd.inputs["Scale"].default_value = scale
        nd.inputs["Detail"].default_value = detail
        nd.inputs["Roughness"].default_value = rough
        return nd.outputs[0]

    def tex(self, img, vec, ext="REPEAT"):
        nd = self.n("ShaderNodeTexImage", image=img, extension=ext, interpolation="Cubic")
        self.set(nd.inputs[0], vec)
        return nd


SPECS = {
    "mail": dict(tint=(0.27, 0.275, 0.29), tile="mail", ts=0.052, nstr=1.0, var=0.16, rust=0.16, rough=0.6, metal=1.0),
    "steel": dict(tint=(0.37, 0.375, 0.385), tile="steel", ts=0.30, nstr=1.0, var=0.18, rust=0.15, rough=0.46, metal=1.0,
                  bump=(11.0, 0.0035, 0.8), holes=True, wear=(0.85, (0.66, 0.67, 0.68))),
    "dark": dict(tint=(0.004, 0.004, 0.004), rough=1.0, metal=0.0, var=0.0),
    "brass": dict(tint=(0.55, 0.38, 0.15), tile="steel", ts=0.12, nstr=0.6, var=0.2, rough=0.45, metal=1.0, rust=0.0,
                  wear=(0.6, (0.80, 0.60, 0.30))),
    "surcoat": dict(tint=(0.33, 0.045, 0.04), tile="weave", ts=0.050, nstr=0.9, var=0.28, var2=(2.3, 0.16), rough=0.9, metal=0.0,
                    bump=(7.0, 0.014, 1.0, (2.2, 2.2, 0.45)), decal=(0.0, 1.245, 0.23, -1.0), dirt=(0.50, 0.33, 0.8),
                    damp=(0.64, 0.42, 0.9), hem=0.354, fade=True, mirrored=True),
    "gambeson": dict(tint=(0.70, 0.63, 0.49), tile="quilt", ts=0.16, nstr=1.0, var=0.2, rough=0.92, metal=0.0, dirt=(0.62, 0.44, 0.5)),
    "glove": dict(tint=(0.21, 0.12, 0.062), tile="leather", ts=0.06, nstr=1.2, var=0.28, rough=0.55, metal=0.0,
                  bump=(70.0, 0.0010, 0.6), wear=(0.5, (0.42, 0.27, 0.15))),
    "leather_thick": dict(tint=(0.17, 0.095, 0.05), tile="leather", ts=0.09, nstr=1.0, var=0.25, rough=0.58, metal=0.0,
                          bump=(30.0, 0.0015, 0.6), wear=(0.5, (0.40, 0.25, 0.14))),
    "leather_boot": dict(tint=(0.12, 0.07, 0.042), tile="leather", ts=0.10, nstr=1.0, var=0.28, rough=0.62, metal=0.0,
                         bump=(16.0, 0.004, 0.8, (1.0, 1.0, 5.0)), dirt=(0.17, 0.0, 0.8), wear=(0.5, (0.30, 0.19, 0.11))),
    "leather_belt": dict(tint=(0.16, 0.085, 0.045), tile="leather", ts=0.06, nstr=1.0, var=0.22, rough=0.52, metal=0.0,
                         stitch_u=0.0128, wear=(0.5, (0.36, 0.22, 0.12))),
    "leather_scab": dict(tint=(0.10, 0.06, 0.04), tile="leather", ts=0.09, nstr=1.0, var=0.2, rough=0.5, metal=0.0, dirt=(0.45, 0.18, 0.4)),
    "grip": dict(tint=(0.13, 0.07, 0.045), tile="wrap", ts=0.022, nstr=1.0, var=0.15, rough=0.62, metal=0.0),
    "shield_face": dict(tint=(0.33, 0.045, 0.04), tile="weave", ts=0.09, nstr=0.25, var=0.2, rough=0.52, metal=0.0,
                        bump=(26.0, 0.0012, 0.5), decal=(0.0, 1.236, 0.40, 1.0), dirt=(1.0, 0.78, 0.35), chips=True),
    "shield_back": dict(tint=(0.30, 0.21, 0.13), tile="leather", ts=0.14, nstr=0.8, var=0.25, rough=0.75, metal=0.0),
}
MUD = (0.105, 0.078, 0.052)
RUST = (0.22, 0.10, 0.05)


def build_bake_material(mat, sp, tiles, charge):
    t = NT(mat)
    geo = t.n("ShaderNodeNewGeometry")
    pos, nrm_g = geo.outputs["Position"], geo.outputs["Normal"]
    sep = t.n("ShaderNodeSeparateXYZ")
    t.set(sep.inputs[0], pos)
    px, py, pz = sep.outputs
    sepn = t.n("ShaderNodeSeparateXYZ")
    t.set(sepn.inputs[0], nrm_g)
    uvm = t.n("ShaderNodeUVMap", uv_map="UVm").outputs[0]

    col = None
    cav, rough, metal = 1.0, sp.get("rough", 0.6), sp.get("metal", 0.0)
    normal = None
    tile_a = None
    if sp.get("tile"):
        ti = tiles[sp["tile"]]
        mp = t.n("ShaderNodeMapping")
        t.set(mp.inputs[0], uvm)
        s = 1.0 / sp["ts"]
        mp.inputs["Scale"].default_value = (s, s, 1)
        ta = t.tex(ti["a"], mp.outputs[0])
        tn = t.tex(ti["n"], mp.outputs[0])
        to = t.tex(ti["o"], mp.outputs[0])
        tile_a = ta.outputs[0]
        col = t.mix(1.0, sp["tint"], tile_a, "MULTIPLY")
        so = t.n("ShaderNodeSeparateColor")
        t.set(so.inputs[0], to.outputs[0])
        cav, rough, metal = so.outputs[0], so.outputs[1], so.outputs[2]
        if sp["tile"] in ("steel",):
            rough = t.math("ADD", rough, sp["rough"] - 0.36, clamp=True)
        nm = t.n("ShaderNodeNormalMap", uv_map="UVm")
        nm.inputs["Strength"].default_value = sp.get("nstr", 1.0)
        t.set(nm.inputs["Color"], tn.outputs[0])
        normal = nm.outputs[0]
    else:
        rgb = t.n("ShaderNodeRGB")
        rgb.outputs[0].default_value = (*sp["tint"], 1)
        col = rgb.outputs[0]

    # broad tonal variation, the same field for colour and roughness
    var = sp.get("var", 0.0)
    big = t.noise(pos, 7.0, 5.0, 0.6)
    if var > 0:
        k = t.math("MULTIPLY_ADD", big, 2 * var, 1 - var)
        gray = t.n("ShaderNodeCombineColor")
        for i in range(3):
            t.set(gray.inputs[i], k)
        col = t.mix(1.0, col, gray.outputs[0], "MULTIPLY")
        rough = t.math("MULTIPLY_ADD", t.math("SUBTRACT", big, 0.5), -0.22, rough, clamp=True)

    if sp.get("fade"):
        # sun-bleached shoulders and chest folds: a little lighter and less saturated high up
        f = t.math("MULTIPLY", t.sstep(1.05, 1.5, pz), 0.10)
        col = t.mix(f, col, (0.50, 0.25, 0.20))

    if sp.get("var2"):
        sc, amp = sp["var2"]
        k2 = t.math("MULTIPLY_ADD", t.noise(pos, sc, 3.0, 0.5), 2 * amp, 1 - amp)
        g2 = t.n("ShaderNodeCombineColor")
        for i in range(3):
            t.set(g2.inputs[i], k2)
        col = t.mix(1.0, col, g2.outputs[0], "MULTIPLY")

    if sp.get("wear"):
        # edges rubbed bright (metal) or pale (leather), broken up so it is not a uniform outline
        ws, wc = sp["wear"]
        edge = t.math("MULTIPLY", t.sstep(0.515, 0.58, geo.outputs["Pointiness"]), ws, clamp=True)
        edge = t.math("MULTIPLY", edge, t.math("MULTIPLY_ADD", t.noise(pos, 60.0, 3.0, 0.6), 1.2, 0.2), clamp=True)
        col = t.mix(edge, col, wc)
        rough = t.lerpf(edge, rough, t.math("MULTIPLY", rough, 0.7))

    if sp.get("rust", 0) > 0:
        r = t.noise(pos, 13.0, 7.0, 0.72)
        rm = t.math("MULTIPLY", t.sstep(0.58, 0.80, r), sp["rust"] * 3.0, clamp=True)
        col = t.mix(rm, col, RUST)
        rough = t.lerpf(rm, rough, 0.85)
        metal = t.lerpf(rm, metal, 0.35)

    height = None
    if sp.get("holes"):
        # breaths: a grid of round holes each side of the helm's face, placed by angle round the helm and height
        ang = t.math("MULTIPLY", t.math("ARCTAN2", t.math("ABSOLUTE", px), t.math("MULTIPLY", t.math("ADD", py, 0.003), -1.0)), 180 / math.pi)
        a = t.math("DIVIDE", t.math("SUBTRACT", ang, 17.0), 7.0)
        bq = t.math("DIVIDE", t.math("SUBTRACT", pz, 1.598), 0.021)
        da = t.math("MULTIPLY", t.math("SUBTRACT", t.math("FRACT", a), 0.5), 0.0165)
        db = t.math("MULTIPLY", t.math("SUBTRACT", t.math("FRACT", bq), 0.5), 0.021)
        dist = t.math("SQRT", t.math("ADD", t.math("MULTIPLY", da, da), t.math("MULTIPLY", db, db)))
        hole = t.sstep(0.0050, 0.0036, dist)
        inside = t.math("MULTIPLY", t.math("MULTIPLY", t.math("GREATER_THAN", a, 0.0), t.math("LESS_THAN", a, 4.0)),
                        t.math("MULTIPLY", t.math("GREATER_THAN", bq, 0.0), t.math("LESS_THAN", bq, 4.0)))
        hole = t.math("MULTIPLY", hole, inside)
        col = t.mix(hole, col, (0.003, 0.003, 0.003))
        rough = t.lerpf(hole, rough, 1.0)
        metal = t.lerpf(hole, metal, 0.0)
        cav = t.lerpf(hole, cav, 0.15)
        height = t.math("MULTIPLY", t.math("MULTIPLY", t.sstep(0.0064, 0.0040, dist), inside), -0.6)

    if sp.get("stitch_u"):
        # a row of stitches along each edge of the wider straps, placed across the strap's metric UV
        su = t.n("ShaderNodeSeparateXYZ")
        t.set(su.inputs[0], uvm)
        du = t.math("ABSOLUTE", t.math("SUBTRACT", t.math("ABSOLUTE", su.outputs[0]), sp["stitch_u"]))
        dash = t.math("LESS_THAN", t.math("FRACT", t.math("DIVIDE", su.outputs[1], 0.0055)), 0.62)
        st = t.math("MULTIPLY", t.sstep(0.0012, 0.0006, du), dash)
        col = t.mix(st, col, (0.50, 0.40, 0.26))
        hs = t.math("MULTIPLY", st, 0.5)
        height = hs if height is None else t.math("ADD", height, hs)

    if sp.get("chips"):
        c = t.noise(pos, 38.0, 6.0, 0.75)
        cm = t.sstep(0.66, 0.72, c)
        col = t.mix(cm, col, (0.42, 0.34, 0.24))
        rough = t.lerpf(cm, rough, 0.85)

    if sp.get("decal"):
        cx, cz, size, sign = sp["decal"]
        cu = t.math("MULTIPLY_ADD", t.math("SUBTRACT", px, cx), 1.0 / size, 0.5)
        cv = t.math("MULTIPLY_ADD", t.math("SUBTRACT", pz, cz), 1.0 / size, 0.5)
        cmb = t.n("ShaderNodeCombineXYZ")
        t.set(cmb.inputs[0], cu)
        t.set(cmb.inputs[1], cv)
        dt = t.tex(charge, cmb.outputs[0], "CLIP")
        facing = t.sstep(0.15, 0.45, t.math("MULTIPLY", sepn.outputs[1], sign))
        am = t.math("MULTIPLY", dt.outputs["Alpha"], facing)
        white = t.mix(1.0, dt.outputs["Color"], tile_a, "MULTIPLY") if tile_a is not None else dt.outputs["Color"]
        if var > 0:
            white = t.mix(1.0, white, gray.outputs[0], "MULTIPLY")
        if sp.get("chips"):
            am = t.math("MULTIPLY", am, t.math("SUBTRACT", 1.0, cm))
        col = t.mix(am, col, white)

    # painted patches placed in rest space, mirrored in x: (cx, cy, cz, rx, ry, rz, colour, strength)
    for cx, cy, cz, rx, ry, rz, scol, k in sp.get("spots", ()):
        dx = t.math("DIVIDE", t.math("SUBTRACT", t.math("ABSOLUTE", px), cx), rx)
        dy = t.math("DIVIDE", t.math("SUBTRACT", py, cy), ry)
        dz = t.math("DIVIDE", t.math("SUBTRACT", pz, cz), rz)
        d2 = t.math("ADD", t.math("ADD", t.math("MULTIPLY", dx, dx), t.math("MULTIPLY", dy, dy)), t.math("MULTIPLY", dz, dz))
        col = t.mix(t.math("MULTIPLY", t.sstep(1.0, 0.25, d2), k), col, scol)
    if sp.get("flecks"):
        sc, th, fc = sp["flecks"]
        col = t.mix(t.sstep(th, th + 0.03, t.noise(pos, sc, 2.0, 0.5)), col, fc)

    if sp.get("damp"):
        z0, z1, k = sp["damp"]
        dmp = t.math("MULTIPLY", t.sstep(z0, z1, pz), t.math("MULTIPLY_ADD", t.noise(pos, 6.0, 4.0, 0.6), 0.9, 0.35), clamp=True)
        dmp = t.math("MULTIPLY", dmp, k, clamp=True)
        col = t.mix(dmp, col, t.mix(1.0, col, (0.45, 0.42, 0.42), "MULTIPLY"))
        rough = t.lerpf(dmp, rough, 0.78)
    if sp.get("hem"):
        hz = sp["hem"]
        band = t.sstep(hz + 0.001, hz - 0.001, pz)            # the turned hem below its stitch line
        col = t.mix(t.math("MULTIPLY", band, 0.22), col, (0.0, 0.0, 0.0))
        dash = t.math("LESS_THAN", t.math("FRACT", t.math("MULTIPLY", t.math("ARCTAN2", px, py), 0.22 / 0.006)), 0.6)
        line = t.sstep(0.0016, 0.0008, t.math("ABSOLUTE", t.math("SUBTRACT", pz, hz + 0.003)))
        col = t.mix(t.math("MULTIPLY", line, dash), col, (0.55, 0.47, 0.36))

    if sp.get("dirt"):
        z0, z1, strength = sp["dirt"]
        dn = t.noise(pos, 11.0, 6.0, 0.7)
        dm = t.math("MULTIPLY", t.sstep(z0, z1, pz), t.math("MULTIPLY_ADD", dn, 1.3, 0.1), clamp=True)
        dm = t.math("MULTIPLY", dm, strength, clamp=True)
        col = t.mix(dm, col, MUD)
        rough = t.lerpf(dm, rough, 0.95)

    if sp.get("bump"):
        b = sp["bump"]
        hn = t.noise(pos, b[0], 5.0, 0.6, stretch=b[3] if len(b) > 3 else None)
        height = hn if height is None else t.math("ADD", height, hn)
        bdist = b[1]
        bstr = b[2]
    else:
        bdist, bstr = 0.002, 0.8
    if height is not None and sp.get("mirrored"):
        # these parts are mirrored halves sharing texels: fade the relief out at the centre line so the two
        # halves meet without a crease
        height = t.math("MULTIPLY", t.math("SUBTRACT", height, 0.5), t.sstep(0.0, 0.04, t.math("ABSOLUTE", px)))
    if height is not None:
        bp = t.n("ShaderNodeBump")
        bp.inputs["Strength"].default_value = bstr
        bp.inputs["Distance"].default_value = bdist
        t.set(bp.inputs["Height"], height)
        if normal is not None:
            t.set(bp.inputs["Normal"], normal)
        normal = bp.outputs[0]

    bsdf = t.n("ShaderNodeBsdfPrincipled")
    t.set(bsdf.inputs["Base Color"], col)
    t.set(bsdf.inputs["Roughness"], rough)
    t.set(bsdf.inputs["Metallic"], metal)
    if normal is not None:
        t.set(bsdf.inputs["Normal"], normal)
    orm = t.n("ShaderNodeCombineColor")
    t.set(orm.inputs[0], cav)
    t.set(orm.inputs[1], rough)
    t.set(orm.inputs[2], metal)
    em = t.n("ShaderNodeEmission")
    out = t.n("ShaderNodeOutputMaterial")
    target = t.n("ShaderNodeTexImage")
    return dict(t=t, col=col, orm=orm.outputs[0], bsdf=bsdf, em=em, out=out, target=target)


# ------------------------------------------------------------------ bake and final materials

def pixels(img):
    w, h = img.size
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(h, w, 4)


def gltf_output_group():
    g = bpy.data.node_groups.get("glTF Material Output")
    if g is None:
        g = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        g.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    return g


def final_material(name, alb, nrm, orm):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = False
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    ta = nt.nodes.new("ShaderNodeTexImage")
    ta.image = alb
    nt.links.new(ta.outputs[0], bsdf.inputs["Base Color"])
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = nrm
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tn.outputs[0], nm.inputs["Color"])
    nt.links.new(nm.outputs[0], bsdf.inputs["Normal"])
    to = nt.nodes.new("ShaderNodeTexImage")
    to.image = orm
    so = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(to.outputs[0], so.inputs[0])
    nt.links.new(so.outputs[1], bsdf.inputs["Roughness"])
    nt.links.new(so.outputs[2], bsdf.inputs["Metallic"])
    gn = nt.nodes.new("ShaderNodeGroup")
    gn.node_tree = gltf_output_group()
    nt.links.new(so.outputs[0], gn.inputs["Occlusion"])
    return m


def bake_and_assign(objs, MATS, SIZE, TEXDIR, log, dump=None):
    scene = bpy.context.scene
    tiles = {"mail": mail_tile(), "steel": steel_tile(), "weave": weave_tile(), "quilt": quilt_tile(),
             "wrap": wrap_tile(), "leather": leather_tile(TEXDIR)}
    charge = charge_image(1024)
    H = {}
    for name in MATS:
        H[name] = build_bake_material(bpy.data.materials[name], SPECS[name], tiles, charge)
    for ob in objs:
        uvl = ob.data.uv_layers
        uvl["UVMap"].active = True
        uvl["UVMap"].active_render = True

    fill = {"col": (0.2, 0.2, 0.2, 1), "orm": (1, 0.6, 0, 1), "nrm": (0.5, 0.5, 1, 1), "ao": (1, 1, 1, 1)}
    baked = {}
    for atlas in K.ATLASES:
        for ps in ("col", "orm", "nrm", "ao"):
            img = bpy.data.images.new("bake_%s_%s" % (atlas, ps), SIZE, SIZE, alpha=False)
            img.colorspace_settings.name = "sRGB" if ps == "col" else "Non-Color"
            img.generated_color = fill[ps]
            px = np.tile(np.array(fill[ps], np.float32), SIZE * SIZE)
            img.pixels.foreach_set(px)
            baked[(atlas, ps)] = img

    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.use_denoising = False
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 6
    if scene.world is None:
        scene.world = bpy.data.worlds.new("bake")
    scene.world.light_settings.distance = 0.30
    scene.render.bake.margin = max(4, SIZE // 256)
    scene.render.bake.use_selected_to_active = False
    scene.render.bake.margin_type = "EXTEND"      # not ADJACENT_FACES: mirrored copies sit outside the image
    scene.render.bake.use_clear = False

    K.shift_nobake(objs, 1.0)
    for ob in bpy.data.objects:
        ob.select_set(False)
    for ob in objs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]

    passes = [("col", "EMIT", 8), ("orm", "EMIT", 8), ("nrm", "NORMAL", 8), ("ao", "AO", 24)]
    import time
    for ps, btype, samples in passes:
        t0 = time.time()
        for name, h in H.items():
            nt = h["t"].nt
            h["target"].image = baked[(MATS[name][0], ps)]
            for nd in nt.nodes:
                nd.select = False
            h["target"].select = True
            nt.nodes.active = h["target"]
            for lk in list(h["out"].inputs[0].links):
                nt.links.remove(lk)
            for lk in list(h["em"].inputs[0].links):
                nt.links.remove(lk)
            if ps in ("col", "orm"):
                nt.links.new(h[ps], h["em"].inputs[0])
                nt.links.new(h["em"].outputs[0], h["out"].inputs[0])
            else:
                nt.links.new(h["bsdf"].outputs[0], h["out"].inputs[0])
        scene.cycles.samples = samples
        bpy.ops.object.bake(type=btype, margin=scene.render.bake.margin, use_clear=False)
        log("baked %s in %.0f s" % (ps, time.time() - t0))
    K.shift_nobake(objs, -1.0)

    finals = {}
    for atlas, mname in (("M", "knight_metal"), ("C", "knight_cloth"), ("L", "knight_leather")):
        col = pixels(baked[(atlas, "col")])
        orm = pixels(baked[(atlas, "orm")])
        nrm = pixels(baked[(atlas, "nrm")])
        ao = pixels(baked[(atlas, "ao")])[..., 0]
        ao = np.clip((ao - 0.08) / 0.92, 0, 1) ** 0.9
        g = (1.0 - ao) ** 1.3 * {"M": 0.8, "C": 0.3, "L": 0.5}[atlas]      # grime gathers where light does not
        col[..., :3] = col[..., :3] * (1 - g[..., None]) + np.array([0.16, 0.12, 0.09], np.float32) * g[..., None]
        col[..., :3] *= (0.78 + 0.22 * ao)[..., None]
        orm[..., 1] = np.clip(orm[..., 1] + 0.4 * g, 0, 1)
        if atlas == "M":
            orm[..., 2] = np.clip(orm[..., 2] * (1 - 0.7 * g), 0, 1)
        orm[..., 0] = np.clip(orm[..., 0] * ao, 0, 1)
        col[..., 3] = orm[..., 3] = nrm[..., 3] = 1.0
        imgs = []
        for suffix, arr, cs in (("albedo", col, "sRGB"), ("normal", nrm, "Non-Color"), ("orm", orm, "Non-Color")):
            img = bpy.data.images.new("%s_%s" % (mname, suffix), SIZE, SIZE, alpha=False)
            img.colorspace_settings.name = cs
            img.pixels.foreach_set(arr.ravel())
            if dump:
                os.makedirs(dump, exist_ok=True)
                img.filepath_raw = os.path.join(dump, img.name + ".png")
                img.file_format = "PNG"
                img.save()
            img.pack()
            imgs.append(img)
        finals[atlas] = final_material(mname, *imgs)

    for ob in objs:
        me = ob.data
        old = [m.name for m in me.materials]
        atl = [MATS[n][0] for n in old]
        order = [a for a in K.ATLASES if a in atl]
        idx = [order.index(a) for a in atl]
        mi = np.empty(len(me.polygons), np.int32)
        me.polygons.foreach_get("material_index", mi)
        mi = np.array(idx, np.int32)[mi]
        me.materials.clear()
        for a in order:
            me.materials.append(finals[a])
        me.polygons.foreach_set("material_index", mi)
        me.uv_layers.remove(me.uv_layers["UVm"])
        me.update()
    for name in MATS:
        bpy.data.materials.remove(bpy.data.materials[name])
    for img in list(bpy.data.images):
        if img.name.startswith(("bake_", "t_")):
            bpy.data.images.remove(img)
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else scene.render.engine
