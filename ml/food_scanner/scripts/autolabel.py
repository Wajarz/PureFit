"""Buat outline (mask) untuk setiap makanan + deteksi piring/mangkuk, dengan model besar gratis.

    .venv/Scripts/python -I -X utf8 scripts/autolabel.py --out data/labels

Hanya dipakai OFFLINE untuk membuat data training; tidak pernah ikut ke aplikasi.

- Makanan: box dari dataset (label manusia) -> SAM 2.1 (Apache-2.0, facebook/sam2.1-hiera-small)
  mengubah box menjadi outline. Jika dataset sudah punya poligon, poligonnya dipakai langsung.
- Piring/mangkuk: Grounding DINO (Apache-2.0, IDEA-Research/grounding-dino-tiny) dengan teks
  "plate. bowl." -> box -> SAM 2 -> outline. Dipakai aplikasi sebagai skala untuk menaksir gram.
- Foto yang hampir sama (dHash <= 2 bit) dengan foto dari sumber sebelumnya dilewati, jadi
  dataset yang saling menyalin tidak diproses dua kali.

Hasil: satu file JSONL per sumber (data/labels/<sumber>.jsonl), satu baris per foto, dengan nama
kelas ASLI dari dataset (dipetakan ke daftar makanan PureFit nanti oleh build_coco.py). Bisa
dilanjutkan: foto yang sudah ada di JSONL dilewati.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
import time
from pathlib import Path

import cv2
import numpy as np
import torch

torch.backends.cudnn.benchmark = False
from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}
OLD_MERGED = ROOT.parent / "food_detector" / "data" / "merged-v4"
# Urutan prioritas: sumber yang labelnya paling rinci/beragam dulu (pemenang saat ada duplikat).
ROBOFLOW_ORDER = [
    "snapcal-v6", "food-detection-v10", "indonesian-combination-food-v14", "indonesian-food-detection-v2",
    "calorease-v1", "food-calories-v3", "indonesian-foods-v1", "food-v1", "food-detection-v2-v1-0-1",
    "indonesia-food-v1", "indonesian-food-v8", "indonesian-food-2000-v2-2228-image",
]
PLATE_PROMPT = "plate. bowl."
DUPLICATE_BITS = 2
BATCH = 8


def read_names(data_yaml: Path) -> list[str]:
    text = data_yaml.read_text(encoding="utf-8", errors="replace")
    m = re.search(r"^names:\s*\[(.*?)\]", text, flags=re.M | re.S)
    if m:
        return [n.strip().strip("'\"") for n in re.findall(r"'[^']*'|\"[^\"]*\"|[^,]+", m.group(1)) if n.strip()]
    return [n.strip("'\"") for n in re.findall(r"^\s*(?:-|\d+:)\s*(.+?)\s*$", text.split("names:", 1)[1], flags=re.M)]


def sources(raw: Path) -> list[tuple[str, Path, list[str]]]:
    out = []
    for name in ROBOFLOW_ORDER:
        folder = raw / "roboflow" / name
        if (folder / "data.yaml").exists():
            out.append((name, folder, read_names(folder / "data.yaml")))
    extra = sorted(p.name for p in (raw / "roboflow").iterdir() if p.is_dir() and p.name not in ROBOFLOW_ORDER)
    for name in extra:
        out.append((name, raw / "roboflow" / name, read_names(raw / "roboflow" / name / "data.yaml")))
    if (OLD_MERGED / "data.yaml").exists():
        out.append(("merged-v4", OLD_MERGED, read_names(OLD_MERGED / "data.yaml")))
    return out


def dhash(image: Image.Image) -> int:
    a = np.asarray(image.convert("L").resize((9, 8)), dtype=np.int16)
    bits = (a[:, 1:] > a[:, :-1]).flatten()
    return int("".join("1" if b else "0" for b in bits), 2)


def parse_label(path: Path, names: list[str], w: int, h: int) -> list[dict]:
    anns = []
    if not path.exists():
        return anns
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        parts = line.split()
        if len(parts) < 5 or not parts[0].isdigit() or int(parts[0]) >= len(names):
            continue
        name = names[int(parts[0])]
        vals = [float(v) for v in parts[1:]]
        if len(vals) == 4:
            cx, cy, bw, bh = vals
            box = [(cx - bw / 2) * w, (cy - bh / 2) * h, (cx + bw / 2) * w, (cy + bh / 2) * h]
            anns.append({"name": name, "box": box, "poly": None})
        elif len(vals) >= 6 and len(vals) % 2 == 0:
            xs, ys = np.array(vals[0::2]) * w, np.array(vals[1::2]) * h
            box = [xs.min(), ys.min(), xs.max(), ys.max()]
            poly = [round(float(v), 1) for xy in zip(xs, ys) for v in xy]
            anns.append({"name": name, "box": box, "poly": [poly]})
    for a in anns:
        x0, y0, x1, y1 = a["box"]
        a["box"] = [max(0.0, x0), max(0.0, y0), min(float(w), x1), min(float(h), y1)]
    return [a for a in anns if a["box"][2] - a["box"][0] > 2 and a["box"][3] - a["box"][1] > 2]


def mask_to_polygons(mask: np.ndarray) -> list[list[float]]:
    contours, _ = cv2.findContours(mask.astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    if not contours:
        return []
    areas = [cv2.contourArea(c) for c in contours]
    biggest = max(areas)
    polys = []
    for c, area in sorted(zip(contours, areas), key=lambda t: -t[1])[:3]:
        if area < max(16.0, 0.05 * biggest):
            continue
        eps = 0.004 * cv2.arcLength(c, True)
        approx = cv2.approxPolyDP(c, eps, True).reshape(-1, 2)
        if len(approx) >= 3:
            polys.append([round(float(v), 1) for v in approx.flatten()])
    return polys


class Labeler:
    def __init__(self, device: str):
        from transformers import (AutoModelForZeroShotObjectDetection, AutoProcessor, Sam2Model,
                                  Sam2Processor)

        self.device = device
        self.gd_proc = AutoProcessor.from_pretrained("IDEA-Research/grounding-dino-tiny")
        self.gd = AutoModelForZeroShotObjectDetection.from_pretrained("IDEA-Research/grounding-dino-tiny").to(device).eval()
        self.sam_proc = Sam2Processor.from_pretrained("facebook/sam2.1-hiera-small")
        self.sam = Sam2Model.from_pretrained("facebook/sam2.1-hiera-small").to(device).eval()

    @torch.no_grad()
    def plates(self, images: list[Image.Image], threshold: float = 0.35) -> list[list[dict]]:
        """Piring/mangkuk untuk beberapa foto sekaligus (batch = jauh lebih cepat)."""
        inputs = self.gd_proc(images=images, text=[PLATE_PROMPT] * len(images), return_tensors="pt",
                              size={"shortest_edge": 512, "longest_edge": 853}).to(self.device)
        with torch.autocast(self.device, dtype=torch.float16):
            outputs = self.gd(**inputs)
        results = self.gd_proc.post_process_grounded_object_detection(
            outputs, inputs.input_ids, threshold=threshold, text_threshold=0.25,
            target_sizes=[im.size[::-1] for im in images])
        batch = []
        for image, res in zip(images, results):
            labels = res.get("text_labels") or res.get("labels")
            out = []
            w, h = image.size
            for box, score, label in zip(res["boxes"].tolist(), res["scores"].tolist(), labels):
                label = str(label)
                kind = "bowl" if "bowl" in label else "plate" if "plate" in label else None
                area = (box[2] - box[0]) * (box[3] - box[1]) / (w * h)
                if kind and area >= 0.03:
                    out.append({"name": kind, "box": [round(v, 1) for v in box], "score": round(score, 3)})
            batch.append(out)
        return batch

    @torch.no_grad()
    def masks(self, image: Image.Image, boxes: list[list[float]]) -> list[np.ndarray]:
        if not boxes:
            return []
        inputs = self.sam_proc(images=image, input_boxes=[boxes], return_tensors="pt").to(self.device)
        with torch.autocast(self.device, dtype=torch.float16):
            outputs = self.sam(**inputs, multimask_output=False)
        masks = self.sam_proc.post_process_masks(outputs.pred_masks.float().cpu(), inputs["original_sizes"])[0]
        return [m[0].numpy() > 0 for m in masks]


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--raw", type=Path, default=ROOT / "data" / "raw")
    p.add_argument("--out", type=Path, default=ROOT / "data" / "labels")
    p.add_argument("--only", nargs="*", help="Hanya sumber ini")
    p.add_argument("--limit", type=int, default=0, help="Maks. foto per sumber (uji cepat)")
    args = p.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    labeler = Labeler("cuda")
    seen_arr = np.zeros(0, dtype=np.uint64)
    for name, folder, names in sources(args.raw):
        if args.only and name not in args.only:
            continue
        out_file = args.out / f"{name}.jsonl"
        done = set()
        if out_file.exists():
            for line in out_file.read_text(encoding="utf-8").splitlines():
                rec = json.loads(line)
                done.add(rec["img"])
                if rec.get("hash") is not None:
                    seen_arr = np.append(seen_arr, np.uint64(rec["hash"]))
        files = [(split, f) for split in ("train", "valid", "test") if (folder / split / "images").exists()
                 for f in sorted((folder / split / "images").iterdir()) if f.suffix.lower() in IMAGE_SUFFIXES]
        if args.limit:
            files = files[:args.limit]
        start, n_dup, n_new = time.time(), 0, 0
        pending: list[tuple] = []

        def flush(fh) -> int:
            if not pending:
                return 0
            plates_all = labeler.plates([item[3] for item in pending])
            for (key, split, img_path, image, h_val), plates in zip(pending, plates_all):
                w, h = image.size
                anns = parse_label(folder / split / "labels" / (img_path.stem + ".txt"), names, w, h)
                need = [a for a in anns if a["poly"] is None] + plates
                for a, m in zip(need, labeler.masks(image, [a["box"] for a in need])):
                    a["poly"] = mask_to_polygons(m)
                    a["area"] = round(float(m.mean()), 5)
                for a in anns:
                    a["box"] = [round(v, 1) for v in a["box"]]
                fh.write(json.dumps({"img": key, "split": split, "w": w, "h": h, "hash": h_val,
                                     "anns": anns, "plates": plates}) + "\n")
            n = len(pending)
            pending.clear()
            fh.flush()
            return n

        with open(out_file, "a", encoding="utf-8") as fh:
            for i, (split, img_path) in enumerate(files):
                key = str(img_path)
                if key in done:
                    continue
                try:
                    with Image.open(img_path) as im:
                        image = ImageOps.exif_transpose(im).convert("RGB")
                except Exception:  # noqa: BLE001 - file rusak
                    continue
                h_val = dhash(image)
                if len(seen_arr):
                    x = np.bitwise_xor(seen_arr, np.uint64(h_val))
                    dist = np.unpackbits(x.view(np.uint8).reshape(-1, 8), axis=1).sum(1)
                    if dist.min() <= DUPLICATE_BITS:
                        n_dup += 1
                        fh.write(json.dumps({"img": key, "dup": True}) + "\n")
                        continue
                seen_arr = np.append(seen_arr, np.uint64(h_val))
                pending.append((key, split, img_path, image, h_val))
                if len(pending) >= BATCH:
                    n_new += flush(fh)
                    if n_new % 400 < BATCH:
                        rate = (time.time() - start) / max(1, n_new + n_dup)
                        print(f"{name}: {i + 1}/{len(files)} ({rate:.2f} s/foto, duplikat {n_dup})", flush=True)
            n_new += flush(fh)
        print(f"{name}: selesai, baru {n_new}, duplikat {n_dup}, {time.time() - start:.0f} s", flush=True)


if __name__ == "__main__":
    sys.exit(main())
