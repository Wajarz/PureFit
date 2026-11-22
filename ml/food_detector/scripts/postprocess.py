"""Post-processing keluaran D-FINE (sama persis dengan versi Dart di aplikasi).

Model mengeluarkan:
    logits     (Q, C)  skor mentah per query & kelas (sigmoid, tanpa kelas background)
    pred_boxes (Q, 4)  box (cx, cy, w, h) relatif 0-1

Langkah (mengikuti RTDetrImageProcessor.post_process_object_detection
dengan use_focal_loss=True):
    1. skor = sigmoid(logits)
    2. ambil top-k dari seluruh pasangan (query, kelas)
    3. buang yang skornya < threshold
    4. ubah box ke (x0, y0, x1, y1) relatif 0-1, dipotong ke [0, 1]

DETR tidak memerlukan NMS. Implementasi Dart: lib/features/food_vision/
domain/food_detector_postprocess.dart; fixture uji dibuat oleh
scripts/make_dart_fixture.py supaya keduanya dijamin sama.
"""
from __future__ import annotations

from dataclasses import dataclass

import numpy as np


@dataclass(frozen=True)
class Detection:
    label: int
    score: float
    x0: float
    y0: float
    x1: float
    y1: float


def sigmoid(x: np.ndarray) -> np.ndarray:
    return 1.0 / (1.0 + np.exp(-x))


def postprocess(
    logits: np.ndarray,
    pred_boxes: np.ndarray,
    threshold: float = 0.3,
    top_k: int = 100,
) -> list[Detection]:
    """Ubah keluaran satu gambar menjadi daftar deteksi, urut skor menurun."""
    if logits.ndim != 2 or pred_boxes.shape != (logits.shape[0], 4):
        raise ValueError(f"bentuk tidak cocok: {logits.shape} vs {pred_boxes.shape}")
    num_classes = logits.shape[1]
    scores = sigmoid(logits.astype(np.float64)).reshape(-1)
    k = min(top_k, scores.size)
    # Urut stabil: skor menurun, lalu indeks menaik (sama dengan Dart).
    order = np.lexsort((np.arange(scores.size), -scores))[:k]
    detections = []
    for flat in order:
        score = float(scores[flat])
        if score < threshold:
            break
        query, label = divmod(int(flat), num_classes)
        cx, cy, w, h = (float(v) for v in pred_boxes[query])
        detections.append(
            Detection(
                label=label,
                score=score,
                x0=min(max(cx - w / 2, 0.0), 1.0),
                y0=min(max(cy - h / 2, 0.0), 1.0),
                x1=min(max(cx + w / 2, 0.0), 1.0),
                y1=min(max(cy + h / 2, 0.0), 1.0),
            )
        )
    return detections


def best_per_label(detections: list[Detection]) -> list[Detection]:
    """Satu deteksi (skor tertinggi) per kelas — yang ditampilkan di aplikasi."""
    seen: set[int] = set()
    result = []
    for det in detections:
        if det.label in seen:
            continue
        seen.add(det.label)
        result.append(det)
    return result
