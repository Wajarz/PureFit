"""Gabungkan indofood-yolo (13 kelas) dengan sumber data baru menjadi satu dataset YOLO.

    .venv/Scripts/python -I scripts/build_dataset.py --raw data/raw --out data/merged
    .venv/Scripts/python -I scripts/build_dataset.py --raw data/raw --out data/eval-lefood --lefood
    .venv/Scripts/python -I scripts/build_dataset.py --raw data/raw --out data/eval-idfood-hard --idfood-hard data/merged

Unduh sumbernya dulu dengan scripts/fetch_sources.py. Hasil:
    <out>/data.yaml                 19 kelas; 0-12 = indofood-yolo (indeks TIDAK berubah)
    <out>/{train,valid,test}/images|labels
    <out>/sources.json              jumlah foto per sumber & split + lisensinya

Nama file diberi awalan sumber (`mbg__`, `foodbd__`, `cafsd__`) supaya evaluasi
bisa dipecah per sumber (metrics.source_of). Foto negatif ("makanan lain":
makanan di luar daftar kelas) disimpan dengan file label KOSONG dan awalan
`neg-<sumber>__`.

Aturan pemetaan kelas per sumber ada di konstanta di bawah. Prinsipnya:
- kelas sumber yang sama dengan kelas kita -> dipetakan (mis. `rice` -> Nasi Putih,
  `french fries` -> French Fries);
- kelas yang jelas bukan kelas kita (buah, sayur, roti, susu, ...) -> dibiarkan
  tanpa box (latar);
- kelas yang MIRIP kelas kita tapi tidak sama (sup ~ soto, sate daging ~ sate,
  kari ayam ~ ayam goreng, mi kuah ~ mi goreng, ...) -> seluruh foto dibuang,
  supaya model tidak diajari bahwa makanan itu "latar".
"""
from __future__ import annotations

import argparse
import collections
import hashlib
import json
import os
import random
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import yolo_data  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
OLD_CLASSES = ["Ayam", "Burger", "French Fries", "Gado-gado", "Ikan", "Mie Goreng", "Nasi Goreng",
               "Nasi Padang", "Pizza", "Rawon", "Rendang", "Sate", "Soto"]
NEW_CLASSES = ["Nasi Putih", "Tempe", "Tahu", "Telur Ceplok", "Telur Rebus", "Telur Dadar"]
CLASSES = OLD_CLASSES + NEW_CLASSES
C = {name: i for i, name in enumerate(CLASSES)}
DROP = "drop"  # seluruh foto dibuang
# Sumber yang hanya melabeli sebagian kelas. Foto indofood memperlihatkan nasi/telur/tahu/
# tempe tanpa label; untuk kelas itu foto indofood tidak boleh dianggap "tidak ada"
# (train.py menutup loss klasifikasinya). Sumber lain dilabeli lengkap untuk 19 kelas.
PARTIAL_LABELS = {"indofood": OLD_CLASSES}

LICENSES = {
    "indofood": "MIT (anotasi: github.com/justwriteandtest/indonesian-food-detection-dataset-YOLO-; "
                "gambar: Kaggle rizkyyk/dataset-food-classification, MIT menurut pengunggah)",
    "mbg": "CC BY 4.0 (Roboflow Universe charladinna-bbx/deteksi_mbg v8, salinan ekspor di "
           "github.com/Adammalzx/Deteksi-Gizi-MBG-CNN)",
    "foodbd": "CC BY 4.0 (FoodBD, Mendeley Data doi:10.17632/xh3ghf3jbg.2)",
    "cafsd": "CC BY 4.0 (Central Asian Food Scenes Dataset, ISSAI)",
    "idfood": "CC BY 4.0 (Indonesian Food Image, Mendeley Data doi:10.17632/vtjd68bmwt.1)",
    "bangka": "CC BY 4.0 (Dataset Makanan Khas Daerah Kep. Bangka Belitung, Mendeley Data doi:10.17632/mxcd27nh33.1)",
    "lefood": "CC BY 4.0 (LeFood-Set, Mendeley Data doi:10.17632/cchsk79jkt.1)",
    "rfindo": "CC BY 4.0 (Roboflow Universe yolo-obopn/indonesia-food-tjvly v1, diekspor manual)",
}

