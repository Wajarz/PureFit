"""Gabungkan hasil autolabel (data/labels/*.jsonl) menjadi dataset COCO segmentasi untuk RF-DETR.

    .venv/Scripts/python -I -X utf8 scripts/build_coco.py --labels data/labels --out data/coco

Hasil:
    <out>/{train,valid,test}/_annotations.coco.json + gambar (hardlink, nama "<sumber>__<file>")
    <out>/class_masks.json   kelas yang BENAR-BENAR dilabeli per foto train (label sebagian)
    <out>/report.json        jumlah box per kelas/sumber, nama kelas yang tidak dikenal

Aturan:
- Nama kelas dataset dipetakan lewat scripts/taxonomy.py (alias, IGNORE, atau "ambigu").
- Tiap sumber hanya melabeli sebagian makanan (mis. CalorEase tidak melabeli telur). Kelas yang
  dilabeli sebuah sumber = kelas yang muncul >= 5 kali di sumber itu; untuk kelas lain foto dari
  sumber itu tidak dianggap "tidak ada" (train_rfdetr.py menutup loss klasifikasinya). Label ambigu
  ("telur", "mie", "ayam" tanpa jenis) menutup grup kelasnya di foto tersebut.
- Piring/mangkuk dari Grounding DINO ada di semua foto, jadi selalu dianggap dilabeli.
- Split mengikuti dataset asal; foto valid/test yang hampir sama (dHash <= 6 bit, juga versi flip/rotasi
  90 derajat) dengan foto train mana pun, atau bernama file Roboflow unik yang sama, dibuang supaya angka
  evaluasi jujur.
- Siomay/batagor = SATU item per piring: potongan dan isi lain di piring itu (telur, bakso, kentang,
  bumbu kacang, ...) dilebur jadi satu outline (convex hull), karena entri database-nya satu porsi utuh.
- Kelas dengan < --min-train box di train dihapus dari daftar.
"""
from __future__ import annotations

import argparse
import collections
import json
import os
import shutil
import sys
from pathlib import Path

import cv2
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import taxonomy as tx  # noqa: E402

LEAK_BITS = 6
PLATE_MIN_SCORE = 0.35
# Nama kelas yang artinya berbeda per sumber.
SOURCE_OVERRIDES = {
    "merged-v4": {"ayam": "Ayam goreng", "ikan": "Ikan goreng", "tempe": "Tempe goreng", "tahu": "Tahu goreng",
                  "telur ceplok": "Telur ceplok", "telur rebus": "Telur rebus", "telur dadar": "Telur dadar"},
    # Separuh "Telur Goreng" di Warteg Enak adalah telur dadar.
    "warteg-enak-v1": {"telur goreng": ("mask", "telur")},
}
# Hidangan yang dihitung SATU item per piring (potongan dan isi lain di piring itu dilebur jadi satu outline).
WHOLE_PLATE_DISHES = {"Siomay", "Batagor"}
SPLITS = ("train", "valid", "test")
# Sumber yang foto tanpa label-nya memang foto negatif. Di sumber lain foto kosong = kelas yang dihapus pembuat
# dataset (mis. donat/kentang di "hujan rintik"), jadi dibuang supaya tidak jadi sinyal "tidak ada" yang salah.
EMPTY_IS_NEGATIVE = {"coco-nonfood", "merged-v4"}
# Foto dibuang bila berisi kelas ini (jeruk busuk dari dataset mutu buah).
DROP_PHOTO = {"pengenalan-kualitas-buah-jeruk-v6-jeruk": {"bad orange"}}
# Batas foto per split: jeruk close-up satu domain akan mendominasi kelas buah dan angka evaluasi.
SOURCE_CAP = {"pengenalan-kualitas-buah-jeruk-v6-jeruk": {"train": 500, "valid": 40, "test": 40}}
# Sumber satu hidangan per foto: lauk/pendamping yang sering ikut terlihat tapi tidak dilabeli (kerupuk di
# gado-gado, kentang di steak) tidak dianggap "tidak ada". Hidangan lain tetap dianggap tidak ada.
# Hanya sumber baru (Desember 2026): sumber lama tetap seperti model sekarang supaya perbandingan adil.
SINGLE_DISH_SOURCES = {"dietary-app-segment-v1", "food-hujan-rintik-v1", "indonesian-traditional-cuisine-v2",
                       "kalori-adi-v16-augmentasi-diubah"}
SIDE_CLASSES = {"Kerupuk", "Sambal", "Lalapan", "Nasi putih", "Kentang goreng", "Telur rebus", "Telur ceplok",
                "Telur dadar", "Perkedel", "Tahu goreng", "Tempe goreng", "Bakwan"}
