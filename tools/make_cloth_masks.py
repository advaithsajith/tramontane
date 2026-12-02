"""Splits the knight's baked cloth colour into a neutral grey cloth texture and
a mask of the heraldic charge, so the game can recolour surcoat and charge.

    python tools/make_cloth_masks.py
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fetch_assets  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "game", "assets", "characters", "knight_knight_cloth_albedo.jpg")
OUT = os.path.join(ROOT, "game", "assets", "characters", "custom")

rgb = np.asarray(Image.open(SRC).convert("RGB")).astype(np.float32) / 255.0
mx, mn = rgb.max(axis=2), rgb.min(axis=2)
sat = (mx - mn) / np.maximum(mx, 1e-4)
# The charge is the pale, unsaturated paint; everything else is dyed cloth.
charge = np.clip((0.3 - sat) / 0.15, 0, 1) * np.clip((mx - 0.5) / 0.15, 0, 1)
mask = Image.fromarray((charge * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))
# Grey cloth keeps the weave, folds and dirt as brightness, lifted so a tint reads true.
dyed = mx * (1 - charge) + charge * np.median(mx[charge < 0.1])
grey = np.clip(dyed / np.percentile(dyed, 90), 0, 1)
Image.fromarray((grey * 255).astype(np.uint8)).convert("RGB").save(os.path.join(OUT, "cloth_grey.jpg"), quality=92)
mask.save(os.path.join(OUT, "charge_mask.png"))
for name in ("cloth_grey.jpg", "charge_mask.png"):
    fetch_assets.write_import_sidecar(os.path.join(OUT, name), False)
print("charge covers %.2f%% of the texture" % (100.0 * float(charge.mean())))
both = Image.new("L", (1024, 512))
both.paste(Image.fromarray((grey * 255).astype(np.uint8)).resize((512, 512)), (0, 0))
both.paste(mask.resize((512, 512)), (512, 0))
both.save(os.path.join(ROOT, "docs", "shots", "cloth_masks.png"))
