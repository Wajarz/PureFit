"""Evaluasi akurasi model di versi ONNX Runtime lain (mis. 1.28 seperti di HP).

    # venv utama: pra-proses foto valid+test sekali (uint8 640x640) + label
    .venv/Scripts/python -I scripts/eval_on_ort.py dump data/raw/indofood-yolo exports/eval_inputs.npz
    # venv mana pun yang punya numpy + onnxruntime:
    .venv-ort128/Scripts/python -I scripts/eval_on_ort.py eval exports/food_detector.int8.onnx exports/eval_inputs.npz --threshold 0.5

Mencetak top-1 accuracy, coverage, dan presisi per split (metrik yang
menentukan perilaku aplikasi), plus sweep threshold. Foto tanpa label
(negatif, "makanan lain") dihitung terpisah: porsi yang tetap dianggap yakin.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from app_rules import AppRules  # noqa: E402  (hanya numpy)
from postprocess import postprocess  # noqa: E402

SPLITS = ("valid", "test")


def dump(dataset: Path, out: Path) -> None:
    import os

    os.environ.setdefault("NO_ALBUMENTATIONS_UPDATE", "1")
    import yolo_data
    from food_dataset import build_transform, load_rgb

    transform = build_transform(train=False)
    arrays, truths = {}, {}
    for split in SPLITS:
        samples = yolo_data.load_split(dataset, split)
        arrays[split] = np.stack([
            transform(image=load_rgb(s.image), bboxes=[], class_labels=[])["image"] for s in samples
        ])
        truths[split] = [sorted({b.cls for b in s.boxes}) for s in samples]
    np.savez_compressed(out, **{f"img_{k}": v for k, v in arrays.items()},
                        truths=np.array(json.dumps(truths)))
    print("disimpan", out, {k: v.shape for k, v in arrays.items()})


def evaluate(model: str, inputs: Path, threshold: float, labels: Path | None = None) -> None:
    """Dengan --labels: aturan aplikasi (threshold per kelas + komposit) di threshold
    yang dipakai; baris sweep lain memakai satu threshold untuk semua kelas."""
    import onnxruntime as ort

    session = ort.InferenceSession(model, providers=["CPUExecutionProvider"])
    data = np.load(inputs)
    truths = json.loads(str(data["truths"]))
    base = AppRules.from_labels(labels) if labels else AppRules(threshold)
    for split in SPLITS:
        images = data[f"img_{split}"]
        all_dets = []
        for i in range(len(images)):
            pixels = images[i].transpose(2, 0, 1)[None].astype(np.float32) / 255.0
            logits, boxes = session.run(["logits", "pred_boxes"], {"pixel_values": pixels})
            all_dets.append(postprocess(logits[0], boxes[0], threshold=0.01))
        if labels:
            app_row(split, all_dets, truths[split], base)
        tops = []
        for dets in all_dets:
            ranked = base.with_thresholds(1.1).apply(dets, confident_only=False)
            top = ranked[0] if ranked else dets[0]
            tops.append((top.label, top.score))
        positives = [(top, truth) for top, truth in zip(tops, truths[split]) if truth]
        negatives = [top for top, truth in zip(tops, truths[split]) if not truth]
        n = max(len(positives), 1)
        correct = sum(label in set(t) for (label, _), t in positives)
        print(f"ort {ort.__version__} {split}: foto={len(positives)} top1={correct / n:.3f} negatif={len(negatives)}")
        for t in sorted({threshold, 0.4, 0.5, 0.6, 0.7}):
            confident = [(label, truth) for (label, score), truth in positives if score >= t]
            right = sum(label in set(truth) for label, truth in confident)
            neg = sum(score >= t for _, score in negatives)
            neg_text = f" negatif_yakin={neg / len(negatives):.3f}" if negatives else ""
            mark = "  <- dipakai" if t == threshold else ""
            print(f"   t={t:.2f} coverage={len(confident) / n:.3f} "
                  f"precision={right / max(len(confident), 1):.3f}{neg_text}{mark}")


def app_row(split: str, all_dets, truths, rules: AppRules) -> None:
    positives = negatives = right = shown = neg_shown = 0
    for dets, truth in zip(all_dets, truths):
        confident = rules.apply(dets)
        if not truth:
            negatives += 1
            neg_shown += bool(confident)
            continue
        positives += 1
        if confident:
            shown += 1
            right += confident[0].label in set(truth)
    print(f"   aturan aplikasi ({split}): coverage={shown / max(positives, 1):.3f} "
          f"precision={right / max(shown, 1):.3f} negatif_yakin={neg_shown / max(negatives, 1):.3f}")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("mode", choices=["dump", "eval"])
    p.add_argument("a")
    p.add_argument("b")
    p.add_argument("--threshold", type=float, default=0.5)
    p.add_argument("--labels", type=Path, help="food_detector_labels.json (aturan aplikasi)")
    args = p.parse_args()
    if args.mode == "dump":
        dump(Path(args.a), Path(args.b))
    else:
        evaluate(args.a, Path(args.b), args.threshold, args.labels)


if __name__ == "__main__":
    main()
