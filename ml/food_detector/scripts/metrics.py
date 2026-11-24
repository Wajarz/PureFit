"""Metrik evaluasi detektor makanan.

- mAP@50:95 dan mAP@50 (COCO, via pycocotools) untuk kualitas box.
- top1_accuracy: apakah deteksi dengan skor tertinggi di sebuah foto memang
  salah satu makanan di foto itu. Ini yang paling dirasakan pengguna
  ("aplikasi menebak makananku dengan benar?").
- detected_rate: porsi foto yang punya minimal satu deteksi >= threshold
  aplikasi (sisanya diarahkan ke analisis AI lengkap).
- negative_confident_rate: dari foto "makanan lain" (tanpa label sama
  sekali; makanan di luar daftar kelas), berapa yang tetap mendapat deteksi
  yakin. Ini tebakan salah yang paling menyesatkan pengguna.

Tiga metrik pertama hanya dihitung dari foto yang punya label (foto negatif
dihitung terpisah), supaya angkanya tetap sebanding dengan model lama.
"""
from __future__ import annotations

import contextlib
import io
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import yolo_data  # noqa: E402
from app_rules import AppRules  # noqa: E402
from postprocess import Detection  # noqa: E402


def coco_map(
    samples: list[yolo_data.Sample],
    predictions: list[list[Detection]],
    num_classes: int,
) -> dict[str, float]:
    """Hitung mAP dengan koordinat relatif 0-1 diskalakan ke 1000x1000."""
    from pycocotools.coco import COCO
    from pycocotools.cocoeval import COCOeval

    scale = 1000.0
    images, annotations, results = [], [], []
    ann_id = 1
    for image_id, (sample, dets) in enumerate(zip(samples, predictions), start=1):
        images.append({"id": image_id, "width": scale, "height": scale})
        for box in sample.boxes:
            x, y, w, h = yolo_data.yolo_to_coco_xywh(box, int(scale), int(scale))
            annotations.append({
                "id": ann_id, "image_id": image_id, "category_id": box.cls + 1,
                "bbox": [x, y, w, h], "area": w * h, "iscrowd": 0,
            })
            ann_id += 1
        for det in dets:
            results.append({
                "image_id": image_id, "category_id": det.label + 1, "score": det.score,
                "bbox": [det.x0 * scale, det.y0 * scale,
                         (det.x1 - det.x0) * scale, (det.y1 - det.y0) * scale],
            })
    gt = COCO()
    gt.dataset = {
        "images": images,
        "annotations": annotations,
        "categories": [{"id": i + 1} for i in range(num_classes)],
    }
    with contextlib.redirect_stdout(io.StringIO()):
        gt.createIndex()
        if not results:
            return {"map": 0.0, "map50": 0.0, "per_class_ap50": [0.0] * num_classes}
        dt = gt.loadRes(results)
        evaluator = COCOeval(gt, dt, "bbox")
        evaluator.evaluate()
        evaluator.accumulate()
        evaluator.summarize()
    # precision: [T, R, K, A, M]; IoU index 0 = 0.50, area all, maxDets 100.
    precision = evaluator.eval["precision"]
    per_class = []
    for k in range(num_classes):
        p = precision[0, :, k, 0, -1]
        p = p[p > -1]
        per_class.append(float(p.mean()) if p.size else 0.0)
    return {
        "map": float(evaluator.stats[0]),
        "map50": float(evaluator.stats[1]),
        "per_class_ap50": per_class,
    }


def image_level(
    samples: list[yolo_data.Sample],
    predictions: list[list[Detection]],
    app_threshold: float | AppRules,
) -> dict[str, float]:
    """`app_threshold`: satu threshold untuk semua kelas, atau AppRules (threshold per
    kelas + aturan hidangan komposit, sama dengan aplikasi)."""
    rules = app_threshold if isinstance(app_threshold, AppRules) else AppRules(float(app_threshold))
    correct = detected = correct_confident = positives = 0
    negatives = negative_confident = 0
    for sample, dets in zip(samples, predictions):
        truth = {b.cls for b in sample.boxes}
        confident = rules.apply(dets)
        if not truth:
            negatives += 1
            if confident:
                negative_confident += 1
            continue
        positives += 1
        ranked = rules.apply(dets, confident_only=False)
        if ranked and ranked[0].label in truth:
            correct += 1
        if confident:
            detected += 1
            if confident[0].label in truth:
                correct_confident += 1
    n = max(positives, 1)
    return {
        "images": positives,
        "top1_accuracy": correct / n,
        "detected_rate": detected / n,
        # Dari foto yang terdeteksi yakin, berapa yang benar (presisi untuk user).
        "confident_precision": correct_confident / max(detected, 1),
        "negatives": negatives,
        # Foto makanan lain yang tetap ditebak dengan yakin (makin kecil makin baik).
        "negative_confident_rate": negative_confident / max(negatives, 1),
        # Presisi jika foto negatif ikut dihitung sebagai tebakan yakin yang salah.
        "confident_precision_with_negatives":
            correct_confident / max(detected + negative_confident, 1),
    }


def source_of(sample: yolo_data.Sample) -> str:
    """Sumber data foto: awalan nama file sebelum `__` (lihat build_dataset.py)."""
    stem = sample.image.name
    return stem.split("__", 1)[0] if "__" in stem else "indofood"


def image_level_by_source(
    samples: list[yolo_data.Sample],
    predictions: list[list[Detection]],
    app_threshold: float | AppRules,
) -> dict[str, dict[str, float]]:
    groups: dict[str, tuple[list, list]] = {}
    for sample, dets in zip(samples, predictions):
        s, p = groups.setdefault(source_of(sample), ([], []))
        s.append(sample)
        p.append(dets)
    return {name: image_level(s, p, app_threshold) for name, (s, p) in sorted(groups.items())}


def per_class_top1(matrix: np.ndarray, names: list[str]) -> dict[str, dict[str, float]]:
    """Akurasi tebakan teratas per kelas dari matriks `confusion` (foto satu-makanan)."""
    result = {}
    for cls, name in enumerate(names):
        total = int(matrix[cls].sum())
        if total:
            result[name] = {"images": total, "top1": float(matrix[cls, cls] / total)}
    return result


def confusion(
    samples: list[yolo_data.Sample],
    predictions: list[list[Detection]],
    num_classes: int,
) -> np.ndarray:
    """Matriks [kelas_asli, kelas_tebakan_top1] untuk foto satu-makanan.

    Kolom terakhir = tidak ada deteksi, atau tebakan kelas di luar kelas dataset
    (mis. model 19 kelas dinilai dengan label indofood 13 kelas).
    """
    matrix = np.zeros((num_classes, num_classes + 1), dtype=int)
    for sample, dets in zip(samples, predictions):
        truth = {b.cls for b in sample.boxes}
        if len(truth) != 1:
            continue
        (cls,) = truth
        label = dets[0].label if dets else num_classes
        matrix[cls, min(label, num_classes)] += 1
    return matrix
