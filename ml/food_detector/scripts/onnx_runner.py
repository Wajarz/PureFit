"""Menjalankan model ONNX detektor makanan seperti di aplikasi (untuk verifikasi)."""
from __future__ import annotations

import os
import sys
from pathlib import Path

import numpy as np

os.environ.setdefault("NO_ALBUMENTATIONS_UPDATE", "1")
sys.path.insert(0, str(Path(__file__).resolve().parent))
from food_dataset import build_transform, load_rgb  # noqa: E402
from postprocess import Detection, postprocess  # noqa: E402


def preprocess(path: Path) -> np.ndarray:
    """Gambar -> tensor (1, 3, 640, 640) float32 0-1, sama dengan training."""
    image = build_transform(train=False)(image=load_rgb(path), bboxes=[], class_labels=[])["image"]
    return np.ascontiguousarray(image.transpose(2, 0, 1)[None].astype(np.float32) / 255.0)


class OnnxDetector:
    def __init__(self, model_path: Path, threads: int = 4):
        import onnxruntime as ort

        options = ort.SessionOptions()
        options.intra_op_num_threads = threads
        self.session = ort.InferenceSession(str(model_path), options, providers=["CPUExecutionProvider"])
        self.input_name = self.session.get_inputs()[0].name

    def raw(self, pixels: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        logits, boxes = self.session.run(["logits", "pred_boxes"], {self.input_name: pixels})
        return logits[0], boxes[0]

    def detect(self, path: Path, threshold: float = 0.01) -> list[Detection]:
        logits, boxes = self.raw(preprocess(path))
        return postprocess(logits, boxes, threshold=threshold)
