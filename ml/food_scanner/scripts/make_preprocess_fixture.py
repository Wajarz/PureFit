"""Buat fixture uji pra-proses Dart (scan_image.dart) dari export_model.preprocess -> test/fixtures/food_scanner/preprocess/.

Tiap kasus: file input (JPEG/PNG), <nama>.bin (float32 little-endian, NCHW 1x3x32x32) dan cases.json.

Jalankan dari root repo:
    <venv>/Scripts/python.exe -I -X utf8 ml/food_scanner/scripts/make_preprocess_fixture.py
"""

import json
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))  # -I: folder skrip tidak otomatis ada di sys.path
import export_model  # noqa: E402

ROOT = HERE.parents[2]
OUT = ROOT / "test" / "fixtures" / "food_scanner" / "preprocess"
OUT.mkdir(parents=True, exist_ok=True)
SIZE = 32

photo = Image.open(ROOT / "assets" / "images" / "food" / "nasi_campur.webp").convert("RGB")
crop = photo.crop((240, 140, 440, 290))  # 200x150, tidak persegi

exif6 = Image.Exif()
exif6[0x0112] = 6  # putar 90 derajat searah jarum jam saat ditampilkan

inputs = {
    "jpeg": ("jpg", lambda p: crop.save(p, quality=90)),
    "jpeg_exif6": ("jpg", lambda p: crop.save(p, quality=90, exif=exif6.tobytes())),
    "png_rgb": ("png", lambda p: crop.save(p)),
    "jpeg_gray": ("jpg", lambda p: crop.convert("L").save(p, quality=90)),
}
meta = []
for name, (ext, save) in inputs.items():
    path = OUT / f"{name}.{ext}"
    save(path)
    x, w, h = export_model.preprocess(path, SIZE)
    (OUT / f"{name}.bin").write_bytes(x.astype("<f4").tobytes())
    meta.append({"name": name, "input": path.name, "w": w, "h": h})
(OUT / "cases.json").write_text(json.dumps(meta, indent=1), encoding="utf8")
