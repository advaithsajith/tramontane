"""Make the game-ready prop files listed in props_catalog.py.

  blender -b --factory-startup --python tools/blender/props_process.py -- [--only name,name] [--force]

Reads each source glTF from assets-src/scout (never written to), splits it into
single props, composes plant clumps, puts the origin where the prop meets the
ground, decimates to the catalogue's triangle target and writes
game/assets/props/<name>/<variant>.gltf + .bin. The materials are copied from
the source glTF and point at the unchanged textures in
game/assets/props/<name>/textures/ (put there by tools/prepare_props.py), so
every variant of a prop shares one set of textures.

Also writes game/assets/props/manifest.json: triangles and bounds (Godot axes)
of every file, which the layout builder and the report use.
"""
import hashlib
import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import props_catalog as cat  # noqa: E402

ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
SCOUT = os.path.join(ROOT, "assets-src", "scout")
PROPS = os.path.join(ROOT, "game", "assets", "props")
MANIFEST = os.path.join(PROPS, "manifest.json")


def src_gltf(name):
    return os.path.join(SCOUT, cat.CATALOG[name]["kind"], "polyhaven__" + name, cat.gltf_name(name))


def spec_hash(spec):
    return hashlib.md5(json.dumps(spec, sort_keys=True, default=str).encode()).hexdigest()[:12]


def tri_count(me):
    me.calc_loop_triangles()
    return len(me.loop_triangles)


def verts_np(me):
    a = np.empty(len(me.vertices) * 3, dtype=np.float32)
    me.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def bounds_godot(me):
    v = verts_np(me)
    g = np.stack([v[:, 0], v[:, 2], -v[:, 1]], axis=1)
    return [round(float(x), 4) for x in g.min(axis=0)], [round(float(x), 4) for x in g.max(axis=0)]


def duplicate(ob):
    new = ob.copy()
    new.data = ob.data.copy()
    bpy.context.scene.collection.objects.link(new)
    return new


def select_only(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]


