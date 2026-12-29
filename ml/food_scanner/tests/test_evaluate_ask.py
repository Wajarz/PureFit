import sys
from pathlib import Path
from types import SimpleNamespace as D

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scripts"))
import evaluate as ev  # noqa: E402

assert ev.wilson_upper(0, 0) == 1.0
assert ev.wilson_upper(0, 4) < 0.9
assert ev.wilson_upper(263, 267) > 0.9

CLASSES = [
    {"label": "Lontong", "kind": "food"},
    {"label": "Nasi", "kind": "food"},
    {"label": "Piring", "kind": "plate"},
    {"label": "Rendang", "kind": "food"},
]


def row(*dets):
    return {"dets": [(s, st, D(cls=c, score=s)) for c, s, st in dets], "gts": []}


rows = [row(*[(0, 0.8, "tp")] * 2, *[(0, 0.8, "wrong")] * 5)]  # Lontong 2/7 -> ask
rows += [row(*[(1, 0.9, "tp")] * 50)]  # Nasi 50/50 -> tidak
rows += [row((3, 0.8, None), (3, 0.5, "wrong"), (2, 0.9, "tp"))]  # status None, di bawah ambang, bukan makanan
out = ev.always_ask_classes([rows[:1], rows[1:]], CLASSES, 0.7, 0.9)
assert out["Lontong"]["ask"] and (out["Lontong"]["n"], out["Lontong"]["ok"]) == (7, 2), out
assert not out["Nasi"]["ask"], out
assert set(out) == {"Lontong", "Nasi"}, out
assert ev.ask_set([{}, {"always_ask": True}]) == frozenset({1})

ev.SKIP[:] = ["a_jpg.rf.1.jpg", "jeruk-v6__*", "b[1]_jpg.rf.2.jpg"]
assert ev.skipped("b[1]_jpg.rf.2.jpg")
assert ev.skipped("a_jpg.rf.1.jpg") and ev.skipped("jeruk-v6__x.jpg")
assert not ev.skipped("a_jpg.rf.2.jpg") and not ev.skipped("x__jeruk-v6__y.jpg")
ev.SKIP.clear()
print("ok")
