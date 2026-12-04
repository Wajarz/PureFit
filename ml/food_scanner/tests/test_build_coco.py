import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scripts"))
import build_coco as b  # noqa: E402


def it(name, box):
    return (name, box, b.box_poly(box))


def raw(box):
    return (box, b.box_poly(box))


PIRING = it("Piring", [0, 0, 100, 100])
PCS = [it("Siomay", [10, 10, 20, 20]), it("Siomay", [30, 12, 40, 22]), it("Siomay", [50, 50, 60, 60])]

# (a) 3 potongan + telur + kentang mentah di satu piring
items = [PIRING, *PCS, it("Telur rebus", [70, 70, 80, 80])]
out = b.merge_whole_plate(items, [raw([85, 20, 95, 30])])
sio = [x for x in out if x[0] == "Siomay"]
assert len(sio) == 1 and not any(x[0] == "Telur rebus" for x in out) and PIRING in out
assert sio[0][1] == [10.0, 10.0, 95.0, 80.0], sio[0][1]

# (b) dua piring -> dua siomay; (c) nasi di piring lain tetap
p2 = it("Piring", [200, 0, 300, 100])
p3 = it("Piring", [400, 0, 500, 100])
items = [PIRING, p2, p3, PCS[0], PCS[1], it("Siomay", [220, 20, 240, 40]), it("Nasi putih", [450, 50, 470, 70])]
out = b.merge_whole_plate(items, [])
assert len([x for x in out if x[0] == "Siomay"]) == 2
assert any(x[0] == "Nasi putih" for x in out) and len([x for x in out if x[0] == "Piring"]) == 3

# satu potongan tanpa isi: tetap satu item
out = b.merge_whole_plate([PIRING, PCS[0]], [])
assert [x[0] for x in out].count("Siomay") == 1 and len(out) == 2

# (d) tanpa siomay/batagor tidak berubah
items = [PIRING, it("Nasi putih", [10, 10, 50, 50])]
assert b.merge_whole_plate(items, [raw([1, 1, 5, 5])]) == items
print("ok")
