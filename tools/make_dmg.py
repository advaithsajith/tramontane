"""Wrap the exported macOS app (build/macos/Tramontane.zip) in a .dmg, from Windows.

    python tools/make_dmg.py

The .dmg is an ISO 9660 image with Rock Ridge names and permissions, which
macOS mounts like any disk image. The app is not signed by Apple or notarized.
"""
import os
import shutil
import sys
import zipfile

import pycdlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ZIP = os.path.join(ROOT, "build", "macos", "Tramontane.zip")
STAGE = os.path.join(ROOT, "build", "macos", "stage")
DMG = os.path.join(ROOT, "build", "macos", "Tramontane-mac.dmg")
README = """Tramontane (early build)

1. Drag Tramontane into Applications.
2. The first time, right-click the app and choose Open, then Open again.
   macOS asks because this build is not signed by Apple.
   If it says the app is damaged, open Terminal and run:
       xattr -cr /Applications/Tramontane.app
3. Controls: WASD move, Shift sprint, Space jump, V view, left mouse strike,
   right mouse guard, G battle arena, Esc menu.
"""


def main():
    if not os.path.exists(ZIP):
        print("missing " + ZIP, file=sys.stderr)
        return 1
    shutil.rmtree(STAGE, ignore_errors=True)
    exec_names = set()
    with zipfile.ZipFile(ZIP) as z:
        for info in z.infolist():
            # Unix mode lives in the top 16 bits; remember which files are executable.
            if (info.external_attr >> 16) & 0o111 and not info.is_dir():
                exec_names.add(info.filename.rstrip("/"))
        z.extractall(STAGE)
    iso = pycdlib.PyCdlib()
    iso.new(interchange_level=4, rock_ridge="1.09", vol_ident="TRAMONTANE")
    counter = iter(range(1, 1000000))
    handles = []

    def add_tree(src, iso_parent, rel):
        for name in sorted(os.listdir(src)):
            p = os.path.join(src, name)
            r = rel + "/" + name if rel else name
            n = next(counter)
            if os.path.isdir(p):
                path = "%s/D%05d" % (iso_parent, n)
                iso.add_directory(path, rr_name=name, file_mode=0o040755)
                add_tree(p, path, r)
            else:
                f = open(p, "rb")
                handles.append(f)
                is_exec = r in exec_names or "/Contents/MacOS/" in "/" + r
                iso.add_fp(f, os.path.getsize(p), "%s/F%05d.;1" % (iso_parent, n), rr_name=name,
                           file_mode=0o100755 if is_exec else 0o100644)

    add_tree(STAGE, "", "")
    import io
    text = io.BytesIO(README.encode())
    iso.add_fp(text, len(README.encode()), "/README.TXT;1", rr_name="Read me first.txt", file_mode=0o100644)
    iso.add_symlink("/APPS.;1", rr_symlink_name="Applications", rr_path="/Applications")
    iso.write(DMG)
    iso.close()
    for f in handles:
        f.close()
    shutil.rmtree(STAGE, ignore_errors=True)
    print("built %s (%.0f MB), %d executable file(s)" % (DMG, os.path.getsize(DMG) / 1e6, len(exec_names)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
