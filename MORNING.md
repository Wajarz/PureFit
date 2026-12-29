# Morning summary — overnight run, 2026-12-04

Branch **`overnight/claude-tasks`**, 14 local commits (the last two add this file and fix `--recalibrate`) on top of `bec5959` (the `purefit-kunyit` tip). Worktree folder: `.claude/worktrees/cranky-banach-2131b1`. **Nothing was pushed** and no PR was opened (see "Needs your review"). Your main folder and `purefit-kunyit` are untouched.

Every commit was checked with `flutter analyze` (no issues) and `flutter test` (all pass; 80 tests at the start, 86 now). One exception: the task 9 commit had 1 lint info; the next commit fixed it (DECISIONS.md #16).

## TL;DR

- **The cat problem is fixed.** The new scanner model shows food on 2.6% of non-food test photos; the old one did on 78.6%. It is never "yakin" (confident) on them; the old one was on 14.5%. It also finds more food confidently (recall 0.156 to 0.274, precision about 0.90).
- **A serious calorie bug was fixed.** A bowl of bakso used to count each ball as a full bowl (9 balls = 2,970 kcal). It now counts as one serving (330 kcal). The same fix covers sate, siomay, pempek, brokoli and nugget.
- **A bug that would have blocked every model update was fixed.** The scanner plugin copies the model to the phone's cache once and never refreshes it, so after an app update phones kept the old model. Found on the emulator.
- **Low-confidence guesses no longer count silently.** "Perkiraan" items start unticked.
- **Partly done: offline meals.** They still vanish when the app is closed. The fix needs your decisions.

## What finished (oldest first)

| Commit | What |
|---|---|
| `ac01e87` | Non-food pipeline: `fetch_nonfood.py` (COCO ids fixed: 78-82, not 68-72), non-food metric, `--weights` fine-tune |
| `7e6ed01` | **Pieces = one dish.** Foods whose serving is not one piece merge their pieces per plate/bowl; calibration redone on merged outlines |
| `89de5d0` | Nested duplicate outlines of the same food are dropped |
| `479a916` | Grayscale PNG was read as red only, which made the model miss food |
| `d428ed3` | "Perkiraan" items are opt-in: tick box per item; not counted or saved until ticked or edited |
| `0f6d6f8` | Double tap on "Ambil foto" no longer shows a fake camera-permission error; better "you removed everything" message |
| `49ad9a3` | Changing a food guess keeps the plate-based grams; slider max fixed |
| `f630336` + `63e6d01` | Android: recover the photo if the system kills the app while the camera is open |
| `d640c29` | Meals that failed to save are retried on pull-to-refresh; warning now honest |
| `32ba904` | **New model shipped** (int8, 38 MB, threshold 0.7) + COCO credits + ML README |
| `f8c5a5d` | **Model cache:** the app drops its cached copy of the model when the model changes (`model_id` in the labels file) |

The details and reasoning for each are in `DECISIONS.md`. The task list is in `TODO.md`.

## Model: old vs new (same test set, 1,513 photos)

| | old | new |
|---|---|---|
| Confident: precision / recall | 0.886 / 0.156 | 0.898 / 0.274 |
| All shown: precision / recall | 0.566 / 0.589 | 0.651 / 0.595 |
| Right name first / in 4 guesses | 86.5% / 96.8% | 88.5% / 97.4% |
| Non-food photos showing food | 78.6% | **2.6%** |
| Non-food photos with confident food | 14.5% | **0%** |
| Foreign-cuisine photos with confident food | 3.4% | 5.0% |

Caveats:
- The non-food test photos come from COCO, the same source as the training negatives, so a real user's cat may do a bit worse than 2.6%.
- Foreign-cuisine false positives rose by 2 photos out of 119.
- On LeFood, tahu goreng was found on 3 of 12 photos (old model: 7). The sample is small.

## What failed or was not done

- **TODO 10, persistent offline queue: not done on purpose.** See below.
- **Not tested on a real phone.** Only on the Android emulator; see "Emulator check" below.
- **The Android lost-photo recovery (TODO 9) has no automated test.** The plugin can't be faked under the lint rules. Check it by hand: in Developer options, turn on "Don't keep activities", take a photo in the scanner, then reopen the scanner.
- **No retrain for the 33 negatives that contain a sink or fridge**, mostly cats in sinks. The script is fixed for next time.

## Needs your review

1. **Push and PR.** Your note says to open a draft PR, but Handoff.md says no push without your OK, and `gh` is not installed. When you're ready:
   `git push -u origin overnight/claude-tasks`, then open the PR on GitHub.
2. **Offline meals (TODO 10).** A queue that survives an app restart needs your decisions on these:
   - Where health data is kept on the phone: `flutter_secure_storage`, or adding Drift. UU PDP applies.
   - A guard so user A's unsaved meals never sync into user B's account after a logout.
   - Wiping the queue on "hapus akun".
   - Client-generated ids, so a retry after a lost reply doesn't duplicate a meal.
3. **int8 over fp32.** The export script's 95% agreement check failed (94.3%), but full test scores are equal. I overruled the check for the 38 MB file (DECISIONS #17).
4. **Opt-in "perkiraan" items.** This changes how the result screen feels; see if you like it.
5. **The merge rule.** It is driven by the serving text in `indonesian_food_data.dart`: "1 potong/buah/butir/..." stays per piece, everything else merges (35 of 62 foods). If you edit serving labels, the rule follows. After such an edit, run this in `ml/food_scanner`: `.venv\Scripts\python -I -X utf8 scripts/export_model.py --recalibrate --out exports/nf-int8`, then copy `exports/nf-int8/food_scanner_labels.json` to `assets/models/`.
6. **The attribution CSV (186 KB) now ships in the app** so the CC BY 2.0 photo credits travel with it.
7. **Safety settings.** I added your deny rules plus `.env` read-blocking to `.claude/settings.json` (main folder and worktree; not committed). Still for you to do:
   - Run `/sandbox`.
   - Add branch protection on `main` in GitHub.
   - `Handoff.md`'s install section is out of date.
8. **"Nasi padang" next to its own parts.** On the nasi padang photo the model offers a whole-plate "Nasi padang" (434 kcal) and also the rice, rendang and sides on that plate. All are unticked perkiraan, so nothing is double-counted unless the user ticks both. This needs a product decision later, e.g. hide the parts when the whole dish is ticked.

## Emulator check

Emulator `Medium_Phone` (Android, debug APK of this branch). The usual AVD folder on drive D: was missing, so I used the AVD on C:. The app was signed in as you. I only scanned gallery photos and never pressed "Simpan", so nothing was saved to your account.

- **First run showed the old model.** The white kitten still came out as "Bubur ayam". Cause: the scanner plugin caches the model and never refreshes it (TODO 11, fixed in `f8c5a5d`). Without that fix, no phone that has scanned once would ever get a new model.
- **After the fix**, the app re-extracted the model on the first scan. The cached file's sha256 starts `944d45fa3fef0864`, the same as `model_id` in the labels file.

| Photo | Result |
|---|---|
| Your white kitten | "Tidak ada makanan yang terdeteksi" |
| Kitten on a keyboard | "Tidak ada makanan yang terdeteksi" |
| Two bowls of bakso | One item "Bakso kuah", 330 kcal, unticked perkiraan (old model and old rules: about 3,300 kcal). The bowls were not detected, so both bowls count as one serving; the user can raise the grams. |
| Nasi padang plate | 5 items: sambal and telur dadar confident (61 kcal counted); nasi padang, nasi putih and rendang unticked perkiraan |

Screenshots are in `overnight-screens/` in the worktree folder (not committed): `kitten.png`, `keyboard-cat.png`, `bakso.png`, `nasi-padang.png`, and `kitten-before-fix.png`.