# Nama file Roboflow sepanjang ini dianggap unik (foto yang sama); nama pendek seperti "11_jpg" tidak.
SPECIFIC_NAME_LEN = 20
# Foto negatif lama dari masakan asing (CAFSD Asia Tengah, FoodBD Bangladesh): tidak ada hidangan yang
# jelas khas Indonesia, jadi kelas-kelas ini dianggap "dilabeli" (= tidak ada) di foto itu. Nasi, telur,
# ayam, gorengan, buah, dll. sengaja tidak dimasukkan karena bisa saja memang ada di foto tersebut.
# (neg-idfood berisi bakso/pempek dan neg-bangka masakan Bangka -> tidak dipakai sebagai negatif.)
DISTINCT_INDONESIAN = {
    "Rendang", "Opor ayam", "Soto", "Rawon", "Gudeg", "Gado-gado", "Bakso", "Pempek", "Siomay", "Batagor",
    "Tempe goreng", "Tempe orek", "Tahu goreng", "Lontong", "Nasi kuning", "Nasi padang", "Mi ayam",
    "Terong balado", "Tumis kangkung", "Capcay", "Kerupuk", "Sambal", "Telur balado", "Martabak manis",
}
NEGATIVE_EXTRA = {"merged-v4/neg-cafsd": DISTINCT_INDONESIAN, "merged-v4/neg-foodbd": DISTINCT_INDONESIAN}
# Sumber tanpa satu box pun (coco-nonfood dari fetch_nonfood.py) tidak ada di `labelled`, jadi fotonya dianggap
# dilabeli untuk SEMUA kelas: tidak ada makanan maupun piring/mangkuk di sana.


def source_key(source: str, img: str) -> str:
    """merged-v4 terdiri dari beberapa sumber lama (awalan nama file "<sumber>__")."""
    if source != "merged-v4":
        return source
    name = Path(img).name
    return "merged-v4/" + (name.split("__", 1)[0] if "__" in name else "indofood")


def map_ann(source: str, raw: str):
    override = SOURCE_OVERRIDES.get(source, {}).get(tx.normalize(raw))
    return override or tx.map_name(raw)


def box_poly(box):
    x0, y0, x1, y1 = box
    return [[x0, y0, x1, y0, x1, y1, x0, y1]]


def poly_area(p) -> float:
    """Luas poligon [x0, y0, x1, y1, ...] (rumus shoelace)."""
    x, y = np.asarray(p[0::2], dtype=np.float64), np.asarray(p[1::2], dtype=np.float64)
    return float(abs(np.dot(x, np.roll(y, -1)) - np.dot(y, np.roll(x, -1))) / 2)


def iou(a, b) -> float:
    ix = max(0.0, min(a[2], b[2]) - max(a[0], b[0]))
    iy = max(0.0, min(a[3], b[3]) - max(a[1], b[1]))
    inter = ix * iy
    union = (a[2] - a[0]) * (a[3] - a[1]) + (b[2] - b[0]) * (b[3] - b[1]) - inter
    return inter / union if union > 0 else 0.0


def dhash(image) -> int:
    """Sama dengan autolabel.py (hash yang tersimpan di JSONL)."""
    a = np.asarray(image.convert("L").resize((9, 8)), dtype=np.int16)
    bits = (a[:, 1:] > a[:, :-1]).flatten()
    return int("".join("1" if b else "0" for b in bits), 2)


def dihedral_hashes(path: str) -> list[int]:
    """dHash 7 versi flip/rotasi 90 derajat (tanpa versi asli): salinan augmentasi di train sering begitu."""
    from PIL import Image, ImageOps
    with Image.open(path) as im:
        image = ImageOps.exif_transpose(im).convert("RGB")
    rots = [image, image.transpose(Image.Transpose.ROTATE_90), image.transpose(Image.Transpose.ROTATE_180),
            image.transpose(Image.Transpose.ROTATE_270)]
    variants = rots[1:] + [r.transpose(Image.Transpose.FLIP_LEFT_RIGHT) for r in rots]
    return [dhash(v) for v in variants]


def rf_base(img: str) -> str | None:
    stem = Path(img).stem
    return stem.rsplit(".rf.", 1)[0] if ".rf." in stem else None


def hamming(arr: np.ndarray, h: int) -> np.ndarray:
    x = np.bitwise_xor(arr, np.uint64(h))
    return np.unpackbits(x.view(np.uint8).reshape(-1, 8), axis=1).sum(1)


def _center_in(box, region) -> bool:
    cx, cy = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
    return region[0] <= cx <= region[2] and region[1] <= cy <= region[3]


