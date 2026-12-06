"""Evaluasi model pemindai dengan aturan yang SAMA dengan aplikasi (scan_rules.py).

    .venv/Scripts/python -I -X utf8 scripts/evaluate.py --model exports/final/food_scanner.onnx \
        --labels exports/final/food_scanner_labels.json --data data/coco --out exports/final/eval \
        [--write-threshold] [--write-always-ask] [--photos FOTO ...]

Yang diukur (item = makanan yang tampil di layar hasil, skor >= min_score):
- valid: ambang "yakin" dipilih = ambang terkecil dengan presisi item yakin >= --target-precision.
  Label sebagian dihormati: deteksi kelas yang TIDAK dilabeli di foto itu & tidak menimpa label apa
  pun diabaikan (bukan dihitung salah).
- test: presisi/recall item yakin & semua item, akurasi kelas (top-1 / ada di 4 tebakan), per kelas.
- foto negatif masakan asing (CAFSD/FoodBD): persentase foto dengan hidangan khas Indonesia "yakin".
- LeFood-Set (berat asli ditimbang): kelas benar? & galat gram (estimasi dari piring) vs porsi
  standar sebagai pembanding.
- --exclude FILE: satu nama file atau pola glob per baris (mis. hasil leak_scan.py, atau
  `pengenalan-kualitas-buah-jeruk-v6-jeruk__*`); foto itu dilewati di valid, test, negatif, dan bukan-makanan.
- --photos: foto bebas (mis. foto pengguna) -> gambar overlay di <out>/overlays.
--write-threshold menulis ambang hasil valid ke file label.
--write-always-ask menulis "always_ask": true pada makanan yang hasil "yakin"-nya sering salah (batas atas
Wilson 95% presisi yakin < --target-precision, valid+test digabung, pada ambang yang dipakai aplikasi);
aplikasi tidak pernah menganggapnya "yakin". Semua metrik dilaporkan dengan daftar itu.
"""
from __future__ import annotations

import argparse
import collections
import fnmatch
import json
import math
import sys
from pathlib import Path

import cv2
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import scan_rules as sr  # noqa: E402
from build_coco import DISTINCT_INDONESIAN  # noqa: E402
from export_model import Runner, preprocess, raster  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
LEFOOD = ROOT.parent / "food_detector" / "data" / "raw" / "lefood"
LEFOOD_CLASSES = {  # folder LeFood -> kelas pemindai (hanya yang jelas sama)
    "001": "Nasi putih", "015": "Telur ceplok", "028": "Tempe goreng", "025": "Tahu goreng", "030": "Tahu goreng",
    "031": "Tempe orek", "024": "Perkedel", "005": "Opor ayam", "011": "Rendang", "009": "Telur balado",
}
THRESHOLDS = [round(t, 2) for t in np.arange(0.30, 0.96, 0.05)]
MATCH_IOU = 0.5
SKIP: list[str] = []  # pola --exclude


def skipped(name: str) -> bool:
    # Nama persis dulu: nama file Roboflow bisa berisi "[" atau "?" yang dibaca fnmatch sebagai pola.
    return name in SKIP or any(fnmatch.fnmatchcase(name, p) for p in SKIP)


def ask_set(classes) -> frozenset[int]:
    """Indeks kelas yang tidak pernah "yakin" (always_ask di file label)."""
    return frozenset(i for i, c in enumerate(classes) if c.get("always_ask"))


def wilson_upper(ok: int, n: int, z: float = 1.96) -> float:
    """Batas atas selang Wilson untuk proporsi ok/n (1.0 jika n == 0)."""
    if n == 0:
        return 1.0
    p = ok / n
    d = 1 + z * z / n
    return min(1.0, (p + z * z / (2 * n) + z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n))) / d)


def always_ask_classes(rows_list, classes, threshold: float, target: float) -> dict[str, dict]:
    """Per kelas makanan: deteksi dengan skor MENTAH >= threshold (status bukan None) -> n, yang benar -> ok.

    "ask" jika batas atas Wilson presisi < target. Flag always_ask yang sudah ada diabaikan.
    """
    n = collections.Counter()
    ok = collections.Counter()
    for rows in rows_list:
        for r in rows:
            for s, st, d in r["dets"]:
                if st is None or s < threshold or classes[d.cls]["kind"] != "food":
                    continue
                n[d.cls] += 1
                ok[d.cls] += st == "tp"
    out = {}
    for c in sorted(n):
        up = wilson_upper(ok[c], n[c])
        out[classes[c]["label"]] = {"n": n[c], "ok": ok[c], "upper": round(up, 3), "ask": up < target}
    return out


