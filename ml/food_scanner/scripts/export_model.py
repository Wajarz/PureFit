"""Ekspor checkpoint RF-DETR-Seg terlatih -> model ONNX + spesifikasi label untuk aplikasi.

    .venv/Scripts/python -I -X utf8 scripts/export_model.py \
        --checkpoint runs/seg-small/checkpoint_best_total.pth --data data/coco --out exports/final

Langkah:
1. Ekspor ONNX fp32 (opset 17, batch 1) dan cek bentuk input/output + tidak ada tensor float64.
2. Kuantisasi int8 dinamis (MatMul/Gemm, bobot per kanal) -> ukuran ~1/3. Model int8 dibandingkan
   dengan fp32 pada foto valid memakai aturan aplikasi (scan_rules.py): kelas sama, IoU mask, skor.
   Jika int8 terlalu menyimpang (--max-int8-disagree), aplikasi memakai fp32.
3. Kalibrasi porsi: per kelas, median (piksel mask makanan / piksel mask piring/mangkuk) di train,
   (kelas yang porsinya bukan satu potong, mis. bakso semangkuk: potongan di satu wadah digabung dulu),
   dihitung pada grid mask yang sama dengan model (mask_size x mask_size, seluruh foto). Rasio inilah
   ref_ratio TIDAK dipakai aplikasi lagi (porsi = porsi standar / jumlah potong, lihat
   buildScanResult di scan_result.dart); tetap ditulis untuk riset taksiran porsi berikutnya.
4. Tulis <out>/food_scanner_labels.json (dibaca ScannerSpec.fromJson di aplikasi). Ambang
   "yakin" diisi dari evaluate.py (--threshold) atau dibiarkan bawaan.
"""
from __future__ import annotations

import argparse
import collections
import hashlib
import json
import shutil
import sys
import time
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageOps

sys.path.insert(0, str(Path(__file__).resolve().parent))
import scan_rules as sr  # noqa: E402
import taxonomy as tx  # noqa: E402

MEAN, STD = [0.485, 0.456, 0.406], [0.229, 0.224, 0.225]
KIND = {"Piring": "plate", "Mangkuk": "bowl"}
MIN_CALIB = 15  # minimal contoh makanan-di-wadah per kelas; kurang dari ini -> pakai median grup/global


def export_onnx(checkpoint: Path, out: Path) -> Path:
    from rfdetr.detr import RFDETR

    model = RFDETR.from_checkpoint(str(checkpoint), device="cpu")  # CPU: GPU bisa sedang dipakai latihan
    tmp = out / "_onnx"
    shutil.rmtree(tmp, ignore_errors=True)
    model.export(output_dir=str(tmp), opset_version=17, batch_size=1)
    files = sorted(tmp.glob("*.onnx"))
    if not files:
        raise SystemExit("ekspor ONNX gagal: tidak ada file .onnx")
    dst = out / "food_scanner.fp32.onnx"
    shutil.move(str(files[0]), dst)
    shutil.rmtree(tmp, ignore_errors=True)
    return dst


def check_graph(path: Path) -> dict:
    import onnx

    g = onnx.load(str(path))
    doubles = [i.name for i in g.graph.initializer if i.data_type == onnx.TensorProto.DOUBLE]
    if doubles:
        raise SystemExit(f"model berisi {len(doubles)} tensor float64 (tidak didukung di HP)")

    def dims(v):
        return [d.dim_value for d in v.type.tensor_type.shape.dim]

    ins = {i.name: dims(i) for i in g.graph.input}
    outs = {o.name: dims(o) for o in g.graph.output}
    return {"inputs": ins, "outputs": outs, "opset": max(o.version for o in g.opset_import if o.domain in ("", "ai.onnx"))}


def strip_docs(path: Path) -> None:
    """Hapus doc_string node: jejak stack Python dari ekspor (~11 MB, berisi path lokal), tidak dipakai saat inferensi."""
    import onnx

    m = onnx.load(str(path))
    for n in m.graph.node:
        n.doc_string = ""
    onnx.save(m, str(path))


def quantize(fp32: Path, dst: Path) -> Path:
    from onnxruntime.quantization import QuantType, quantize_dynamic

    quantize_dynamic(str(fp32), str(dst), op_types_to_quantize=["MatMul", "Gemm"], per_channel=True,
                     weight_type=QuantType.QInt8)
    return dst


