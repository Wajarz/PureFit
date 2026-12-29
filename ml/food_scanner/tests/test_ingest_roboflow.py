import sys
from pathlib import Path, PurePosixPath

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scripts"))
import ingest_roboflow as ing  # noqa: E402

P = PurePosixPath
paths = [P(p) for p in [
    # train: 2 foto berbeda bernama "a_jpg", masing-masing 3 salinan augmentasi -> 2 disimpan
    *[f"train/images/a_jpg.rf.{h}.jpg" for h in "123456"], *[f"train/labels/a_jpg.rf.{h}.txt" for h in "123456"],
    "valid/images/a_jpg.rf.7.jpg", "valid/images/a_jpg.rf.8.jpg",  # valid tidak diaugmentasi: semua disimpan
    "train/images/c.jpg",
]]
keep = ing.pick_copies(paths, versions=3)
assert keep == {("train", "a_jpg", "1"), ("train", "a_jpg", "2"), ("valid", "a_jpg", "7"), ("valid", "a_jpg", "8")}, keep
assert ing.pick_copies(paths, versions=1) >= {("train", "a_jpg", h) for h in "123456"}
assert ing.rf_parts(P("train/images/c.jpg")) is None
assert ing.rf_parts(P("train/labels/a_jpg.rf.1.txt")) == ("a_jpg", "1")
assert ing.augment_versions("...applied to create 3 versions of each source image:") == 3
assert ing.augment_versions("No image augmentation techniques were applied.") == 1

# Nama zip yang bentrok dengan "food-v1" lama harus diganti sebelum ingest.
assert ing.slug("food.v1i.yolov8(hujan rintik).zip") == "food-v1"
assert ing.slug("Food-Hujan-Rintik.v1i.yolov8.zip") == "food-hujan-rintik-v1"
assert ing.slug("Dietary App Segment.v1i.yolov8.zip") == "dietary-app-segment-v1"
print("ok")
