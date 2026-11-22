"""Statistik dataset berformat YOLO (jumlah gambar, objek per kelas, ukuran gambar).

Pemakaian:
    python scripts/dataset_stats.py data/raw/indofood-yolo
"""
from __future__ import annotations

import argparse
import collections
import sys
from pathlib import Path

from PIL import Image

# Script dijalankan dengan `python -I` (folder data tidak ikut sys.path),
# jadi tambahkan folder scripts ini secara eksplisit.
sys.path.insert(0, str(Path(__file__).resolve().parent))
import yolo_data  # noqa: E402


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("dataset", type=Path, help="Folder berisi data.yaml")
    args = parser.parse_args()

    names = yolo_data.read_class_names(args.dataset / "data.yaml")
    for split in ("train", "valid", "test"):
        samples = yolo_data.load_split(args.dataset, split)
        per_class = collections.Counter()
        images_per_class = collections.Counter()
        boxes_per_image = collections.Counter()
        sizes = collections.Counter()
        tiny = invalid = 0
        for sample in samples:
            boxes_per_image[min(len(sample.boxes), 5)] += 1
            for cls in {b.cls for b in sample.boxes}:
                images_per_class[cls] += 1
            for box in sample.boxes:
                per_class[box.cls] += 1
                if box.w * box.h < 0.0025:
                    tiny += 1
                if not (0 <= box.cls < len(names)):
                    invalid += 1
            with Image.open(sample.image) as img:
                sizes[img.size] += 1
        print(f"== {split}: {len(samples)} gambar, {sum(per_class.values())} objek")
        for cls, name in enumerate(names):
            print(f"   {name:<14} objek={per_class[cls]:>4}  gambar={images_per_class[cls]:>4}")
        print("   objek/gambar:", dict(sorted(boxes_per_image.items())), "(5 = 5+)")
        print("   ukuran gambar teratas:", sizes.most_common(3))
        print(f"   box sangat kecil (<0.25% area): {tiny}, kelas tidak valid: {invalid}")


if __name__ == "__main__":
    main()