def preprocess(path: Path, size: int) -> tuple[np.ndarray, int, int]:
    """Sama dengan pipeline val RF-DETR (dipakai saat training) dan aplikasi: orientasi EXIF, RGB, resize PIL
    BILINEAR (dengan antialias) ke size x size tanpa menjaga rasio, normalisasi ImageNet.

    Bukan cv2.INTER_LINEAR: cv2 tidak menghaluskan saat mengecilkan, jadi berbeda dari input training
    (rata-rata 1-3, maks. >170 dari 255 pada foto uji)."""
    try:
        with Image.open(path) as im:
            rgb = ImageOps.exif_transpose(im).convert("RGB")
    except OSError as e:
        raise ValueError(f"tidak bisa membaca {path}") from e
    w, h = rgb.size
    small = np.asarray(rgb.resize((size, size), Image.BILINEAR), np.float32)
    x = (small / 255.0 - np.array(MEAN, np.float32)) / np.array(STD, np.float32)
    return x.transpose(2, 0, 1)[None].copy(), w, h


class Runner:
    def __init__(self, path: Path, threads: int = 0):
        import onnxruntime as ort

        opts = ort.SessionOptions()
        if threads:
            opts.intra_op_num_threads = threads
        self.session = ort.InferenceSession(str(path), opts, providers=["CPUExecutionProvider"])
        self.input = self.session.get_inputs()[0]
        self.size = int(self.input.shape[-1])
        self.names = [o.name for o in self.session.get_outputs()]

    def __call__(self, x: np.ndarray) -> dict[str, np.ndarray]:
        return dict(zip(self.names, self.session.run(None, {self.input.name: x})))


def detect(outs: dict[str, np.ndarray], kinds: list[str], min_score: float, container_score: float):
    return sr.postprocess(outs["labels"][0], outs["dets"][0], outs["masks"][0], kinds,
                          min_score=min_score, container_score=container_score)


def compare_int8(fp32: Path, int8: Path, images: list[Path], kinds: list[str], min_score: float,
                 container_score: float) -> dict:
    a, b = Runner(fp32), Runner(int8)
    matched, total, score_diff, ious, ms_a, ms_b, max_logit = 0, 0, [], [], [], [], 0.0
    for p in images:
        x, _, _ = preprocess(p, a.size)
        t0 = time.perf_counter()
        oa = a(x)
        t1 = time.perf_counter()
        ob = b(x)
        t2 = time.perf_counter()
        ms_a.append((t1 - t0) * 1000)
        ms_b.append((t2 - t1) * 1000)
        max_logit = max(max_logit, float(np.abs(oa["labels"] - ob["labels"]).max()))
        da = detect(oa, kinds, min_score, container_score)
        db = detect(ob, kinds, min_score, container_score)
        for d in da:
            total += 1
            best = max((e for e in db if e.cls == d.cls), key=lambda e: e.mask_iou(d), default=None)
            if best is not None and best.mask_iou(d) >= 0.5:
                matched += 1
                ious.append(best.mask_iou(d))
                score_diff.append(abs(best.score - d.score))
    return {
        "images": len(images), "fp32_detections": total,
        "int8_same_class_and_mask": round(matched / total, 4) if total else None,
        "median_mask_iou": round(float(np.median(ious)), 4) if ious else None,
        "p95_score_diff": round(float(np.percentile(score_diff, 95)), 4) if score_diff else None,
        "max_logit_diff": round(max_logit, 3),
        "cpu_ms_fp32": round(float(np.median(ms_a)), 1), "cpu_ms_int8": round(float(np.median(ms_b)), 1),
    }


def raster(polys, w: int, h: int, m: int) -> np.ndarray:
    canvas = np.zeros((m, m), np.uint8)
    for p in polys:
        pts = np.asarray(p, np.float64).reshape(-1, 2) * [m / w, m / h]
        cv2.fillPoly(canvas, [np.round(pts).astype(np.int32)], 1)
    return canvas.astype(bool)


def merge_classes(classes: list[str]) -> set[str]:
    """Kelas yang porsi standarnya bukan satu potong: potongan di satu wadah = satu item (scan_rules.merges_pieces)."""
    foods = sr.load_foods()
    return {n for n in classes if n not in KIND and sr.merges_pieces(foods[tx.FOOD_IDS[n]]["serving_label"])}


def _container(fm: np.ndarray, conts: list) -> int:
    """Indeks wadah untuk mask makanan (aturan containerFor di aplikasi), -1 jika tidak ada."""
    fp = int(fm.sum())
    best, best_inside = -1, 0.5
    for i, (_, cm) in enumerate(conts):
        inside = float((fm & cm).sum() / fp)
        if inside >= best_inside and cm.sum() > fp:
            best, best_inside = i, inside
    return best


