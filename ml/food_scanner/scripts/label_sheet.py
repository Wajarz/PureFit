"""Lembar kontak outline hasil autolabel: label_sheet.py LABELS.jsonl OUT.jpg [N] [SEED]."""
from __future__ import annotations

import json
import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps

COLORS = [(255, 80, 80), (80, 200, 80), (80, 140, 255), (255, 200, 0), (200, 80, 255), (0, 220, 220)]


def main() -> None:
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    n = int(sys.argv[3]) if len(sys.argv) > 3 else 12
    recs = [json.loads(l) for l in src.read_text(encoding="utf-8").splitlines()]
    recs = [r for r in recs if not r.get("dup")]
    random.Random(int(sys.argv[4]) if len(sys.argv) > 4 else 0).shuffle(recs)
    tile, cols = 320, 4
    rows = (min(n, len(recs)) + cols - 1) // cols
    sheet = Image.new("RGB", (tile * cols, tile * rows), "white")
    for i, r in enumerate(recs[:n]):
        with Image.open(r["img"]) as im:
            image = ImageOps.exif_transpose(im).convert("RGB")
        s = tile / max(image.size)
        image = image.resize((int(image.width * s), int(image.height * s)))
        overlay = Image.new("RGBA", image.size, (0, 0, 0, 0))
        d = ImageDraw.Draw(overlay)
        items = [(a, False) for a in r["anns"]] + [(pl, True) for pl in r["plates"]]
        for k, (a, is_plate) in enumerate(items):
            color = (255, 255, 255) if is_plate else COLORS[k % len(COLORS)]
            for poly in a.get("poly") or []:
                pts = [(poly[j] * s, poly[j + 1] * s) for j in range(0, len(poly), 2)]
                if len(pts) >= 3:
                    d.polygon(pts, fill=color + (60 if not is_plate else 0,), outline=color + (255,), width=2)
            x0, y0 = a["box"][0] * s, a["box"][1] * s
            d.text((x0 + 2, y0 + 2), a["name"], fill=color + (255,))
        image = Image.alpha_composite(image.convert("RGBA"), overlay).convert("RGB")
        sheet.paste(image, ((i % cols) * tile, (i // cols) * tile))
    sheet.save(out, quality=85)


if __name__ == "__main__":
    main()
