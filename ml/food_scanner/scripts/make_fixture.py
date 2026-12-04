"""Fixture uji agar aturan Python (scan_rules.py) & Dart (food_scanner/domain) dijamin sama.

    .venv/Scripts/python -I scripts/make_fixture.py ../../test/fixtures/food_scanner/rules.json

Keluaran model acak (dengan beberapa query yang sengaja dibuat duplikat & berada di dalam piring)
+ hasil postprocess/porsi Python. Test Dart menjalankan kode aplikasi pada input yang sama.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import scan_rules as sr  # noqa: E402

CLASSES = [
    {"index": 0, "label": "Nasi putih", "food_id": "nasi_putih", "kind": "food", "ref_ratio": 0.22, "merge_pieces": True},
    {"index": 1, "label": "Ayam goreng", "food_id": "ayam_goreng", "kind": "food", "ref_ratio": 0.12,
     "always_ask": True},
    {"index": 2, "label": "Tempe goreng", "food_id": "tempe_goreng", "kind": "food", "ref_ratio": 0.05},
    {"index": 3, "label": "Piring", "food_id": "", "kind": "plate"},
    {"index": 4, "label": "Mangkuk", "food_id": "", "kind": "bowl"},
    {"index": 5, "label": "Bakso", "food_id": "bakso", "kind": "food", "ref_ratio": 0.3, "merge_pieces": True},
    {"index": 6, "label": "Nasi padang", "food_id": "nasi_padang", "kind": "food", "ref_ratio": 0.4, "merge_pieces": True},
    {"index": 7, "label": "Siomay", "food_id": "siomay", "kind": "food", "ref_ratio": 0.3, "merge_pieces": True},
]
Q0, Q, L, M = 12, 20, 8, 8  # Q0 = query acak lama; sisanya (hidangan lengkap & tebakan lain) bersih


def main() -> None:
    out = Path(sys.argv[1])
    rng = np.random.default_rng(3)
    logits = np.hstack([rng.normal(-3, 1.5, (Q0, L - 1)), np.full((Q0, 1), -8.0)])  # L-1 kolom lama: acak tetap sama
    boxes = np.clip(rng.random((Q0, 4)), 0.05, 0.95)
    masks = rng.normal(-1, 1, (Q0, M, M))
    logits = np.vstack([logits, np.full((Q - Q0, L), -8.0)])
    boxes = np.vstack([boxes, np.full((Q - Q0, 4), 0.5)])
    masks = np.concatenate([masks, np.full((Q - Q0, M, M), -4.0)])
    yy, xx = np.mgrid[0:M, 0:M]
    # q0: piring besar; q1: nasi di dalam piring; q2: duplikat nasi; q3: ayam; q4: tempe kecil di luar piring
    masks[0] = np.where((xx >= 1) & (xx <= 6) & (yy >= 1) & (yy <= 6), 4, -4)
    masks[1] = np.where((xx >= 2) & (xx <= 4) & (yy >= 2) & (yy <= 4), 4, -4)
    masks[2] = masks[1].copy()
    masks[3] = np.where((xx >= 4) & (xx <= 5) & (yy >= 3) & (yy <= 5), 4, -4)
    masks[4] = np.where((xx == 7) & (yy <= 1), 4, -4)
    # q5, q6: dua butir bakso di piring (digabung jadi satu item); q7: bakso di luar piring
    masks[5] = np.where((xx >= 2) & (xx <= 3) & (yy == 5), 4, -4)
    masks[6] = np.where((xx >= 5) & (xx <= 6) & (yy == 1), 4, -4)
    masks[7] = np.where((xx == 0) & (yy == 7), 4, -4)
    # q9, q10: dua potong tempe di piring (digabung: 2 potong); nasi (hidangan) selalu 1 porsi
    masks[9] = np.where((xx >= 5) & (xx <= 6) & (yy == 6), 4, -4)
    masks[10] = np.where((xx == 1) & (yy == 6), 4, -4)
    # q8: nasi kecil di dalam nasi q1 (IoU 0,44 tapi 100% di dalam) -> duplikat
    masks[8] = np.where((xx >= 2) & (xx <= 3) & (yy >= 2) & (yy <= 3), 4, -4)
    # Nasi padang: q11 piring penuh (kiri bawah), isi q12 (nasi) + q13 (ayam) menutup 75% -> hidangan dibuang;
    # q14 hidangan lain (kanan atas), isi q15 (tempe) cuma 1/4 -> isi dibuang, hidangan tetap
    masks[11] = np.where((xx <= 3) & (yy >= 4), 4, -4)
    masks[12] = np.where((xx <= 3) & (yy >= 4) & (yy <= 5), 4, -4)
    masks[13] = np.where((xx <= 3) & (yy == 6), 4, -4)
    masks[14] = np.where((xx >= 4) & (yy >= 2) & (yy <= 3), 4, -4)
    masks[15] = np.where((xx == 7) & (yy == 2), 4, -4)
    # Siomay: q18 hidangan (baris bawah, 4 sel), isi q19 (nasi) menutup 50% -> isi dibuang, siomay tetap
    masks[18] = np.where((xx >= 4) & (yy == 7), 4, -4)
    masks[19] = np.where((xx >= 4) & (xx <= 5) & (yy == 7), 4, -4)
    # q16: tebakan lain 0,1 (tidak tampil); q17: tebakan lain 0,2 (tampil)
    masks[16] = np.where((xx == 7) & (yy == 4), 4, -4)
    masks[17] = np.where((xx == 7) & (yy == 5), 4, -4)
    logits[11, 6], logits[12, 0], logits[13, 1] = 2.0, 1.5, 1.0
    logits[14, 6], logits[15, 2] = 1.8, 0.9
    logits[16, 1], logits[16, 0] = 1.2, -2.2
    logits[17, 1], logits[17, 0] = 1.1, -1.4
    logits[18, 7], logits[19, 0] = 2.0, 1.5
    logits[0, 3] = 2.5
    logits[1, 0], logits[1, 1] = 2.0, -0.5
    logits[2, 0] = 1.0
    logits[3, 1], logits[3, 2] = 0.3, -0.2
    logits[4, 2] = 0.1
    logits[5, 5], logits[6, 5], logits[7, 5] = 1.5, 0.8, 0.0
    logits[8, 0] = 0.5
    logits[9, 2], logits[10, 2] = 1.2, 0.7
    kinds = [c["kind"] for c in CLASSES]
    dets = sr.postprocess(logits, boxes, masks, kinds, min_score=0.3, container_score=0.4,
                         meals=frozenset(i for i, c in enumerate(CLASSES) if c["food_id"] in sr.WHOLE_MEAL_FOOD_IDS),
                         always=frozenset(i for i, c in enumerate(CLASSES) if c["food_id"] in sr.ALWAYS_WHOLE_FOOD_IDS))
    foods = sr.load_foods()
    items = sr.build_result(dets, CLASSES, foods, threshold=0.6)
    fixture = {
        "spec": {
            "input": {"name": "input", "size": 384},
            "outputs": {"boxes": "dets", "logits": "labels", "masks": "masks", "num_queries": Q, "num_logits": L,
                        "mask_size": M},
            "threshold": 0.6, "min_score": 0.3, "container_score": 0.4, "classes": CLASSES,
        },
        "logits": logits.flatten().round(6).tolist(),
        "boxes": boxes.flatten().round(6).tolist(),
        "masks": masks.flatten().round(6).tolist(),
        "detections": [{"query": d.query, "class": d.cls, "score": round(d.score, 9), "pixels": d.pixels,
                        "alternatives": [a for a, _ in d.alternatives]} for d in dets],
        "items": [{"food_id": i.food_id, "grams": i.grams, "pieces": i.pieces,
                   "confident": i.confident, "pixels": i.det.pixels} for i in items],
    }
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(fixture), encoding="utf-8")
    print(f"{len(dets)} deteksi, {len(items)} item ->", out)
    for i in items:
        print(" ", i.food_id, i.grams, i.pieces, i.confident)


if __name__ == "__main__":
    main()
