"""Aturan aplikasi pemindai, versi Python (SAMA dengan Dart):

    lib/features/food_scanner/domain/scan_postprocess.dart  -> postprocess()
    lib/features/food_scanner/domain/scan_result.dart       -> build_result()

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
    pieces: int  # jumlah potong yang digabung (1 jika tidak digabung)
    confident: bool
    alternatives: list[str] = field(default_factory=list)


def load_foods(path: Path = FOOD_DB) -> dict[str, dict]:
    """food_id -> {name, serving (g), kcal per 100 g} dari data Dart."""
    text = path.read_text(encoding="utf-8")
    pat = re.compile(r"_Food\('([a-z0-9_]+)', '([^']+)', [^,]+, '([^']*)', ([0-9.]+), ([0-9.]+), ([0-9.]+), ([0-9.]+), ([0-9.]+)")
    return {m.group(1): {"name": m.group(2), "serving_label": m.group(3), "serving": float(m.group(4)),
                         "kcal": float(m.group(5)), "protein": float(m.group(6)), "carbs": float(m.group(7)),
                         "fat": float(m.group(8))}
            for m in pat.finditer(text)}


MIN_ALT_SCORE = 0.15  # skor minimum sebuah kelas makanan untuk jadi tebakan lain
WHOLE_MEAL_FOOD_IDS = {"nasi_padang", "gado_gado", "siomay", "batagor"}  # porsi standarnya sudah termasuk nasi, lauk, telur, tahu, dll.
ALWAYS_WHOLE_FOOD_IDS = {"siomay", "batagor"}  # porsi database sudah memuat semua isi piring: hidangan tidak pernah dibuang

ONE_PIECE = re.compile(r"^(1|1/2) (potong|buah|butir|lembar|ekor|keping|biji|batang)\b")


def merges_pieces(serving_label: str) -> bool:
    """Porsi standar bukan satu potong ("1 mangkuk", "10 tusuk", "1 porsi") -> potongan di satu wadah = satu item."""
    return not ONE_PIECE.match(serving_label)


def sigmoid(x: np.ndarray) -> np.ndarray:
    return 1.0 / (1.0 + np.exp(-x.astype(np.float64)))


def smaller_inside(a: Detection, b: Detection) -> float:
    """Bagian mask yang lebih kecil yang berada di dalam mask yang lebih besar."""
    return a.inside_fraction(b) if a.pixels <= b.pixels else b.inside_fraction(a)


def postprocess(logits: np.ndarray, boxes: np.ndarray, masks: np.ndarray, kinds: list[str],
                min_score: float, container_score: float, max_det: int = 20,
                meals: frozenset[int] = frozenset(), always: frozenset[int] = frozenset()) -> list[Detection]:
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
            [(c, float(probs[q, c])) for c in range(nc) if kinds[c] == "food" and probs[q, c] >= MIN_ALT_SCORE],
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
            elif not container and k.cls == d.cls and (d.mask_iou(k) > 0.5 or smaller_inside(d, k) >= 0.8):
                dup = True
        if not dup:
            kept.append(d)
        if len(kept) >= max_det:
            break
    return drop_whole_meal_overlaps(kept, kinds, meals, always)


def drop_whole_meal_overlaps(kept: list[Detection], kinds: list[str], meals: frozenset[int],
                            always: frozenset[int] = frozenset()) -> list[Detection]:
    """Hidangan lengkap vs isinya: isi menutup >= 50% mask hidangan -> hidangan dibuang, jika tidak isinya.
    Kelas di `always` (siomay, batagor): isinya selalu yang dibuang."""
    dropped: set[int] = set()  # id() deteksi
    for w in kept:
        if w.cls not in meals or id(w) in dropped:
            continue
        parts = [p for p in kept if id(p) not in dropped and kinds[p.cls] == "food" and p.cls != w.cls
                 and p.pixels < w.pixels and p.inside_fraction(w) >= 0.5]
        if not parts:
            continue
        covered = 0 if w.cls in always else int((w.mask & np.logical_or.reduce([p.mask for p in parts])).sum())
        dropped.update([id(w)] if covered / w.pixels >= 0.5 else [id(p) for p in parts])
    return [d for d in kept if id(d) not in dropped]


def container_for(food: Detection, containers: list[Detection]) -> Detection | None:
    """Wadah yang memuat >= 50% mask makanan (terbanyak) dan lebih besar dari makanannya."""
    container, best_inside = None, 0.5
    for c in containers:
        inside = food.inside_fraction(c)
        if inside >= best_inside and c.pixels > food.pixels:
            best_inside, container = inside, c
    return container


def merge_detections(parts: list[Detection]) -> Detection:
    """Mask & box gabungan; kelas, skor, query & alternatif dari potongan pertama (skor tertinggi)."""
    first = parts[0]
    box = (min(p.box[0] for p in parts), min(p.box[1] for p in parts),
           max(p.box[2] for p in parts), max(p.box[3] for p in parts))
    return Detection(first.query, first.cls, first.score, first.alternatives, box,
                     np.logical_or.reduce([p.mask for p in parts]))


def build_result(dets: list[Detection], classes: list[dict], foods: dict[str, dict], threshold: float) -> list[Item]:
    containers = [d for d in dets if classes[d.cls]["kind"] != "food"]
    groups: list[list[Detection]] = []
    by_key: dict[tuple[int, int], list[Detection]] = {}
    for d in dets:
        c = classes[d.cls]
        if c["kind"] != "food":
            continue
        cont = container_for(d, containers)
        key = (d.cls, -1 if cont is None else next(i for i, x in enumerate(containers) if x is cont))
        if key in by_key:
            by_key[key].append(d)
        else:
            by_key[key] = [d]
            groups.append(by_key[key])
    items = []
    for g in groups:
        d = g[0] if len(g) == 1 else merge_detections(g)
        c = classes[d.cls]
        if c["food_id"] not in foods:
            continue
        # hidangan: 1 porsi standar; per potong: jumlah potong x porsi standar
        grams = foods[c["food_id"]]["serving"] * (1 if c.get("merge_pieces") else len(g))
        alts = [classes[a]["food_id"] for a, _ in d.alternatives if a != d.cls and classes[a]["food_id"] in foods]
        items.append(Item(d, c["food_id"], grams, len(g), d.score >= threshold and not c.get("always_ask", False), alts))
    return items
