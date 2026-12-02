"""Download the CC0 assets listed in tools/assets.json.

    python tools/fetch_assets.py [--only id,id]

Each asset is kept in assets-src/<source>/<id>/ and the maps the game uses are
copied to game/assets/textures/<id>/{albedo,normal,orm}.jpg. One line per new
asset is appended to CREDITS.md. Exits non-zero, naming the asset, if any fail.
"""
import argparse
import hashlib
import json
import os
import shutil
import sys
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UA = {"User-Agent": "asset-fetch/1.0"}

# Poly Haven map name -> file name in the game
POLYHAVEN_MAPS = {"Diffuse": "albedo.jpg", "nor_gl": "normal.jpg", "arm": "orm.jpg"}

IMPORT_TEMPLATE = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/normal_map=%d
mipmaps/generate=true
"""


def write_import_sidecar(image_path, is_normal):
    """Make Godot import the image VRAM-compressed with mipmaps. If Godot has
    already written a sidecar, only the three settings are corrected."""
    side = image_path + ".import"
    want = {"compress/mode": "2", "compress/normal_map": "1" if is_normal else "0",
            "mipmaps/generate": "true"}
    if not os.path.exists(side):
        with open(side, "w", encoding="utf-8", newline="\n") as f:
            f.write(IMPORT_TEMPLATE % (1 if is_normal else 0))
        return
    with open(side, encoding="utf-8") as f:
        lines = f.read().splitlines()
    seen = set()
    for i, ln in enumerate(lines):
        key = ln.split("=", 1)[0]
        if key in want:
            lines[i] = "%s=%s" % (key, want[key])
            seen.add(key)
    for key, val in want.items():
        if key not in seen:
            lines.append("%s=%s" % (key, val))
    with open(side, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


def _get(url):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read()


def _md5(path):
    h = hashlib.md5()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def _fetch_polyhaven(entry, src_root, tex_root):
    """Returns the credit line. Raises on any failure, leaving no game files."""
    aid, res = entry["id"], entry.get("res", "1k")
    files = json.loads(_get("https://api.polyhaven.com/files/" + aid))
    info = json.loads(_get("https://api.polyhaven.com/info/" + aid))
    if not isinstance(files, dict) or "Diffuse" not in files or "name" not in info:
        raise ValueError("not a Poly Haven texture")
    src_dir = os.path.join(src_root, "polyhaven", aid)
    os.makedirs(src_dir, exist_ok=True)
    got = {}
    for map_name, out_name in POLYHAVEN_MAPS.items():
        meta = files[map_name][res]["jpg"]
        dst = os.path.join(src_dir, "%s_%s" % (res, out_name))
        if not (os.path.exists(dst) and _md5(dst) == meta["md5"]):
            with open(dst, "wb") as f:
                f.write(_get(meta["url"]))
            if _md5(dst) != meta["md5"]:
                os.remove(dst)
                raise ValueError("checksum mismatch for " + map_name)
        got[out_name] = dst
    tex_dir = os.path.join(tex_root, aid)
    os.makedirs(tex_dir, exist_ok=True)
    for out_name, srcfile in got.items():
        shutil.copyfile(srcfile, os.path.join(tex_dir, out_name))
    for out_name in got:
        write_import_sidecar(os.path.join(tex_dir, out_name), out_name == "normal.jpg")
    return "- %s (texture, %s) — https://polyhaven.com/a/%s — CC0" % (info["name"], res, aid)


FETCHERS = {"polyhaven": _fetch_polyhaven}


def _add_credit(credits_path, line, key):
    with open(credits_path, encoding="utf-8") as f:
        text = f.read()
    if key in text:
        return
    with open(credits_path, "a", encoding="utf-8", newline="\n") as f:
        f.write(("" if text.endswith("\n") else "\n") + line + "\n")


def fetch(manifest_path, src_root, tex_root, credits_path, only=None):
    """Fetch every manifest entry. Returns the list of ids that failed."""
    with open(manifest_path, encoding="utf-8") as f:
        entries = json.load(f)
    failed = []
    for e in entries:
        if only and e["id"] not in only:
            continue
        try:
            line = FETCHERS[e["source"]](e, src_root, tex_root)
        except (urllib.error.URLError, KeyError, ValueError, OSError) as err:
            print("FAILED %s: %s" % (e["id"], err), file=sys.stderr)
            shutil.rmtree(os.path.join(tex_root, e["id"]), ignore_errors=True)
            failed.append(e["id"])
            continue
        _add_credit(credits_path, line, "/a/%s " % e["id"])
        print("ok %s" % e["id"])
    return failed


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", default=os.path.join(ROOT, "tools", "assets.json"))
    ap.add_argument("--src", default=os.path.join(ROOT, "assets-src"))
    ap.add_argument("--tex", default=os.path.join(ROOT, "game", "assets", "textures"))
    ap.add_argument("--credits", default=os.path.join(ROOT, "CREDITS.md"))
    ap.add_argument("--only", default="")
    a = ap.parse_args(argv)
    only = set(x for x in a.only.split(",") if x) or None
    failed = fetch(a.manifest, a.src, a.tex, a.credits, only)
    if failed:
        print("FAILED: " + ", ".join(failed), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