def build_variant(spec, sources):
    """Returns one new object holding the variant mesh, origin at world 0."""
    parts = []
    names = spec["parts"]
    if names == ["*"]:
        names = sorted(sources)
    squash = spec.get("squash_z", 1.0)
    first_origin = None
    for p in names:
        if isinstance(p, str):
            ob = duplicate(sources[p])
            if first_origin is None:
                first_origin = ob.matrix_world.translation.copy()
        else:
            nm, (dx, dy, dz), yaw, sc = p
            ob = duplicate(sources[nm])
            rot = ob.matrix_world.to_3x3().normalized().to_4x4()
            ob.matrix_world = (Matrix.Translation((dx, -dz * squash, dy)) @ Matrix.Rotation(math.radians(yaw), 4, "Z")
                               @ Matrix.Scale(sc, 4) @ rot)
            if first_origin is None:
                first_origin = Vector((0, 0, 0))
        parts.append(ob)
    select_only(parts)
    if len(parts) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = ob.data

    if spec.get("special") == "ladder":
        # the step half of a step ladder, doubled end to end into a long ladder
        v = verts_np(me).astype(np.float64)
        c = v.mean(axis=0)
        w, vec = np.linalg.eigh(np.cov((v - c).T))
        axis = vec[:, np.argmax(w)]
        if axis[2] < 0:
            axis = -axis
        t = (v - c) @ axis
        length = float(t.max() - t.min())
        up = duplicate(ob)
        up.location = Vector(axis * (length - 0.035))
        select_only([ob, up])
        bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        me = ob.data

    target = spec.get("tris")
    n = tri_count(me)
    if target and n > target * 1.08:
        mod = ob.modifiers.new("dec", "DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = target / n
        mod.use_collapse_triangulate = True
        select_only([ob])
        bpy.ops.object.modifier_apply(modifier=mod.name)
        me = ob.data

    v = verts_np(me)
    lo, hi = v.min(axis=0), v.max(axis=0)
    mode = spec.get("origin", "own")
    if mode == "own":
        o = np.array(first_origin)
    elif mode == "keep":
        o = np.zeros(3)
    elif mode == "base":
        o = np.array([(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]])
    elif mode == "center":
        o = (lo + hi) / 2
    elif mode == "foot":
        o = v[v[:, 2] < lo[2] + 0.015].mean(axis=0)
        o[2] = lo[2]
    elif mode == "tip+z":          # Godot +Z is Blender -Y
        o = v[v[:, 1] < lo[1] + 0.006].mean(axis=0)
    else:
        raise ValueError(mode)
    me.transform(Matrix.Translation(Vector(-o)))
    me.update()
    return ob


def patch_materials(out_path, src, spec):
    """Replace the exporter's materials with the source file's own, so the
    textures are referenced in place rather than re-encoded."""
    with open(out_path, encoding="utf-8") as f:
        g = json.load(f)
    by_name = {m["name"]: m for m in src["materials"]}
    tex_map, textures, images = {}, [], []

    def tex(ref):
        i = ref["index"]
        if i not in tex_map:
            st = src["textures"][i]
            img = dict(src["images"][st["source"]])
            images.append(img)
            textures.append({"sampler": 0, "source": len(images) - 1})
            tex_map[i] = len(textures) - 1
        out = dict(ref)
        out["index"] = tex_map[i]
        return out

    mats = []
    for m in g.get("materials", []):
        base = m["name"].split(".")[0]
        sm = by_name.get(m["name"]) or by_name.get(base)
        assert sm, "material %s not in source" % m["name"]
        nm = {"name": base, "doubleSided": sm.get("doubleSided", False)}
        pbr = dict(sm.get("pbrMetallicRoughness", {}))
        for k in ("baseColorTexture", "metallicRoughnessTexture"):
            if k in pbr:
                pbr[k] = tex(pbr[k])
        nm["pbrMetallicRoughness"] = pbr
        for k in ("normalTexture", "occlusionTexture"):
            if k in sm:
                nm[k] = tex(sm[k])
        mats.append(nm)       # alphaMode left out on purpose: the JPEG textures carry no alpha
    if spec.get("diffuse"):
        for m in mats:
            bi = m["pbrMetallicRoughness"]["baseColorTexture"]["index"]
            img = images[textures[bi]["source"]]
            img["uri"] = "textures/" + spec["diffuse"]
            img["name"] = os.path.splitext(spec["diffuse"])[0]
    g["materials"] = mats
    g["textures"] = textures
    g["images"] = images
    g["samplers"] = [{"magFilter": 9729, "minFilter": 9987}]
    g.pop("extensionsUsed", None)
    g.pop("extensionsRequired", None)
    g["asset"]["extras"] = {"source": "Poly Haven (CC0), prepared by tools/blender/props_process.py"}
    with open(out_path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(g, f, separators=(",", ":"))


def process(name, manifest, force):
    entry = cat.CATALOG[name]
    out_dir = os.path.join(PROPS, name)
    os.makedirs(out_dir, exist_ok=True)
    todo = {}
    for vname, spec in entry["variants"].items():
        key = "%s/%s.gltf" % (name, vname)
        h = spec_hash(spec)
        if (force or manifest.get(key, {}).get("spec") != h
                or not os.path.isfile(os.path.join(out_dir, vname + ".gltf"))):
            todo[vname] = (spec, h, key)
    src_path = src_gltf(name)
    if entry.get("as_is"):
        key = "%s/%s" % (name, cat.gltf_name(name))
        if force or key not in manifest:
            todo["__as_is__"] = (None, "as_is", key)
    if not todo:
        return
    with open(src_path, encoding="utf-8") as f:
        src = json.load(f)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src_path, merge_vertices=True)
    sources = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
    for o in sources.values():
        select_only([o])
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    for vname, (spec, h, key) in todo.items():
        if vname == "__as_is__":
            objs = [duplicate(o) for o in sources.values()]
            select_only(objs)
            if len(objs) > 1:
                bpy.ops.object.join()
            ob = bpy.context.view_layer.objects.active
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            lo, hi = bounds_godot(ob.data)
            manifest[key] = {"tris": tri_count(ob.data), "min": lo, "max": hi, "spec": h, "as_is": True}
            bpy.data.objects.remove(ob)
            print("ASIS  %-44s tris=%6d" % (key, manifest[key]["tris"]), flush=True)
            continue
        missing = [p if isinstance(p, str) else p[0] for p in spec["parts"]
                   if (p if isinstance(p, str) else p[0]) not in sources and p != "*"]
        assert not missing, (name, vname, missing, sorted(sources))
        ob = build_variant(spec, sources)
        ob.name = vname
        ob.data.name = vname
        select_only([ob])
        out_path = os.path.join(out_dir, vname + ".gltf")
        bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLTF_SEPARATE", use_selection=True,
                                  export_image_format="NONE", export_materials="EXPORT", export_yup=True,
                                  export_apply=True, export_normals=True, export_tangents=False,
                                  export_texcoords=True, export_animations=False, export_cameras=False,
                                  export_lights=False, export_extras=False)
        patch_materials(out_path, src, spec)
        lo, hi = bounds_godot(ob.data)
        manifest[key] = {"tris": tri_count(ob.data), "min": lo, "max": hi, "spec": h}
        print("MADE  %-44s tris=%6d size=%s" % (key, manifest[key]["tris"],
                                                [round(hi[i] - lo[i], 3) for i in range(3)]), flush=True)
        bpy.data.objects.remove(ob)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    force = "--force" in argv
    manifest = {}
    if os.path.isfile(MANIFEST):
        with open(MANIFEST, encoding="utf-8") as f:
            manifest = json.load(f)
    failed = []
    for name in cat.CATALOG:
        if only and name not in only:
            continue
        try:
            process(name, manifest, force)
        except Exception as e:
            import traceback
            traceback.print_exc()
            failed.append(name)
            print("FAILED", name, repr(e), flush=True)
    # forget files whose catalogue entry is gone
    live = set()
    for name, entry in cat.CATALOG.items():
        for v in entry["variants"]:
            live.add("%s/%s.gltf" % (name, v))
        if entry.get("as_is"):
            live.add("%s/%s" % (name, cat.gltf_name(name)))
    manifest = {k: v for k, v in sorted(manifest.items()) if k in live}
    os.makedirs(PROPS, exist_ok=True)
    with open(MANIFEST, "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, indent=1)
    print("PROCESS DONE files=%d failed=%s" % (len(manifest), failed), flush=True)
    if failed:
        sys.exit(1)


main()
