"""Tampilkan apa yang akan ditunjukkan aplikasi untuk beberapa foto.

    .venv/Scripts/python -I -X utf8 scripts/show_detections.py --model exports/food_detector.int8.onnx \
        --labels exports/food_detector_labels.json FOTO [FOTO ...]

Per foto: makanan yang tampil (aturan aplikasi: threshold per kelas + aturan hidangan
komposit, scripts/app_rules.py) dan 3 kelas teratas mentah dengan skornya.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from app_rules import AppRules  # noqa: E402
from onnx_runner import OnnxDetector  # noqa: E402
from postprocess import best_per_label  # noqa: E402


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--model", type=Path, required=True)
    p.add_argument("--labels", type=Path, required=True)
    p.add_argument("images", type=Path, nargs="+")
    args = p.parse_args()
    labels = json.loads(args.labels.read_text(encoding="utf-8"))
    names = [c["label"] for c in labels["classes"]]
    rules = AppRules.from_labels(args.labels)
    detector = OnnxDetector(args.model)
    for image in args.images:
        dets = detector.detect(image, threshold=0.01)
        shown = rules.apply(dets)
        top3 = best_per_label(dets)[:3]
        shown_text = ", ".join(f"{names[d.label]} {d.score:.2f}" for d in shown) or "belum dikenali (-> cari di database)"
        print(f"{image.name}\n   tampil: {shown_text}\n   top-3 : "
              + ", ".join(f"{names[d.label]} {d.score:.2f}" for d in top3))


if __name__ == "__main__":
    main()
