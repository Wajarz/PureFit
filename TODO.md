# TODO (branch `porsi-hitung-butir`)

Updated 2026-12-04. The previous overnight list (tasks 1-11) is finished and kept in git history; its one open part (offline outbox) is carried over below.
Order: what most affects users first. After each task: `flutter analyze` + `flutter test` (and the Python self-checks for ML scripts), then one commit. Nothing is pushed or merged without your OK.

## Claude's tasks

- [ ] 1. **Phone and PC give different scan results for the same photo.** On the emulator the current model reads `siomay_komplit_11` as Bakso kuah + Telur + Siomay; the same model in Python on the PC gives Telur + Siomay + Lalapan. Every accuracy number so far was measured on the PC, so users may get results we never measured.
   - Suspects (not confirmed): the app re-saves the picked photo (max 1600 px, JPEG quality 85, `food_scan_screen.dart:101`); the app resizes to 384×384 with the Dart `image` package (`scan_image.dart:27`) while Python uses its own resize. The emulator is x86_64 like the PC, so ARM int8 is not the cause here, but real ARM phones may add their own difference.
   - Steps: dump the app's exact 384×384 input and raw model output for that photo; feed the same input to the model in Python; find the first step that differs; make the app match the evaluation; add a parity test so it cannot drift again.
   - Done when: app and Python give the same items for the test photos, and a test checks it.
- [ ] 2. **Re-run the evaluation the way the app sees photos** (after 1), so the numbers in DECISIONS.md describe what users get.
- [ ] 3. **More photos for the weakest foods** (needs your zips: list B1-B7 in `ml/food_scanner/DATASETS_TO_EXPORT.md`; no usable dataset found for buncis and udang, skipped): Jeruk (67 training examples), Udang, Buncis, Gudeg, Gado-gado, Opor ayam, Kerupuk. Ingest, autolabel and rebuild the dataset with the same pipeline as the siomay round.
- [ ] 4. **Full retrain, not a short fine-tune** (after 3). The 3-epoch fine-tune on 2026-12-04 gained siomay but lost perkedel/tahu/tempe orek on LeFood. Ship gate: global P/R not worse at the same threshold, non-food ~2.6% shown / 0% confident, LeFood per food not worse, always-whole diff loses no confident food.
- [ ] 5. **Clean up the failed siomay round** (ask first): `runs/seg-small-sb` (about 2 GB of checkpoints) and `exports/sb`, `exports/sb-int8` in the cranky-banach-2131b1 worktree.

## Done since this list was made

- [x] **Always "perkiraan" for foods whose confident results are often wrong** (11 foods, DECISIONS #23). Re-run `evaluate.py --write-always-ask` after every retrain.

## Waiting for you

- [ ] **Siomay model:** keep the current model (recommended), ship `exports/sb-int8` anyway, or retrain. Numbers are in the chat of 2026-12-04 and in the memory note.
- [ ] **Review and merge/push `porsi-hitung-butir`:** portion by piece count, whole-meal rule (nasi padang, gado-gado, siomay, batagor), siomay/batagor one item per plate, add a missed food from the scan screen. Screenshots in `porsi-screens/` (not committed).
- [ ] **Roboflow zips for task 3:** datasets B1-B7 in `ml/food_scanner/DATASETS_TO_EXPORT.md` (check licence and type on each page first), as YOLOv8 into `C:\Users\user\Documents\PureFit\roboflow\`.
- [ ] **Offline outbox (old TODO 10):** meals that fail to save are lost if the app is closed. Needs your decisions on device storage (flutter_secure_storage vs Drift, UU PDP), logout between accounts, "hapus akun", and duplicate ids. See DECISIONS.md #15 and MORNING.md.
