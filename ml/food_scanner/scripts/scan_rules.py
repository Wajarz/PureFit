"""Aturan aplikasi pemindai, versi Python (SAMA dengan Dart):

    lib/features/food_scanner/domain/scan_postprocess.dart  -> postprocess()
    lib/features/food_scanner/domain/scan_result.dart       -> estimate_portion(), build_result()

Dipakai evaluate.py supaya angka evaluasi = apa yang tampil di aplikasi. Kesamaan dengan Dart
diuji lewat fixture (make_fixture.py -> test/fixtures/food_scanner/rules.json).
"""
from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
FOOD_DB = ROOT.parents[1] / "lib" / "features" / "food_database" / "data" / "indonesian_food_data.dart"
MIN_PORTION, MAX_PORTION = 0.35, 3.0


@dataclass
class Detection:
    query: int
    cls: int
    score: float
    alternatives: list[tuple[int, float]]
    box: tuple[float, float, float, float]  # x0, y0, x1, y1 relatif 0-1
    mask: np.ndarray  # bool (M, M), seluruh foto

    @property
    def pixels(self) -> int:
        return int(self.mask.sum())

    @property
    def area(self) -> float:
        return self.pixels / self.mask.size

    def inside_fraction(self, other: "Detection") -> float:
        return float((self.mask & other.mask).sum() / self.pixels) if self.pixels else 0.0

    def mask_iou(self, other: "Detection") -> float:
        inter = int((self.mask & other.mask).sum())
        union = self.pixels + other.pixels - inter
        return inter / union if union else 0.0


@dataclass
class Item:
    det: Detection
    food_id: str
    grams: float
    factor: float
    from_container: bool
    confident: bool
    alternatives: list[str] = field(default_factory=list)


def load_foods(path: Path = FOOD_DB) -> dict[str, dict]:
    """food_id -> {name, serving (g), kcal per 100 g} dari data Dart."""
    text = path.read_text(encoding="utf-8")
    pat = re.compile(r"_Food\('([a-z0-9_]+)', '([^']+)', [^,]+, '[^']*', ([0-9.]+), ([0-9.]+), ([0-9.]+), ([0-9.]+), ([0-9.]+)")
    return {m.group(1): {"name": m.group(2), "serving": float(m.group(3)), "kcal": float(m.group(4)),
                         "protein": float(m.group(5)), "carbs": float(m.group(6)), "fat": float(m.group(7))}
            for m in pat.finditer(text)}


def sigmoid(x: np.ndarray) -> np.ndarray:
    return 1.0 / (1.0 + np.exp(-x.astype(np.float64)))


def postprocess(logits: np.ndarray, boxes: np.ndarray, masks: np.ndarray, kinds: list[str],
                min_score: float, container_score: float, max_det: int = 20) -> list[Detection]:
    """logits (Q, L), boxes (Q, 4) cxcywh relatif, masks (Q, M, M) logit."""
    nc = len(kinds)
    probs = sigmoid(logits[:, :nc])
    out = []
    for q in range(probs.shape[0]):
        best = int(np.argmax(probs[q]))
        score = float(probs[q, best])
        if score <= 0:
            continue
        container = kinds[best] != "food"
        if score < (container_score if container else min_score):
            continue
        mask = masks[q] > 0
        if mask.sum() < mask.size * 0.002:
            continue
        foods = [] if container else sorted(
            [(c, float(probs[q, c])) for c in range(nc) if kinds[c] == "food" and probs[q, c] >= 0.05],
            key=lambda t: -t[1])[:4]
        cx, cy, w, h = (float(v) for v in boxes[q])
        box = tuple(float(np.clip(v, 0, 1)) for v in (cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2))
        out.append(Detection(q, best, score, foods, box, mask))
    out.sort(key=lambda d: (-d.score, d.query))
    kept: list[Detection] = []
    for d in out:
        container = kinds[d.cls] != "food"
        dup = False
        for k in kept:
            if (kinds[k.cls] != "food") != container:
                continue
            if container and d.mask_iou(k) > 0.7:
                dup = True
            elif not container and k.cls == d.cls and d.mask_iou(k) > 0.5:
                dup = True
        if not dup:
            kept.append(d)
        if len(kept) >= max_det:
            break
    return kept


def estimate_portion(food: Detection, ref_ratio: float, serving: float, containers: list[Detection]):
    """-> (gram, kelipatan porsi, pakai wadah?)"""
    container, best_inside = None, 0.5
    for c in containers:
        inside = food.inside_fraction(c)
        if inside >= best_inside and c.pixels > food.pixels:
            best_inside, container = inside, c
    if container is None or ref_ratio <= 0:
        return serving, 1.0, False
    ratio = food.pixels / container.pixels
    factor = float(np.clip(ratio / ref_ratio, MIN_PORTION, MAX_PORTION))
    grams = round(serving * factor / 5) * 5.0
    return max(grams, 5.0), factor, True


def build_result(dets: list[Detection], classes: list[dict], foods: dict[str, dict], threshold: float) -> list[Item]:
    containers = [d for d in dets if classes[d.cls]["kind"] != "food"]
    items = []
    for d in dets:
        c = classes[d.cls]
        if c["kind"] != "food" or c["food_id"] not in foods:
            continue
        grams, factor, used = estimate_portion(d, c.get("ref_ratio", 0.0), foods[c["food_id"]]["serving"], containers)
        alts = [classes[a]["food_id"] for a, _ in d.alternatives if a != d.cls and classes[a]["food_id"] in foods]
        items.append(Item(d, c["food_id"], grams, factor, used, d.score >= threshold, alts))
    return items
