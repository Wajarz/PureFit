import sys
from pathlib import Path, PurePosixPath

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scripts"))
import ingest_roboflow as ing  # noqa: E402

P = PurePosixPath
paths = [P(p) for p in [
    "train/images/a_jpg.rf.2.jpg", "train/labels/a_jpg.rf.2.txt",  # salinan flip
    "train/images/a_jpg.rf.1.jpg", "train/labels/a_jpg.rf.1.txt",
    "test/images/a_jpg.rf.0.jpg", "test/labels/a_jpg.rf.0.txt",    # foto sama di test: tidak dipakai
    "valid/images/b_jpg.rf.9.jpg", "valid/labels/b_jpg.rf.9.txt",
    "train/images/c.jpg",
]]
keep = ing.pick_copies(paths)
assert keep == {"a_jpg": "1", "b_jpg": "9"}, keep
assert ing.rf_parts(P("train/images/c.jpg")) is None
assert ing.rf_parts(P("train/labels/a_jpg.rf.1.txt")) == ("a_jpg", "1")

# Nama zip yang bentrok dengan "food-v1" lama harus diganti sebelum ingest.
assert ing.slug("food.v1i.yolov8(hujan rintik).zip") == "food-v1"
assert ing.slug("Food-Hujan-Rintik.v1i.yolov8.zip") == "food-hujan-rintik-v1"
assert ing.slug("Dietary App Segment.v1i.yolov8.zip") == "dietary-app-segment-v1"
print("ok")
