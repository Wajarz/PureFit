"""Buat bounding box otomatis untuk foto yang hanya punya label folder (klasifikasi).

    .venv/Scripts/python -I -X utf8 scripts/pseudo_label_folders.py \
        --model exports/food_detector.int8.onnx --raw data/raw \
        --out data_sources/idfood_boxes.json

Dataset "Indonesian Food Image" (Mendeley, CC BY 4.0) mengelompokkan foto per
hidangan (folder nasi_goreng, rendang, ...) tanpa bounding box. Kelasnya sudah
pasti dari folder; yang dicari hanya LETAK hidangannya. Untuk tiap foto, model
yang ada dijalankan dan box deteksi kelas folder itu diambil (bukan tebakan
teratas model): kelas tidak pernah diambil dari model, hanya posisinya.

Foto dilewati jika model sama sekali tidak menemukan kelas itu (skor < --min-score),
atau box-nya terlalu kecil. Hasil disimpan ke JSON kecil di data_sources/ supaya
build_dataset.py bisa membangun ulang dataset tanpa model ini.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import yolo_data  # noqa: E402
from onnx_runner import OnnxDetector  # noqa: E402

# Folder dataset -> nama kelas PureFit (indeks sama dengan data/merged/data.yaml).
FOLDER_CLASSES = {
    "nasi_goreng": "Nasi Goreng",
    "rendang": "Rendang",
    "soto": "Soto",
    "rawon": "Rawon",
    "sate": "Sate",
    "gado_gado": "Gado-gado",
}


def iou(a, b) -> float:
    ix = max(0.0, min(a[2], b[2]) - max(a[0], b[0]))
    iy = max(0.0, min(a[3], b[3]) - max(a[1], b[1]))
    inter = ix * iy
    union = (a[2] - a[0]) * (a[3] - a[1]) + (b[2] - b[0]) * (b[3] - b[1]) - inter
    return inter / union if union > 0 else 0.0


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--model", type=Path, required=True)
    p.add_argument("--raw", type=Path, required=True)
    p.add_argument("--classes", type=Path, default=Path(__file__).resolve().parents[1] / "data" / "merged" / "data.yaml")
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--min-score", type=float, default=0.10)
    p.add_argument("--min-area", type=float, default=0.03)
    args = p.parse_args()

    names = yolo_data.read_class_names(args.classes)
    detector = OnnxDetector(args.model)
    boxes: dict[str, list[list[float]]] = {}
    skipped: dict[str, int] = {}
    for folder, cls_name in FOLDER_CLASSES.items():
        cls = names.index(cls_name)
        files = sorted(f for f in (args.raw / "idfood" / folder).iterdir()
                       if f.suffix.lower() in yolo_data.IMAGE_SUFFIXES)
        kept_here = 0
        for path in files:
            try:
                with Image.open(path) as im:
                    im.load()
                dets = detector.detect(path, threshold=0.01)
            except Exception:  # noqa: BLE001 - file rusak dari web scraping
                skipped["rusak"] = skipped.get("rusak", 0) + 1
                continue
            mine = [d for d in dets if d.label == cls]
            if not mine or mine[0].score < args.min_score:
                skipped["kelas_tidak_ditemukan"] = skipped.get("kelas_tidak_ditemukan", 0) + 1
                continue
            top = mine[0].score
            kept: list = []
            for d in mine:
                box = (d.x0, d.y0, d.x1, d.y1)
                area = (d.x1 - d.x0) * (d.y1 - d.y0)
                if d.score < max(args.min_score, 0.5 * top) or area < args.min_area:
                    continue
                if any(iou(box, k[:4]) > 0.5 for k in kept):
                    continue
                kept.append((*box, d.score))
            if not kept:
                skipped["box_terlalu_kecil"] = skipped.get("box_terlalu_kecil", 0) + 1
                continue
            boxes[f"{folder}/{path.name}"] = [
                [round((x0 + x1) / 2, 5), round((y0 + y1) / 2, 5), round(x1 - x0, 5), round(y1 - y0, 5), round(s, 3)]
                for x0, y0, x1, y1, s in kept
            ]
            kept_here += 1
        print(f"{folder}: {kept_here}/{len(files)} foto mendapat box", flush=True)
    report = {
        "_comment": "Box otomatis (cx, cy, w, h, skor) untuk foto 'Indonesian Food Image' per folder; "
                    "kelas dari folder, posisi dari model. Dibuat scripts/pseudo_label_folders.py.",
        "model": args.model.name,
        "min_score": args.min_score,
        "classes": FOLDER_CLASSES,
        "skipped": skipped,
        "boxes": boxes,
    }
    args.out.write_text(json.dumps(report, indent=0), encoding="utf-8")
    print("dilewati:", skipped, "->", args.out)


if __name__ == "__main__":
    main()
