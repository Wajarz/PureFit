"""Fine-tune D-FINE (Apache-2.0) untuk mendeteksi makanan Indonesia.

Contoh (dari folder ml/food_detector):
    .venv/Scripts/python -I scripts/train.py --dataset data/raw/indofood-yolo \
        --model ustc-community/dfine-small-coco --epochs 36 --out runs/dfine-s

Menambah kelas ke model yang sudah ada (indeks kelas lama tetap sama):
    .venv/Scripts/python -I scripts/train.py --dataset data/merged         --model ustc-community/dfine-small-coco --init-from runs/dfine-s/best --epochs 18 --out runs/dfine-s-19

Hasil:
    runs/<nama>/best/         checkpoint terbaik (bobot EMA) format Hugging Face
    runs/<nama>/log.jsonl     loss & metrik validasi per evaluasi
    runs/<nama>/metrics.json  metrik akhir di split test + confusion matrix
"""
from __future__ import annotations

import argparse
import json
import math
import random
import sys
import time
from pathlib import Path

import numpy as np
import torch
from torch.utils.data import DataLoader

sys.path.insert(0, str(Path(__file__).resolve().parent))
import metrics  # noqa: E402
import yolo_data  # noqa: E402
from food_dataset import YoloDetectionDataset, collate  # noqa: E402
from postprocess import postprocess  # noqa: E402

# Skor minimum agar aplikasi menampilkan hasil deteksi (sama dengan Dart).
APP_THRESHOLD = 0.5


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser()
    p.add_argument("--dataset", type=Path, required=True)
    p.add_argument("--model", default="ustc-community/dfine-small-coco")
    p.add_argument("--init-from", type=Path,
                   help="Checkpoint hasil fine-tune sebelumnya sebagai titik awal (bukan bobot COCO). "
                        "Baris kepala klasifikasi untuk kelas yang namanya sama disalin; kelas baru mulai dari nol.")
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--epochs", type=int, default=36)
    p.add_argument("--batch", type=int, default=8)
    p.add_argument("--lr", type=float, default=1e-4)
    p.add_argument("--backbone-lr", type=float, default=2e-5)
    p.add_argument("--weight-decay", type=float, default=1e-4)
    p.add_argument("--warmup-steps", type=int, default=200)
    p.add_argument("--workers", type=int, default=4)
    p.add_argument("--eval-every", type=int, default=2)
    p.add_argument("--max-steps-per-epoch", type=int, default=0, help="0 = semua (untuk uji cepat)")
    p.add_argument("--seed", type=int, default=42)
    p.add_argument("--no-bf16", action="store_true")
    return p.parse_args()


def seed_everything(seed: int) -> None:
    random.seed(seed)
    np.random.seed(seed)
    torch.manual_seed(seed)
    torch.cuda.manual_seed_all(seed)


def param_groups(model, lr: float, backbone_lr: float, weight_decay: float):
    groups = {
        ("backbone", True): [], ("backbone", False): [],
        ("rest", True): [], ("rest", False): [],
    }
    for name, param in model.named_parameters():
        if not param.requires_grad:
            continue
        part = "backbone" if ".backbone." in f".{name}" else "rest"
        decay = param.ndim > 1 and "norm" not in name.lower()
        groups[(part, decay)].append(param)
    return [
        {"params": params, "lr": backbone_lr if part == "backbone" else lr,
         "weight_decay": weight_decay if decay else 0.0}
        for (part, decay), params in groups.items() if params
    ]


@torch.no_grad()
def copy_class_rows(model, checkpoint: Path, names: list[str]) -> list[str]:
    """Salin bobot kepala klasifikasi per kelas dari checkpoint lama ke model baru.

    Tensor yang dimensi pertamanya = jumlah kelas lama (enc_score_head, class_embed per
    lapisan decoder) atau jumlah kelas + 1 (denoising_class_embed; baris terakhir =
    padding) disalin baris demi baris untuk kelas yang namanya sama. Bagian lain model
    sudah dimuat utuh oleh from_pretrained.
    """
    from safetensors.torch import load_file

    old_config = json.loads((checkpoint / "config.json").read_text(encoding="utf-8"))
    old_names = [old_config["id2label"][str(i)] for i in range(len(old_config["id2label"]))]
    pairs = [(names.index(n), j) for j, n in enumerate(old_names) if n in names]
    old_state = load_file(str(checkpoint / "model.safetensors"))
    new_state = model.state_dict()
    copied = []
    for key, old_tensor in old_state.items():
        if key not in new_state or new_state[key].shape == old_tensor.shape:
            continue
        rows = old_tensor.shape[0]
        if rows not in (len(old_names), len(old_names) + 1) or new_state[key].shape[1:] != old_tensor.shape[1:]:
            continue
        for new_index, old_index in pairs:
            new_state[key][new_index].copy_(old_tensor[old_index])
        if rows == len(old_names) + 1:  # baris padding denoising -> indeks padding baru
            new_state[key][-1].copy_(old_tensor[-1])
        copied.append(key)
    return copied


@torch.no_grad()
def predict_split(model, samples, device, batch_size=8, workers=2, threshold=0.01):
    dataset = YoloDetectionDataset(samples, train=False)
    loader = DataLoader(dataset, batch_size=batch_size, shuffle=False,
                        num_workers=workers, collate_fn=collate)
    model.eval()
    predictions: list = [None] * len(samples)
    for pixels, _, indices in loader:
        outputs = model(pixel_values=pixels.to(device, non_blocking=True))
        logits = outputs.logits.float().cpu().numpy()
        boxes = outputs.pred_boxes.float().cpu().numpy()
        for row, index in enumerate(indices):
            predictions[index] = postprocess(logits[row], boxes[row], threshold=threshold)
    return predictions