# --- deteksi_mbg (ompreng Makan Bergizi Gratis; label poligon) -------------------
MBG_MAP = {"ayam": C["Ayam"], "mie": C["Mie Goreng"], "nasi": C["Nasi Putih"], "tempe": C["Tempe"],
           "tahu": C["Tahu"], "kentang": DROP}  # kentang: kadang goreng, kadang balado -> ragu
MBG_EGG = {"ceplok": C["Telur Ceplok"], "rebus": C["Telur Rebus"], "dadar": C["Telur Dadar"], "puyuh_buang": DROP}

# --- FoodBD (makanan Bangladesh, foto HP; label poligon) -------------------------
FOODBD_MAP = {"rice": C["Nasi Putih"], "egg-boiled": C["Telur Rebus"], "egg": DROP}
FOODBD_AMBIGUOUS = {"chicken", "fish", "beef", "kabab", "noodles", "biriyani", "khichuri", "potato", "puffed-rice"}
# `egg-poached` di FoodBD berisi telur dadar (omelet) DAN telur ceplok. Dipisah dengan porsi
# piksel putih (putih telur) di dalam poligon; nilai tengah = ragu -> foto dibuang.
OMELETTE_MAX_WHITE = 0.03
FRIED_EGG_MIN_WHITE = 0.40
FOODBD_CAPS = {"train": (600, 150), "valid": (120, 40), "test": (120, 40)}  # (positif, negatif)

# --- CAFSD (makanan Asia Tengah; label box) ---------------------------------------
CAFSD_MAP = {"rice": C["Nasi Putih"], "fried eggs": C["Telur Ceplok"], "boiled eggs": C["Telur Rebus"],
             "french fries": C["French Fries"], "pizza": C["Pizza"], "hamburger": C["Burger"],
             "fried chicken": C["Ayam"], "wings": C["Ayam"], "fried fish": C["Ikan"], "egg product": DROP}
CAFSD_SELECT = {"rice", "fried eggs", "boiled eggs", "egg product"}
CAFSD_AMBIGUOUS = {
    "plov", "lagman-fried", "lagman-w-soup", "noodles soup", "meat based soup", "shorpa", "shorpa chicken",
    "soup-plain", "bean soup", "borsch", "seafood soup", "vegetable soup", "beef shashlyk", "beef shashlyk-v",
    "chicken shashlyk", "chicken shashlyk-v", "minced meat shashlyk", "boiled chicken", "fish", "smoked fish",
    "sushi", "sushi fish", "sushi nori", "nuggets", "fried meat", "cooked food based on meat",
    "cooked food meat with vegetables", "boiled meat", "kuyrdak", "ribs", "cutlet", "pasta",
    "cereal based cooked food", "salad with fried meat veggie", "casserole with meat and vegetables", "sandwich",
    "potatoes", "onion rings", "hachapuri", "seafood", "porridge", "okroshka", "shelpek"}
CAFSD_NEGATIVES = {"train": 350, "valid": 80, "test": 80}

# --- Roboflow "Indonesia Food" (yolo-obopn, v1; perlu login -> diekspor manual) -------
# Foto satu/beberapa hidangan; ayam/ikan bakar dipetakan ke Ayam/Ikan karena foto yang
# sama di indofood-yolo juga dilabeli begitu. Kelas lain (bakso, capcay, donat, puding,
# roti, sayur sop, tumis kangkung, kentang rebus) = latar -> foto tanpa kelas kita
# menjadi contoh negatif.
RFINDO_MAP = {"Ayam Goreng": C["Ayam"], "Ayam Bakar": C["Ayam"], "Ikan Goreng": C["Ikan"], "Ikan Bakar": C["Ikan"],
              "Kentang Goreng": C["French Fries"], "Nasi Putih": C["Nasi Putih"], "Rendang": C["Rendang"],
              "Sate": C["Sate"], "Tahu Goreng": C["Tahu"], "Tempe Goreng": C["Tempe"],
              "Telur Ceplok": C["Telur Ceplok"], "Telur Dadar": C["Telur Dadar"], "Telur Rebus": C["Telur Rebus"]}