class Scanner:
    def __init__(self, model: Path, labels: dict):
        self.run = Runner(model)
        self.labels = labels
        self.classes = labels["classes"]
        self.kinds = [c["kind"] for c in self.classes]
        self.foods = sr.load_foods()
        self.meals = frozenset(i for i, c in enumerate(self.classes) if c["food_id"] in sr.WHOLE_MEAL_FOOD_IDS)
        self.always = frozenset(i for i, c in enumerate(self.classes) if c["food_id"] in sr.ALWAYS_WHOLE_FOOD_IDS)
        self.ask = ask_set(self.classes)

    def __call__(self, path: Path):
        x, w, h = preprocess(path, self.labels["input"]["size"])
        o = self.run(x)
        dets = sr.postprocess(o["labels"][0], o["dets"][0], o["masks"][0], self.kinds,
                              min_score=self.labels["min_score"], container_score=self.labels["container_score"],
                              meals=self.meals, always=self.always)
        items = sr.build_result(dets, self.classes, self.foods, threshold=self.labels["threshold"])
        return dets, items, w, h


def match_image(dets, gts, labelled: set[int] | None, kinds):
    """-> daftar (skor, status) per deteksi makanan + status per GT.

    status deteksi: "tp", "wrong" (menimpa makanan lain), "fp" (latar, kelas dilabeli), None (diabaikan).
    """
    food_dets = [d for d in dets if kinds[d.cls] == "food"]
    food_gts = [(c, m) for c, m in gts if kinds[c] == "food"]
    used = set()
    out = []
    gt_hit = [None] * len(food_gts)  # (skor, kelas benar?, ada di tebakan?)
    for d in sorted(food_dets, key=lambda d: -d.score):
        ious = [(_iou(d.mask, m), j) for j, (_, m) in enumerate(food_gts)]
        same = [(i, j) for i, j in ious if food_gts[j][0] == d.cls and j not in used and i >= MATCH_IOU]
        if same:
            _, j = max(same)
            used.add(j)
            out.append((d.score, "tp", d))
            continue
        overlap = [(i, j) for i, j in ious if i >= MATCH_IOU]
        if overlap:
            out.append((d.score, "wrong", d))
        elif labelled is None or d.cls in labelled:
            out.append((d.score, "fp", d))
        else:
            out.append((d.score, None, d))
    for j, (c, m) in enumerate(food_gts):
        best = max(food_dets, key=lambda d: _iou(d.mask, m), default=None)
        if best is not None and _iou(best.mask, m) >= MATCH_IOU:
            alts = {best.cls} | {a for a, _ in best.alternatives}
            gt_hit[j] = (best.score, best.cls == c, c in alts)
    return out, list(zip([c for c, _ in food_gts], gt_hit))


def _iou(a: np.ndarray, b: np.ndarray) -> float:
    inter = int((a & b).sum())
    union = int(a.sum() + b.sum()) - inter
    return inter / union if union else 0.0


def run_split(scanner: Scanner, data: Path, split: str, masks: dict, limit: int | None):
    coco = json.loads((data / split / "_annotations.coco.json").read_text(encoding="utf-8"))
    by_img = collections.defaultdict(list)
    for a in coco["annotations"]:
        by_img[a["image_id"]].append(a)
    m = scanner.labels["outputs"]["mask_size"]
    images = [i for i in coco["images"] if not skipped(i["file_name"])]
    images = images[:limit] if limit else images
    rows = []
    for n, info in enumerate(images, 1):
        dets, _, _, _ = scanner(data / split / info["file_name"])
        gts = [(a["category_id"], raster(a["segmentation"], info["width"], info["height"], m))
               for a in by_img[info["id"]]]
        lab = masks.get(str(info["id"]))
        res, gt = match_image(dets, gts, set(lab) if lab is not None else None, scanner.kinds)
        rows.append({"file": info["file_name"], "dets": res, "gts": gt})
        if n % 250 == 0:
            print(f"  {split}: {n}/{len(images)}", flush=True)
    return rows


def summarize(rows, threshold: float, nc: int, ask: frozenset = frozenset()):
    tp = fp = 0
    for r in rows:
        for s, st, d in r["dets"]:
            if s < threshold or st is None or d.cls in ask:  # kelas "ask" tidak pernah yakin
                continue
            tp += st == "tp"
            fp += st in ("fp", "wrong")
    n_gt = sum(len(r["gts"]) for r in rows)
    found = sum(1 for r in rows for c, h in r["gts"] if h is not None and h[0] >= threshold and h[1] and c not in ask)
    return {"precision": round(tp / (tp + fp), 4) if tp + fp else None, "recall": round(found / n_gt, 4) if n_gt else None,
            "tp": tp, "fp": fp, "gt": n_gt}


