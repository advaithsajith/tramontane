"""Tests for fetch_assets.py. Uses the real Poly Haven API with a small 1k asset.

Run: python -m unittest tools/test_fetch_assets.py   (from tramontane/)
"""
import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fetch_assets  # noqa: E402


class FetchAssetsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = self.tmp.name
        self.src = os.path.join(t, "src")
        self.tex = os.path.join(t, "tex")
        self.credits = os.path.join(t, "CREDITS.md")
        with open(self.credits, "w", encoding="utf-8") as f:
            f.write("# credits\n")
        self.manifest = os.path.join(t, "assets.json")

    def tearDown(self):
        self.tmp.cleanup()

    def write_manifest(self, entries):
        with open(self.manifest, "w", encoding="utf-8") as f:
            json.dump(entries, f)

    def run_fetch(self):
        return fetch_assets.fetch(self.manifest, self.src, self.tex, self.credits)

    def credit_lines(self):
        with open(self.credits, encoding="utf-8") as f:
            return [ln for ln in f.read().splitlines() if ln.startswith("- ")]

    def test_good_asset_gives_three_maps_and_one_credit(self):
        self.write_manifest([{"id": "brown_mud_dry", "source": "polyhaven", "res": "1k", "use": "test"}])
        self.assertEqual(self.run_fetch(), [])
        for name in ("albedo.jpg", "normal.jpg", "orm.jpg"):
            p = os.path.join(self.tex, "brown_mud_dry", name)
            self.assertTrue(os.path.getsize(p) > 10000, name)
        for name in ("albedo.jpg", "normal.jpg", "orm.jpg"):
            with open(os.path.join(self.tex, "brown_mud_dry", name + ".import"), encoding="utf-8") as f:
                side = f.read()
            self.assertIn("compress/mode=2", side, name + " is VRAM-compressed")
            self.assertIn("mipmaps/generate=true", side, name + " has mipmaps")
            self.assertEqual("compress/normal_map=1" in side, name == "normal.jpg", name)
        lines = self.credit_lines()
        self.assertEqual(len(lines), 1)
        self.assertIn("https://polyhaven.com/a/brown_mud_dry", lines[0])
        self.assertIn("CC0", lines[0])

    def test_running_twice_does_not_duplicate_the_credit(self):
        self.write_manifest([{"id": "brown_mud_dry", "source": "polyhaven", "res": "1k", "use": "test"}])
        self.run_fetch()
        self.assertEqual(self.run_fetch(), [])
        self.assertEqual(len(self.credit_lines()), 1)

    def test_bad_id_is_reported_and_leaves_credits_unchanged(self):
        self.write_manifest([{"id": "no_such_texture_xyz", "source": "polyhaven", "res": "1k", "use": "test"}])
        failed = self.run_fetch()
        self.assertEqual(failed, ["no_such_texture_xyz"])
        self.assertEqual(self.credit_lines(), [])
        self.assertFalse(os.path.exists(os.path.join(self.tex, "no_such_texture_xyz")))

    def test_main_exits_nonzero_on_failure(self):
        self.write_manifest([{"id": "no_such_texture_xyz", "source": "polyhaven", "res": "1k", "use": "test"}])
        code = fetch_assets.main(["--manifest", self.manifest, "--src", self.src,
                                  "--tex", self.tex, "--credits", self.credits])
        self.assertNotEqual(code, 0)


if __name__ == "__main__":
    unittest.main()