DUPLICATE_MAX_BITS = 4  # dHash 64-bit; foto valid/test semirip ini dengan foto lain dibuang

# --- Negatif dari foto makanan Indonesia lain (tanpa label) ------------------------
# Indeks (setelah diacak dengan Random(0)) yang dibuang karena ada telur/tahu/nasi di foto;
# diperiksa manual dari lembar kontak.
IDFOOD_NEGATIVES = {
    "bakso": {"take": 96, "skip": {1, 2, 11, 19, 20, 21, 24, 25, 26, 33, 38,
                                   48, 64, 65, 67, 68, 70, 74, 80, 81, 84, 91, 92, 94}},
    "pempek": {"take": 96, "skip": {2, 3, 7, 14, 25, 36, 39, 43, 49, 57, 68, 69, 76, 77, 78, 92, 93}},
}
BANGKA_NEGATIVES = {"martabak bangka": 30, "otak-otak": 30, "sambelingkung": 30, "bong li piang": 30, "Rusip": 30}

# --- Positif dari "Indonesian Food Image" (foto per folder, box otomatis) ---------
# Kelas dari nama folder, posisi box dari model sebelumnya (scripts/pseudo_label_folders.py ->
# data_sources/idfood_boxes.json). Tujuannya variasi foto hidangan yang tadinya sedikit
# (Nasi Goreng ~80 foto train, Rendang ~75), terutama supaya Nasi Goreng tidak hampir seri
# dengan Rendang/Nasi Padang. Hanya hidangan utama yang diberi box; lauk/pendamping yang
# bisa ikut terlihat (ayam, ikan, sate, nasi, telur, tempe, tahu, kentang) tidak diberi
# sinyal (partial label), sedangkan hidangan lain yang mirip (Rendang, Nasi Padang, ...)
# tetap belajar "bukan ini".
IDFOOD_POSITIVES = {"nasi_goreng": 260, "rendang": 240, "soto": 150, "rawon": 150, "sate": 150,
                    "gado_gado": 150}  # folder -> maks. foto train
IDFOOD_EVAL_CAP = 40  # maks. foto per folder di valid dan di test
# Box dengan skor model < 0,25 sering hanya menutupi sebagian hidangan, piring samping, atau
# foto kemasan (diperiksa di lembar kontak), jadi foto seperti itu tidak dipakai.
IDFOOD_MIN_SCORE = 0.25
IDFOOD_COMPANIONS = {"Ayam", "Ikan", "Sate", "French Fries", *NEW_CLASSES}
IDFOOD_EXTRA_UNLABELED = {"rendang": {"Nasi Padang"}}  # rendang sering disajikan sebagai nasi padang

# --- LeFood-Set (hanya evaluasi; foto satu hidangan, tanpa box) --------------------
LEFOOD_POSITIVE = {"001": "Nasi Putih", "015": "Telur Ceplok", "028": "Tempe", "029": "Tempe", "025": "Tahu",
                   "030": "Tahu", "026": "Tahu", "009": "Telur Rebus"}
LEFOOD_NEGATIVE = {"004", "017", "018", "019", "020", "021", "022", "024", "032", "034", "035", "037", "038",
                   "039", "040", "041", "042", "044", "045", "046", "047", "048", "049"}


def split_of(key: str, valid: float = 0.15, test: float = 0.15) -> str:
    h = int(hashlib.sha1(key.encode("utf-8")).hexdigest()[:8], 16) / 0xFFFFFFFF
    return "test" if h < test else "valid" if h < test + valid else "train"


