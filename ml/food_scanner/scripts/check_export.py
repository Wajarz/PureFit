"""Cek awal: apakah RF-DETR-Seg bisa diekspor ke ONNX dan jalan di ONNX Runtime versi HP.

    .venv/Scripts/python -I scripts/check_export.py --size small --out exports/check
    <venv ORT 1.28>/python -I scripts/check_export.py --run-only exports/check/inference_model.onnx

Langkah 1 (venv utama): ekspor model pralatih (COCO) ke ONNX, cetak input/output,
opset, jenis operator, dan waktu inferensi CPU di ONNX Runtime versi terpasang.
Langkah 2 (--run-only, venv lain): muat file yang sama di versi ONNX Runtime lain
(1.28 = versi flutter_onnxruntime di Android/iOS) dan bandingkan keluarannya.
"""
from __future__ import annotations

import argparse
import collections
import json
import time
from pathlib import Path

import numpy as np


def run(model_path: Path, seed: int = 0) -> dict:
    import onnxruntime as ort

    session = ort.InferenceSession(str(model_path), providers=["CPUExecutionProvider"])
    inputs = session.get_inputs()
    shape = [d if isinstance(d, int) else 1 for d in inputs[0].shape]
    pixels = np.random.default_rng(seed).random(shape, dtype=np.float32)
    session.run(None, {inputs[0].name: pixels})  # pemanasan
    start = time.perf_counter()
    outs = session.run(None, {inputs[0].name: pixels})
    ms = (time.perf_counter() - start) * 1000
    return {
        "ort": ort.__version__,
        "input": (inputs[0].name, shape),
        "outputs": [(o.name, list(v.shape)) for o, v in zip(session.get_outputs(), outs)],
        "ms": round(ms, 1),
        "values": outs,
    }


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--size", default="small", choices=["nano", "small", "medium"])
    p.add_argument("--out", type=Path, default=Path("exports/check"))
    p.add_argument("--run-only", type=Path)
    args = p.parse_args()

    if args.run_only:
        result = run(args.run_only)
        ref = args.run_only.with_suffix(".ref.npz")
        print(f"ONNX Runtime {result['ort']}: input {result['input']}, {result['ms']} ms")
        for name, shape in result["outputs"]:
            print(f"  output {name} {shape}")
        if ref.exists():
            saved = np.load(ref)
            for i, value in enumerate(result["values"]):
                diff = float(np.abs(value - saved[f"o{i}"]).max())
                print(f"  selisih maks output {i} vs referensi: {diff:.3g}")
        return

    import onnx
    from rfdetr import RFDETRSegMedium, RFDETRSegNano, RFDETRSegSmall

    cls = {"nano": RFDETRSegNano, "small": RFDETRSegSmall, "medium": RFDETRSegMedium}[args.size]
    model = cls()
    args.out.mkdir(parents=True, exist_ok=True)
    model.export(output_dir=str(args.out), opset_version=17, batch_size=1)
    files = sorted(args.out.glob("*.onnx"))
    print("file ONNX:", [f"{f.name} ({f.stat().st_size / 1e6:.1f} MB)" for f in files])
    path = files[0]
    graph = onnx.load(str(path))
    ops = collections.Counter(n.op_type for n in graph.graph.node)
    doubles = [i.name for i in graph.graph.initializer if i.data_type == onnx.TensorProto.DOUBLE]
    print("opset:", [(o.domain or "ai.onnx", o.version) for o in graph.opset_import])
    print("operator:", json.dumps(dict(sorted(ops.items()))))
    print("tensor float64:", len(doubles))
    result = run(path)
    print(f"ONNX Runtime {result['ort']}: input {result['input']}, {result['ms']} ms")
    for name, shape in result["outputs"]:
        print(f"  output {name} {shape}")
    np.savez(path.with_suffix(".ref.npz"), **{f"o{i}": v for i, v in enumerate(result["values"])})


if __name__ == "__main__":
    main()
