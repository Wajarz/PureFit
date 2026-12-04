"""Buat fixture uji resize Dart (pil_resize.dart) dari PIL BILINEAR -> test/fixtures/food_scanner/resize/.

Jalankan dari root repo:
    <venv>/Scripts/python.exe -I -X utf8 ml/food_scanner/scripts/make_resize_fixture.py
"""

import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "test" / "fixtures" / "food_scanner" / "resize"
OUT.mkdir(parents=True, exist_ok=True)


def synthetic(w, h, seed):
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:h, 0:w]
    img = np.stack([x * 255 / w, y * 255 / h, (x + y) * 255 / (w + h)], axis=-1)
    img[: h // 2, : w // 3] = 40 + rng.integers(0, 40, (h // 2, w // 3, 3))  # area berisik
    img[h // 3 : h // 3 + 4, :] = 255  # tepi tajam
    img[:, w // 2 : w // 2 + 3] = 0
    img[h // 2 :, w // 2 :] += rng.integers(0, 60, (h - h // 2, w - w // 2, 3)) - 30
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")


photo = Image.open(ROOT / "assets" / "images" / "food" / "nasi_campur.webp").convert("RGB")
cases = [
    ("down_big", synthetic(400, 400, 1), (96, 96)),
    ("down_mild", synthetic(173, 173, 2), (96, 96)),
    ("non_square", synthetic(300, 200, 3), (96, 96)),
    ("upscale", synthetic(50, 70, 4), (96, 96)),
    ("photo_crop", photo.crop((240, 140, 560, 460)), (96, 96)),
]
meta = []
for name, im, size in cases:
    im.save(OUT / f"{name}_in.png")
    im.resize(size, Image.BILINEAR).save(OUT / f"{name}_out.png")
    meta.append({"name": name, "in": list(im.size), "out": list(size)})
(OUT / "cases.json").write_text(json.dumps(meta, indent=1), encoding="utf8")