def parse_lines(path: Path) -> list[tuple[int, list[float]]]:
    """Baris label YOLO (box 4 angka ATAU poligon) -> [(kelas, koordinat)]."""
    rows = []
    if not path.exists():
        return rows
    for raw in path.read_text(encoding="utf-8").splitlines():
        parts = raw.split()
        if len(parts) < 5:
            continue
        coords = [float(v) for v in parts[1:]]
        if len(coords) != 4 and len(coords) % 2:
            continue
        rows.append((int(float(parts[0])), coords))
    return rows


def to_box(coords: list[float]) -> tuple[float, float, float, float] | None:
    """Box (cx, cy, w, h) dari box YOLO atau poligon; dipotong ke 0-1."""
    if len(coords) == 4:
        cx, cy, w, h = coords
        x0, y0, x1, y1 = cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2
    else:
        xs, ys = coords[0::2], coords[1::2]
        x0, y0, x1, y1 = min(xs), min(ys), max(xs), max(ys)
    x0, y0 = max(x0, 0.0), max(y0, 0.0)
    x1, y1 = min(x1, 1.0), min(y1, 1.0)
    if x1 - x0 <= 1e-3 or y1 - y0 <= 1e-3:
        return None
    return ((x0 + x1) / 2, (y0 + y1) / 2, x1 - x0, y1 - y0)


def find_image(folder: Path, stem: str) -> Path | None:
    for suffix in (".jpg", ".jpeg", ".png", ".JPG", ".JPEG", ".webp"):
        p = folder / f"{stem}{suffix}"
        if p.exists():
            return p
    return None


class Writer:
    def __init__(self, out: Path):
        self.out = out
        self.counts: dict = collections.defaultdict(lambda: collections.Counter())
        self.objects: dict = collections.defaultdict(lambda: collections.Counter())
        for split in ("train", "valid", "test"):
            (out / split / "images").mkdir(parents=True, exist_ok=True)
            (out / split / "labels").mkdir(parents=True, exist_ok=True)

    def add(self, source: str, split: str, name: str, image: Path, boxes: list[tuple[int, tuple]]) -> None:
        stem = f"{source}__{name}" if source != "indofood" else name
        dst = self.out / split / "images" / f"{stem}{image.suffix.lower()}"
        if not dst.exists():
            try:
                os.link(image, dst)
            except OSError:
                shutil.copy2(image, dst)
        lines = [f"{cls} {cx:.6f} {cy:.6f} {w:.6f} {h:.6f}" for cls, (cx, cy, w, h) in boxes]
        (self.out / split / "labels" / f"{stem}.txt").write_text("\n".join(lines) + ("\n" if lines else ""),
                                                                 encoding="utf-8")
        self.counts[source][split] += 1
        for cls, _ in boxes:
            self.objects[source][CLASSES[cls]] += 1


def map_boxes(rows, names, mapping, ambiguous=frozenset(), override=None):
    """Kembalikan list box terpetakan, atau None jika foto harus dibuang."""
    boxes = []
    for k, (cls, coords) in enumerate(rows):
        name = names[cls]
        if name in ambiguous:
            return None
        target = override(k, name, coords) if override else None
        if target is None:
            target = mapping.get(name)
        if target == DROP:
            return None
        if target is None:
            continue
        box = to_box(coords)
        if box:
            boxes.append((target, box))
    return boxes


def add_indofood(w: Writer, raw: Path) -> None:
    root = raw / "indofood-yolo"
    assert yolo_data.read_class_names(root / "data.yaml") == OLD_CLASSES, "urutan kelas indofood berubah"
    for split in ("train", "valid", "test"):
        for s in yolo_data.load_split(root, split):
            w.add("indofood", split, s.image.stem, s.image,
                  [(b.cls, (b.cx, b.cy, b.w, b.h)) for b in s.boxes])