def per_class(rows, classes, threshold: float, ask: frozenset = frozenset()):
    st = collections.defaultdict(lambda: collections.Counter())
    for r in rows:
        for c, h in r["gts"]:
            st[c]["gt"] += 1
            if h is not None:
                st[c]["located"] += 1
                st[c]["top1"] += h[1]
                st[c]["in_guesses"] += h[2]
                st[c]["confident_correct"] += h[1] and h[0] >= threshold and c not in ask
        for s, status, d in r["dets"]:
            if status is None:
                continue
            st[d.cls]["shown"] += 1
            st[d.cls]["shown_correct"] += status == "tp"
    out = {}
    for c, v in sorted(st.items(), key=lambda kv: -kv[1]["gt"]):
        if classes[c]["kind"] != "food":
            continue
        out[classes[c]["label"]] = {
            "gt": v["gt"], "recall": round(v["top1"] / v["gt"], 3) if v["gt"] else None,
            "in_4_guesses": round(v["in_guesses"] / v["gt"], 3) if v["gt"] else None,
            "confident_recall": round(v["confident_correct"] / v["gt"], 3) if v["gt"] else None,
            "precision_shown": round(v["shown_correct"] / v["shown"], 3) if v["shown"] else None,
        }
    return out


def negatives(scanner: Scanner, data: Path, split: str, threshold: float):
    files = sorted(p for p in (data / split).glob("merged-v4-neg-*") if ("neg-cafsd" in p.name or "neg-foodbd" in p.name)
                   and not skipped(p.name))
    distinct = any_food = 0
    for p in files:
        dets, _, _, _ = scanner(p)
        conf = [d for d in dets if scanner.kinds[d.cls] == "food" and d.score >= threshold and d.cls not in scanner.ask]
        any_food += bool(conf)
        distinct += any(scanner.classes[d.cls]["label"] in DISTINCT_INDONESIAN for d in conf)
    return {"images": len(files), "distinct_indonesian_confident": round(distinct / len(files), 4) if files else None,
            "any_food_confident": round(any_food / len(files), 4) if files else None}


def nonfood(scanner: Scanner, data: Path, split: str, threshold: float):
    """Foto bukan makanan (COCO: kucing, anjing, orang, ruangan): bagian foto yang tetap menampilkan makanan."""
    files = sorted(p for p in (data / split).glob("coco-nonfood__*") if not skipped(p.name))
    shown = confident = 0
    for p in files:
        dets, _, _, _ = scanner(p)
        foods = [d for d in dets if scanner.kinds[d.cls] == "food"]
        shown += bool(foods)
        confident += any(d.score >= threshold and d.cls not in scanner.ask for d in foods)
    n = len(files)
    return {"images": n, "any_food_shown": round(shown / n, 4) if n else None,
            "any_food_confident": round(confident / n, 4) if n else None}


def lefood(scanner: Scanner):
    """Foto LeFood 'sebelum dimakan' dengan berat asli."""
    import openpyxl

    xlsx = LEFOOD / "data_original.xlsx"
    if not xlsx.exists():
        return None
    rows = list(openpyxl.load_workbook(xlsx, read_only=True).active.iter_rows(values_only=True))[1:]
    root = LEFOOD / "leftover dataset" / "data_before"
    label_idx = {c["label"]: c["index"] for c in scanner.classes}
    res = collections.defaultdict(list)
    for r in rows:
        if r[0] is None or not r[2]:
            continue
        folder = str(r[2])[:3]
        target = LEFOOD_CLASSES.get(folder)
        path = root / folder / str(r[2])
        if target is None or target not in label_idx or not path.exists():
            continue
        dets, items, _, _ = scanner(path)
        foods = [i for i in items]
        top = max(foods, key=lambda i: i.det.score, default=None)
        want = scanner.classes[label_idx[target]]["food_id"]
        hit = next((i for i in foods if i.food_id == want), None)
        serving = scanner.foods[want]["serving"]
        real = float(r[3])
        res[target].append({
            "top_correct": top is not None and top.food_id == want,
            "found": hit is not None,
            "grams": hit.grams if hit else None, "pieces": hit.pieces if hit else None,
            "real": real, "serving": serving,
        })
    out = {}
    for name, v in res.items():
        found = [x for x in v if x["grams"] is not None]
        err = [abs(x["grams"] - x["real"]) / x["real"] for x in found]
        base = [abs(x["serving"] - x["real"]) / x["real"] for x in found]
        ratio = [x["grams"] / x["real"] for x in found]
        out[name] = {
            "photos": len(v), "top_correct": round(sum(x["top_correct"] for x in v) / len(v), 3),
            "found": round(len(found) / len(v), 3),
            "median_pieces": float(np.median([x["pieces"] for x in found])) if found else None,
            "median_real_g": float(np.median([x["real"] for x in v])),
            "median_estimate_g": float(np.median([x["grams"] for x in found])) if found else None,
            "mdape_estimate": round(float(np.median(err)), 3) if err else None,
            "mdape_standard_serving": round(float(np.median(base)), 3) if base else None,
            "median_estimate_over_real": round(float(np.median(ratio)), 3) if ratio else None,
        }
    return out


