# TODO (branch `porsi-hitung-butir`)

Rewritten 2026-12-04 after a QA run on the emulator, using the real account (findings F01-F20 in `QA_FINDINGS.md`; that file and `qa-screens/` stay local, not committed, because they contain the owner's health data). Each task below was checked against the code unless it says otherwise.
Order: user safety first, then wrong numbers, then missing features, then polish. After each task: `flutter analyze` + `flutter test` (and the Python self-checks for ML scripts), then one commit. Nothing is pushed or merged without your OK.

## Claude's tasks

### Safety
- (tasks 1-2 done, see below)

### Wrong numbers

### Missing features (spec, AGENTS.md)

### Polish
- [ ] 16. **Scanner first impression (F06).** A single-dish scan shows "0 kkal" and a greyed-out Simpan, because perkiraan items start unchecked. Add a hint next to the total ("Centang makanan yang benar untuk menghitung").
- [ ] 17. **AI chat doesn't scroll to the newest reply (F15).** The reply is hidden behind the quick-prompt chips.
- [ ] 18. **Small UI fixes:**
  - The floating button covers the last row's "+" and delete (F01).
  - Tentang dialog buttons are in English: "View licenses", "Close" (F17).
  - The wording "Tidak apa-apa sekali" (F20).
  - The search list jumps when "Terakhir dicatat" loads (F20).
  - Search has no typo tolerance: "nasi gorang" gives 0 results (F02).

### Food scanner model (carried over)
- [ ] 19. **Real ARM phone check.** App and PC input are now bit-identical (DECISIONS #25), but the emulator is x86_64 like the PC. The model changes its output on input differences of 1e-7, so ARM int8 kernels may change results. Run the 4 emulator photos on a real Android phone (and an iPhone if possible, for wide-gamut decoding) and compare items with Python.
- [ ] 20. **More photos for the weakest foods** (needs your zips: list B1-B7 in `ml/food_scanner/DATASETS_TO_EXPORT.md`; buncis and udang skipped, no usable dataset): Jeruk, Gudeg, Gado-gado, Opor ayam, Kerupuk. Ingest, autolabel and rebuild the dataset with the same pipeline as the siomay round.
- [ ] 21. **Full retrain, not a short fine-tune** (after 20). Ship gate: global P/R not worse at the same threshold, non-food ~1.7% shown / 0% confident, LeFood per food not worse, the always-whole diff loses no confident food. Re-run `evaluate.py --write-always-ask` afterwards.
- [ ] 22. **Clean up the failed siomay round** (ask first): `runs/seg-small-sb` (about 2 GB) and `exports/sb`, `exports/sb-int8` in the cranky-banach-2131b1 worktree.

## Checked, not a bug
- **Nasi putih 180 kcal / 39.8 g carbs per 100 g (F18):** this matches TKPI "Nasi", the project's source. The usual "130 kcal" is the USDA value.
- **QA offline meal:** saved locally with a cloud icon and synced after the network came back.

## Done since the last list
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
- [ ] **Try GPS recording on a real phone:** walk a short loop with Jalan, turn the screen off for a minute, then Stop. Check the distance and that recording went on with the screen off.
- [ ] **AI Coach always answers in "Mode offline" (F13).** The app falls back to offline on a 404 or 5xx from the server, so the `ai-coach` Edge Function is probably not deployed, or its API key secret is not set. I can't check this (no keys). Deploy it and set the secret, then the 5 QA questions can be re-run against the real model.
- [ ] **QA test data left in your account:** the custom food "QA Kerupuk Tes". You can now delete it in the app: Tambah Makanan, search "QA", menu (three dots) on the "Buatanmu" tile, Hapus. (The 3 QA workouts were never saved to the server.)
- [ ] **Siomay model:** keep the current model (recommended), ship `exports/sb-int8` anyway, or retrain.
- [ ] **Review and merge/push `porsi-hitung-butir`.**
- [ ] **Roboflow zips for task 20:** datasets B1-B7 in `ml/food_scanner/DATASETS_TO_EXPORT.md`.
- [ ] **Offline outbox:** meals that fail to save are lost if the app is closed. Needs your decisions on device storage, logout between accounts, "hapus akun" and duplicate ids (DECISIONS.md #15, MORNING.md).