def add_mbg(w: Writer, raw: Path) -> None:
    import re

    root = raw / "mbg"
    names = yolo_data.read_class_names(root / "data.yaml")
    eggs = json.loads((ROOT / "data_sources" / "mbg_telur.json").read_text(encoding="utf-8"))["telur"]
    for split in ("train", "valid", "test"):
        for label in sorted((root / split / "labels").glob("*.txt")):
            image = find_image(root / split / "images", label.stem)
            if image is None:
                continue
            group = re.sub(r"\.rf\.[0-9a-f]+$", "", label.stem)

            def egg(_k, name, _coords, group=group, split=split):
                return MBG_EGG[eggs[f"{split}/{group}"]] if name == "telur" else None

            boxes = map_boxes(parse_lines(label), names, MBG_MAP, override=egg)
            if boxes:
                w.add("mbg", split, label.stem, image, boxes)


def has_horizontal_bars(image: Image.Image) -> bool:
    """Foto lanskap yang di-letterbox (pita hitam atas-bawah): label FoodBD-nya tidak pas."""
    small = np.asarray(image.convert("L").resize((128, 128)))
    return bool(small[:6].mean() < 8 and small[-6:].mean() < 8)


def white_share(image: Image.Image, coords: list[float]) -> float:
    mask = Image.new("L", image.size, 0)
    ImageDraw.Draw(mask).polygon(
        [(coords[j] * image.width, coords[j + 1] * image.height) for j in range(0, len(coords), 2)], fill=1)
    m = np.asarray(mask).astype(bool)
    if m.sum() < 50:
        return 0.5  # terlalu kecil -> ragu
    hsv = np.asarray(image.convert("HSV")).astype(np.float32) / 255.0
    s, v = hsv[..., 1][m], hsv[..., 2][m]
    return float(((v > 0.72) & (s < 0.22)).mean())


def add_foodbd(w: Writer, raw: Path) -> None:
    root = raw / "foodbd"
    names = yolo_data.read_class_names(root / "data.yaml")
    for split in ("train", "valid", "test"):
        positives, negatives = [], []
        for label in sorted((root / split / "labels").glob("*.txt")):
            image_path = find_image(root / split / "images", label.stem)
            if image_path is None:
                continue
            rows = parse_lines(label)
            if not rows:
                continue
            with Image.open(image_path) as im:
                image = im.convert("RGB")
            if has_horizontal_bars(image):
                continue

            def egg(_k, name, coords, image=image):
                if name != "egg-poached":
                    return None
                share = white_share(image, coords)
                if share < OMELETTE_MAX_WHITE:
                    return C["Telur Dadar"]
                return C["Telur Ceplok"] if share >= FRIED_EGG_MIN_WHITE else DROP

            boxes = map_boxes(rows, names, FOODBD_MAP, FOODBD_AMBIGUOUS, override=egg)
            if boxes is None:
                continue
            key = hashlib.sha1(label.stem.encode()).hexdigest()
            (positives if boxes else negatives).append((key, label.stem, image_path, boxes))
        pos_cap, neg_cap = FOODBD_CAPS[split]
        # Utamakan foto bertelur (lebih langka), sisanya acak deterministik.
        egg_classes = {C["Telur Ceplok"], C["Telur Rebus"], C["Telur Dadar"]}
        positives.sort(key=lambda r: (not any(c in egg_classes for c, _ in r[3]), r[0]))
        for _, stem, image_path, boxes in positives[:pos_cap]:
            w.add("foodbd", split, stem, image_path, boxes)
        for _, stem, image_path, _ in sorted(negatives)[:neg_cap]:
            w.add("neg-foodbd", split, stem, image_path, [])


def cafsd_selection(root: Path) -> list[tuple[str, str, bool]]:
    """(split, stem, positif?) foto CAFSD yang dipakai. Dipakai juga oleh fetch_sources.py."""
    names = yolo_data.read_class_names(root / "data.yaml")
    select = {names.index(n) for n in CAFSD_SELECT}
    ambiguous = {names.index(n) for n in CAFSD_AMBIGUOUS}
    rng = random.Random(0)
    chosen = []
    for split in ("train", "valid", "test"):
        pool = []
        for label in sorted((root / "CAFSD" / split / "labels").glob("*.txt")):
            classes = {b.cls for b in yolo_data.parse_label_file(label)}
            if not classes or classes & ambiguous:
                continue
            if classes & select:
                chosen.append((split, label.stem, True))
            else:
                pool.append(label.stem)
        for stem in rng.sample(pool, min(CAFSD_NEGATIVES[split], len(pool))):
            chosen.append((split, stem, False))
    return chosen


