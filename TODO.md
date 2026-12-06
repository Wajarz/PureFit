# TODO (branch `porsi-hitung-butir`)

Rewritten 2026-12-04 after a QA run on the emulator, using the real account (findings F01-F20 in `QA_FINDINGS.md`; that file and `qa-screens/` stay local, not committed, because they contain the owner's health data). Each task below was checked against the code unless it says otherwise.
Order: user safety first, then wrong numbers, then missing features, then polish. After each task: `flutter analyze` + `flutter test` (and the Python self-checks for ML scripts), then one commit. Nothing is pushed or merged without your OK.

## Claude's tasks

### Safety
- (tasks 1-2 done, see below)

### Wrong numbers

### Missing features (spec, AGENTS.md)

### Polish

### Food scanner model (carried over)
- [ ] 19. **Real ARM phone check.** App and PC input are now bit-identical (DECISIONS #25), but the emulator is x86_64 like the PC. The model changes its output on input differences of 1e-7, so ARM int8 kernels may change results. Run the 4 emulator photos on a real Android phone (and an iPhone if possible, for wide-gamut decoding) and compare items with Python.
- [ ] 21. **Full retrain, not a short fine-tune** on `data/coco-b` (task 20 done). Compare old and new model on the coco-b test set; add the new datasets to `assets/models/THIRD_PARTY_NOTICES.txt` before shipping. Ship gate: global P/R not worse at the same threshold, non-food ~1.7% shown / 0% confident, LeFood per food not worse, the always-whole diff loses no confident food. Re-run `evaluate.py --write-always-ask` afterwards.
- [ ] 22. **Clean up the failed siomay round** (ask first): `runs/seg-small-sb` (about 2 GB) and `exports/sb`, `exports/sb-int8` in the cranky-banach-2131b1 worktree.

### From the task 20 data review (commit `c5e49fc`)
A subagent reviewed only the task 20 data work. Tasks 8-18 (GPS, UI) were not part of this review.
Already fixed in `ca1f6b3`: name and flip/rot90 leak checks, copies picked per (split, name) and version count, empty-label photos skipped, single-dish sources no longer mark side dishes as absent, Warteg "Telur Goreng" as an unknown egg, Jeruk capped and rotten oranges dropped, Ayam left out, docs corrected.
The training data in `data/coco-b` stays as it is: the task 21 run is training on it.
- [x] 23. **Leak scan for slightly rotated or sheared twins.** Hujan train copies are rotated up to ±22° and Dietary copies are sheared. The existing checks miss both. Check every coco-b valid/test photo against all train photos of coco-b and coco-sb (the old model's train set) with a rotation sweep. Write the matches to an exclusion list and check the top matches by eye. Do not change `data/coco-b`.
- [x] 24. **`evaluate.py --exclude`** so both models are scored without the leaked photos, and once more without the Jeruk source's eval photos. The review warned that easy hand-held oranges inflate the overall scores. Done: `--exclude FILE...`, one file name or glob per line, applied to valid, test, negatives and non-food.
- [x] 25. **Fairness check:** no coco-b test photo may be in coco-sb train, by name or by picture. Otherwise the old model has seen part of the test set. Covered by the scan in 23, plus an exact file-name check. Done (DECISIONS #47): 246 of 3,674 valid/test photos have a twin in train, 120 of them only in the new sources; none only in coco-sb train, and no file name is shared. List: `data/coco-b-leaks.txt` (cranky-banach-2131b1).
- [x] 26. **Draft the third-party notices** for the 6 new datasets as a separate file. It goes into `assets/models` only when the new model ships. Done: `ml/food_scanner/THIRD_PARTY_NOTICES-coco-b.txt` (section 8, with the MIT text for Dietary).
- [ ] 27. **After training:** export the new model to its own folder and evaluate old and new with the same exclusions (task 21 ship gate).

Needs you (from the review):
- **Clean copies of Hujan and Dietary:** re-export these two Roboflow datasets without augmentation. The train copies have 7% noise and ±22° rotation (Hujan) or shear (Dietary), but their test photos are clean. Only you can sign in to Roboflow.
- **More Gudeg and Buncis photos:** Gudeg grew only +27 boxes and no dataset has Buncis.

Won't fix:
- **Warteg "Nasi":** about 4 of its 29 boxes are nasi kuning. That is too few to matter, and fixing it would mean relabelling by hand.

## Checked, not a bug
- **Nasi putih 180 kcal / 39.8 g carbs per 100 g (F18):** this matches TKPI "Nasi", the project's source. The usual "130 kcal" is the USDA value.
- **QA offline meal:** saved locally with a cloud icon and synced after the network came back.
- **"Tidak apa-apa sekali" (F20):** the app says "Tidak apa-apa sesekali" ("now and then"), which is correct Indonesian.

## Done since the last list
- [x] 20. More photos for the weakest foods: 6 zips ingested and autolabelled, dataset rebuilt as `data/coco-b` after a review found leaks and lost photos (Jeruk 67 -> 1,050 train boxes, Opor ayam +83, Gado-gado +119, Kerupuk +240, Udang +141, Gudeg +27; buncis has no source). DECISIONS #46.
- [x] 18. Small UI fixes: centred add button, Indonesian built-in texts, no jump in Tambah Makanan, typo-tolerant search (DECISIONS #44).
- [x] 17. AI chat scrolls to the newest reply after the chips come back (DECISIONS #43).
- [x] 16. Scanner total card explains unchecked items (DECISIONS #42).
- [x] 15. GPS workout tracking: recording for Lari/Jalan/Sepeda, route map, session detail with splits, weekly/monthly stats, GPS records, Yoga and Renang in the manual form (DECISIONS #40, #41). Health Connect waits for you.
- [x] **Reminders (task 14, spec G):** Profil, Pengingat: meals, water, workout, weekly weigh-in; local notifications, off by default. DECISIONS #39.
- [x] **Favorites (task 13, spec B):** star in the portion sheet, "Favorit" chips in Tambah Makanan; stored on the device per account. DECISIONS #38.
- [x] **Edit food entries, undo after delete, edit/delete custom foods (task 12, F19).** DECISIONS #37.
- [x] **Export data (JSON) and delete account (task 11, UU PDP):** in Profil, Ringkasan Data. The `delete-account` server function is written but not deployed (see "Waiting for you"). DECISIONS #36.
- [x] **Target date that the daily kcal target can't reach is explained (task 10, F19).** DECISIONS #35.
- [x] **Manual macros accept "1,5" and "1.5"; short labels; old error clears on edit (task 9, F04; F03 from task 18).** DECISIONS #34.
- [x] **Open Food Facts products with missing or mismatched nutrients are hidden (task 8, F05).** DECISIONS #33.
- [x] **Weight chart and big jumps (task 7, F07/F19):** one chart point per day; "Yakin X kg?" before saving a big jump from the weight sheet or the profile. DECISIONS #32.
- [x] **Deleting a weigh-in updates the profile weight (task 6, F11):** the profile weight (and so BMR, TDEE and the kcal target) moves to the newest weigh-in left. DECISIONS #31.
- [x] **Workouts are saved, limited and deletable (task 5, F10):** table `workouts` (migration not applied yet, see "Waiting for you"), limits 1-600 min / 0-300 km / max 60 km/h / max 5000 kcal, delete with confirmation, "Simpan sesi?" after Stop, kcal from the profile weight. DECISIONS #30.
- [x] **Workouts count on Home (task 4, F12):** today's saved workouts set "olahraga +X" and the remaining kcal. DECISIONS #29.
- [x] **Weight prediction uses a real trend (task 3, F08/F16):** at least 14 days, 4 weigh-ins and 7 logged days, ± 500 kcal of the formula; formula TDEE and "butuh X hari lagi" until then. DECISIONS #28.
- [x] **Offline coach menu ideas fit the remaining budget (task 2, F13):** DECISIONS #27.
- [x] **AI Coach risk detection understands everyday language (task 1, F14):** shared patterns and test sentences for app and server (DECISIONS #26). Re-check with the real model once the server runs.
- [x] **Phone and PC input now bit-identical** (resize, JPEG decoding, float32 rounding): DECISIONS #24/#25.
- [x] **Always "perkiraan" for foods whose confident results are often wrong** (12 foods): DECISIONS #23/#24.

## Waiting for you
- [ ] **Deploy the `delete-account` Edge Function** (`supabase/functions/delete-account/index.ts`; needs no extra secret, it uses the built-in `SUPABASE_SERVICE_ROLE_KEY`). Until then "Hapus akun" says it is not active on the server yet and keeps the user signed in. It was never run (no Deno here).
- [ ] **Apply the `workouts` migration** (`supabase/migrations/20261204000000_workouts.sql`) to the production database before this branch ships. Until then every workout is kept only on the device and the app says "belum tersimpan ke server".
- [ ] **Apply the GPS route migration** (`supabase/migrations/20261205000000_workout_routes.sql`) after the one above. Until then GPS sessions are saved without their route, elevation and splits.
- [ ] **Health Connect / HealthKit (spec E):** not built. Google Play needs a health-permissions declaration and a public privacy policy first, and both are yours to write. Say when you want it.
- [ ] **Play Console, before release:** declare the `location` foreground service (App content, foreground service permissions) with a short video of starting a recording in Olahraga. Without it Play rejects the upload (DECISIONS #45).
- [ ] **Try GPS recording on a real phone:** walk a short loop with Jalan, turn the screen off for a minute, then Stop. Check the distance and that recording went on with the screen off.
- [ ] **AI Coach always answers in "Mode offline" (F13).** The app falls back to offline on a 404 or 5xx from the server, so the `ai-coach` Edge Function is probably not deployed, or its API key secret is not set. I can't check this (no keys). Deploy it and set the secret, then the 5 QA questions can be re-run against the real model.
- [ ] **QA test data left in your account:** the custom food "QA Kerupuk Tes". You can now delete it in the app: Tambah Makanan, search "QA", menu (three dots) on the "Buatanmu" tile, Hapus. (The 3 QA workouts were never saved to the server.)
- [ ] **Siomay model:** keep the current model (recommended), ship `exports/sb-int8` anyway, or retrain.
- [ ] **Open the PR for `porsi-hitung-butir`** (pushed 2026-12-05; `gh` is not installed here, so open it from GitHub), then review and merge.
- [ ] **Offline outbox:** meals that fail to save are lost if the app is closed. Needs your decisions on device storage, logout between accounts, "hapus akun" and duplicate ids (DECISIONS.md #15, MORNING.md).