def merge_whole_plate(items, raw_polys):
    """Lebur tiap piring WHOLE_PLATE_DISHES jadi satu item; `raw_polys` = [(box, polys)] semua anotasi mentah."""
    for d in sorted(WHOLE_PLATE_DISHES):
        pieces = [it for it in items if it[0] == d]
        if not pieces:
            continue
        conts = [it for it in items if it[0] in tx.SCALE_CLASSES]
        groups: dict[int, list] = {}  # indeks container -> potongan; -1 = lepas
        for pc in pieces:
            cands = [i for i, c in enumerate(conts) if _center_in(pc[1], c[1])]
            k = min(cands, key=lambda i: (conts[i][1][2] - conts[i][1][0]) * (conts[i][1][3] - conts[i][1][1])) if cands else -1
            groups.setdefault(k, []).append(pc)
        drop, new = {id(pc) for pc in pieces}, []
        for k, pcs in groups.items():
            region = conts[k][1] if k >= 0 else [min(b[0] for _, b, _ in pcs), min(b[1] for _, b, _ in pcs),
                                                 max(b[2] for _, b, _ in pcs), max(b[3] for _, b, _ in pcs)]
            parts = [it for it in items if it[0] != d and it[0] not in tx.SCALE_CLASSES and _center_in(it[1], region)]
            drop |= {id(it) for it in parts}
            polys = [q for _, _, ps in pcs + parts for q in ps]
            polys += [q for b, ps in raw_polys if _center_in(b, region) for q in ps]
            pts = np.array([[q[i], q[i + 1]] for q in polys for i in range(0, len(q) - 1, 2)], dtype=np.float32)
            hull = cv2.convexHull(pts).reshape(-1, 2)
            flat = [round(float(v), 1) for pt in hull for v in pt]
            box = [round(float(hull[:, 0].min()), 1), round(float(hull[:, 1].min()), 1),
                   round(float(hull[:, 0].max()), 1), round(float(hull[:, 1].max()), 1)]
            new.append((d, box, [flat]))
        items = [it for it in items if id(it) not in drop] + new
    return items


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--labels", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--min-train", type=int, default=80)
    args = p.parse_args()

    records = []
    unknown = collections.Counter()
    for f in sorted(args.labels.glob("*.jsonl")):
        source = f.stem
        for line in f.read_text(encoding="utf-8").splitlines():
            rec = json.loads(line)
            if rec.get("dup") or "anns" not in rec:
                continue
            if not rec["anns"] and source not in EMPTY_IS_NEGATIVE:
                continue
            if any(tx.normalize(a["name"]) in DROP_PHOTO.get(source, ()) for a in rec["anns"]):
                continue
            rec["source"] = source_key(source, rec["img"])
            items, groups = [], set()
            for a in rec["anns"]:
                m = map_ann(source, a["name"])
                if m is None:
                    unknown[f"{source}:{tx.normalize(a['name'])}"] += 1
                elif m == tx.IGNORE:
                    continue
                elif isinstance(m, tuple):
                    groups.add(m[1])
                else:
                    items.append((m, a["box"], a.get("poly") or box_poly(a["box"])))
            for pl in rec.get("plates", []):
                if pl.get("score", 1) >= PLATE_MIN_SCORE:
                    name = "Piring" if pl["name"] == "plate" else "Mangkuk"
                    if not any(n == name and iou(b, pl["box"]) > 0.7 for n, b, _ in items):
                        items.append((name, pl["box"], pl.get("poly") or box_poly(pl["box"])))
            raw_polys = [(a["box"], a.get("poly") or box_poly(a["box"])) for a in rec["anns"]]
            items = merge_whole_plate(items, raw_polys)
            rec["items"], rec["groups"] = items, groups
            records.append(rec)

    # Batas foto per sumber/split (urutan hash: deterministik).
    capped = collections.Counter()
    for src, caps in SOURCE_CAP.items():
        for split, cap in caps.items():
            group = sorted((r for r in records if r["source"] == src and r["split"] == split), key=lambda r: r["hash"])
            drop = {id(r) for r in group[cap:]}
            capped[f"{src}/{split}"] = len(drop)
            records = [r for r in records if id(r) not in drop]

    # Kelas yang dilabeli tiap sumber (data-driven).
    per_source = collections.defaultdict(collections.Counter)
    for r in records:
        for name, _, _ in r["items"]:
            per_source[r["source"]][name] += 1
    labelled = {s: ({n for n, c in cnt.items() if c >= 5} - (SIDE_CLASSES if s in SINGLE_DISH_SOURCES else set()))
                | tx.SCALE_CLASSES | NEGATIVE_EXTRA.get(s, set())
                for s, cnt in per_source.items()}
    assert all(n in tx.NAMES for v in NEGATIVE_EXTRA.values() for n in v)

    # Anti-bocor: valid/test yang mirip foto train dibuang, juga versi flip/rotasi 90 derajat-nya dan foto dengan
    # nama file Roboflow unik yang sama dengan foto train (salinan augmentasi rotasi bebas/noise lolos dari dHash).
    train_hashes = np.array([r["hash"] for r in records if r["split"] == "train"], dtype=np.uint64)
    train_names = {b for r in records if r["split"] == "train" and (b := rf_base(r["img"])) and len(b) >= SPECIFIC_NAME_LEN}
    kept, leaked = [], collections.Counter()

    def near(h: int) -> bool:
        return bool(len(train_hashes)) and hamming(train_hashes, h).min() <= LEAK_BITS

    for r in records:
        if r["split"] != "train":
            if near(r["hash"]):
                leaked["dhash"] += 1
                continue
            if rf_base(r["img"]) in train_names:
                leaked["name"] += 1
                continue
            if any(near(h) for h in dihedral_hashes(r["img"])):
                leaked["flip_rot90"] += 1
                continue
        kept.append(r)

    train_count = collections.Counter(n for r in kept if r["split"] == "train" for n, _, _ in r["items"])
    classes = [n for n in tx.NAMES if train_count[n] >= args.min_train]
    dropped_classes = {n: train_count[n] for n in tx.NAMES if n not in classes}
    cid = {n: i for i, n in enumerate(classes)}

    if args.out.exists():
        shutil.rmtree(args.out)
    coco = {s: {"images": [], "annotations": [],
                "categories": [{"id": i, "name": n, "supercategory": "makanan"} for i, n in enumerate(classes)]}
            for s in SPLITS}
    masks: dict[str, dict[str, list[int]]] = {s: {} for s in SPLITS}
    counts = {s: collections.Counter() for s in SPLITS}
    next_img, next_ann = 1, 1
    for r in kept:
        split = r["split"]
        src = Path(r["img"])
        stem = f"{r['source'].replace('/', '-')}__{src.stem}"[:150]
        dst = args.out / split / f"{stem}{src.suffix.lower()}"
        dst.parent.mkdir(parents=True, exist_ok=True)
        if not dst.exists():
            try:
                os.link(src, dst)
            except OSError:
                shutil.copy2(src, dst)
        image_id = next_img
        next_img += 1
        coco[split]["images"].append({"id": image_id, "file_name": dst.name, "width": r["w"], "height": r["h"]})
        for name, box, polys in r["items"]:
            if name not in cid:
                continue
            x0, y0, x1, y1 = box
            polys = [p for p in polys if len(p) >= 6]
            if not polys:
                polys = box_poly(box)
            area = sum(poly_area(p) for p in polys) or (x1 - x0) * (y1 - y0)
            coco[split]["annotations"].append({
                "id": next_ann, "image_id": image_id, "category_id": cid[name], "iscrowd": 0,
                "bbox": [round(x0, 1), round(y0, 1), round(x1 - x0, 1), round(y1 - y0, 1)],
                "area": round(area, 1), "segmentation": polys})
            next_ann += 1
            counts[split][name] += 1
        lab = set(labelled.get(r["source"], set(classes)))
        for g in r["groups"]:
            lab -= set(tx.MASK_GROUPS[g])
        lab |= {n for n, _, _ in r["items"]}  # kelas yang benar-benar digambar di foto ini selalu dihitung
        if lab != set(classes):
            masks[split][str(image_id)] = sorted(cid[n] for n in lab if n in cid)
    for s in SPLITS:
        (args.out / s).mkdir(parents=True, exist_ok=True)
        (args.out / s / "_annotations.coco.json").write_text(json.dumps(coco[s]), encoding="utf-8")
    (args.out / "class_masks.json").write_text(json.dumps({"classes": classes, **masks}), encoding="utf-8")
    report = {
        "classes": classes,
        "food_ids": {n: tx.FOOD_IDS[n] for n in classes},
        "dropped_classes_lt_min": dropped_classes,
        "images": {s: len(coco[s]["images"]) for s in SPLITS},
        "boxes": {s: dict(counts[s].most_common()) for s in SPLITS},
        "leaked_dropped": dict(leaked),
        "capped": dict(capped),
        "labelled_by_source": {s: sorted(v) for s, v in labelled.items()},
        "unknown_names": dict(unknown.most_common(80)),
        "masked_images": {s: len(masks[s]) for s in SPLITS},
    }
    (args.out / "report.json").write_text(json.dumps(report, indent=1, ensure_ascii=False), encoding="utf-8")
    print(f"{len(classes)} kelas; foto {report['images']}; valid/test bocor dibuang {dict(leaked)}; "
          f"foto dengan label sebagian {dict((s, len(masks[s])) for s in SPLITS)}")
    print("kelas dibuang (<min):", dropped_classes, "| dibatasi:", dict(capped))
    print("box train:", dict(counts["train"].most_common()))
    print("nama tak dikenal teratas:", dict(unknown.most_common(25)))


if __name__ == "__main__":
    main()