def add_cafsd(w: Writer, raw: Path) -> None:
    root = raw / "cafsd"
    names = yolo_data.read_class_names(root / "data.yaml")
    missing = 0
    for split, stem, positive in cafsd_selection(root):
        image = find_image(root / "CAFSD" / split / "images", stem)
        if image is None:
            missing += 1
            continue
        if not positive:
            w.add("neg-cafsd", split, stem, image, [])
            continue
        boxes = map_boxes(parse_lines(root / "CAFSD" / split / "labels" / f"{stem}.txt"), names, CAFSD_MAP)
        if boxes:
            w.add("cafsd", split, stem, image, boxes)
    if missing:
        print(f"PERINGATAN: {missing} foto CAFSD belum diunduh (jalankan fetch_sources.py)")


def dhash(path: Path) -> np.ndarray:
    with Image.open(path) as im:
        a = np.asarray(im.convert("L").resize((9, 8)), dtype=np.int16)
    return (a[:, 1:] > a[:, :-1]).flatten()


def add_rfindo(w: Writer, raw: Path) -> None:
    """Dataset Roboflow yang diekspor sendiri (zip YOLOv8 diekstrak ke data/raw/rf-indofood).

    Dipanggil paling akhir: foto valid/test yang hampir sama dengan foto mana pun yang
    sudah ada di train/valid (sumber ini atau sumber lain) dibuang, supaya tidak ada
    foto training yang diam-diam ikut dinilai.
    """
    root = raw / "rf-indofood"
    if not (root / "data.yaml").exists():
        print("PERINGATAN: data/raw/rf-indofood tidak ada (perlu ekspor manual dari Roboflow), dilewati")
        return
    names = yolo_data.read_class_names(root / "data.yaml")
    seen = [dhash(p) for split in ("train", "valid") for p in (w.out / split / "images").iterdir()]
    dropped = 0
    for split in ("train", "valid", "test"):
        for label in sorted((root / split / "labels").glob("*.txt")):
            image = find_image(root / split / "images", label.stem)
            if image is None:
                continue
            boxes = map_boxes(parse_lines(label), names, RFINDO_MAP)
            if boxes is None:
                continue
            h = dhash(image)
            if split != "train" and seen and (np.stack(seen) != h).sum(1).min() <= DUPLICATE_MAX_BITS:
                dropped += 1
                continue
            if split != "test":
                seen.append(h)
            w.add("rfindo" if boxes else "neg-rfindo", split, label.stem, image, boxes)
    print(f"rf-indofood: {dropped} foto valid/test duplikat dibuang")


def idfood_source(folder: str) -> str:
    return "idfood-" + folder.replace("_", "-")


