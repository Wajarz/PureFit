"""Foto BUKAN makanan dari COCO 2017 (kucing, anjing, orang, ruangan) sebagai contoh negatif.

    .venv/Scripts/python -I -X utf8 scripts/fetch_nonfood.py --zip data/raw/coco2017/annotations_trainval2017.zip \
        --out data/raw/coco2017/nonfood --labels data/labels

Tanpa ini model hanya pernah melihat foto makanan, jadi kucing krem yang bulat bisa ditebak "Bubur ayam".

- Lisensi: hanya CC BY 2.0, "No known copyright restrictions", atau karya Pemerintah AS (aplikasi akan
  dijual; foto COCO lain ada yang NonCommercial). Sumber tiap foto: <out>/attribution.csv.
- Dibuang: foto dengan makanan COCO, mangkuk/gelas/alat makan, meja makan, dapur, atau caption yang
  menyebut makanan/minuman (makanan Indonesia tidak dilabeli di COCO, jadi caption ikut menyaring).
- Kucing & anjing hanya yang besar di foto (>= 10% luas): itulah yang tertukar dengan hidangan.
- Hasil: data/labels/coco-nonfood.jsonl (format autolabel, tanpa anotasi). build_coco.py menganggap sumber
  tanpa satu box pun "dilabeli untuk semua kelas", jadi loss mengajarkan: tidak ada makanan/piring di sini.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import io
import json
import re
import time
import urllib.request
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image

OK_LICENSES = {4: "Attribution License", 7: "No known copyright restrictions", 8: "United States Government Work"}
# COCO: gelas wine, cangkir, garpu, pisau, sendok, mangkuk, 10 makanan, meja makan, microwave, oven, pemanggang,
# wastafel, kulkas.
EXCLUDE_CATS = {46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 67, 78, 79, 80, 81, 82}
EXCLUDE_NAMES = {"wine glass", "cup", "fork", "knife", "spoon", "bowl", "banana", "apple", "sandwich", "orange",
                 "broccoli", "carrot", "hot dog", "pizza", "donut", "cake", "dining table", "microwave", "oven",
                 "toaster", "sink", "refrigerator"}
FOOD_WORDS = re.compile(
    r"\b(food|foods|eat|eats|eating|ate|meal|meals|plate|plates|dish|dishes|bowl|bowls|rice|noodles?|soup|bread|"
    r"cake|fruits?|vegetables?|veggies?|snacks?|dinner|lunch|breakfast|kitchen|restaurant|pizza|sandwich|donuts?|"
    r"doughnuts?|cookies?|meat|chicken|eggs?|bananas?|apples?|oranges?|broccoli|carrots?|hot ?dogs?|burgers?|fries|"
    r"dessert|cheese|pastry|pie|sauce|porridge|cereal|feeding|treats?|cups?|mugs?|drinks?|drinking|coffee|tea|"
    r"wine|beer|bottles?|table|tray|counter|cooking|chef|bakery|market)\b")
CAT, DOG, PERSON = 17, 18, 1
QUOTA = {"cat": 500, "dog": 300, "person": 300, "other": 400}
ANN_RE = re.compile(rb'"image_id": ?(\d+), ?"bbox": ?\[([^\]]*)\], ?"category_id": ?(\d+)')
UA = {"User-Agent": "dataset-fetch"}


def dhash(image: Image.Image) -> int:
    """Sama dengan autolabel.dhash (tidak diimpor: autolabel memuat SAM/torch)."""
    a = np.asarray(image.convert("L").resize((9, 8)), dtype=np.int16)
    bits = (a[:, 1:] > a[:, :-1]).flatten()
    return int("".join("1" if b else "0" for b in bits), 2)


def parse_anns(raw: bytes) -> dict[int, list[tuple[int, float]]]:
    """image_id -> [(category_id, luas bbox)], dibaca dengan regex (instances_train2017.json 448 MB)."""
    out: dict[int, list[tuple[int, float]]] = {}
    for m in ANN_RE.finditer(raw):
        _, _, w, h = (float(v) for v in m.group(2).split(b","))
        out.setdefault(int(m.group(1)), []).append((int(m.group(3)), w * h))
    return out


def split_of(image_id: int) -> str:
    v = int(hashlib.md5(str(image_id).encode()).hexdigest(), 16) % 10
    return "test" if v == 0 else "valid" if v == 1 else "train"


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--zip", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--labels", type=Path, required=True)
    p.add_argument("--threads", type=int, default=12)
    args = p.parse_args()

    z = zipfile.ZipFile(args.zip)
    # Cek parser regex terhadap json.load pada file val yang kecil.
    val = json.loads(z.read("annotations/instances_val2017.json"))
    want = sorted((a["image_id"], a["category_id"]) for a in val["annotations"])
    got = sorted((i, c) for i, v in parse_anns(z.read("annotations/instances_val2017.json")).items() for c, _ in v)
    assert got == want, f"parser regex tidak cocok ({len(got)} vs {len(want)})"
    lic = {x["id"]: x["name"] for x in val["licenses"]}
    assert all(lic[k] == v for k, v in OK_LICENSES.items()), lic
    cat_names = {c["id"]: c["name"] for c in val["categories"]}
    assert {cat_names.get(i) for i in EXCLUDE_CATS} == EXCLUDE_NAMES, {i: cat_names.get(i) for i in EXCLUDE_CATS}
    del val

    raw = z.read("annotations/instances_train2017.json")
    anns = parse_anns(raw)
    images = {}
    for m in re.finditer(rb'\{"license": ?(\d+), ?"file_name": ?"([^"]+)", ?"coco_url": ?"([^"]+)", ?"height": ?(\d+), '
                         rb'?"width": ?(\d+),[^{}]*?"flickr_url": ?"([^"]*)", ?"id": ?(\d+)\}', raw):
        images[int(m.group(7))] = {"license": int(m.group(1)), "file": m.group(2).decode(), "url": m.group(3).decode(),
                                   "h": int(m.group(4)), "w": int(m.group(5)), "flickr": m.group(6).decode()}
    del raw
    assert len(images) == 118287, f"jumlah foto train2017 {len(images)}"
    captions: dict[int, list[str]] = {}
    for c in json.loads(z.read("annotations/captions_train2017.json"))["annotations"]:
        captions.setdefault(c["image_id"], []).append(c["caption"].lower())

    buckets: dict[str, list[int]] = {k: [] for k in QUOTA}
    for iid, im in images.items():
        a = anns.get(iid, [])
        cats = {c for c, _ in a}
        if im["license"] not in OK_LICENSES or cats & EXCLUDE_CATS:
            continue
        if any(FOOD_WORDS.search(t) for t in captions.get(iid, [])):
            continue
        big = lambda k: max((ar for c, ar in a if c == k), default=0) >= 0.1 * im["w"] * im["h"]  # noqa: E731
        key = "cat" if big(CAT) else "dog" if big(DOG) else "person" if PERSON in cats else "other"
        if key == "other" and cats & {CAT, DOG}:
            continue  # kucing/anjing kecil: bukan kasus yang dicari, juga bukan "foto biasa"
        buckets[key].append(iid)
    picked = []
    for key, ids in buckets.items():
        ids.sort(key=lambda i: hashlib.md5(f"nf{i}".encode()).hexdigest())
        picked += [(key, i) for i in ids[: QUOTA[key]]]
        print(f"{key}: {len(ids)} kandidat, diambil {min(len(ids), QUOTA[key])}", flush=True)

    def fetch(item):
        key, iid = item
        im = images[iid]
        dst = args.out / split_of(iid) / im["file"]
        if not dst.exists():
            for attempt in range(5):
                try:
                    with urllib.request.urlopen(urllib.request.Request(im["url"], headers=UA), timeout=60) as r:
                        data = r.read()
                    Image.open(io.BytesIO(data)).verify()
                    break
                except Exception as e:  # noqa: BLE001 - jaringan / file rusak: coba lagi
                    if attempt == 4:
                        print(f"gagal {im['url']}: {e}", flush=True)
                        return None
                    time.sleep(3 * (attempt + 1))
            dst.parent.mkdir(parents=True, exist_ok=True)
            dst.write_bytes(data)
        with Image.open(dst) as img:
            w, h = img.size
            return key, iid, dst, w, h, dhash(img)

    rows = []
    with ThreadPoolExecutor(args.threads) as ex:
        for n, res in enumerate(ex.map(fetch, picked), 1):
            if res:
                rows.append(res)
            if n % 100 == 0:
                print(f"{n}/{len(picked)} foto", flush=True)
    args.labels.mkdir(parents=True, exist_ok=True)
    with open(args.labels / "coco-nonfood.jsonl", "w", encoding="utf-8") as fh:
        for _, iid, dst, w, h, hv in rows:
            fh.write(json.dumps({"img": str(dst.resolve()), "split": split_of(iid), "w": w, "h": h, "hash": hv,
                                 "anns": [], "plates": []}) + "\n")
    with open(args.out / "attribution.csv", "w", newline="", encoding="utf-8") as fh:
        wr = csv.writer(fh)
        wr.writerow(["file", "group", "license", "flickr_photo", "coco_url"])
        for key, iid, dst, _, _, _ in rows:
            im = images[iid]
            photo = re.search(r"/(\d+)_", im["flickr"])
            wr.writerow([dst.name, key, OK_LICENSES[im["license"]],
                         f"https://www.flickr.com/photo.gne?id={photo.group(1)}" if photo else im["flickr"], im["url"]])
    per = {s: sum(split_of(i) == s for _, i, *_ in rows) for s in ("train", "valid", "test")}
    print(f"selesai: {len(rows)} foto {per}; label: {args.labels / 'coco-nonfood.jsonl'}")


if __name__ == "__main__":
    main()