def calibrate(coco_path: Path, classes: list[str], mask_size: int,
              merge: set[str] = frozenset()) -> tuple[dict[str, float], dict]:
    """Median rasio piksel makanan/wadah per kelas (food di dalam wadah, aturan sama dengan aplikasi).

    Kelas [merge]: semua potongan kelas itu di wadah yang sama digabung dulu (seperti buildScanResult).
    """
    coco = json.loads(coco_path.read_text(encoding="utf-8"))
    names = {c["id"]: c["name"] for c in coco["categories"]}
    imgs = {i["id"]: i for i in coco["images"]}
    by_img = collections.defaultdict(list)
    for a in coco["annotations"]:
        by_img[a["image_id"]].append(a)
    ratios = collections.defaultdict(list)
    seen = collections.Counter()
    for image_id, anns in by_img.items():
        info = imgs[image_id]
        w, h = info["width"], info["height"]
        conts, foods = [], []
        for a in anns:
            mask = raster(a["segmentation"], w, h, mask_size)
            if mask.sum() < mask.size * 0.002:
                continue
            (conts if names[a["category_id"]] in KIND else foods).append((names[a["category_id"]], mask))
        units, merged = [], {}
        for name, fm in foods:
            if name in merge:
                key = (name, _container(fm, conts))
                merged[key] = merged[key] | fm if key in merged else fm
            else:
                units.append((name, fm))
        units += [(name, fm) for (name, _), fm in merged.items()]
        for name, fm in units:
            seen[name] += 1
            k = _container(fm, conts)
            if k >= 0:
                ratios[name].append(int(fm.sum()) / float(conts[k][1].sum()))
    allr = [r for v in ratios.values() for r in v]
    global_median = float(np.median(allr)) if allr else 0.0
    out, info = {}, {}
    for n in classes:
        if n in KIND:
            continue
        v = ratios.get(n, [])
        if len(v) >= MIN_CALIB:
            out[n] = float(np.median(v))
            src = "kelas"
        else:
            out[n] = 0.0  # terlalu sedikit contoh -> aplikasi memakai porsi standar
            src = "porsi standar (contoh kurang)"
        info[n] = {"in_container": len(v), "annotations": seen[n],
                   "coverage": round(len(v) / seen[n], 3) if seen[n] else 0.0,
                   "ref_ratio": round(out[n], 4), "p25": round(float(np.percentile(v, 25)), 4) if v else None,
                   "p75": round(float(np.percentile(v, 75)), 4) if v else None, "source": src}
    info["_global_median"] = round(global_median, 4)
    return out, info


def model_id(onnx: Path) -> str:
    """Sidik isi model; aplikasi membuang salinan model lama di cache jika berbeda."""
    return hashlib.sha256(onnx.read_bytes()).hexdigest()[:16]


