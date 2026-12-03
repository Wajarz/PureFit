"""Latih RF-DETR-Seg (Apache-2.0) pada dataset COCO dari build_coco.py.

    .venv/Scripts/python -I -X utf8 scripts/train_rfdetr.py --data data/coco --out runs/seg-small \
        --size small --epochs 24 --batch 4 --accum 4

Bobot awal: checkpoint RF-DETR-Seg pralatih COCO (gratis, Apache-2.0); seluruh model lalu dilatih
pada foto makanan. Satu tambahan dari pustaka standar: **label sebagian**. Banyak dataset hanya
melabeli sebagian makanan (mis. CalorEase tidak melabeli telur). data/coco/class_masks.json
mencatat, per foto train, kelas yang benar-benar dilabeli; untuk kelas lain loss klasifikasi foto
itu ditutup (bukan dianggap "tidak ada"), sehingga telur di foto CalorEase tidak mengajari model
bahwa telur itu latar. Loss box & mask tidak berubah. Tanpa class_masks.json loss = bawaan.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import torch
import torch.nn.functional as F  # noqa: N812

MASKS: dict[int, torch.Tensor] = {}
USED: list[int] = []


def install_class_masks(path: Path) -> int:
    """Pasang mask kelas per foto ke loss klasifikasi IA-BCE RF-DETR (default TrainConfig)."""
    from rfdetr.models import criterion as crit
    from rfdetr.utilities import box_ops

    data = json.loads(path.read_text(encoding="utf-8"))
    n = len(data["classes"])
    for image_id, labelled in data["train"].items():
        m = torch.zeros(n)
        m[labelled] = 1.0
        MASKS[int(image_id)] = m
    original = crit.SetCriterion.loss_labels

    def loss_labels(self, outputs, targets, indices, num_boxes, log=True, matched_targets=None):
        ids = [int(t["image_id"]) for t in targets]
        if not self.ia_bce_loss or not any(i in MASKS for i in ids):
            return original(self, outputs, targets, indices, num_boxes, log=log, matched_targets=matched_targets)
        src_logits = outputs["pred_logits"]
        valid_mask = self._matched_valid_mask(targets, indices)
        if matched_targets is None:
            idx = self._get_src_permutation_idx(indices)
            target_classes_o = torch.cat([t["labels"][j] for t, (_, j) in zip(targets, indices)])
            target_boxes = torch.cat([t["boxes"][j] for t, (_, j) in zip(targets, indices)], dim=0)
        else:
            idx = matched_targets.source_indices
            target_classes_o = matched_targets.labels
            target_boxes = matched_targets.boxes
        alpha, gamma = self.focal_alpha, 2
        src_boxes = outputs["pred_boxes"][idx]
        iou_targets, _ = box_ops.elementwise_box_iou(
            box_ops.box_cxcywh_to_xyxy(src_boxes.detach()), box_ops.box_cxcywh_to_xyxy(target_boxes))
        pos_ious = iou_targets.clone().detach()
        prob = src_logits.sigmoid()
        pos_weights = torch.zeros_like(src_logits)
        neg_weights = prob ** gamma
        pos_ind = list(idx) + [target_classes_o]
        t = torch.clamp(prob[tuple(pos_ind)].pow(alpha) * pos_ious.pow(1 - alpha), 0.01).detach()
        if valid_mask is None:
            pos_weights[tuple(pos_ind)] = t.to(pos_weights.dtype)
            neg_weights[tuple(pos_ind)] = 1 - t.to(neg_weights.dtype)
        else:
            keep = valid_mask.to(torch.bool)
            pos_weights[tuple(pos_ind)] = (t * valid_mask).to(pos_weights.dtype)
            neg_weights[tuple(pos_ind)] = torch.where(keep, (1 - t).to(neg_weights.dtype), neg_weights[tuple(pos_ind)])
        loss_ce = neg_weights * src_logits - F.logsigmoid(src_logits) * (pos_weights + neg_weights)
        # Mask kelas: (B, C) -> (B, 1, C); kolom ekstra RF-DETR (num_classes + 1) selalu 1.
        full = torch.ones(src_logits.shape[-1], device=src_logits.device)
        rows = []
        for i in ids:
            row = full.clone()
            if i in MASKS:
                row[: MASKS[i].numel()] = MASKS[i].to(src_logits.device)
            rows.append(row)
        mask = torch.stack(rows)[:, None, :].to(loss_ce.dtype)
        if not USED:
            USED.append(1)
            print(f"label sebagian aktif: logits {tuple(src_logits.shape)}, kelas tertutup di batch pertama "
                  f"{int((mask[:, 0, :n] == 0).sum())}", flush=True)
        losses = {"loss_ce": (loss_ce * mask).sum() / num_boxes}
        if log:
            if valid_mask is None:
                correct = (src_logits[idx].argmax(dim=-1) == target_classes_o).float()
                losses["class_error"] = 100 - 100 * correct.mean() if correct.numel() else src_logits.new_zeros(())
            else:
                correct = (src_logits[idx].argmax(dim=-1) == target_classes_o).to(valid_mask.dtype)
                losses["class_error"] = 100 - 100 * (correct * valid_mask).sum() / valid_mask.sum().clamp(min=1)
        return losses

    crit.SetCriterion.loss_labels = loss_labels
    return len(MASKS)


def install_worker_cleanup() -> None:
    """Matikan worker DataLoader yang sudah selesai SEBELUM worker baru dibuat.

    Dengan persistent_workers=False, Lightning tetap memegang iterator train lama selama validasi dan
    iterator validasi selama epoch berikutnya: 4 worker train + 4 worker validasi + 4 worker train baru
    (masing-masing ~2-4 GB commit di Windows) -> alokasi gagal (OpenBLAS) dan latihan macet berjam-jam.
    Iterator yang sudah menyerahkan semua batch-nya (atau milik DataLoader yang sama) tidak dipakai lagi.
    """
    import weakref

    from torch.utils.data import dataloader as dl

    live: weakref.WeakSet = weakref.WeakSet()
    original_init = dl._MultiProcessingDataLoaderIter.__init__

    def __init__(self, loader):  # noqa: N807
        for it in list(live):
            if it._shutdown or it._persistent_workers:
                continue
            try:
                finished = it._num_yielded >= len(it)
            except TypeError:
                finished = False
            if finished or it._dataset is loader.dataset:
                it._shutdown_workers()
                print(f"worker DataLoader lama dimatikan ({it._num_yielded} batch)", flush=True)
        original_init(self, loader)
        live.add(self)

    dl._MultiProcessingDataLoaderIter.__init__ = __init__


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--data", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--size", default="small", choices=["nano", "small", "medium"])
    p.add_argument("--epochs", type=int, default=24)
    p.add_argument("--batch", type=int, default=4)
    p.add_argument("--accum", type=int, default=4)
    p.add_argument("--lr", type=float, default=1e-4)
    p.add_argument("--workers", type=int, default=4)
    p.add_argument("--resume", type=Path)
    p.add_argument("--weights", type=Path, help="mulai dari bobot ini (mis. checkpoint_best_total.pth run lama)")
    p.add_argument("--min-factor", type=float, default=0.05, help="LR akhir cosine = lr x min_factor")
    p.add_argument("--warmup", type=float, default=0.3, help="epoch warmup LR")
    p.add_argument("--eval-interval", type=int, default=1)
    p.add_argument("--device", help="mis. cpu (uji cepat saat GPU dipakai)")
    args = p.parse_args()

    from rfdetr import RFDETRSegMedium, RFDETRSegNano, RFDETRSegSmall

    install_worker_cleanup()
    masks_file = args.data / "class_masks.json"
    if masks_file.exists():
        print(f"label sebagian: mask kelas untuk {install_class_masks(masks_file)} foto train", flush=True)
    classes = json.loads((args.data / "train" / "_annotations.coco.json").read_text(encoding="utf-8"))["categories"]
    cls = {"nano": RFDETRSegNano, "small": RFDETRSegSmall, "medium": RFDETRSegMedium}[args.size]
    model_kwargs = {"device": args.device} if args.device else {}
    if args.weights:
        model_kwargs["pretrain_weights"] = str(args.weights)
    model = cls(**model_kwargs)
    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / "train_args.json").write_text(json.dumps({k: str(v) for k, v in vars(args).items()}, indent=1))
    kwargs = dict(dataset_dir=str(args.data), output_dir=str(args.out), epochs=args.epochs, batch_size=args.batch,
                  grad_accum_steps=args.accum, lr=args.lr, num_workers=args.workers,
                  class_names=[c["name"] for c in sorted(classes, key=lambda c: c["id"])],
                  checkpoint_interval=1, tensorboard=False, progress_bar="tqdm",
                  # Jadwal bawaan "step" baru turun di epoch 100 -> untuk run pendek pakai cosine.
                  lr_scheduler="cosine", lr_scheduler_kwargs={"min_factor": args.min_factor},
                  warmup_epochs=args.warmup, eval_interval=args.eval_interval,
                  # Windows: tiap worker memuat DLL CUDA (~2-3 GB commit). Worker train yang tetap hidup saat
                  # validasi + worker validasi pernah melebihi batas page file (WinError 1455) -> matikan.
                  persistent_workers=False,
                  # Validasi bawaan memperbesar SEMUA mask prediksi ke resolusi asli foto (s/d 4000 px) untuk
                  # 2.035 foto -> RAM habis saat menghitung mAP (proses mati, checkpoint epoch hilang). Nilai di
                  # resolusi head (96x96) = resolusi yang dipakai aplikasi juga.
                  eval_masks_head_resolution=True)
    if args.resume:
        kwargs["resume"] = str(args.resume)
    model.train(**kwargs)


if __name__ == "__main__":
    main()
