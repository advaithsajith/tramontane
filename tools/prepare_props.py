"""Bring the scouted props the courtyard uses into the game.

    python tools/prepare_props.py [--only name,name] [--force] [--no-blender]

For every prop in tools/blender/props_catalog.py:
  1. copies its textures, unchanged, from assets-src/scout/<kind>/polyhaven__<name>/textures
     to game/assets/props/<name>/textures; props used exactly as scanned also
     get their .gltf and .bin copied unchanged;
  2. writes the one derived texture (the trestle table's paint shifted to wood);
  3. writes a Godot .import sidecar beside every texture (VRAM-compressed, mipmaps);
  4. appends the prop's credit line, taken from assets-src/scout/REPORT.md, to
     CREDITS.md unless it is already there;
  5. runs Blender once (tools/blender/props_process.py) to write the split and
     decimated game files game/assets/props/<name>/<variant>.gltf.

Safe to run again: nothing is copied, credited or rebuilt twice. assets-src is
only read. The Blender step is skipped when every variant is already up to date.
"""
import argparse
import filecmp
import json
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
import fetch_assets  # noqa: E402
import props_catalog as cat  # noqa: E402

SCOUT = os.path.join(ROOT, "assets-src", "scout")
PROPS = os.path.join(ROOT, "game", "assets", "props")
CREDITS = os.path.join(ROOT, "CREDITS.md")
REPORT = os.path.join(SCOUT, "REPORT.md")
BLENDER = os.environ.get("BLENDER", r"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe")


def copy_if_changed(src, dst):
    if os.path.isfile(dst) and filecmp.cmp(src, dst, shallow=False):
        return False
    shutil.copyfile(src, dst)
    return True


def copy_prop(name):
    entry = cat.CATALOG[name]
    src_dir = os.path.join(SCOUT, entry["kind"], "polyhaven__" + name)
    if not os.path.isdir(src_dir):
        raise FileNotFoundError(src_dir)
    out_dir = os.path.join(PROPS, name)
    os.makedirs(os.path.join(out_dir, "textures"), exist_ok=True)
    n = 0
    for f in sorted(os.listdir(os.path.join(src_dir, "textures"))):
        if f.lower().endswith((".jpg", ".jpeg", ".png")):
            n += copy_if_changed(os.path.join(src_dir, "textures", f), os.path.join(out_dir, "textures", f))
    if entry.get("as_is"):
        gltf = cat.gltf_name(name)
        with open(os.path.join(src_dir, gltf), encoding="utf-8") as fh:
            buffers = [b["uri"] for b in json.load(fh).get("buffers", [])]
        for f in [gltf] + buffers:
            n += copy_if_changed(os.path.join(src_dir, f), os.path.join(out_dir, f))
    return n


def recolour(prop, src_name, dst_name):
    """Blue paint -> brown wood stain, keeping the worn wood showing through."""
    src = os.path.join(PROPS, prop, "textures", src_name)
    dst = os.path.join(PROPS, prop, "textures", dst_name)
    if os.path.isfile(dst) and os.path.getmtime(dst) >= os.path.getmtime(src):
        return 0
    from PIL import Image
    h, s, v = Image.open(src).convert("HSV").split()
    cool = h.point(lambda x: 255 if 95 <= x <= 200 else 0)          # the blue paint
    h2 = Image.composite(Image.new("L", h.size, 20), h, cool)       # hue of oak
    s2 = Image.composite(s.point(lambda x: min(255, int(x * 0.85 + 40))), s, cool)
    v2 = Image.composite(v.point(lambda x: int(x * 0.62)), v, cool)
    Image.merge("HSV", (h2, s2, v2)).convert("RGB").save(dst, quality=92)
    return 1


def sidecars(name):
    tdir = os.path.join(PROPS, name, "textures")
    for f in sorted(os.listdir(tdir)):
        if f.lower().endswith((".jpg", ".jpeg", ".png")):
            fetch_assets.write_import_sidecar(os.path.join(tdir, f), "_nor" in f)


def credit_lines():
    """{asset id: ready-made line} from the scout report."""
    out = {}
    with open(REPORT, encoding="utf-8") as fh:
        text = fh.read()
    section = text.split("## Credit lines", 1)[1].split("\n## ", 1)[0]
    for ln in section.splitlines():
        if ln.startswith("- ") and "polyhaven.com/a/" in ln:
            out[ln.split("polyhaven.com/a/", 1)[1].split(" ", 1)[0]] = ln.strip()
    return out


def clean_stale(only):
    """Remove variant files whose catalogue entry no longer exists."""
    for name, entry in cat.CATALOG.items():
        if only and name not in only:
            continue
        keep = set(entry["variants"])
        if entry.get("as_is"):
            keep.add(os.path.splitext(cat.gltf_name(name))[0])
            keep.add(name)      # Poly Haven names the buffer <name>.bin
        d = os.path.join(PROPS, name)
        for f in os.listdir(d):
            stem = f.split(".")[0]
            if os.path.isfile(os.path.join(d, f)) and f.split(".", 1)[1].split(".")[0] in ("gltf", "bin") and stem not in keep:
                os.remove(os.path.join(d, f))
                print("removed stale", os.path.join(name, f))


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    ap.add_argument("--force", action="store_true", help="rebuild every variant")
    ap.add_argument("--no-blender", action="store_true")
    a = ap.parse_args(argv)
    only = [x for x in a.only.split(",") if x] or None
    lines = credit_lines()
    copied = 0
    for name in cat.CATALOG:
        if only and name not in only:
            continue
        copied += copy_prop(name)
    for prop, src_name, dst_name in cat.RECOLOUR:
        if not only or prop in only:
            copied += recolour(prop, src_name, dst_name)
    for name in cat.CATALOG:
        if only and name not in only:
            continue
        sidecars(name)
        if name not in lines:
            print("no credit line in the scout report for " + name, file=sys.stderr)
            return 1
        fetch_assets._add_credit(CREDITS, lines[name], "/a/%s " % name)
    print("copied %d files, %d props" % (copied, len(only or cat.CATALOG)))
    if a.no_blender:
        return 0
    cmd = [BLENDER, "-b", "--factory-startup", "--python",
           os.path.join(ROOT, "tools", "blender", "props_process.py"), "--"]
    if only:
        cmd += ["--only", ",".join(only)]
    if a.force:
        cmd.append("--force")
    proc = subprocess.run(cmd, capture_output=True, text=True, errors="replace")
    for ln in proc.stdout.splitlines():
        if ln.startswith(("MADE", "ASIS", "FAILED", "PROCESS", "Traceback", "  File", "AssertionError")) or "Error" in ln:
            print(ln)
    if proc.returncode != 0 or "PROCESS DONE" not in proc.stdout:
        print(proc.stdout[-3000:], file=sys.stderr)
        print(proc.stderr[-3000:], file=sys.stderr)
        print("Blender step failed", file=sys.stderr)
        return 1
    clean_stale(only)
    return 0


if __name__ == "__main__":
    sys.exit(main())
