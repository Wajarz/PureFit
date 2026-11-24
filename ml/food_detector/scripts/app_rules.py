"""Aturan aplikasi di atas deteksi mentah, sama persis dengan `interpretDetections`
di lib/features/food_vision/domain/on_device_detection.dart.

1. Satu deteksi per kelas (skor tertinggi), urut skor menurun.
2. Deteksi dianggap yakin jika skornya >= threshold kelasnya (`threshold` per kelas
   di food_detector_labels.json; jika tidak ada, threshold global).
3. Hidangan komposit (mis. nasi goreng, soto, gado-gado) sudah berisi nasi/telur/
   tahu/tempe. Deteksi komponen yang box-nya sebagian besar (>= COMPONENT_INSIDE dari
   luasnya) berada di dalam box hidangan komposit yang yakin dibuang, supaya telur di
   atas nasi goreng tidak menggantikan hidangannya atau dihitung dua kali.
"""
from __future__ import annotations

import json
from dataclasses import dataclass, field
from pathlib import Path

from postprocess import Detection, best_per_label

COMPONENT_INSIDE = 0.6


def inside_fraction(part: Detection, whole: Detection) -> float:
    """Porsi luas box `part` yang berada di dalam box `whole`."""
    ix = max(0.0, min(part.x1, whole.x1) - max(part.x0, whole.x0))
    iy = max(0.0, min(part.y1, whole.y1) - max(part.y0, whole.y0))
    area = (part.x1 - part.x0) * (part.y1 - part.y0)
    return ix * iy / area if area > 0 else 0.0


@dataclass
class AppRules:
    threshold: float
    class_thresholds: dict[int, float] = field(default_factory=dict)
    composite: frozenset[int] = frozenset()
    component: frozenset[int] = frozenset()

    def threshold_for(self, label: int) -> float:
        return self.class_thresholds.get(label, self.threshold)

    def with_thresholds(self, threshold: float, class_thresholds: dict[int, float] | None = None) -> "AppRules":
        return AppRules(threshold, dict(class_thresholds or {}), self.composite, self.component)

    def apply(self, detections: list[Detection], confident_only: bool = True) -> list[Detection]:
        """Deteksi yang ditampilkan aplikasi (urut skor). `confident_only=False`: semua
        kelas (untuk metrik top-1), tetapi aturan komposit tetap memakai komposit yang yakin."""
        best = best_per_label(detections)
        confident = [d for d in best if d.score >= self.threshold_for(d.label)]
        composites = [d for d in confident if d.label in self.composite]
        pool = confident if confident_only else best
        return [
            d for d in pool
            if not (d.label in self.component
                    and any(inside_fraction(d, c) >= COMPONENT_INSIDE for c in composites))
        ]

    @classmethod
    def from_labels(cls, path: Path) -> "AppRules":
        """Dari food_detector_labels.json (hasil export_onnx/evaluate_onnx)."""
        data = json.loads(Path(path).read_text(encoding="utf-8"))
        classes = data["classes"]
        return cls(
            threshold=float(data.get("threshold", 0.5)),
            class_thresholds={c["index"]: float(c["threshold"]) for c in classes if c.get("threshold") is not None},
            composite=frozenset(c["index"] for c in classes if c.get("composite")),
            component=frozenset(c["index"] for c in classes if c.get("component")),
        )

    @classmethod
    def from_class_map(cls, names: list[str], class_map_path: Path, threshold: float = 0.5) -> "AppRules":
        """Dari class_map.json + daftar kelas dataset (tanpa threshold per kelas)."""
        class_map = json.loads(Path(class_map_path).read_text(encoding="utf-8"))["classes"]
        return cls(
            threshold=threshold,
            composite=frozenset(i for i, n in enumerate(names) if class_map.get(n, {}).get("composite")),
            component=frozenset(i for i, n in enumerate(names) if class_map.get(n, {}).get("component")),
        )
