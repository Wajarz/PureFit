"""Cek model ONNX di versi ONNX Runtime tertentu (mis. 1.28 seperti di Android/iOS).

Mode `check` hanya butuh numpy + onnxruntime, jadi bisa dijalankan di venv
kecil terpisah:
    py -3.12 -m venv .venv-ort128
    .venv-ort128/Scripts/python -m pip install onnxruntime==1.28.0 numpy

Langkah:
    1. venv utama   : python -I scripts/check_ort_compat.py dump  MODEL ref.npz --dataset DATA
    2. venv ORT lama: python -I scripts/check_ort_compat.py check MODEL ref.npz

`dump` menyimpan tensor beberapa foto test (sudah dipra-proses) + hasil
deteksinya. `check` menjalankan ulang di ORT lain dan membandingkan DETEKSI
(bukan per indeks query: proposal latar belakang yang hampir seri bisa
bertukar urutan, dan kernel int8 tiap versi membulatkan sedikit berbeda).
Tanpa --dataset, dipakai input acak (hanya menguji model bisa dimuat).
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
import onnxruntime as ort

sys.path.insert(0, str(Path(__file__).resolve().parent))
from postprocess import postprocess  # noqa: E402  (hanya numpy)

SCORE_TOL = 0.02
BOX_TOL = 0.02


def run(session, pixels: np.ndarray):
    logits, boxes = session.run(["logits", "pred_boxes"], {"pixel_values": pixels})
    return logits[0], boxes[0]


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("mode", choices=["dump", "check"])
    p.add_argument("model")
    p.add_argument("ref")
    p.add_argument("--dataset", type=Path)
    p.add_argument("--images", type=int, default=20)
    args = p.parse_args()
    session = ort.InferenceSession(args.model, providers=["CPUExecutionProvider"])

    if args.mode == "dump":
        if args.dataset:
            import yolo_data
            from onnx_runner import preprocess

            samples = yolo_data.load_split(args.dataset, "test")[: args.images]
            pixels = np.concatenate([preprocess(s.image) for s in samples])
        else:
            pixels = np.random.default_rng(0).random((1, 3, 640, 640), dtype=np.float32)
        outs = [run(session, pixels[i : i + 1]) for i in range(len(pixels))]
        np.savez(args.ref, pixels=pixels, logits=np.stack([o[0] for o in outs]),
                 boxes=np.stack([o[1] for o in outs]))
        print(f"ort {ort.__version__}: referensi {len(pixels)} gambar disimpan")
        return

    ref = np.load(args.ref)
    worst_score = worst_box = 0.0
    problems = 0
    for i in range(len(ref["pixels"])):
        logits, boxes = run(session, ref["pixels"][i : i + 1])
        expected = postprocess(ref["logits"][i], ref["boxes"][i], threshold=0.1)
        actual = postprocess(logits, boxes, threshold=0.05)
        if expected and (not actual or actual[0].label != expected[0].label):
            problems += 1
        for e in expected:
            same = [a for a in actual if a.label == e.label]
            if not same:
                problems += 1
                continue
            best = min(same, key=lambda a: abs(a.x0 - e.x0) + abs(a.y0 - e.y0) + abs(a.x1 - e.x1) + abs(a.y1 - e.y1))
            worst_score = max(worst_score, abs(best.score - e.score))
            worst_box = max(worst_box, abs(best.x0 - e.x0), abs(best.y0 - e.y0),
                            abs(best.x1 - e.x1), abs(best.y1 - e.y1))
    ok = problems == 0 and worst_score < SCORE_TOL and worst_box < BOX_TOL
    print(f"ort {ort.__version__}: {len(ref['pixels'])} gambar, selisih skor maks={worst_score:.2e}, "
          f"box maks={worst_box:.2e}, deteksi hilang/berbeda={problems} -> {'OK' if ok else 'BEDA'}")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
