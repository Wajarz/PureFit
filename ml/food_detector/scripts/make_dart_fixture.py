"""Buat fixture untuk unit test Dart agar logika Python & Dart dijamin sama.

    .venv/Scripts/python -I scripts/make_dart_fixture.py ../../test/fixtures/food_detector

Menulis:
    postprocess.json   logits/boxes acak + hasil postprocess Python
    preprocess.png     gambar sintetis (gradien + blok warna)
    preprocess.json    statistik tensor Python (resize cv2 seperti training)
"""
from __future__ import annotations

import json
import os
import sys
from pathlib import Path

import numpy as np
from PIL import Image

os.environ.setdefault("NO_ALBUMENTATIONS_UPDATE", "1")
sys.path.insert(0, str(Path(__file__).resolve().parent))
from food_dataset import INPUT_SIZE, build_transform  # noqa: E402
from postprocess import postprocess  # noqa: E402


def postprocess_fixture(out: Path) -> None:
    rng = np.random.default_rng(7)
    queries, classes = 30, 13
    logits = rng.normal(-3.0, 2.0, size=(queries, classes)).astype(np.float32)
    logits[4, 2] = 3.0
    logits[9, 2] = 2.5          # kelas sama, skor lebih rendah
    logits[11, 7] = 1.2
    logits[12, 5] = logits[13, 5] = 0.8  # skor seri: indeks kecil dulu
    boxes = rng.uniform(0.1, 0.9, size=(queries, 4)).astype(np.float32)
    boxes[4] = [0.05, 0.95, 0.3, 0.3]  # keluar batas -> harus dipotong ke 0-1
    cases = []
    for threshold, top_k in ((0.5, 100), (0.2, 5), (0.0, 10)):
        dets = postprocess(logits, boxes, threshold=threshold, top_k=top_k)
        cases.append({
            "threshold": threshold, "top_k": top_k,
            "expected": [d.__dict__ for d in dets],
        })
    data = {
        "num_queries": queries, "num_classes": classes,
        "logits": [float(v) for v in logits.reshape(-1)],
        "boxes": [float(v) for v in boxes.reshape(-1)],
        "cases": cases,
    }
    (out / "postprocess.json").write_text(json.dumps(data), encoding="utf-8")


def preprocess_fixture(out: Path) -> None:
    h, w = 150, 200
    y, x = np.mgrid[0:h, 0:w]
    image = np.zeros((h, w, 3), dtype=np.uint8)
    image[..., 0] = (x * 255 / (w - 1)).astype(np.uint8)        # merah: kiri->kanan
    image[..., 1] = (y * 255 / (h - 1)).astype(np.uint8)        # hijau: atas->bawah
    image[..., 2] = 40
    image[20:60, 30:90] = [250, 200, 20]                        # blok kuning
    image[90:140, 120:190] = [10, 30, 220]                      # blok biru
    path = out / "preprocess.png"
    Image.fromarray(image).save(path)

    resized = build_transform(train=False)(image=image, bboxes=[], class_labels=[])["image"]
    tensor = resized.transpose(2, 0, 1).astype(np.float64) / 255.0  # (3, 640, 640)
    points = [(px, py) for py in range(8, INPUT_SIZE, 79) for px in range(8, INPUT_SIZE, 79)]
    data = {
        "size": INPUT_SIZE,
        "channel_means": [float(tensor[c].mean()) for c in range(3)],
        "samples": [
            {"x": px, "y": py, "rgb": [float(tensor[c, py, px]) for c in range(3)]}
            for px, py in points
        ],
    }
    (out / "preprocess.json").write_text(json.dumps(data, indent=1), encoding="utf-8")


def main() -> None:
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    postprocess_fixture(out)
    preprocess_fixture(out)
    print("fixture ditulis ke", out.resolve())


if __name__ == "__main__":
    main()
