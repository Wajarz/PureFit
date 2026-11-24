"""Dataset PyTorch untuk training D-FINE dari data berformat YOLO.

Pra-proses HARUS sama dengan aplikasi (lihat preprocessor_config D-FINE):
resize langsung ke 640x640 (bilinear, tanpa menjaga rasio), skala 0-1
(dibagi 255), tanpa normalisasi mean/std, urutan channel RGB, layout NCHW.
"""
from __future__ import annotations

import os
import sys
from pathlib import Path

# Jangan cek versi albumentations ke internet setiap import.
os.environ.setdefault("NO_ALBUMENTATIONS_UPDATE", "1")

import albumentations as A  # noqa: E402
import cv2
import numpy as np
import torch
from PIL import Image, ImageOps
from torch.utils.data import Dataset

sys.path.insert(0, str(Path(__file__).resolve().parent))
import yolo_data  # noqa: E402

INPUT_SIZE = 640


def load_rgb(path: Path) -> np.ndarray:
    with Image.open(path) as img:
        img = ImageOps.exif_transpose(img).convert("RGB")
        return np.asarray(img)


def build_transform(train: bool) -> A.Compose:
    resize = A.Resize(height=INPUT_SIZE, width=INPUT_SIZE, interpolation=cv2.INTER_LINEAR)
    if not train:
        steps = [resize]
    else:
        steps = [
            A.HorizontalFlip(p=0.5),
            A.Affine(
                scale=(0.75, 1.25),
                translate_percent=(-0.1, 0.1),
                rotate=(-10, 10),
                border_mode=cv2.BORDER_CONSTANT,
                p=0.5,
            ),
            A.RandomBrightnessContrast(brightness_limit=0.2, contrast_limit=0.2, p=0.4),
            # Hue dibatasi kecil: warna penting untuk membedakan makanan.
            A.HueSaturationValue(hue_shift_limit=4, sat_shift_limit=20, val_shift_limit=15, p=0.3),
            A.ImageCompression(quality_range=(60, 100), p=0.3),
            A.GaussNoise(std_range=(0.02, 0.06), p=0.15),
            resize,
        ]
    return A.Compose(
        steps,
        bbox_params=A.BboxParams(
            format="yolo",
            label_fields=["class_labels"],
            min_visibility=0.3,
            clip=True,
        ),
    )


def to_pixel_tensor(image: np.ndarray) -> torch.Tensor:
    """HWC uint8 RGB 640x640 -> CHW float32 0-1."""
    return torch.from_numpy(np.ascontiguousarray(image)).permute(2, 0, 1).float().div_(255.0)


class YoloDetectionDataset(Dataset):
    def __init__(self, samples: list[yolo_data.Sample], train: bool, class_masks: list | None = None):
        """`class_masks[i]`: tensor (jumlah kelas,) 1 = kelas dilabeli di foto i, 0 = tidak diketahui."""
        self.samples = samples
        self.transform = build_transform(train)
        self.class_masks = class_masks

    def __len__(self) -> int:
        return len(self.samples)

    def __getitem__(self, index: int):
        sample = self.samples[index]
        image = load_rgb(sample.image)
        boxes = [[b.cx, b.cy, b.w, b.h] for b in sample.boxes]
        labels = [b.cls for b in sample.boxes]
        out = self.transform(image=image, bboxes=boxes, class_labels=labels)
        target = {
            "class_labels": torch.tensor(list(out["class_labels"]), dtype=torch.long),
            "boxes": torch.tensor(np.asarray(out["bboxes"], dtype=np.float32).reshape(-1, 4)),
        }
        if self.class_masks is not None:
            target["class_mask"] = self.class_masks[index]
        return to_pixel_tensor(out["image"]), target, index


def collate(batch):
    pixels = torch.stack([item[0] for item in batch])
    targets = [item[1] for item in batch]
    indices = [item[2] for item in batch]
    return pixels, targets, indices
