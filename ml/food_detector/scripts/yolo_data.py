"""Membaca dataset deteksi objek berformat YOLO (Ultralytics/Roboflow export).

Struktur yang didukung:
    <dataset>/data.yaml            (berisi `names: [...]`)
    <dataset>/<split>/images/*.jpg
    <dataset>/<split>/labels/*.txt  (baris: `cls cx cy w h`, nilai 0-1)

Hanya format label, tidak bergantung pada library Ultralytics.
"""
from __future__ import annotations

import ast
from dataclasses import dataclass
from pathlib import Path

IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}


@dataclass(frozen=True)
class Box:
    """Bounding box YOLO: pusat (cx, cy), lebar w, tinggi h; semuanya 0-1."""

    cls: int
    cx: float
    cy: float
    w: float
    h: float


@dataclass(frozen=True)
class Sample:
    image: Path
    boxes: tuple[Box, ...]


def read_class_names(data_yaml: Path) -> list[str]:
    """Ambil daftar `names` dari data.yaml tanpa dependensi PyYAML.

    Mendukung bentuk list satu baris (`names: ['a', 'b']`) maupun
    mapping/list multi-baris (`names:\\n  0: a\\n  1: b` atau `- a`).
    """
    lines = data_yaml.read_text(encoding="utf-8").splitlines()
    for index, line in enumerate(lines):
        stripped = line.strip()
        if not stripped.startswith("names:"):
            continue
        rest = stripped[len("names:"):].strip()
        if rest:
            value = ast.literal_eval(rest)
            if isinstance(value, dict):
                return [str(value[k]) for k in sorted(value)]
            return [str(v) for v in value]
        names: list[str] = []
        for item in lines[index + 1:]:
            if not item.startswith((" ", "\t")) or not item.strip():
                break
            entry = item.strip()
            if entry.startswith("- "):
                names.append(entry[2:].strip().strip("'\""))
            elif ":" in entry:
                names.append(entry.split(":", 1)[1].strip().strip("'\""))
        return names
    raise ValueError(f"`names` tidak ditemukan di {data_yaml}")


def parse_label_file(path: Path) -> tuple[Box, ...]:
    """Baca satu file label YOLO. Baris rusak atau box nol dilewati."""
    if not path.exists():
        return ()
    boxes: list[Box] = []
    for raw in path.read_text(encoding="utf-8").splitlines():
        parts = raw.split()
        if len(parts) != 5:
            # Label poligon (segmentasi) atau baris rusak: lewati.
            continue
        try:
            cls = int(float(parts[0]))
            cx, cy, w, h = (float(p) for p in parts[1:])
        except ValueError:
            continue
        cx, cy = min(max(cx, 0.0), 1.0), min(max(cy, 0.0), 1.0)
        w, h = min(max(w, 0.0), 1.0), min(max(h, 0.0), 1.0)
        if w <= 0 or h <= 0:
            continue
        boxes.append(Box(cls, cx, cy, w, h))
    return tuple(boxes)


def load_split(dataset: Path, split: str) -> list[Sample]:
    image_dir = dataset / split / "images"
    label_dir = dataset / split / "labels"
    if not image_dir.is_dir():
        return []
    samples = []
    for image in sorted(image_dir.iterdir()):
        if image.suffix.lower() not in IMAGE_SUFFIXES:
            continue
        samples.append(Sample(image, parse_label_file(label_dir / f"{image.stem}.txt")))
    return samples


def yolo_to_coco_xywh(box: Box, width: int, height: int) -> list[float]:
    """Ubah box YOLO (relatif, pusat) menjadi COCO [x, y, w, h] dalam piksel."""
    w = box.w * width
    h = box.h * height
    x = box.cx * width - w / 2
    y = box.cy * height - h / 2
    x0, y0 = max(x, 0.0), max(y, 0.0)
    x1, y1 = min(x + w, float(width)), min(y + h, float(height))
    return [x0, y0, max(x1 - x0, 0.0), max(y1 - y0, 0.0)]
