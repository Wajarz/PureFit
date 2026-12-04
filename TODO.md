# TODO (branch `porsi-hitung-butir`)

Updated 2026-12-04. The previous overnight list (tasks 1-11) is finished and kept in git history; its one open part (offline outbox) is carried over below.
Order: what most affects users first. After each task: `flutter analyze` + `flutter test` (and the Python self-checks for ML scripts), then one commit. Nothing is pushed or merged without your OK.

## Claude's tasks

- [ ] 1. **Phone and PC still differ slightly: JPEG decoding.** The resize now matches training (DECISIONS #24); 133 of 150 test photos give identical items, 147 the same confident foods. The rest comes from package:image's JPEG decoder vs libjpeg (PIL). Try decoding with the platform decoder (`dart:ui` `instantiateImageCodec`, Skia's libjpeg-turbo, also EXIF) and passing RGBA bytes to the isolate; measure with the same 150-photo comparison. Done when the remaining differences drop clearly or are explained.
- [ ] 1b. **Real ARM phone check.** The emulator is x86_64 like the PC; run the 4 emulator photos on a real Android phone (int8 kernels can differ on ARM) and compare items with Python.
- [ ] 3. **More photos for the weakest foods** (needs your zips: list B1-B7 in `ml/food_scanner/DATASETS_TO_EXPORT.md`; no usable dataset found for buncis and udang, skipped): Jeruk (67 training examples), Udang, Buncis, Gudeg, Gado-gado, Opor ayam, Kerupuk. Ingest, autolabel and rebuild the dataset with the same pipeline as the siomay round.
- [ ] 4. **Full retrain, not a short fine-tune** (after 3). The 3-epoch fine-tune on 2026-12-04 gained siomay but lost perkedel/tahu/tempe orek on LeFood. Ship gate: global P/R not worse at the same threshold, non-food ~2.6% shown / 0% confident, LeFood per food not worse, always-whole diff loses no confident food.
- [ ] 5. **Clean up the failed siomay round** (ask first): `runs/seg-small-sb` (about 2 GB of checkpoints) and `exports/sb`, `exports/sb-int8` in the cranky-banach-2131b1 worktree.

## Done since this list was made

- [x] **Phone and PC prepared photos differently** (resize): app and evaluation now match RF-DETR training (PIL bilinear), numbers re-measured (DECISIONS #24).
- [x] **Always "perkiraan" for foods whose confident results are often wrong** (12 foods with PIL input, DECISIONS #23/#24). Re-run `evaluate.py --write-always-ask` after every retrain.

## Waiting for you

- [ ] **Siomay model:** keep the current model (recommended), ship `exports/sb-int8` anyway, or retrain. Numbers are in the chat of 2026-12-04 and in the memory note.
- [ ] **Review and merge/push `porsi-hitung-butir`:** portion by piece count, whole-meal rule (nasi padang, gado-gado, siomay, batagor), siomay/batagor one item per plate, add a missed food from the scan screen. Screenshots in `porsi-screens/` (not committed).
- [ ] **Roboflow zips for task 3:** datasets B1-B7 in `ml/food_scanner/DATASETS_TO_EXPORT.md` (check licence and type on each page first), as YOLOv8 into `C:\Users\user\Documents\PureFit\roboflow\`.
- [ ] **Offline outbox (old TODO 10):** meals that fail to save are lost if the app is closed. Needs your decisions on device storage (flutter_secure_storage vs Drift, UU PDP), logout between accounts, "hapus akun", and duplicate ids. See DECISIONS.md #15 and MORNING.md.
