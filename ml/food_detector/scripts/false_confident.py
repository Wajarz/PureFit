"""Ukur tebakan "yakin tapi salah" sebuah model ONNX (sebelum/sesudah).

    .venv/Scripts/python -I scripts/false_confident.py --model ../../assets/models/food_detector.onnx \
        --dataset data/merged --split test --threshold 0.5 --out exports/false_confident_old.json

Foto dikelompokkan menjadi:
    negatif     foto "makanan lain" tanpa label (makanan di luar daftar kelas)
    kelas_baru  semua makanan di foto berasal dari kelas yang TIDAK dikenal model
                (mis. nasi putih/tempe untuk model lama 13 kelas)
    kelas_lama  minimal satu makanan di foto dikenal model

"Salah-yakin" = deteksi teratas >= threshold, tetapi kelasnya tidak ada di
foto (untuk foto negatif: deteksi yakin apa pun). Inilah kasus yang membuat
aplikasi langsung menampilkan makanan yang salah (user harus mengoreksinya).
"Benar-yakin" = deteksi teratas >= threshold dan kelasnya ada di foto.
Foto satu-makanan juga dirangkum per kelas (`kelas/<nama>`).
Jumlah kelas model dibaca dari keluaran `logits`, jadi model lama (13 kelas)
bisa diukur di dataset gabungan (indeks 0-12 sama).

Dengan --labels, aturan aplikasi dari file label itu yang dipakai (threshold per
kelas + aturan hidangan komposit, scripts/app_rules.py); tanpa itu, --threshold
untuk semua kelas.
"""
from __future__ import annotations

import argparse
import collections
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import metrics  # noqa: E402
import yolo_data  # noqa: E402
from app_rules import AppRules  # noqa: E402
from onnx_runner import OnnxDetector, preprocess  # noqa: E402
from postprocess import postprocess  # noqa: E402


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--model", type=Path, required=True)
    p.add_argument("--dataset", type=Path, required=True)
    p.add_argument("--split", default="test")
    p.add_argument("--threshold", type=float, help="Threshold semua kelas (jika tanpa --labels)")
    p.add_argument("--labels", type=Path, help="food_detector_labels.json: threshold per kelas + aturan komposit")
    p.add_argument("--out", type=Path)
    args = p.parse_args()

    names = yolo_data.read_class_names(args.dataset / "data.yaml")
    samples = yolo_data.load_split(args.dataset, args.split)
    detector = OnnxDetector(args.model)
    if args.labels:
        rules = AppRules.from_labels(args.labels)
    elif args.threshold is not None:
        rules = AppRules(args.threshold)
    else:
        raise SystemExit("isi --labels atau --threshold")

    groups: dict[str, dict] = {}
    for sample in samples:
        logits, boxes = detector.raw(preprocess(sample.image))
        known = logits.shape[1]
        dets = postprocess(logits, boxes, threshold=0.01)
        ranked = rules.apply(dets, confident_only=False) or postprocess(logits, boxes, threshold=0.0, top_k=1)
        top = ranked[0]
        shown = rules.apply(dets)  # yang ditampilkan aplikasi; jawabannya = shown[0]
        confident = bool(shown)
        truth = {b.cls for b in sample.boxes}
        if not truth:
            kind = "negatif"
        elif all(cls >= known for cls in truth):
            kind = "kelas_baru"
        else:
            kind = "kelas_lama"
        keys = [kind, f"{kind}/{metrics.source_of(sample)}"]
        if len(truth) == 1:
            keys.append(f"kelas/{names[next(iter(truth))]}")
        for key in keys:
            g = groups.setdefault(key, {"images": 0, "top1": 0, "confident": 0, "right_confident": 0,
                                        "wrong_confident": 0, "wrong_labels": collections.Counter()})
            g["images"] += 1
            g["top1"] += top.label in truth
            if confident:
                g["confident"] += 1
                if shown[0].label in truth:
                    g["right_confident"] += 1
                else:
                    g["wrong_confident"] += 1
                    g["wrong_labels"][names[shown[0].label]] += 1

    report = {"model": str(args.model), "split": args.split, "threshold": rules.threshold,
              "class_thresholds": rules.class_thresholds, "groups": {}}
    for key in sorted(groups):
        g = groups[key]
        n = g["images"]
        row = {
            "images": n,
            "top1": g["top1"] / n,
            "confident_rate": g["confident"] / n,
            "right_confident_rate": g["right_confident"] / n,
            "wrong_confident_rate": g["wrong_confident"] / n,
            "top_wrong_labels": dict(g["wrong_labels"].most_common(5)),
        }
        report["groups"][key] = row
        indent = "    " if "/" in key else ""
        right = "" if key.startswith("negatif") else f" top1={row['top1']:.3f} benar-yakin={row['right_confident_rate']:.3f}"
        print(f"{indent}{key:<28} foto={n:>4} yakin={row['confident_rate']:.3f}{right} "
              f"salah-yakin={row['wrong_confident_rate']:.3f} {row['top_wrong_labels']}")
    if args.out:
        args.out.write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")


if __name__ == "__main__":
    main()
