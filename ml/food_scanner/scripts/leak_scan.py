"""Cari foto valid/test yang kembarannya ada di train dalam versi diputar sedikit (augmentasi Roboflow, mis. Hujan
±22 derajat), diberi noise garam-merica, atau dicerminkan/diputar 90 derajat. dHash, flip/rot90, dan cek nama di
build_coco.py tidak menangkap rotasi kecil.

Cara kerja: tiap foto dijadikan persegi abu-abu 128 px (median 3x3 membuang noise), lalu dHash 256-bit dari bagian
tengahnya (sudut hitam akibat rotasi tidak ikut). Foto valid/test disapu 4 x rot90, cermin, dan sudut -26..26 derajat;
jarak terkecil ke semua foto train dicatat. Hasil ke CSV (urut dari yang paling mirip); file dengan jarak
<= --max-bits ditulis ke daftar untuk `evaluate.py --exclude`. data/ tidak diubah.

  python scripts/leak_scan.py --eval data/coco-b --train data/coco-b data/coco-sb --out data/coco-b-leaks
"""
from __future__ import annotations

import argparse
import csv
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter, ImageOps

SIZE = 128
CROP = 32  # tengah 64x64 px: masih di dalam gambar walau diputar 26 derajat
ANGLES = range(-26, 27, 2)
# shortcut: shear (Dietary) tidak disapu, hanya ditoleransi sebagian oleh hash kasar; tambah sapuan shear bila
# montase menunjukkan kembaran shear yang lolos.


def load(path: Path) -> Image.Image:
    with Image.open(path) as im:
        im.draft("L", (2 * SIZE, 2 * SIZE))  # JPEG: decode langsung di resolusi kecil
        im = ImageOps.exif_transpose(im).convert("L")
    # Persegi seperti resize "stretch" Roboflow, lalu median untuk noise garam-merica.
    return im.resize((2 * SIZE, 2 * SIZE), Image.BILINEAR).filter(ImageFilter.MedianFilter(3)).resize(
        (SIZE, SIZE), Image.BILINEAR)


def crop_hash(im: Image.Image) -> np.ndarray:
    c = np.asarray(im.crop((CROP, CROP, SIZE - CROP, SIZE - CROP)).resize((17, 16), Image.BILINEAR), dtype=np.int16)
    return np.packbits(c[:, 1:] > c[:, :-1]).view(">u8").astype(np.uint64)  # 4 x uint64


def variants(im: Image.Image) -> tuple[np.ndarray, list[str]]:
    hashes, names = [], []
    for flip in (False, True):
        base = ImageOps.mirror(im) if flip else im
        for k in range(4):
            r = base.rotate(90 * k) if k else base
            for a in ANGLES:
                hashes.append(crop_hash(r.rotate(a, resample=Image.BILINEAR)))
                names.append(f"{'cermin ' if flip else ''}rot{90 * k}{a:+d}")
    return np.stack(hashes), names


def distances(queries: np.ndarray, pool: np.ndarray) -> np.ndarray:
    """Jarak Hamming (bit) tiap query ke tiap foto pool: (Q, N)."""
    return np.bitwise_count(queries[:, None, :] ^ pool[None, :, :]).sum(-1, dtype=np.int32)


def images(split_dir: Path) -> list[Path]:
    return sorted(p for p in split_dir.iterdir() if p.suffix.lower() in (".jpg", ".jpeg", ".png"))


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--eval", type=Path, required=True, help="dataset yang valid/test-nya diperiksa")
    p.add_argument("--train", type=Path, nargs="+", required=True, help="dataset yang split train-nya jadi pembanding")
    p.add_argument("--out", type=Path, required=True, help="awalan output: <out>.csv dan <out>.txt")
    p.add_argument("--max-bits", type=int, default=40, help="jarak (dari 256 bit) yang dianggap kembaran")
    args = p.parse_args()

    pool_files = {f.name: f for d in args.train for f in images(d / "train")}  # nama sama = file sama
    names = sorted(pool_files)
    print(f"hash {len(names)} foto train...", flush=True)
    pool = np.stack([crop_hash(load(pool_files[n])) for n in names])

    rows = []
    for split in ("valid", "test"):
        files = images(args.eval / split)
        for i, f in enumerate(files, 1):
            q, vnames = variants(load(f))
            d = distances(q, pool)
            vi, pi = np.unravel_index(int(d.argmin()), d.shape)
            rows.append({"split": split, "file": f.name, "bits": int(d[vi, pi]), "train_file": names[pi],
                         "variant": vnames[vi], "same_name": f.name in pool_files})
            if i % 250 == 0:
                print(f"  {split}: {i}/{len(files)}", flush=True)

    rows.sort(key=lambda r: r["bits"])
    args.out.parent.mkdir(parents=True, exist_ok=True)
    with open(args.out.with_suffix(".csv"), "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
    leaks = [r["file"] for r in rows if r["bits"] <= args.max_bits or r["same_name"]]
    args.out.with_suffix(".txt").write_text("".join(f + "\n" for f in sorted(leaks)), encoding="utf-8")
    hist = np.bincount([min(r["bits"] // 8, 16) for r in rows], minlength=17)
    print("sebaran jarak (per 8 bit):", {f"{8 * i}-{8 * i + 7}": int(n) for i, n in enumerate(hist) if n})
    print(f"{len(leaks)} foto valid/test dianggap bocor (<= {args.max_bits} bit atau nama sama) -> "
          f"{args.out.with_suffix('.txt')}")


if __name__ == "__main__":
    main()
