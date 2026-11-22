"""Evaluasi model ONNX (file yang benar-benar dipakai aplikasi) dan pilih threshold.

    .venv/Scripts/python -I scripts/evaluate_onnx.py --model exports/food_detector.onnx \
        --dataset data/raw/indofood-yolo --pick-threshold-on valid --report-on test \
        --target-precision 0.9 --labels exports/food_detector_labels.json

Threshold dipilih di split validasi: nilai TERKECIL yang presisinya (tebakan
teratas benar di antara foto yang dianggap yakin) >= --target-precision dan,
jika dataset punya foto negatif ("makanan lain", tanpa label), yang porsi
foto negatif-yakinnya <= --max-negative-rate.
Foto di bawah threshold diarahkan aplikasi ke analisis AI (Claude), jadi
threshold tinggi = lebih jarang salah, tapi lebih sering memanggil AI.
Angka akhir dilaporkan di split test yang tidak dipakai untuk memilih,
juga per sumber data (awalan nama file, lihat build_dataset.py) dan per kelas.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import metrics  # noqa: E402
import yolo_data  # noqa: E402
from onnx_runner import OnnxDetector  # noqa: E402

THRESHOLDS = [round(0.30 + 0.05 * i, 2) for i in range(14)]  # 0.30 .. 0.95


def sweep(samples, predictions) -> list[dict]:
    rows = []
    for t in THRESHOLDS:
        r = metrics.image_level(samples, predictions, t)
        rows.append({"threshold": t, "coverage": r["detected_rate"], "precision": r["confident_precision"],
                     "negative_rate": r["negative_confident_rate"] if r["negatives"] else None})
    return rows


def pick(rows: list[dict], target: float, max_negative_rate: float | None = None) -> dict:
    def negatives_ok(r: dict) -> bool:
        return max_negative_rate is None or r["negative_rate"] is None or r["negative_rate"] <= max_negative_rate

    ok = [r for r in rows if r["precision"] >= target and r["coverage"] > 0 and negatives_ok(r)]
    if ok:
        return min(ok, key=lambda r: r["threshold"])
    return max(rows, key=lambda r: (negatives_ok(r), r["precision"], r["coverage"]))


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--model", type=Path, required=True)
    p.add_argument("--dataset", type=Path, required=True)
    p.add_argument("--pick-threshold-on", default="valid")
    p.add_argument("--report-on", default="test")
    p.add_argument("--target-precision", type=float, default=0.9)
    p.add_argument("--max-negative-rate", type=float, default=None,
                   help="Batas porsi foto negatif yang boleh dianggap yakin (mis. 0.1)")
    p.add_argument("--threshold", type=float, default=None,
                   help="Pakai threshold ini (mis. yang sudah dipilih di dataset lain), tanpa memilih ulang")
    p.add_argument("--labels", type=Path, help="Tulis threshold terpilih ke file label ini")
    p.add_argument("--out", type=Path, help="Simpan laporan JSON")
    args = p.parse_args()

    names = yolo_data.read_class_names(args.dataset / "data.yaml")
    detector = OnnxDetector(args.model)
    report: dict = {"model": str(args.model), "class_names": names}

    cache = {}
    for split in dict.fromkeys([args.pick_threshold_on, args.report_on]):
        samples = yolo_data.load_split(args.dataset, split)
        predictions = [detector.detect(s.image, threshold=0.01) for s in samples]
        cache[split] = (samples, predictions)

    samples, predictions = cache[args.pick_threshold_on]
    rows = sweep(samples, predictions)
    if args.threshold is not None:
        chosen = {"threshold": args.threshold}
    else:
        chosen = pick(rows, args.target_precision, args.max_negative_rate)
    report["threshold_sweep"] = {args.pick_threshold_on: rows}
    report["chosen_threshold"] = chosen["threshold"]

    samples, predictions = cache[args.report_on]
    result = metrics.coco_map(samples, predictions, len(names))
    result.update(metrics.image_level(samples, predictions, chosen["threshold"]))
    result["per_class_ap50"] = dict(zip(names, result["per_class_ap50"]))
    matrix = metrics.confusion(samples, predictions, len(names))
    result["confusion_top1"] = matrix.tolist()
    result["per_class_top1"] = metrics.per_class_top1(matrix, names)
    result["by_source"] = metrics.image_level_by_source(samples, predictions, chosen["threshold"])
    report["threshold_sweep"][args.report_on] = sweep(samples, predictions)
    report[args.report_on] = result

    def fmt_neg(value) -> str:
        return "" if value is None else f" negatif_yakin={value:.3f}"

    print(f"threshold sweep ({args.pick_threshold_on}):")
    for r in rows:
        mark = "  <- dipilih" if r["threshold"] == chosen["threshold"] else ""
        print(f"  t={r['threshold']:.2f} coverage={r['coverage']:.3f} precision={r['precision']:.3f}"
              f"{fmt_neg(r['negative_rate'])}{mark}")
    print(f"{args.report_on}: map={result['map']:.3f} map50={result['map50']:.3f} "
          f"top1={result['top1_accuracy']:.3f} coverage={result['detected_rate']:.3f} "
          f"precision={result['confident_precision']:.3f}"
          f"{fmt_neg(result['negative_confident_rate'] if result['negatives'] else None)} "
          f"(threshold {chosen['threshold']})")
    print("AP50 per kelas:", {k: round(v, 3) for k, v in result["per_class_ap50"].items()})
    print("top-1 per kelas:", {k: f"{v['top1']:.2f} ({v['images']})" for k, v in result["per_class_top1"].items()})
    for source, r in result["by_source"].items():
        print(f"  [{source}] foto={r['images']} top1={r['top1_accuracy']:.3f} coverage={r['detected_rate']:.3f} "
              f"precision={r['confident_precision']:.3f} negatif={r['negatives']}"
              f"{fmt_neg(r['negative_confident_rate'] if r['negatives'] else None)}")

    if args.labels:
        labels = json.loads(args.labels.read_text(encoding="utf-8"))
        labels["threshold"] = chosen["threshold"]
        args.labels.write_text(json.dumps(labels, indent=2, ensure_ascii=False), encoding="utf-8")
        print("threshold ditulis ke", args.labels)
    if args.out:
        args.out.write_text(json.dumps(report, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