def add_idfood_positives(w: Writer, raw: Path) -> None:
    """Foto hidangan dari "Indonesian Food Image" dengan box otomatis. Dipanggil paling akhir.

    Anti-bocor: foto yang hampir sama dengan foto valid/test mana pun dibuang (semua split),
    dan foto valid/test baru yang hampir sama dengan foto train/valid mana pun juga dibuang.
    """
    boxes_file = ROOT / "data_sources" / "idfood_boxes.json"
    if not boxes_file.exists():
        print("PERINGATAN: data_sources/idfood_boxes.json tidak ada (jalankan pseudo_label_folders.py), dilewati")
        return
    data = json.loads(boxes_file.read_text(encoding="utf-8"))
    folders = {f: c for f, c in data["classes"].items() if f in IDFOOD_POSITIVES}
    boxes = data["boxes"]
    existing = {split: [dhash(p) for p in (w.out / split / "images").iterdir()] for split in ("train", "valid", "test")}
    eval_hashes = np.stack(existing["valid"] + existing["test"])

    def near(h: np.ndarray, pool: np.ndarray | list) -> bool:
        if isinstance(pool, list):
            if not pool:
                return False
            pool = np.stack(pool)
        return bool((pool != h).sum(1).min() <= DUPLICATE_MAX_BITS)

    candidates: dict[str, list] = collections.defaultdict(list)  # split -> [(folder, name, path, hash, boxes)]
    for folder, cls_name in folders.items():
        files = sorted(k for k in boxes if k.startswith(folder + "/") and max(b[4] for b in boxes[k]) >= IDFOOD_MIN_SCORE)
        random.Random(0).shuffle(files)
        for key in files:
            path = raw / "idfood" / key
            name = f"{folder}_{path.stem}".replace(" ", "-")
            rows = [(C[cls_name], tuple(b[:4])) for b in boxes[key]]
            candidates[split_of(name)].append((folder, name, path, dhash(path), rows))
    dropped = collections.Counter()
    train_pool = existing["train"] + existing["valid"]
    taken = collections.Counter()
    for folder, name, path, h, rows in candidates["train"]:
        if taken[folder] >= IDFOOD_POSITIVES[folder]:
            continue
        if near(h, eval_hashes):
            dropped["mirip_valid_test"] += 1
            continue
        w.add(idfood_source(folder), "train", name, path, rows)
        train_pool.append(h)
        taken[folder] += 1
    train_hashes = np.stack(train_pool)
    for split in ("valid", "test"):
        kept: list[np.ndarray] = []
        for folder, name, path, h, rows in candidates[split]:
            if taken[(folder, split)] >= IDFOOD_EVAL_CAP:
                continue
            if near(h, eval_hashes) or near(h, train_hashes) or near(h, kept):
                dropped[f"{split}_duplikat"] += 1
                continue
            w.add(idfood_source(folder), split, name, path, rows)
            kept.append(h)
            taken[(folder, split)] += 1
        eval_hashes = np.concatenate([eval_hashes, np.stack(kept)]) if kept else eval_hashes
    for folder, cls_name in folders.items():
        unlabeled = (IDFOOD_COMPANIONS | IDFOOD_EXTRA_UNLABELED.get(folder, set())) - {cls_name}
        PARTIAL_LABELS[idfood_source(folder)] = [c for c in CLASSES if c not in unlabeled]
    print(f"idfood positif: dibuang {dict(dropped)}")


def add_folder_negatives(w: Writer, source: str, folder: Path, take: int, skip=frozenset()) -> None:
    files = sorted(p for p in folder.iterdir() if p.suffix.lower() in yolo_data.IMAGE_SUFFIXES)
    random.Random(0).shuffle(files)
    for index, path in enumerate(files[:take]):
        if index in skip:
            continue
        try:
            with Image.open(path) as im:
                im.verify()
        except Exception:  # noqa: BLE001 - file rusak dari web scraping
            continue
        name = f"{folder.name}_{path.stem}".replace(" ", "-")
        w.add(source, split_of(name), name, path, [])


def build_lefood(w: Writer, raw: Path) -> None:
    """Set evaluasi independen (foto rumah sakit, satu hidangan/piring). Semua masuk split test.

    Tanpa bounding box: foto positif diberi box seluruh gambar, jadi hanya metrik
    tingkat-foto (top-1, yakin/salah-yakin) yang bermakna, bukan mAP.
    """
    root = raw / "lefood" / "leftover dataset" / "data_before"
    for folder in sorted(root.iterdir()):
        if folder.name in LEFOOD_POSITIVE:
            cls = C[LEFOOD_POSITIVE[folder.name]]
            for path in sorted(folder.iterdir()):
                w.add("lefood", "test", path.stem, path, [(cls, (0.5, 0.5, 1.0, 1.0))])
        elif folder.name in LEFOOD_NEGATIVE:
            for path in sorted(folder.iterdir()):
                w.add("neg-lefood", "test", path.stem, path, [])


