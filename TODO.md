# Overnight TODO (branch `overnight/claude-tasks`)

Source: tonight's non-food fine-tune plus the review subagent's findings on the food scanner.
Order: what most hurts a user first, but small tasks that unblock others go early.
After each task: `flutter analyze` + `flutter test` (and the Python self-checks for ML scripts), then one commit.

- [x] 1. **Fix `fetch_nonfood.py` COCO ids.** `EXCLUDE_CATS` uses 68-72 (toilet, tv, non-existent ids) instead of microwave/oven/toaster/sink/fridge (78-82). Fix, add a name-based assert, and count how many of tonight's training negatives were affected. Commit with the other non-food pipeline scripts (evaluate.py, train_rfdetr.py, build_coco.py).
- [x] 2. **Ship the fine-tuned model.** Choose int8 or fp32 from the full evaluation, put the calibrated threshold in the labels file, copy into `assets/models/`, add the COCO 2017 credit to `THIRD_PARTY_NOTICES.txt`, update the ML README.
- [x] 3. **Pieces counted as whole dishes (severe, wrong calories).** Bakso, Sate, Siomay, Pempek and Brokoli outlines are per piece, but each becomes one full serving (9 bakso balls = 2,970 kcal). Merge same-food pieces before the portion estimate; keep Dart and the Python twin (`scan_rules.py`) and the fixture in sync.
- [x] 4. **"Perkiraan" (low-confidence) items count in the total and are saved by default.** Make them opt-in.
- [x] 5. **Grayscale PNG read as red only.** `.convert(numChannels: 3)` after `bakeOrientation`, with a test.
- [x] 6. **Nested duplicates of the same food are not removed.** Also drop a smaller same-food outline that sits >= 80% inside a larger one. Dart, Python twin and fixture.
- [x] 7. **Double-tap on "Ambil foto" shows a false permission error;** removing the last item shows "Tidak ada makanan yang terdeteksi".
- [x] 8. **Changing the food guess throws away the plate-based grams;** slider max can be below the typed grams.
- [x] 9. **Photo lost when Android kills the app during camera capture.** Recover with `ImagePicker.retrieveLostData()`.
- [~] 10. **Offline food logs vanish after restart, but the snackbar says "ditambahkan".** At minimum stop the false success message; a persistent outbox is likely too big for tonight.
- [x] 11. **New model never reaches existing installs (found in the emulator check).** `flutter_onnxruntime`'s `createSessionFromAsset` copies the model to the cache once and never refreshes it, so after an app update the phone keeps running the old model. Add a model fingerprint to the labels file and delete the cached copy when it differs.
