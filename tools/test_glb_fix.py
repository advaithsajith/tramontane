"""Tests for glb_fix.py.  Run: python -m unittest tools/test_glb_fix.py"""
import io
import json
import os
import struct
import sys
import tempfile
import unittest

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import glb_fix  # noqa: E402


def jpeg_bytes(with_icc):
    buf = io.BytesIO()
    im = Image.new("RGB", (16, 16), (200, 30, 30))
    im.save(buf, "JPEG", quality=90, icc_profile=(b"fake-profile" * 20) if with_icc else None)
    return buf.getvalue()


def build_glb(images):
    """A minimal glb: a leading 12-byte dummy view, then one view per image."""
    chunks = [b"\x01" * 12]
    views = [{"buffer": 0, "byteOffset": 0, "byteLength": 12}]
    offset = 12
    for data in images:
        views.append({"buffer": 0, "byteOffset": offset, "byteLength": len(data)})
        pad = (-len(data)) % 4
        chunks.append(data + b"\x00" * pad)
        offset += len(data) + pad
    binary = b"".join(chunks)
    doc = {"asset": {"version": "2.0"}, "buffers": [{"byteLength": len(binary)}], "bufferViews": views,
           "images": [{"bufferView": i + 1, "mimeType": "image/jpeg", "name": "img%d" % i} for i in range(len(images))]}
    js = json.dumps(doc).encode()
    js += b" " * ((-len(js)) % 4)
    body = struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(binary), 0x004E4942) + binary
    return struct.pack("<III", 0x46546C67, 2, 12 + len(body)) + body


def markers(data):
    out, k = [], 2
    while k < len(data) - 4 and data[k] == 0xFF:
        m = data[k + 1]
        out.append(m)
        if m == 0xDA:
            break
        k += 2 + struct.unpack(">H", data[k + 2:k + 4])[0]
    return out


class GlbFixTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.path = os.path.join(self.tmp.name, "m.glb")

    def tearDown(self):
        self.tmp.cleanup()

    def test_icc_profiles_are_removed_and_the_file_stays_valid(self):
        with open(self.path, "wb") as f:
            f.write(build_glb([jpeg_bytes(False), jpeg_bytes(True), jpeg_bytes(True)]))
        self.assertEqual(glb_fix.strip_jpeg_icc(self.path), 2)
        doc, binary = glb_fix.read_glb(self.path)
        with open(self.path, "rb") as f:
            raw = f.read()
        self.assertEqual(struct.unpack("<I", raw[8:12])[0], len(raw), "header length matches the file")
        self.assertEqual(doc["buffers"][0]["byteLength"], len(binary))
        self.assertEqual(binary[:12], b"\x01" * 12, "data before the images is untouched")
        for im in doc["images"]:
            bv = doc["bufferViews"][im["bufferView"]]
            self.assertEqual(bv["byteOffset"] % 4, 0)
            data = binary[bv["byteOffset"]:bv["byteOffset"] + bv["byteLength"]]
            self.assertNotIn(0xE2, markers(data))
            pic = Image.open(io.BytesIO(data))
            pic.load()
            self.assertEqual(pic.size, (16, 16))
            self.assertLess(abs(pic.getpixel((8, 8))[0] - 200), 12, "pixels are unchanged")

    def test_a_clean_file_is_left_alone(self):
        original = build_glb([jpeg_bytes(False)])
        with open(self.path, "wb") as f:
            f.write(original)
        self.assertEqual(glb_fix.strip_jpeg_icc(self.path), 0)
        with open(self.path, "rb") as f:
            self.assertEqual(f.read(), original)


if __name__ == "__main__":
    unittest.main()
