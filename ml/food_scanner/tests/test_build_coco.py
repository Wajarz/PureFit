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

# Versi flip/rotasi 90 derajat sebuah foto cocok dengan dHash salinannya di train.
import tempfile  # noqa: E402

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

rng = np.random.default_rng(0)
img = Image.fromarray(rng.integers(0, 255, (40, 60, 3), dtype="uint8"))
with tempfile.TemporaryDirectory() as d:
    path = f"{d}/x.png"
    img.save(path)
    variants = b.dihedral_hashes(path)
    assert b.dhash(img.transpose(Image.Transpose.FLIP_LEFT_RIGHT)) in variants
    assert b.dhash(img.transpose(Image.Transpose.ROTATE_90)) in variants
    assert b.dhash(img) not in variants
assert b.rf_base("x/y/IMG_2023_jpg.rf.abc.jpg") == "IMG_2023_jpg" and b.rf_base("x/plain.jpg") is None
print("ok")
