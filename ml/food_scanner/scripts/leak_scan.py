"""Cari foto valid/test yang kembarannya ada di train dalam versi diputar sedikit (augmentasi Roboflow, mis. Hujan
±22 derajat), diberi noise garam-merica, atau dicerminkan/diputar 90 derajat. dHash, flip/rot90, dan cek nama di
build_coco.py tidak menangkap rotasi kecil.

Cara kerja: tiap foto dijadikan persegi abu-abu 128 px (median 3x3 membuang noise), lalu dHash 256-bit dari bagian
tengahnya (sudut hitam akibat rotasi tidak ikut). Foto valid/test disapu 4 x rot90, cermin, dan sudut -26..26 derajat;
jarak terkecil ke semua foto train dicatat. Pasangan <= --sure-bits selalu dianggap bocor (kembaran
yang NCC-nya rendah ada di sini; salah buang foto polos cuma membuang foto eval untuk kedua model). Antara itu dan
--max-bits hash saja sering salah pada foto polos, jadi korelasi piksel (NCC) bagian tengah kedua foto setelah
disejajarkan juga harus >= --min-ncc.
Hasil ke CSV (urut dari yang paling mirip); yang lolos keduanya ditulis ke daftar untuk `evaluate.py --exclude`.
--reuse memakai CSV yang sudah ada (sapuan hash ~35 menit) dan hanya menghitung ulang NCC. data/ tidak diubah.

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


VARIANTS = [(flip, k, a) for flip in (False, True) for k in range(4) for a in ANGLES]


def variant_name(v) -> str:
    return f"{'cermin ' if v[0] else ''}rot{90 * v[1]}{v[2]:+d}"


def parse_variant(name: str):
    flip = name.startswith("cermin ")
    rot = name.removeprefix("cermin ").removeprefix("rot")
    i = max(rot.rfind("+"), rot.rfind("-"))
    return flip, int(rot[:i]) // 90, int(rot[i:])


def transform(im: Image.Image, v) -> Image.Image:
    flip, k, a = v
    r = ImageOps.mirror(im) if flip else im
    r = r.rotate(90 * k) if k else r
    return r.rotate(a, resample=Image.BILINEAR)


def variants(im: Image.Image) -> tuple[np.ndarray, list[str]]:
    return np.stack([crop_hash(transform(im, v)) for v in VARIANTS]), [variant_name(v) for v in VARIANTS]


def ncc(a: Image.Image, b: Image.Image) -> float:
    """Korelasi piksel bagian tengah (32x32); 0 bila salah satu hampir polos (tidak ada yang bisa dibandingkan)."""
    x, y = (np.asarray(i.crop((CROP, CROP, SIZE - CROP, SIZE - CROP)).resize((32, 32), Image.BILINEAR),
                       dtype=np.float32) for i in (a, b))
    x, y = x - x.mean(), y - y.mean()
    if x.std() < 8 or y.std() < 8:
        return 0.0
    return float((x * y).sum() / np.sqrt((x * x).sum() * (y * y).sum()))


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
    p.add_argument("--sure-bits", type=int, default=40, help="jarak hash yang selalu dianggap kembaran")
    p.add_argument("--max-bits", type=int, default=76, help="jarak hash (dari 256 bit) yang dicek dengan NCC")
    p.add_argument("--min-ncc", type=float, default=0.8, help="korelasi piksel minimum untuk dianggap kembaran")
    p.add_argument("--reuse", action="store_true", help="pakai <out>.csv yang ada; hanya hitung ulang NCC")
    args = p.parse_args()

    pool_files = {f.name: f for d in args.train for f in images(d / "train")}  # nama sama = file sama
    out_csv = args.out.with_suffix(".csv")
    if args.reuse:
        rows = [{**r, "bits": int(r["bits"]), "same_name": r["same_name"] == "True"}
                for r in csv.DictReader(open(out_csv, encoding="utf-8"))]
    else:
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

    for r in rows:
        r["ncc"] = (round(ncc(transform(load(args.eval / r["split"] / r["file"]), parse_variant(r["variant"])),
                              load(pool_files[r["train_file"]])), 3) if r["bits"] <= args.max_bits else "")
    args.out.parent.mkdir(parents=True, exist_ok=True)
    with open(out_csv, "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
    leaks = [r["file"] for r in rows if r["same_name"] or r["bits"] <= args.sure_bits
             or (r["ncc"] != "" and r["ncc"] >= args.min_ncc)]
    args.out.with_suffix(".txt").write_text("".join(f + "\n" for f in sorted(leaks)), encoding="utf-8")
    hist = np.bincount([min(r["bits"] // 8, 16) for r in rows], minlength=17)
    print("sebaran jarak (per 8 bit):", {f"{8 * i}-{8 * i + 7}": int(n) for i, n in enumerate(hist) if n})
    print(f"{len(leaks)} foto valid/test dianggap bocor (<= {args.sure_bits} bit, <= {args.max_bits} bit "
          f"dengan NCC >= {args.min_ncc}, atau nama sama) -> {args.out.with_suffix('.txt')}")


if __name__ == "__main__":
    main()
