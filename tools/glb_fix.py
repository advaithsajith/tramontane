"""Fix-ups for exported .glb files.

    python tools/glb_fix.py <file.glb> [...]

strip_jpeg_icc: Godot 4.7's JPEG loader rejects embedded JPEGs that carry an
ICC colour profile (APP2 segment), which Blender writes for colour images.
The material then imports with no base-colour texture and renders white.
This removes the profile segments in place; pixels are untouched.
"""
import json
import struct
import sys

GLB_MAGIC, JSON_CHUNK, BIN_CHUNK = 0x46546C67, 0x4E4F534A, 0x004E4942


def read_glb(path):
    with open(path, "rb") as f:
        raw = f.read()
    magic, _version, _length = struct.unpack("<III", raw[:12])
    if magic != GLB_MAGIC:
        raise ValueError("%s is not a glb file" % path)
    json_len, json_type = struct.unpack("<II", raw[12:20])
    if json_type != JSON_CHUNK:
        raise ValueError("first chunk is not JSON")
    doc = json.loads(raw[20:20 + json_len])
    pos = 20 + json_len
    bin_len, bin_type = struct.unpack("<II", raw[pos:pos + 8])
    if bin_type != BIN_CHUNK:
        raise ValueError("second chunk is not binary")
    return doc, raw[pos + 8:pos + 8 + bin_len]


def write_glb(path, doc, binary):
    binary += b"\x00" * ((-len(binary)) % 4)
    doc["buffers"][0]["byteLength"] = len(binary)
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * ((-len(js)) % 4)
    body = struct.pack("<II", len(js), JSON_CHUNK) + js + struct.pack("<II", len(binary), BIN_CHUNK) + binary
    with open(path, "wb") as f:
        f.write(struct.pack("<III", GLB_MAGIC, 2, 12 + len(body)) + body)


def _without_app2(jpeg):
    """Returns the JPEG with its APP2 (ICC) segments removed, or None if it has none."""
    out = bytearray(jpeg[:2])
    k, found = 2, False
    while k < len(jpeg) - 4 and jpeg[k] == 0xFF:
        marker = jpeg[k + 1]
        if marker == 0xDA:  # start of scan: the rest is image data
            break
        seg_len = 2 + struct.unpack(">H", jpeg[k + 2:k + 4])[0]
        if marker == 0xE2:
            found = True
        else:
            out += jpeg[k:k + seg_len]
        k += seg_len
    if not found:
        return None
    out += jpeg[k:]
    return bytes(out)


def strip_jpeg_icc(path):
    """Removes ICC profiles from embedded JPEGs. Returns how many images changed."""
    doc, binary = read_glb(path)
    views = doc.get("bufferViews", [])
    replacements = {}
    for im in doc.get("images", []):
        if im.get("mimeType") != "image/jpeg" or "bufferView" not in im:
            continue
        bv = views[im["bufferView"]]
        start = bv.get("byteOffset", 0)
        cleaned = _without_app2(binary[start:start + bv["byteLength"]])
        if cleaned is not None:
            replacements[im["bufferView"]] = cleaned
    if not replacements:
        return 0
    # Rebuild the binary chunk view by view, in file order, keeping 4-byte alignment.
    order = sorted(range(len(views)), key=lambda i: views[i].get("byteOffset", 0))
    new_bin = bytearray()
    for i in order:
        bv = views[i]
        start = bv.get("byteOffset", 0)
        data = replacements.get(i, binary[start:start + bv["byteLength"]])
        new_bin += b"\x00" * ((-len(new_bin)) % 4)
        bv["byteOffset"] = len(new_bin)
        bv["byteLength"] = len(data)
        new_bin += data
    write_glb(path, doc, bytes(new_bin))
    return len(replacements)


if __name__ == "__main__":
    for p in sys.argv[1:]:
        print("%s: stripped %d colour profile(s)" % (p, strip_jpeg_icc(p)))