def evaluate(model, samples, device, num_classes, workers=2) -> dict:
    predictions = predict_split(model, samples, device, workers=workers)
    result = metrics.coco_map(samples, predictions, num_classes)
    result.update(metrics.image_level(samples, predictions, APP_THRESHOLD))
    return result, predictions


def main() -> None:
    args = parse_args()
    seed_everything(args.seed)
    args.out.mkdir(parents=True, exist_ok=True)
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")

    from timm.utils import ModelEmaV3
    from transformers import DFineForObjectDetection

    names = yolo_data.read_class_names(args.dataset / "data.yaml")
    train_samples = yolo_data.load_split(args.dataset, "train")
    val_samples = yolo_data.load_split(args.dataset, "valid")
    test_samples = yolo_data.load_split(args.dataset, "test")
    # Foto tanpa label tetap dipakai (contoh negatif), tapi beri tahu.
    print(f"train={len(train_samples)} valid={len(val_samples)} test={len(test_samples)} kelas={names}")

    id2label = dict(enumerate(names))
    model = DFineForObjectDetection.from_pretrained(
        args.init_from or args.model,
        id2label=id2label,
        label2id={v: k for k, v in id2label.items()},
        ignore_mismatched_sizes=True,
    )
    if args.init_from:
        copied = copy_class_rows(model, args.init_from, names)
        print(f"kepala klasifikasi disalin dari {args.init_from}: {copied}")
    model = model.to(device)
    ema = ModelEmaV3(model, decay=0.9995, use_warmup=True)

    loader = DataLoader(
        YoloDetectionDataset(train_samples, train=True),
        batch_size=args.batch, shuffle=True, drop_last=True,
        num_workers=args.workers, persistent_workers=args.workers > 0,
        pin_memory=True, collate_fn=collate,
    )
    steps_per_epoch = len(loader) if not args.max_steps_per_epoch else min(len(loader), args.max_steps_per_epoch)
    total_steps = steps_per_epoch * args.epochs
    optimizer = torch.optim.AdamW(param_groups(model, args.lr, args.backbone_lr, args.weight_decay))
    base_lrs = [g["lr"] for g in optimizer.param_groups]

    def set_lr(step: int) -> None:
        if step < args.warmup_steps:
            factor = (step + 1) / args.warmup_steps
        else:
            progress = (step - args.warmup_steps) / max(total_steps - args.warmup_steps, 1)
            factor = 0.05 + 0.95 * 0.5 * (1 + math.cos(math.pi * progress))
        for group, base in zip(optimizer.param_groups, base_lrs):
            group["lr"] = base * factor

    use_bf16 = device.type == "cuda" and not args.no_bf16
    log_path = args.out / "log.jsonl"
    log_path.write_text("", encoding="utf-8")
    (args.out / "train_args.json").write_text(
        json.dumps({k: str(v) for k, v in vars(args).items()}, indent=2), encoding="utf-8")

    best_map, step = -1.0, 0
    started = time.time()
    for epoch in range(1, args.epochs + 1):
        model.train()
        losses = []
        for batch_index, (pixels, targets, _) in enumerate(loader):
            if args.max_steps_per_epoch and batch_index >= args.max_steps_per_epoch:
                break
            set_lr(step)
            pixels = pixels.to(device, non_blocking=True)
            labels = [{k: v.to(device) for k, v in t.items()} for t in targets]
            with torch.autocast("cuda", dtype=torch.bfloat16, enabled=use_bf16):
                outputs = model(pixel_values=pixels, labels=labels)
            loss = outputs.loss
            if not torch.isfinite(loss):
                raise RuntimeError(f"loss tidak valid di step {step}: {loss.item()}")
            optimizer.zero_grad(set_to_none=True)
            loss.backward()
            torch.nn.utils.clip_grad_norm_(model.parameters(), max_norm=0.1)
            optimizer.step()
            ema.update(model, step=step)
            losses.append(loss.item())
            step += 1

        record = {
            "epoch": epoch, "step": step, "loss": float(np.mean(losses)),
            "lr": optimizer.param_groups[-1]["lr"], "minutes": (time.time() - started) / 60,
        }
        is_last = epoch == args.epochs
        if epoch % args.eval_every == 0 or is_last or epoch > args.epochs - 4:
            result, _ = evaluate(ema.module, val_samples, device, len(names))
            record.update({f"val_{k}": v for k, v in result.items() if k != "per_class_ap50"})
            if result["map"] > best_map:
                best_map = result["map"]
                ema.module.save_pretrained(args.out / "best")
                record["saved"] = True
        print(json.dumps(record), flush=True)
        with log_path.open("a", encoding="utf-8") as f:
            f.write(json.dumps(record) + "\n")

    # Evaluasi akhir checkpoint terbaik di split test (belum pernah dipakai memilih).
    best = DFineForObjectDetection.from_pretrained(args.out / "best").to(device)
    final = {}
    for split, samples in (("valid", val_samples), ("test", test_samples)):
        result, predictions = evaluate(best, samples, device, len(names))
        result["per_class_ap50"] = dict(zip(names, result["per_class_ap50"]))
        result["confusion_top1"] = metrics.confusion(samples, predictions, len(names)).tolist()
        final[split] = result
    final["class_names"] = names
    final["app_threshold"] = APP_THRESHOLD
    (args.out / "metrics.json").write_text(json.dumps(final, indent=2), encoding="utf-8")
    print("TEST", json.dumps({k: v for k, v in final["test"].items()
                              if k not in ("per_class_ap50", "confusion_top1")}))


if __name__ == "__main__":
    main()