def build_idfood_hard(w: Writer, raw: Path, merged: Path) -> None:
    """Set evaluasi "sulit": foto folder idfood yang TIDAK dipakai (model lama tidak yakin, skor < 0,25).

    Tanpa box (box = seluruh gambar), jadi hanya metrik tingkat-foto (jawaban pertama aplikasi
    benar/salah, yakin/tidak). Foto yang hampir sama dengan foto mana pun di <merged> dibuang.
    Isinya apa adanya dari web: sebagian foto kemasan, kolase, atau hidangan kecil di pojok.
    """
    data = json.loads((ROOT / "data_sources" / "idfood_boxes.json").read_text(encoding="utf-8"))
    used = {k for k, rows in data["boxes"].items() if max(r[4] for r in rows) >= IDFOOD_MIN_SCORE}
    seen = np.stack([dhash(p) for split in ("train", "valid", "test") for p in (merged / split / "images").iterdir()])
    kept: list[np.ndarray] = []
    for folder, cls_name in data["classes"].items():
        for path in sorted((raw / "idfood" / folder).iterdir()):
            if f"{folder}/{path.name}" in used or path.suffix.lower() not in yolo_data.IMAGE_SUFFIXES:
                continue
            try:
                h = dhash(path)
            except Exception:  # noqa: BLE001 - file rusak dari web scraping
                continue
            if (seen != h).sum(1).min() <= DUPLICATE_MAX_BITS or (kept and (np.stack(kept) != h).sum(1).min() <= DUPLICATE_MAX_BITS):
                continue
            kept.append(h)
            w.add(idfood_source(folder), "test", f"{folder}_{path.stem}".replace(" ", "-"), path,
                  [(C[cls_name], (0.5, 0.5, 1.0, 1.0))])


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--raw", type=Path, default=ROOT / "data" / "raw")
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--lefood", action="store_true", help="Buat set evaluasi LeFood saja")
    p.add_argument("--idfood-hard", type=Path, metavar="MERGED",
                   help="Buat set evaluasi foto idfood yang tidak dipakai (dedupe terhadap dataset MERGED)")
    args = p.parse_args()
    if args.out.exists():
        shutil.rmtree(args.out)
    w = Writer(args.out)
    if args.lefood:
        build_lefood(w, args.raw)
    elif args.idfood_hard:
        build_idfood_hard(w, args.raw, args.idfood_hard)
    else:
        add_indofood(w, args.raw)
        add_mbg(w, args.raw)
        add_foodbd(w, args.raw)
        add_cafsd(w, args.raw)
        for cls, cfg in IDFOOD_NEGATIVES.items():
            add_folder_negatives(w, "neg-idfood", args.raw / "idfood" / cls, cfg["take"], cfg["skip"])
        for cls, take in BANGKA_NEGATIVES.items():
            add_folder_negatives(w, "neg-bangka", args.raw / "bangka" / cls, take)
        add_rfindo(w, args.raw)
        add_idfood_positives(w, args.raw)

    (args.out / "data.yaml").write_text(
        "train: ../train/images\nval: ../valid/images\ntest: ../test/images\n\n"
        f"nc: {len(CLASSES)}\nnames: {json.dumps(CLASSES, ensure_ascii=False)}\n", encoding="utf-8")
    manifest = {
        "classes": CLASSES,
        "partial_labels": {k: v for k, v in PARTIAL_LABELS.items() if k in w.counts},
        "sources": {
            source: {
                "images": dict(w.counts[source]),
                "objects": dict(w.objects[source]),
                "license": LICENSES[source.removeprefix("neg-").split("-")[0]],
            }
            for source in sorted(w.counts)
        },
    }
    (args.out / "sources.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    for source, info in manifest["sources"].items():
        print(f"{source:<12} {info['images']}  {dict(sorted(info['objects'].items()))}")


if __name__ == "__main__":
    main()
