"""Evaluasi model ONNX (file yang benar-benar dipakai aplikasi) dan pilih threshold.

    .venv/Scripts/python -I scripts/evaluate_onnx.py --model exports/food_detector.int8.onnx \
        --dataset data/merged --max-negative-rate 0.1 --per-class \
        --labels exports/food_detector_labels.json --out exports/eval_report.json

Semua metrik memakai aturan aplikasi (scripts/app_rules.py = interpretDetections di
Dart): satu deteksi per kelas, threshold per kelas, dan komponen (nasi/telur/tahu/
tempe) di dalam hidangan komposit yang yakin tidak dihitung terpisah.

Threshold dipilih di split validasi:
- global: nilai TERKECIL yang presisinya (tebakan teratas benar di antara foto yang
  dianggap yakin) >= --target-precision dan, jika ada foto negatif ("makanan lain",
  tanpa label), porsi foto negatif-yakinnya <= --max-negative-rate.
- --per-group: dua threshold, satu untuk hidangan dan satu untuk komponen
  (nasi putih/telur/tahu/tempe; `component` di class_map.json), dipilih bersama:
  pasangan dengan coverage valid tertinggi yang presisinya >= --target-precision dan
  porsi negatif-yakinnya <= --max-negative-rate. (Threshold per kelas yang dipilih
  kelas demi kelas terbukti overfit: sampel valid per kelas terlalu kecil.)
  Ditulis sebagai threshold global = hidangan, threshold per kelas = komponen.
Foto di bawah threshold ditampilkan aplikasi sebagai "belum dikenali" (user memilih dari
database makanan), jadi threshold tinggi = lebih jarang salah, tapi lebih sering user
harus mencari sendiri. Angka akhir dilaporkan
di split test yang tidak dipakai untuk memilih, juga per sumber data (awalan nama
file, lihat build_dataset.py) dan per kelas.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import metrics  # noqa: E402
import yolo_data  # noqa: E402
from app_rules import AppRules  # noqa: E402
from onnx_runner import OnnxDetector  # noqa: E402
from postprocess import best_per_label  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
THRESHOLDS = [round(0.30 + 0.05 * i, 2) for i in range(14)]  # 0.30 .. 0.95
PRECISION_STEPS = [0.90, 0.92, 0.94, 0.96, 0.98]


def sweep(samples, predictions, rules: AppRules) -> list[dict]:
    rows = []
    for t in THRESHOLDS:
        r = metrics.image_level(samples, predictions, rules.with_thresholds(t))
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


def group_search(samples, predictions, rules: AppRules, num_classes: int, target: float,
                 max_negative_rate: float | None) -> tuple[AppRules, list[dict]]:
    """Cari (threshold hidangan, threshold komponen) dengan coverage valid tertinggi."""
    predictions = [best_per_label(d) for d in predictions]  # sama hasilnya, jauh lebih cepat
    rows = []
    for t_dish in THRESHOLDS:
        for t_part in THRESHOLDS:
            trial = rules.with_thresholds(t_dish, {c: t_part for c in rules.component})
            rows.append({"dish": t_dish, "component": t_part, **summary(samples, predictions, trial)})
    feasible = [r for r in rows if r["precision"] >= target and r["coverage"] > 0
                and (max_negative_rate is None or r["negative_rate"] is None
                     or r["negative_rate"] <= max_negative_rate)]
    if not feasible:
        return rules, rows
    best = max(feasible, key=lambda r: (round(r["coverage"], 6), r["precision"], -r["dish"], -r["component"]))
    return rules.with_thresholds(best["dish"], {c: best["component"] for c in rules.component}), rows


def summary(samples, predictions, rules: AppRules) -> dict:
    r = metrics.image_level(samples, predictions, rules)
    return {"coverage": r["detected_rate"], "precision": r["confident_precision"],
            "negative_rate": r["negative_confident_rate"] if r["negatives"] else None, "top1": r["top1_accuracy"]}


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--model", type=Path, required=True)
    p.add_argument("--dataset", type=Path, required=True)
    p.add_argument("--pick-threshold-on", default="valid")
    p.add_argument("--report-on", default="test")
    p.add_argument("--target-precision", type=float, default=0.9)
    p.add_argument("--max-negative-rate", type=float, default=None,
                   help="Batas porsi foto negatif yang boleh dianggap yakin (mis. 0.1)")
    p.add_argument("--per-group", action="store_true",
                   help="Pilih threshold hidangan & komponen bersama (lihat docstring)")
    p.add_argument("--threshold", type=float, default=None,
                   help="Pakai threshold global ini tanpa memilih ulang (tanpa threshold per kelas)")
    p.add_argument("--rules", type=Path,
                   help="Pakai threshold (global + per kelas) dari file label ini tanpa memilih ulang")
    p.add_argument("--class-map", type=Path, default=ROOT / "class_map.json")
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
    num_classes = int(detector.session.get_outputs()[0].shape[-1])

    if args.rules:
        rules = AppRules.from_labels(args.rules)
    else:
        rules = AppRules.from_class_map(_model_names(args, names, num_classes), args.class_map)

    samples, predictions = cache[args.pick_threshold_on]
    rows = sweep(samples, predictions, rules)
    if args.rules:
        chosen = {"threshold": rules.threshold}
    elif args.threshold is not None:
        chosen = {"threshold": args.threshold}
        rules = rules.with_thresholds(args.threshold)
    else:
        chosen = pick(rows, args.target_precision, args.max_negative_rate)
        rules = rules.with_thresholds(chosen["threshold"])
    report["threshold_sweep"] = {args.pick_threshold_on: rows}
    report["chosen_threshold"] = chosen["threshold"]

    if args.per_group and not args.rules:
        rules, grid = group_search(samples, predictions, rules, num_classes, args.target_precision,
                                   args.max_negative_rate)
        report["group_search"] = grid
        report["chosen_threshold"] = rules.threshold
        if not rules.class_thresholds:
            print("PERINGATAN: tidak ada pasangan threshold yang memenuhi syarat; dipakai threshold global")
    report["class_thresholds"] = {(_model_names(args, names, num_classes)[c]): t
                                  for c, t in sorted(rules.class_thresholds.items())}
    report["valid_with_rules"] = summary(samples, predictions, rules)

    samples, predictions = cache[args.report_on]
    ranked = [rules.apply(d, confident_only=False) for d in predictions]
    result = metrics.coco_map(samples, predictions, len(names))
    result.update(metrics.image_level(samples, predictions, rules))
    result["per_class_ap50"] = dict(zip(names, result["per_class_ap50"]))
    matrix = metrics.confusion(samples, ranked, len(names))
    result["confusion_top1"] = matrix.tolist()
    result["per_class_top1"] = metrics.per_class_top1(matrix, names)
    result["by_source"] = metrics.image_level_by_source(samples, predictions, rules)
    report["threshold_sweep"][args.report_on] = sweep(samples, predictions, rules)
    report[args.report_on] = result

    def fmt_neg(value) -> str:
        return "" if value is None else f" negatif_yakin={value:.3f}"

    print(f"threshold sweep global ({args.pick_threshold_on}):")
    for r in rows:
        mark = "  <- dipilih" if r["threshold"] == chosen["threshold"] else ""
        print(f"  t={r['threshold']:.2f} coverage={r['coverage']:.3f} precision={r['precision']:.3f}"
              f"{fmt_neg(r['negative_rate'])}{mark}")
    if rules.class_thresholds:
        print(f"threshold hidangan={rules.threshold} komponen={sorted(set(rules.class_thresholds.values()))}")
    v = report["valid_with_rules"]
    print(f"{args.pick_threshold_on} (aturan akhir): top1={v['top1']:.3f} coverage={v['coverage']:.3f} "
          f"precision={v['precision']:.3f}{fmt_neg(v['negative_rate'])}")
    print(f"{args.report_on}: map={result['map']:.3f} map50={result['map50']:.3f} "
          f"top1={result['top1_accuracy']:.3f} coverage={result['detected_rate']:.3f} "
          f"precision={result['confident_precision']:.3f}"
          f"{fmt_neg(result['negative_confident_rate'] if result['negatives'] else None)} "
          f"(threshold global {rules.threshold}{', + per kelas' if rules.class_thresholds else ''})")
    print("AP50 per kelas:", {k: round(v, 3) for k, v in result["per_class_ap50"].items()})
    print("top-1 per kelas:", {k: f"{v['top1']:.2f} ({v['images']})" for k, v in result["per_class_top1"].items()})
    for source, r in result["by_source"].items():
        print(f"  [{source}] foto={r['images']} top1={r['top1_accuracy']:.3f} coverage={r['detected_rate']:.3f} "
              f"precision={r['confident_precision']:.3f} negatif={r['negatives']}"
              f"{fmt_neg(r['negative_confident_rate'] if r['negatives'] else None)}")

    if args.labels:
        labels = json.loads(args.labels.read_text(encoding="utf-8"))
        labels["threshold"] = rules.threshold
        for cls in labels["classes"]:
            if cls["index"] in rules.class_thresholds:
                cls["threshold"] = rules.class_thresholds[cls["index"]]
            else:
                cls.pop("threshold", None)
        args.labels.write_text(json.dumps(labels, indent=2, ensure_ascii=False), encoding="utf-8")
        print("threshold ditulis ke", args.labels)
    if args.out:
        args.out.write_text(json.dumps(report, indent=2), encoding="utf-8")


def _model_names(args, names: list[str], num_classes: int) -> list[str]:
    """Nama kelas MODEL (bisa lebih banyak dari kelas dataset, mis. indofood 13 vs model 19)."""
    if num_classes == len(names):
        return names
    class_map = json.loads(args.class_map.read_text(encoding="utf-8"))["classes"]
    model_names = list(class_map)
    if len(model_names) != num_classes:
        raise SystemExit(f"jumlah kelas model {num_classes} tidak cocok dengan class_map.json ({len(model_names)})")
    return model_names


if __name__ == "__main__":
    main()
