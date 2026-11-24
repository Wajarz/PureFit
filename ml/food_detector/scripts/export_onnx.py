"""Ekspor checkpoint D-FINE ke ONNX untuk aplikasi, lalu verifikasi.

Contoh:
    .venv/Scripts/python -I scripts/export_onnx.py --checkpoint runs/dfine-s/best \
        --dataset data/raw/indofood-yolo --out exports

Hasil di --out:
    food_detector.onnx        input `pixel_values` (1,3,640,640) float32 0-1
                              output `logits` (1,Q,C) dan `pred_boxes` (1,Q,4)
    food_detector_labels.json kelas, id makanan PureFit, threshold, versi
    export_report.json        selisih PyTorch vs ONNX + info opset

Verifikasi: keluaran ONNX Runtime dibandingkan dengan PyTorch pada beberapa
foto test; ekspor gagal jika selisih skor > 1e-3 atau label top-1 berbeda.
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import sys
from pathlib import Path

import numpy as np
import torch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import yolo_data  # noqa: E402
from onnx_runner import OnnxDetector, preprocess  # noqa: E402
from postprocess import postprocess, sigmoid  # noqa: E402

OPSET = 18
APP_THRESHOLD = 0.5
ROOT = Path(__file__).resolve().parents[1]


class Wrapper(torch.nn.Module):
    def __init__(self, model):
        super().__init__()
        self.model = model

    def forward(self, pixel_values):
        out = self.model(pixel_values=pixel_values)
        return out.logits, out.pred_boxes


def freeze_position_embeddings(model, size: int):
    """Jadikan position embedding sin/cos konstanta untuk input ukuran tetap.

    transformers menghitungnya dengan float64; ONNX Runtime 1.28 (versi di
    Android/iOS lewat flutter_onnxruntime) tidak punya kernel Cos/Sin untuk
    double sehingga model gagal dimuat. Karena ukuran input selalu `size`,
    nilainya dihitung sekali (eager) lalu dipakai sebagai konstanta.
    Mengembalikan fungsi untuk memulihkan perilaku asli.
    """
    from transformers.models.d_fine import modeling_d_fine as md

    original = md.DFineSinePositionEmbedding.forward
    captured: dict[int, torch.Tensor] = {}

    def capture(self, width, height, device, dtype):
        out = original(self, width, height, device, dtype)
        captured[id(self)] = out.detach().clone()
        return out

    md.DFineSinePositionEmbedding.forward = capture
    with torch.no_grad():
        model(pixel_values=torch.zeros(1, 3, size, size))
    if not captured:
        md.DFineSinePositionEmbedding.forward = original
        raise RuntimeError("Position embedding tidak ditemukan; struktur model berubah?")

    def frozen(self, width, height, device, dtype):
        return captured[id(self)].to(device=device, dtype=dtype)

    md.DFineSinePositionEmbedding.forward = frozen

    def restore() -> None:
        md.DFineSinePositionEmbedding.forward = original

    return restore


def double_tensors(proto) -> list[str]:
    """Nama tensor bertipe float64 di graph (harus kosong untuk ORT mobile)."""
    import onnx

    inferred = onnx.shape_inference.infer_shapes(proto)
    double = onnx.TensorProto.DOUBLE
    names = [v.name for v in list(inferred.graph.value_info) + list(inferred.graph.output)
             if v.type.tensor_type.elem_type == double]
    names += [i.name for i in inferred.graph.initializer if i.data_type == double]
    for node in inferred.graph.node:
        if node.op_type == "Cast":
            for attr in node.attribute:
                if attr.name == "to" and attr.i == double:
                    names.append(node.name)
    return names


def export(model, path: Path, size: int) -> None:
    dummy = torch.rand(1, 3, size, size)
    restore = freeze_position_embeddings(model, size)
    try:
        _export(model, path, dummy)
    finally:
        restore()


def _export(model, path: Path, dummy: torch.Tensor) -> None:
    wrapper = Wrapper(model).eval()
    try:
        torch.onnx.export(
            wrapper, (dummy,), str(path), input_names=["pixel_values"],
            output_names=["logits", "pred_boxes"], opset_version=OPSET, dynamo=True,
            external_data=False,
        )
    except Exception as error:  # noqa: BLE001 - fallback ke exporter lama
        print(f"exporter dynamo gagal ({type(error).__name__}: {error}); mencoba exporter TorchScript")
        torch.onnx.export(
            wrapper, (dummy,), str(path), input_names=["pixel_values"],
            output_names=["logits", "pred_boxes"], opset_version=OPSET, dynamo=False,
            do_constant_folding=True,
        )


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--checkpoint", required=True, help="Folder checkpoint HF atau id model")
    p.add_argument("--dataset", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--class-map", type=Path, default=ROOT / "class_map.json")
    p.add_argument("--verify-images", type=int, default=12)
    p.add_argument("--version", default=dt.date.today().strftime("%Y.%m.%d"))
    p.add_argument("--int8", action="store_true", help="Juga buat versi int8 (lebih kecil)")
    args = p.parse_args()

    import onnx
    from transformers import DFineForObjectDetection

    args.out.mkdir(parents=True, exist_ok=True)
    model = DFineForObjectDetection.from_pretrained(args.checkpoint).eval()
    names = [model.config.id2label[i] for i in range(len(model.config.id2label))]
    onnx_path = args.out / "food_detector.onnx"
    export(model, onnx_path, 640)

    proto = onnx.load(str(onnx_path))
    onnx.checker.check_model(proto)
    opsets = {o.domain or "ai.onnx": o.version for o in proto.opset_import}
    op_types = sorted({n.op_type for n in proto.graph.node})
    doubles = double_tensors(proto)
    if doubles:
        raise SystemExit(f"Masih ada tensor float64 (tidak jalan di ORT mobile): {doubles[:10]}")

    # Bandingkan PyTorch vs ONNX Runtime pada foto test, di level DETEKSI.
    # Perbandingan per indeks query tidak bisa dipakai: D-FINE memilih 300
    # proposal encoder dengan TopK, sehingga proposal latar belakang yang
    # skornya hampir seri bisa bertukar urutan (selisih numerik ~1e-6).
    samples = yolo_data.load_split(args.dataset, "test")[: args.verify_images]
    detector = OnnxDetector(onnx_path)
    max_score_diff = max_box_diff = 0.0
    raw_score_diff = raw_box_diff = 0.0
    top1_mismatch = unmatched = 0
    for sample in samples:
        pixels = preprocess(sample.image)
        with torch.no_grad():
            ref = model(pixel_values=torch.from_numpy(pixels))
        ref_logits, ref_boxes = ref.logits[0].numpy(), ref.pred_boxes[0].numpy()
        logits, boxes = detector.raw(pixels)
        raw_score_diff = max(raw_score_diff, float(np.abs(sigmoid(logits) - sigmoid(ref_logits)).max()))
        raw_box_diff = max(raw_box_diff, float(np.abs(boxes - ref_boxes).max()))
        expected = postprocess(ref_logits, ref_boxes, threshold=0.05)
        actual = postprocess(logits, boxes, threshold=0.05)
        if expected and (not actual or expected[0].label != actual[0].label):
            top1_mismatch += 1
        for e in expected:
            same = [a for a in actual if a.label == e.label]
            if not same:
                unmatched += 1
                continue
            best = min(same, key=lambda a: abs(a.x0 - e.x0) + abs(a.y0 - e.y0) + abs(a.x1 - e.x1) + abs(a.y1 - e.y1))
            max_score_diff = max(max_score_diff, abs(best.score - e.score))
            max_box_diff = max(max_box_diff, abs(best.x0 - e.x0), abs(best.y0 - e.y0),
                               abs(best.x1 - e.x1), abs(best.y1 - e.y1))
    report = {
        "opsets": opsets,
        "ir_version": proto.ir_version,
        "op_types": op_types,
        "size_mb": round(onnx_path.stat().st_size / 2**20, 2),
        "sha256": hashlib.sha256(onnx_path.read_bytes()).hexdigest(),
        "verified_images": len(samples),
        "max_score_diff": max_score_diff,
        "max_box_diff": max_box_diff,
        "unmatched_detections": unmatched,
        "top1_mismatch": top1_mismatch,
        "raw_per_query_score_diff": raw_score_diff,
        "raw_per_query_box_diff": raw_box_diff,
        "num_queries": int(model.config.num_queries),
    }
    (args.out / "export_report.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps({k: v for k, v in report.items() if k != "op_types"}, indent=2))
    if max_score_diff > 1e-3 or max_box_diff > 1e-3 or unmatched or top1_mismatch:
        raise SystemExit("Verifikasi ONNX gagal: deteksi berbeda dari PyTorch.")

    class_map = json.loads(args.class_map.read_text(encoding="utf-8"))["classes"]
    labels = {
        "model": "D-FINE small (Apache-2.0), fine-tuned untuk makanan Indonesia",
        "version": args.version,
        "input": {"name": "pixel_values", "size": 640, "layout": "NCHW", "scale": "0-1", "channels": "RGB"},
        "outputs": {"logits": "logits", "boxes": "pred_boxes", "num_queries": int(model.config.num_queries)},
        "threshold": APP_THRESHOLD,
        "classes": [
            {
                "index": i,
                "name": name,
                "label": class_map[name]["label"],
                "food_id": class_map[name]["food_id"],
                "mixed_dish": bool(class_map[name].get("mixed_dish", False)),
                "composite": bool(class_map[name].get("composite", False)),
                "component": bool(class_map[name].get("component", False)),
            }
            for i, name in enumerate(names)
        ],
    }
    (args.out / "food_detector_labels.json").write_text(
        json.dumps(labels, indent=2, ensure_ascii=False), encoding="utf-8")
    print("OK ->", onnx_path)

    if args.int8:
        # Kuantisasi dinamis bobot MatMul (bagian transformer) ke int8. Backbone
        # konvolusi tetap float32. Cek akurasinya dengan evaluate_onnx.py
        # sebelum dipakai di aplikasi.
        from onnxruntime.quantization import QuantType, quantize_dynamic

        int8_path = args.out / "food_detector.int8.onnx"
        quantize_dynamic(str(onnx_path), str(int8_path),
                         op_types_to_quantize=["MatMul", "Gemm"], weight_type=QuantType.QInt8)
        print(f"int8 -> {int8_path} ({int8_path.stat().st_size / 2**20:.1f} MB)")


if __name__ == "__main__":
    main()