def spec(classes: list[str], ref: dict[str, float], shapes: dict, threshold: float, min_score: float,
         container_score: float, description: str, merge: set[str], mid: str) -> dict:
    (in_name, in_shape), = shapes["inputs"].items()
    outs = shapes["outputs"]
    q, num_logits = outs["labels"][1], outs["labels"][2]
    return {
        "description": description,
        "model": "RF-DETR-Seg Small (Apache-2.0), dilatih ulang pada foto makanan; berjalan di perangkat",
        "model_id": mid,
        "input": {"name": in_name, "size": in_shape[-1], "mean": MEAN, "std": STD},
        "outputs": {"boxes": "dets", "logits": "labels", "masks": "masks", "num_queries": q,
                    "num_logits": num_logits, "mask_size": outs["masks"][-1]},
        "threshold": threshold, "min_score": min_score, "container_score": container_score,
        "classes": [{"index": i, "label": n, "food_id": tx.FOOD_IDS[n], "kind": KIND.get(n, "food"),
                     **({"ref_ratio": round(ref.get(n, 0.0), 5), "merge_pieces": n in merge} if n not in KIND else {})}
                    for i, n in enumerate(classes)],
    }


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--checkpoint", type=Path, help="wajib, kecuali dengan --recalibrate")
    p.add_argument("--data", type=Path, default=Path("data/coco"))
    p.add_argument("--out", type=Path, default=Path("exports/final"))
    p.add_argument("--threshold", type=float, default=0.6)
    p.add_argument("--min-score", type=float, default=0.3)
    p.add_argument("--container-score", type=float, default=0.4)
    p.add_argument("--compare-images", type=int, default=150)
    p.add_argument("--max-int8-disagree", type=float, default=0.05)
    p.add_argument("--skip-export", action="store_true", help="pakai food_scanner.fp32.onnx yang sudah ada")
    p.add_argument("--recalibrate", action="store_true",
                   help="hanya hitung ulang ref_ratio/merge_pieces di <out>/food_scanner_labels.json (ambang tetap)")
    args = p.parse_args()
    if not args.recalibrate and not args.checkpoint:
        p.error("--checkpoint wajib")

    args.out.mkdir(parents=True, exist_ok=True)
    classes = json.loads((args.data / "class_masks.json").read_text(encoding="utf-8"))["classes"]
    merge = merge_classes(classes)
    if args.recalibrate:
        path = args.out / "food_scanner_labels.json"
        labels = json.loads(path.read_text(encoding="utf-8"))
        assert [c["label"] for c in labels["classes"]] == classes, "kelas label != dataset"
        ref, calib = calibrate(args.data / "train" / "_annotations.coco.json", classes,
                               labels["outputs"]["mask_size"], merge)
        for c in labels["classes"]:
            if c["kind"] == "food":
                c["ref_ratio"], c["merge_pieces"] = round(ref.get(c["label"], 0.0), 5), c["label"] in merge
        if (args.out / "food_scanner.onnx").exists():
            labels["model_id"] = model_id(args.out / "food_scanner.onnx")
        path.write_text(json.dumps(labels, indent=1, ensure_ascii=False), encoding="utf-8")
        report = args.out / "export_report.json"
        if report.exists():
            r = json.loads(report.read_text(encoding="utf-8"))
            r["calibration"] = calib
            report.write_text(json.dumps(r, indent=1, ensure_ascii=False), encoding="utf-8")
        print(f"dikalibrasi ulang: {path}; digabung per wadah: {sorted(merge)}")
        return
    fp32 = args.out / "food_scanner.fp32.onnx"
    if not args.skip_export:
        fp32 = export_onnx(args.checkpoint, args.out)
    strip_docs(fp32)
    shapes = check_graph(fp32)
    print("graf:", shapes, f"{fp32.stat().st_size / 1e6:.1f} MB", flush=True)
    num_logits = shapes["outputs"]["labels"][2]
    if num_logits < len(classes):
        raise SystemExit(f"model punya {num_logits} logit, tapi dataset {len(classes)} kelas")
    kinds = [KIND.get(n, "food") for n in classes]

    int8 = quantize(fp32, args.out / "food_scanner.int8.onnx")
    print(f"int8: {int8.stat().st_size / 1e6:.1f} MB", flush=True)
    valid = sorted((args.data / "valid").glob("*.jpg"))
    rng = np.random.default_rng(0)
    pick = [valid[i] for i in rng.choice(len(valid), min(args.compare_images, len(valid)), replace=False)]
    cmp = compare_int8(fp32, int8, pick, kinds, args.min_score, args.container_score)
    print("fp32 vs int8:", cmp, flush=True)
    agree = cmp["int8_same_class_and_mask"] or 0.0
    chosen = int8 if agree >= 1 - args.max_int8_disagree else fp32
    shutil.copy2(chosen, args.out / "food_scanner.onnx")

    ref, calib = calibrate(args.data / "train" / "_annotations.coco.json", classes, shapes["outputs"]["masks"][-1],
                           merge)
    description = (f"Pemindai makanan PureFit: {len(classes) - len(KIND)} makanan + piring/mangkuk "
                   f"(skala porsi). Model {'int8' if chosen == int8 else 'fp32'}.")
    labels = spec(classes, ref, shapes, args.threshold, args.min_score, args.container_score, description, merge,
                  model_id(args.out / "food_scanner.onnx"))
    (args.out / "food_scanner_labels.json").write_text(json.dumps(labels, indent=1, ensure_ascii=False),
                                                       encoding="utf-8")
    report = {"graph": shapes, "int8_vs_fp32": cmp, "shipped": chosen.name, "calibration": calib}
    (args.out / "export_report.json").write_text(json.dumps(report, indent=1, ensure_ascii=False), encoding="utf-8")
    print(f"dipakai: {chosen.name} -> {args.out / 'food_scanner.onnx'}")
    low = {n: v["in_container"] for n, v in calib.items() if isinstance(v, dict) and v["ref_ratio"] == 0}
    print("kelas tanpa kalibrasi (porsi standar):", low)


if __name__ == "__main__":
    main()
