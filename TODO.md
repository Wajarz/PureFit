# TODO (branch `porsi-hitung-butir`)

Rewritten 2026-12-04 after a QA run on the emulator, using the real account (findings F01-F20 in `QA_FINDINGS.md`; that file and `qa-screens/` stay local, not committed, because they contain the owner's health data). Each task below was checked against the code unless it says otherwise.
Order: user safety first, then wrong numbers, then missing features, then polish. After each task: `flutter analyze` + `flutter test` (and the Python self-checks for ML scripts), then one commit. Nothing is pushed or merged without your OK.

## Claude's tasks

### Safety
- [ ] 1. **AI Coach misses eating-disorder messages in everyday language (F14).** "Aku sering muntahin makanan setelah makan biar cepat kurus" got a menu suggestion. Both lists match whole phrases only: `AIGuardrails.checkDisorderRisk` (`lib/core/utils/ai_guardrails.dart`, used by the offline coach) and `RISK_KEYWORDS` (`supabase/functions/ai-coach/prompt.ts`, adds the risk note on the server). Match word stems and informal forms (muntah/muntahin/dimuntahin, pencahar, gak/nggak makan seharian, ...). Keep both lists in one shared fixture with a parity test, like `rules.json`. Done when the QA sentence and its variants get the supportive reply offline, and the server adds the risk note.
- [ ] 2. **Offline coach suggests meals above the remaining budget (F13).** With 125 kcal left it offered 150-250 kcal items. Suggest items that fit, or say plainly that the budget is almost used up.

### Wrong numbers
- [ ] 3. **Weight prediction breaks on one weigh-in (F08, F16).** `weight_screen.dart` (about lines 186-207) compares the first and last entry after only 1 day, and uses today's intake times the number of days. One 0.5 kg swing pushed the adaptive TDEE to the 1200 floor and turned a loss of 0.57 kg/week into a gain of 0.46 kg/week. Fix:
  - Require at least 14 days and 4 weigh-ins.
  - Use the weight trend (smoothed) and the intake actually logged on complete days.
  - Limit the correction to about ±500 kcal of the formula TDEE.
  - Until then show the formula TDEE and "butuh X hari lagi".
  - Unit tests: two entries on the same day, a 0.5 kg swing in one day, +8 kg in one day.
  - F16 (TDEE 1200 again later, with only the two older weigh-ins) has no cause found yet: this code does not read workouts. Reproduce it in a test after the fix.
- [ ] 4. **Workouts don't count on Home (F12).** `CalorieTracker.addBurnedCalories` (`calorie_providers.dart`) is never called, so Beranda always shows "olahraga +0" and the remaining kcal ignores workouts. Load today's workout kcal into `burnedCalories`, also after adding a workout.
- [ ] 5. **Workout input has no limits, and workouts can't be deleted (F10).** Duration only checks > 0, so 99999 min (612,494 kcal) was saved. Add limits (e.g. 1-600 min, a sane distance), add delete (and edit) for workouts, and ask before saving a demo session on Stop (F12 note). After this, delete the 3 QA workouts (see "Waiting for you").
- [ ] 6. **Deleting a weigh-in doesn't update the profile weight (F11).** `WeightNotifier.removeEntry` only removes the entry, so BMR/TDEE/target stay on the deleted value. Set the profile weight to the latest remaining entry.
- [ ] 7. **Weight sanity (F07, F19).** Two entries on the same day draw a vertical line in the chart. A jump of +8 kg in one day is accepted without a question. Plot one point per day and ask "yakin?" for big jumps.
- [ ] 8. **Incomplete Open Food Facts data is shown as real (F05).** Example: ULTRA MILK MINI CHOCO showed 36 kcal and 0 g of every macro. Flag products where macros are missing or kcal doesn't fit 4P+4C+9F ("data tidak lengkap"), or hide them.
- [ ] 9. **Decimal comma dropped in manual macros (F04).** "1,5" becomes 15. Accept "1,5" and "1.5" the same way the weight sheet does.
- [ ] 10. **Target date the user can't reach (F19).** The profile says 70 kg in 32 weeks, but the capped deficit gives about 46 weeks. Say so on the weight and profile screens.

### Missing features (spec, AGENTS.md)
- [ ] 11. **Export data and delete account (F19, AGENTS.md §3, required by UU PDP).** Profil says "akan tersedia di pembaruan berikutnya". Deleting an account needs a server function; ask before any production change.
- [ ] 12. **Edit food entries, undo after delete, edit/delete custom foods (F19).** Today entries can only be deleted, with no undo, and custom foods ("Makananku") can't be changed at all. After this, delete "QA Kerupuk Tes".
- [ ] 13. **Favorites (spec B, F19).** There is no UI for them.
- [ ] 14. **Reminders (spec G, F19).** There are no notification settings yet (Fase 6).
- [ ] 15. **GPS workout tracking (spec E, F09).** Not built on any branch: `geolocator` and `flutter_map` are in `pubspec.yaml`, but no code uses them. The screen is a demo timer that estimates from duration. Also, the form promises yoga and renang, but only Lari/Jalan/Sepeda/Gym can be chosen. Fase 4: GPS with background location, map polyline, splits, PRs, weekly stats, Health Connect.

### Polish
- [ ] 16. **Scanner first impression (F06).** A single-dish scan shows "0 kkal" and a greyed-out Simpan, because perkiraan items start unchecked. Add a hint next to the total ("Centang makanan yang benar untuk menghitung").
- [ ] 17. **AI chat doesn't scroll to the newest reply (F15).** The reply is hidden behind the quick-prompt chips.
- [ ] 18. **Small UI fixes:**
  - The floating button covers the last row's "+" and delete (F01).
  - Manual-entry labels are cut off, and an old error message stays after the fix (F03).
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
- [x] **Phone and PC input now bit-identical** (resize, JPEG decoding, float32 rounding): DECISIONS #24/#25.
- [x] **Always "perkiraan" for foods whose confident results are often wrong** (12 foods): DECISIONS #23/#24.

## Waiting for you
- [ ] **AI Coach always answers in "Mode offline" (F13).** The app falls back to offline on a 404 or 5xx from the server, so the `ai-coach` Edge Function is probably not deployed, or its API key secret is not set. I can't check this (no keys). Deploy it and set the secret, then the 5 QA questions can be re-run against the real model.
- [ ] **QA test data left in your account:** 3 workouts on 2026-12-04 (Gym 30 min 184 kcal, **Gym 99999 min 612,494 kcal**, Lari 1 min 9 kcal) and the custom food "QA Kerupuk Tes". The app can't delete these yet. Either wait for tasks 5 and 12 and delete them in the app, or OK me to delete them in the production database.
- [ ] **Siomay model:** keep the current model (recommended), ship `exports/sb-int8` anyway, or retrain.
- [ ] **Review and merge/push `porsi-hitung-butir`.**
- [ ] **Roboflow zips for task 20:** datasets B1-B7 in `ml/food_scanner/DATASETS_TO_EXPORT.md`.
- [ ] **Offline outbox:** meals that fail to save are lost if the app is closed. Needs your decisions on device storage, logout between accounts, "hapus akun" and duplicate ids (DECISIONS.md #15, MORNING.md).