PALETTE = [(80, 175, 76), (243, 150, 33), (54, 67, 244), (0, 152, 255), (176, 39, 156), (136, 150, 0),
           (59, 235, 255), (96, 125, 139)]


def overlay(scanner: Scanner, path: Path, out: Path) -> dict:
    dets, items, w, h = scanner(path)
    img = cv2.imread(str(path))
    scale = 1024 / max(w, h)
    img = cv2.resize(img, (round(w * scale), round(h * scale)))
    H, W = img.shape[:2]
    layer = img.copy()
    summary = []
    for k, it in enumerate(items):
        color = PALETTE[k % len(PALETTE)]
        m = cv2.resize(it.det.mask.astype(np.uint8), (W, H), interpolation=cv2.INTER_NEAREST).astype(bool)
        layer[m] = color
        food = scanner.foods[it.food_id]
        kcal = round(it.grams * food["kcal"] / 100)
        summary.append({"food": food["name"], "grams": it.grams, "kcal": kcal, "score": round(it.det.score, 3),
                        "confident": it.confident, "pieces": it.pieces,
                        "alternatives": [scanner.foods[a]["name"] for a in it.alternatives]})
    img = cv2.addWeighted(layer, 0.4, img, 0.6, 0)
    for k, it in enumerate(items):
        ys, xs = np.nonzero(it.det.mask)
        if not len(xs):
            continue
        m = it.det.mask.shape[0]
        x, y = int(xs.mean() / m * W), int(ys.mean() / m * H)
        s = summary[k]
        text = f"{s['food']} {s['grams']:.0f} g {s['kcal']} kkal" + ("" if s["confident"] else " ?")
        (tw, th), _ = cv2.getTextSize(text, cv2.FONT_HERSHEY_SIMPLEX, 0.6, 2)
        x = min(max(0, x - tw // 2), W - tw)
        cv2.rectangle(img, (x - 4, y - th - 6), (x + tw + 4, y + 6), (255, 255, 255), -1)
        cv2.putText(img, text, (x, y), cv2.FONT_HERSHEY_SIMPLEX, 0.6, PALETTE[k % len(PALETTE)], 2)
    total = sum(s["kcal"] for s in summary)
    cv2.putText(img, f"Total {total} kkal", (12, 34), cv2.FONT_HERSHEY_SIMPLEX, 1.0, (255, 255, 255), 4)
    cv2.putText(img, f"Total {total} kkal", (12, 34), cv2.FONT_HERSHEY_SIMPLEX, 1.0, (30, 30, 30), 2)
    out.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(out / f"{path.stem}.jpg"), img)
    return {"items": summary, "total_kcal": total,
            "containers": [scanner.classes[d.cls]["label"] for d in dets if scanner.kinds[d.cls] != "food"]}


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--model", type=Path, required=True)
    p.add_argument("--labels", type=Path, required=True)
    p.add_argument("--data", type=Path, default=Path("data/coco"))
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--target-precision", type=float, default=0.9)
    p.add_argument("--limit", type=int, help="batasi jumlah foto per split (uji cepat)")
    p.add_argument("--photos", type=Path, nargs="*", default=[])
    p.add_argument("--exclude", type=Path, nargs="*", default=[], help="file daftar nama/pola foto yang dilewati")
    p.add_argument("--write-threshold", action="store_true")
    p.add_argument("--write-always-ask", action="store_true", help="tulis always_ask ke file label (butuh split)")
    p.add_argument("--skip-splits", action="store_true", help="hanya LeFood & --photos")
    args = p.parse_args()
    if args.write_always_ask and args.skip_splits:
        p.error("--write-always-ask butuh split valid/test (jangan pakai --skip-splits)")

    SKIP.extend(ln.strip() for f in args.exclude for ln in f.read_text(encoding="utf-8").splitlines() if ln.strip())
    labels = json.loads(args.labels.read_text(encoding="utf-8"))
    scanner = Scanner(args.model, labels)
    nc = len(labels["classes"])
    report: dict = {"model": args.model.name, "exclude": [str(f) for f in args.exclude], "excluded_patterns": len(SKIP)}
    if not args.skip_splits:
        masks = json.loads((args.data / "class_masks.json").read_text(encoding="utf-8"))
        valid = run_split(scanner, args.data, "valid", masks["valid"], args.limit)
        # daftar ask dihitung ulang setelah ambang dipilih; saat --write-always-ask sapuan tanpa daftar lama
        sweep_ask = frozenset() if args.write_always_ask else scanner.ask
        sweep = {t: summarize(valid, t, nc, sweep_ask) for t in THRESHOLDS}
        ok = [t for t, s in sweep.items() if s["precision"] is not None and s["precision"] >= args.target_precision]
        threshold = min(ok) if ok else max(THRESHOLDS)
        report["valid_sweep"] = {str(t): s for t, s in sweep.items()}
        report["threshold"] = threshold
        print(f"ambang yakin (presisi valid >= {args.target_precision}): {threshold}", flush=True)
        test = run_split(scanner, args.data, "test", masks["test"], args.limit)
        if args.write_always_ask:
            # Dihitung dari valid+test digabung (data lebih banyak untuk makanan langka), jadi angka
            # "yakin" di test sedikit optimis.
            thr = threshold if args.write_threshold else labels["threshold"]
            table = always_ask_classes([valid, test], labels["classes"], thr, args.target_precision)
            for c in labels["classes"]:
                if table.get(c["label"], {}).get("ask"):
                    c["always_ask"] = True
                else:
                    c.pop("always_ask", None)
            report["always_ask"] = table
            print(f"always_ask (batas atas Wilson presisi yakin < {args.target_precision}, ambang {thr}):")
            for name, v in table.items():
                if v["ask"]:
                    print(f"  {name}: n={v['n']} ok={v['ok']} upper={v['upper']}")
        if args.write_threshold:
            labels["threshold"] = threshold
        if args.write_threshold or args.write_always_ask:
            args.labels.write_text(json.dumps(labels, indent=1, ensure_ascii=False), encoding="utf-8")
        scanner.ask = ask_set(labels["classes"])
        ask = scanner.ask
        report["test_confident"] = summarize(test, threshold, nc, ask)
        report["test_all_shown"] = summarize(test, labels["min_score"], nc)
        loc = [h for r in test for _, h in r["gts"]]
        report["test_class_accuracy"] = {
            "located": round(sum(h is not None for h in loc) / len(loc), 4),
            "top1_of_located": round(sum(h[1] for h in loc if h) / max(1, sum(h is not None for h in loc)), 4),
            "in_4_guesses_of_located": round(sum(h[2] for h in loc if h) / max(1, sum(h is not None for h in loc)), 4),
        }
        report["test_per_class"] = per_class(test, labels["classes"], threshold, ask)
        report["test_negatives"] = negatives(scanner, args.data, "test", threshold)
        report["test_nonfood"] = nonfood(scanner, args.data, "test", threshold)
        scanner.labels = {**labels, "threshold": threshold}
    report["lefood"] = lefood(scanner)
    report["photos"] = {ph.name: overlay(scanner, ph, args.out / "overlays") for ph in args.photos}
    args.out.mkdir(parents=True, exist_ok=True)
    # default: skalar numpy (mis. np.bool_ dari perbandingan skor) -> tipe Python
    (args.out / "eval_report.json").write_text(json.dumps(report, indent=1, ensure_ascii=False, default=lambda o: o.item()),
                                               encoding="utf-8")
    for k in ("threshold", "test_confident", "test_all_shown", "test_class_accuracy", "test_negatives", "test_nonfood"):
        if k in report:
            print(k, report[k])
    print("lefood:", json.dumps(report["lefood"], ensure_ascii=False, default=lambda o: o.item()))
    for name, v in report["photos"].items():
        print(name, v["total_kcal"], [(i["food"], i["grams"], i["confident"]) for i in v["items"]])


if __name__ == "__main__":
    main()
