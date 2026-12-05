"""Ekstrak zip ekspor Roboflow (format YOLOv8) ke data/raw/roboflow/<nama>/ dan ringkas kelasnya.

    .venv/Scripts/python -I -X utf8 scripts/ingest_roboflow.py --zips C:/Users/user/Downloads \
        --out data/raw/roboflow --report data/raw/roboflow/classes.json

Zip diperlakukan sebagai data tak tepercaya: hanya gambar (.jpg/.jpeg/.png/.webp/.bmp),
label (.txt), dan data.yaml yang diekstrak; path absolut atau yang keluar dari folder
tujuan ditolak. Tidak ada isi zip yang dijalankan.

Nama folder tujuan dibuat dari nama zip (mis. "CalorEase.v1i.yolov8.zip" -> "calorease-v1").
Zip yang sudah diekstrak dilewati, jadi skrip ini bisa dijalankan ulang setiap ada zip baru.
"""
from __future__ import annotations

import argparse
import collections
import json
import re
import zipfile
from pathlib import Path, PurePosixPath

ALLOWED = {".jpg", ".jpeg", ".png", ".webp", ".bmp", ".txt", ".yaml"}


def slug(zip_name: str) -> str:
    stem = zip_name.removesuffix(".zip")
    m = re.match(r"(.+?)\.v(\d+)", stem)
    base, version = (m.group(1), m.group(2)) if m else (stem, "0")
    suffix = stem[m.end():] if m else ""
    extra = re.sub(r"[^a-z0-9]+", "-", suffix.lower().replace("yolov8", "")).strip("-")
    name = re.sub(r"[^a-z0-9]+", "-", base.lower()).strip("-")
    return f"{name}-v{version}" + (f"-{extra}" if extra and not extra.startswith("i") else "")


SPLIT_RANK = {"train": 0, "valid": 1, "test": 2}


def rf_parts(rel: PurePosixPath) -> tuple[str, str] | None:
    """Roboflow menamai salinan augmentasi "<asli>.rf.<hash>.<ext>" -> (asli, hash)."""
    return tuple(rel.stem.rsplit(".rf.", 1)) if ".rf." in rel.stem else None


def pick_copies(paths: list[PurePosixPath]) -> dict[str, str]:
    """Satu salinan per foto asli (hash terpilih), utamakan train supaya flip foto test tidak masuk training.

    Salinan augmentasi (flip) hanya menambah waktu autolabel dan bobot sumber itu; training sudah mem-flip sendiri.
    """
    best: dict[str, tuple[int, str]] = {}
    for rel in paths:
        parts = rf_parts(rel)
        if parts is None or rel.suffix.lower() == ".txt":
            continue
        key = (SPLIT_RANK.get(rel.parts[0], 3), parts[1])
        if parts[0] not in best or key < best[parts[0]]:
            best[parts[0]] = key
    return {base: h for base, (_, h) in best.items()}


def safe_extract(zip_path: Path, dest: Path) -> int:
    count = 0
    with zipfile.ZipFile(zip_path) as z:
        infos = [i for i in z.infolist() if not i.is_dir()]
        keep = pick_copies([PurePosixPath(i.filename.replace("\\", "/")) for i in infos])
        for info in infos:
            rel = PurePosixPath(info.filename.replace("\\", "/"))
            if rel.is_absolute() or ".." in rel.parts or rel.suffix.lower() not in ALLOWED:
                continue
            parts = rf_parts(rel)
            if parts and keep.get(parts[0], parts[1]) != parts[1]:
                continue
            target = dest.joinpath(*rel.parts)
            if dest.resolve() not in target.resolve().parents:
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            with z.open(info) as src, open(target, "wb") as dst:
                dst.write(src.read())
            count += 1
    return count


def read_names(data_yaml: Path) -> list[str]:
    text = data_yaml.read_text(encoding="utf-8", errors="replace")
    m = re.search(r"^names:\s*\[(.*?)\]", text, flags=re.M | re.S)
    if m:
        return [n.strip().strip("'\"") for n in m.group(1).split(",") if n.strip()]
    names = re.findall(r"^\s*(?:-|\d+:)\s*(.+?)\s*$", text.split("names:", 1)[1], flags=re.M)
    return [n.strip("'\"") for n in names]


def summarize(folder: Path) -> dict:
    names = read_names(folder / "data.yaml")
    images = collections.Counter()
    objects = collections.Counter()
    for split in ("train", "valid", "test"):
        labels = folder / split / "labels"
        if not labels.exists():
            continue
        for f in labels.glob("*.txt"):
            images[split] += 1
            for line in f.read_text(encoding="utf-8", errors="replace").splitlines():
                parts = line.split()
                if parts and parts[0].isdigit() and int(parts[0]) < len(names):
                    objects[names[int(parts[0])]] += 1
    return {"images": dict(images), "classes": names, "objects": dict(objects.most_common())}


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--zips", type=Path, nargs="+", required=True, help="Folder atau file zip")
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--report", type=Path, required=True)
    args = p.parse_args()
    zips = []
    for z in args.zips:
        zips += sorted(z.glob("*.yolov8*.zip")) if z.is_dir() else [z]
    args.out.mkdir(parents=True, exist_ok=True)
    report = {}
    for z in zips:
        dest = args.out / slug(z.name)
        if not (dest / "data.yaml").exists():
            n = safe_extract(z, dest)
            print(f"{z.name} -> {dest.name}: {n} file")
        report[dest.name] = {"zip": z.name, **summarize(dest)}
    args.report.write_text(json.dumps(report, indent=1, ensure_ascii=False), encoding="utf-8")
    for name, info in report.items():
        print(f"{name}: {info['images']} {len(info['classes'])} kelas")


if __name__ == "__main__":
    main()
