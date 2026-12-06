import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "scripts"))
import leak_scan as ls  # noqa: E402

rng = np.random.default_rng(0)


def photo(seed: int, w=640, h=480) -> Image.Image:
    a = np.random.default_rng(seed).integers(0, 256, (h // 16, w // 16, 3), dtype=np.uint8)
    return Image.fromarray(a).resize((w, h), Image.BICUBIC).filter(ImageFilter.GaussianBlur(6))


def salt_pepper(im: Image.Image, frac: float) -> Image.Image:
    a = np.asarray(im).copy()
    m = rng.random(a.shape[:2]) < frac
    a[m] = rng.choice([0, 255], size=(int(m.sum()), 1))
    return Image.fromarray(a)


def best(eval_im: Image.Image, train_im: Image.Image, tmp: Path) -> int:
    e, t = tmp / "e.png", tmp / "t.png"
    eval_im.save(e)
    train_im.save(t)
    q, _ = ls.variants(ls.load(e))
    return int(ls.distances(q, ls.crop_hash(ls.load(t))[None]).min())


with tempfile.TemporaryDirectory() as d:
    tmp = Path(d)
    orig = photo(1)
    # Salinan train ala Roboflow: persegi 640, diputar 18 derajat, 7% noise garam-merica, dicerminkan.
    twin = salt_pepper(orig.resize((640, 640)).rotate(18, resample=Image.BILINEAR), 0.07).transpose(
        Image.Transpose.FLIP_LEFT_RIGHT)
    near = best(orig, twin, tmp)
    far = min(best(orig, photo(s), tmp) for s in (2, 3, 4))
    assert near <= 40 < far, (near, far)
    assert ls.distances(np.zeros((2, 4), np.uint64), np.full((3, 4), 2**64 - 1, np.uint64)).tolist() == [[256] * 3] * 2
print("ok")
