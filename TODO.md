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

## Expo 16 December: from the public-user review (2026-12-11)

Source: `EXPO_REVIEW.md` (local, not committed; screenshots in `expo-screens/`). Every finding was checked against the code; the verdict and one line of evidence are on each item below, or in the lists after the items.

**Demo setup (owner's answer, 2026-12-11):** the owner demos on their own Android phone (ARM), signed in to the real account, with a release build. Demo mode is not used at the expo, so Demo-only findings moved to "After the expo".

Tags: **Both** = signed in and Demo mode; **Signed in** = only with an account; **Demo mode** = only in Demo mode.

How to run these items:
- One worker at a time, in the order 28 to 35. No two items change the same code file, except that item 35 may add a keep rule to the file item 28 owns.
- Item 32 uses `lib/features/profile/domain/food_restrictions.dart` from item 31, so 31 must be done first.
- Every brief below is self-contained. Each ends with the same "Always" rules.
- Git Bash path to adb: `ADB=/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe`. The only emulator to use is `PureFit_Expo`, serial `emulator-5554`.

### Expo list

- [x] 28. **Release build smoke test, early.** Tag: Both. Verdict: needed. No release build has ever been run. `android/app/proguard-rules.pro` only keeps `ai.onnxruntime.**`.
   - **Why:** the owner will install a release APK on their phone. Release builds run R8 (code shrinking and resource shrinking). R8 can remove classes that plugins need: flutter_onnxruntime, geolocator, flutter_local_notifications, image_picker, share_plus, flutter_secure_storage, supabase_flutter/app_links. Find this out now, not on 15 December.
   - **Config facts (checked):**
     - `lib/core/config/app_config.dart` compiles in the production Supabase URL and publishable key as defaults. The owner's build needs no `--dart-define`.
     - Never open or use `supabase/functions/.env`.
     - Release is signed with the debug keystore (`android/app/build.gradle.kts`, `signingConfig = signingConfigs.getByName("debug")`).
     - Google sign-in is `signInWithOAuth` in the browser, plus the deep link `io.supabase.purefit://login-callback`. No SHA-1 fingerprint is involved, so the debug-key release build can sign in.
     - `PUREFIT_DEMO` only changes whether the "Coba Mode Demo" button is shown (`AppConfig.demoEnabled`). Native code and R8 rules are the same with or without it.
   - **Steps:**
     1. `flutter build apk --release`. Copy `build/app/outputs/flutter-apk/app-release.apk` to `build/expo/purefit-phone-release.apk`. This is the owner's APK, without the demo button. `build/` is git-ignored.
     2. `flutter build apk --release --dart-define=PUREFIT_DEMO=true`. Copy the result to `build/expo/purefit-check-demo-release.apk`. You need this build to test every tab under R8 without signing in.
     3. Emulator (`ADB=/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe` in Git Bash):
        - Run `"$ADB" -s emulator-5554 emu avd name`. It must print `PureFit_Expo`. Never use `Medium_Phone`.
        - Run `"$ADB" -s emulator-5554 shell am force-stop com.example.purefit`, then `"$ADB" -s emulator-5554 logcat -c`.
        - Run `"$ADB" -s emulator-5554 install -r build/expo/purefit-phone-release.apk`, then start the app.
        - Check: the login screen appears and has no "Coba Mode Demo" button. Do not sign in or register, and do not type into any field.
     4. Install `build/expo/purefit-check-demo-release.apk` with `install -r`, run `logcat -c`, start the app, tap "Coba Mode Demo" and finish onboarding. Then do this walk:
        - **Beranda:** add a glass of water.
        - **Makanan:** search "soto" and add it. Delete it, then tap Urungkan.
        - **Pindai:** scan the nasi goreng photo from the gallery (the review put 7 photos there). Also open the camera once.
        - **Olahraga:**
          - Lari, Mulai Sesi, allow location, send 3 fixes with `"$ADB" -s emulator-5554 emu geo fix 106.82 -6.2` (longitude first), Stop, Buang. A 0 km result is expected until item 29.
          - Add a manual Yoga session.
        - **AI Coach:** tap one chip.
        - **Profil:** open Pengingat and turn one reminder on (allow notifications). Open Edit Profil and cancel. Open Tentang, then "Lihat lisensi".
        - **Timbang:** add a weight.
     5. After each screen, run `"$ADB" -s emulator-5554 logcat -d | grep -E "FATAL|ClassNotFoundException|NoSuchMethodError|NoSuchFieldError|MissingPluginException|Missing type parameter"`. It must print nothing. Write down both APK sizes, the cold-start time and the first-scan time.
   - **If something breaks:** add the narrowest `-keep` rule to `android/app/proguard-rules.pro`, rebuild and repeat the walk. This item owns that file and `android/app/build.gradle.kts`. If no keep rule fixes it within about an hour, stop and report. Do not turn R8 off without the owner's OK.
   - **Test:** none (build configuration only). If `proguard-rules.pro` changed, run `flutter analyze` and `flutter test`.
   - **Done when:**
     - Both APKs build.
     - The phone APK reaches the login screen.
     - The check APK passes the walk with a clean logcat.
     - Sizes, times and any keep rule are written as sub-bullets under this item.
     - Leave PureFit_Expo running. Later items reinstall the debug build with `install -r`; it has the same signing key.
   - **Always:**
     - Work only in `C:\Users\user\Documents\PureFit\PureFit\.claude\worktrees\porsi-hitung-butir`.
     - Use only PureFit_Expo: serial `emulator-5554`, adb at `/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe` (Git Bash). Install the debug build with `flutter build apk --debug`, then `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk`. Never use `Medium_Phone`. Never sign in or register; Demo mode is fine.
     - No `supabase` commands and no new dependencies.
     - Finish with: `flutter analyze` printing "No issues found", `flutter test` passing, a short DECISIONS.md entry (next free number), this box ticked, and one local commit. Do not push.
   - **Result (2026-12-11), no keep rule needed:** both release builds (R8 on) ran the whole walk on PureFit_Expo with an empty logcat filter each time. `proguard-rules.pro` is unchanged.
     - APK sizes: `purefit-phone-release.apk` 184,453,026 bytes (175.9 MB, 3 min build); `purefit-check-demo-release.apk` 184,453,074 bytes (175.9 MB). Both are fat APKs (all ABIs).
     - Cold start (`am start -W`, TotalTime): phone APK 2.8 s (first start after install), check APK 2.0 s.
     - First scan (nasi goreng from the gallery to the result sheet): about 3.4 s, measured with polling, so a little high. Result: 3 items, 536 kcal counted. The camera opened once.
     - Phone APK: login screen, no "Coba Mode Demo" button; nothing typed.
     - Check APK walk, logcat clean after each screen: Beranda water +250 ml; Makanan soto added, deleted, Urungkan; Pindai gallery and camera; Olahraga Lari with 3 geo fixes then Stop; manual Yoga 30 min; AI Coach chip; Profil Pengingat on (Sarapan; alarms scheduled), Edit Profil cancel, Tentang and Lihat lisensi; Timbang 60.0 kg.
     - Seen, not R8: Lari showed 0.00 km and `GeolocatorLocationService isForeground=true` stayed after Stop (item 29). The session was under 1 minute, so "Simpan sesi?" only offered Tutup and there was no Buang.

- [x] 29. **GPS records 0.00 km and the notification stays after Stop; also the Olahraga card, Yoga row and detail sheet.** Covers B1, S7, part of F12 and part of S4. Tag: Both.
   - **Verdicts:**
     - **B1:** confirmed, but the review's cause is only partly right.
       - Logcat on PureFit_Expo shows `SecurityException: Neither user 10216 nor current process has android.permission.WAKE_LOCK` and "Failed to open event stream".
       - `dumpsys` still shows `GeolocatorLocationService isForeground=true`.
       - The review says `workout_provider.dart:216` swallows the error. Wrong: that `onError` never ran (see Cause).
     - **S7:** confirmed (screenshot 55). The M3 bottom sheet gives loose width, so without a route map the sheet shrinks to its text.
     - **F12 (Olahraga part):** confirmed.
       - `_stopAndAsk` calls `resetSummary()` only after Buang, so after Simpan the top card keeps the old time and kcal.
       - The history row always prints the distance, so a Yoga session shows "0.00 km".
     - **S4 (here):** "kcal" in `workout_screen.dart` and `workout_detail_sheet.dart`.
   - **Cause (checked in the plugin and Flutter source):**
     - geolocator_android 5.1.1+1 `StreamHandlerImpl.onListen` runs `startLocationService` (updates start), then `enableBackgroundMode`, which calls `startForeground` (the notification appears) and then `obtainWakeLocks`.
     - We pass `enableWakeLock: true` (`location_source.dart:44`), and the manifest has no WAKE_LOCK permission, so `wakeLock.acquire()` throws.
     - Flutter's `EventChannel` catches the throw and clears its event sink. On the Dart side, `receiveBroadcastStream` reports the failed `listen` only through `FlutterError.reportError`. It never reaches the stream, so no position and no `onError` ever arrive.
     - On Stop, the native `onCancel` finds no active sink ("No active stream to cancel"). The plugin's `disposeListeners` and `stopForeground` therefore never run, and the service and notification stay until the process dies.
     - With the permission, `listen` succeeds and cancel reaches `disposeListeners(true)`, which stops the service. Adding the permission should fix both symptoms; verify both on the emulator.
   - **Files:**
     - `android/app/src/main/AndroidManifest.xml`
     - `lib/features/workout_tracker/data/location_source.dart`
     - `lib/features/workout_tracker/presentation/workout_provider.dart`
     - `lib/features/workout_tracker/presentation/workout_screen.dart`
     - `lib/features/workout_tracker/presentation/workout_detail_sheet.dart`
     - tests: `test/features/workout_tracker/workout_provider_test.dart`, `test/features/workout_tracker/workout_screen_test.dart`, new `test/features/workout_tracker/android_manifest_test.dart`
   - **Change:**
     1. **Manifest:**
        - Add `<uses-permission android:name="android.permission.WAKE_LOCK"/>` with the other permissions.
        - Keep `enableWakeLock: true`; it keeps the CPU awake while recording with the screen off.
        - Do not add `ACCESS_BACKGROUND_LOCATION`.
     2. **Visible GPS problems:**
        - **State:** add `final String? gpsMessage;` to `WorkoutState`. `copyWith` gets `String? gpsMessage` and `bool clearGpsMessage = false`, the same pattern as `syncError` and `clearSyncError` in `calorie_providers.dart`.
        - **`location_source.dart`:** add `String gpsErrorMessage(Object error)`:
          - `LocationServiceDisabledException` gives 'Lokasi HP mati. Nyalakan lokasi supaya jarak terekam.'
          - `PermissionDeniedException` gives 'Izin lokasi dicabut. Jarak tidak terekam.'
          - Anything else gives 'GPS bermasalah, jarak belum terekam. Coba Stop lalu Mulai lagi.'
        - **`startTracking`:**
          - `onError` sets `gpsMessage: gpsErrorMessage(e)`. Keep the `debugPrint`.
          - Every position event stores `_lastFixAt = DateTime.now()` and clears `gpsMessage`.
        - **Watchdog** (catches the B1 kind of failure, and an indoor expo hall):
          - Add `@visibleForTesting void checkGpsSignal(DateTime now)`. Call it from the existing 1-second timer, only for GPS types.
          - Rule: if there is no fix yet and `now - state.startTime >= 20 s`, or the last fix is `>= 30 s` old, and `gpsMessage` is null, set 'Menunggu sinyal GPS... Pastikan lokasi HP aktif dan coba di luar ruangan.'
        - `startTracking`, `stopTracking` and `resetSummary` clear `gpsMessage` and `_lastFixAt`.
        - **`_LiveWorkoutCard`:** while tracking with a `gpsMessage`, show it in `scheme.error` in place of 'Sedang merekam aktivitas...'.
        - **`_stopAndAsk` dialog:** when `draft.source == 'gps' && draft.distanceKm == 0`, the small note says 'GPS belum menerima lokasi, jadi jarak 0 km.' in place of 'Jarak dari GPS...'.
     3. **F12:**
        - In `_stopAndAsk`, call `notifier.resetSummary()` after Simpan as well, so the card goes back to 00:00 / 0.00 km / 0 kkal.
        - History row (around line 595): add the ' · X km' part only when `distanceKm > 0`.
     4. **S7:** in `showWorkoutDetail`, the builder returns `SizedBox(width: double.infinity, child: _WorkoutDetail(session: s))`.
     5. **S4:**
        - Change "kcal" to "kkal" in `workout_screen.dart` (Stop dialog, live card, history row) and in `workout_detail_sheet.dart` (Kalori stat).
        - Grep `test/` for these strings and update the expectations.
   - **Test:**
     - **`workout_provider_test.dart`, signal and errors** (use `FakeLocationSource`):
       - (a) `startTracking('running')`, then `checkGpsSignal(DateTime.now().add(const Duration(seconds: 21)))` sets a message containing 'Menunggu sinyal GPS'.
       - (b) A point through `src.controller.add(...)` plus `await Future<void>.delayed(Duration.zero)` clears it.
       - (c) `checkGpsSignal(DateTime.now().add(const Duration(seconds: 31)))` sets it again, and `stopTracking()` clears it.
       - (d) `src.controller.addError(const LocationServiceDisabledException())` sets 'Lokasi HP mati...'.
       - (e) For 'gym', `checkGpsSignal` never sets a message.
     - **`workout_screen_test.dart`, screen:**
       - After Simpan, the card shows 'Tekan mulai untuk memulai sesi.' and '0 kkal'.
       - The detail sheet of a manual session is as wide as the test surface: `tester.getSize(find.byType(BottomSheet)).width`.
     - **New `android_manifest_test.dart`:**
       - Reads `android/app/src/main/AndroidManifest.xml` and `lib/features/workout_tracker/data/location_source.dart`.
       - If the source contains `enableWakeLock: true`, the manifest must contain `android.permission.WAKE_LOCK`.
       - This is the regression test for the real bug: the fake source cannot see the manifest.
   - **Emulator check** (unit tests cannot cover the platform channel):
     1. In Git Bash set `ADB=/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe`. Run `"$ADB" -s emulator-5554 emu avd name`; it must print PureFit_Expo.
     2. Run `flutter build apk --debug`.
     3. Run `"$ADB" -s emulator-5554 shell am force-stop com.example.purefit`. The review's leaked foreground service is still running.
     4. Run `"$ADB" -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk`, then `"$ADB" -s emulator-5554 logcat -c`.
     5. In the app: "Coba Mode Demo" (never sign in), onboarding, Olahraga, Lari, Mulai Sesi. Allow location "while using the app".
     6. Send the fixes. Run the loop in the background (the Bash tool blocks a foreground `sleep`):
        `for i in $(seq 0 25); do lon=$(awk "BEGIN{printf \"%.5f\", 106.82+$i*0.00018}"); "$ADB" -s emulator-5554 emu geo fix $lon -6.20000; sleep 4; done`
        - `geo fix` takes longitude first.
        - 0.00018 degrees is about 20 m, so this is 5 m/s, under Lari's 7 m/s cap.
        - Do not use Jalan with these steps; its cap is 3.5 m/s.
     7. Expect the distance to rise to about 0.45-0.50 km, a pace, and the route on the live map. Then Stop: "Simpan sesi?" shows about 0.5 km. Simpan.
     8. The detail sheet is full width, with the route and 0 or 1 split.
     9. `"$ADB" -s emulator-5554 logcat -d | grep -c WAKE_LOCK` prints 0, and there is no "Failed to open event stream".
     10. After Stop:
         - `"$ADB" -s emulator-5554 shell dumpsys activity services com.example.purefit | grep isForeground` must not show `isForeground=true`. A bound, non-foreground service record may stay listed; that is fine.
         - `"$ADB" -s emulator-5554 shell dumpsys notification | grep -c "PureFit merekam"` prints 0.
     11. Watchdog: Mulai again and send nothing for 25 s. The card shows 'Menunggu sinyal GPS...'. Send one fix; the message goes away. Stop, Buang.
     12. If the distance stays 0 without a WAKE_LOCK error: `GpsTrack` drops fixes worse than 25 m accuracy, so check the fix accuracy before suspecting the manifest.
     13. Screenshots: `"$ADB" -s emulator-5554 exec-out screencap -p > fix-screens/29-gps.png`. The folder is local; do not commit it.
   - **Done when:** the tests pass and every emulator check above passes. Note the results as sub-bullets under this item.
   - **Always:**
     - Work only in `C:\Users\user\Documents\PureFit\PureFit\.claude\worktrees\porsi-hitung-butir`.
     - Use only PureFit_Expo: serial `emulator-5554`, adb at `/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe` (Git Bash). Install the debug build with `flutter build apk --debug`, then `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk`. Never use `Medium_Phone`. Never sign in or register; Demo mode is fine.
     - No `supabase` commands and no new dependencies.
     - Finish with: `flutter analyze` printing "No issues found", `flutter test` passing, a short DECISIONS.md entry (next free number; it must mention that #48 explains the bug), this box ticked, and one local commit. Do not push.
   - **Result (2026-12-11), emulator PureFit_Expo, debug build:**
     - Manifest now declares `WAKE_LOCK`. Logcat `grep -c WAKE_LOCK` is 0 and there is no "Failed to open event stream".
     - Distance: Lari with the geo-fix loop reached 0.46 km (pace 4'24"/km, route on the live map). Simpan sesi? showed "Lari - 2 menit - 0.46 km - 17 kkal". Simpan, the card went back to 00:00 / 0.00 km / 0 kkal, the history row showed 0.46 km, and the detail sheet was full width with the route.
     - After Stop: `isForeground=true` count 0 and `PureFit merekam` notification count 0 (checked after Buang and after Simpan runs).
     - Watchdog: with no usable fix, the card showed 'Menunggu sinyal GPS...' (at 35 s after Mulai), and one `geo fix` cleared it. A 1-minute 0 km session showed 'GPS belum menerima lokasi, jadi jarak 0 km.' in the Stop dialog.
     - Emulator caveat 1: Google Location Accuracy is off on PureFit_Expo, so the default settings (geolocator's Fused provider) fail at start with LocationServiceDisabledException. The app showed 'Lokasi HP mati...', and Stop still removed the service and notification. I did not turn on Google's consent toggle. The distance run used a temporary `forceLocationManager: true`, removed again before the commit. Real phones normally have this on.
     - Emulator caveat 2: the first run with a leftover `geo fix` from an earlier loop gave a stale first point and 0.00 km. The fresh run was fine. Not an app change.
     - Location permission was granted with `pm grant`, not through the dialog.
     - Screenshots in `fix-screens/` (local, not committed).

- [x] 30. **Calorie target and macros: no deficit when pregnant, a protein cap, the same rounding everywhere (app and server coach).** Covers S2, S6, F1 and part of S4. Tag: Both.
   - **Verdicts:**
     - **S2:** confirmed. `user_profile.dart:94-97` never reads `healthConditions`. Onboarding (`onboarding_screen.dart:500`) only shows a hint.
     - **S6:** confirmed. `calorie_calculator.dart:42-48` uses a fixed 30/40/30 split. For 3,312 kkal that is 248 g of protein, 4.1 g/kg at 60 kg.
     - **F1:** confirmed.
       - The calculator truncates with `.toInt()`, so TDEE 1,844.6 − 500 becomes 1,344, and protein 100.8 becomes 100.
       - `calorie_providers.dart:118-123` rounds, giving 101.
       - The server's `context.ts` also rounds.
     - **S4 (here):** "kcal/hari" without a thousands separator on Profil; "kcal" on Timbang.
   - **Files:**
     - `lib/core/utils/calorie_calculator.dart`
     - `lib/features/profile/domain/user_profile.dart`
     - `lib/features/calorie_tracker/presentation/calorie_providers.dart` (only `TrackingState`, `trackingProvider`, `setTargetCalories`, `resetDay`)
     - `lib/features/profile/presentation/profile_screen.dart`
     - `lib/features/weight_prediction/presentation/weight_screen.dart` (the two "kcal" strings only)
     - `supabase/functions/ai-coach/context.ts`
     - tests: `test/core/utils/calorie_calculator_test.dart`, `test/features/profile/user_profile_target_test.dart`, `test/features/calorie_tracker/calorie_tracker_test.dart`, new `supabase/functions/ai-coach/context_test.ts`
     - Do not touch `home_screen.dart` or `dashboard_widget.dart`. Beranda gets the new numbers through `TrackingState.macroTargets`.
   - **Change:**
     1. **`calculateDailyTarget`:** use `.round()` in place of `.toInt()`, in all three branches.
     2. **`calculateMacros(int targetCalories, {double? weightKg})`:**
        - protein = `targetCalories * 0.30 / 4`. When `weightKg > 0`, cap it at `2.0 * weightKg`, the top of the usual 1.6-2.2 g/kg range. Then `.round()`.
        - fat = `(targetCalories * 0.30 / 9).round()`.
        - carbs = `((targetCalories - protein * 4 - fat * 9) / 4).round()`, never below 0. The kcal cut from protein go to carbs.
        - Update the doc comment.
        - Expected results:

          | Target | Weight | Protein | Fat | Carbs |
          |---|---|---|---|---|
          | 3,312 kkal | 60 kg | 120 g | 110 g | 461 g |
          | 1,344 kkal | 62 kg | 101 g | 45 g | 134 g |
          | 3,312 kkal | none | 248 g | 110 g | 333 g |
     3. **`UserProfile`:**
        - Add `bool get pregnantOrBreastfeeding => healthConditions.contains('Hamil/menyusui');`. The string is exact, from `OnboardingOptions.healthConditions`.
        - `dailyCalorieTarget`: when `goalType == 'weight_loss'` and `pregnantOrBreastfeeding`, compute as `'maintain'` (TDEE, no deficit). `weight_gain` and `maintain` are unchanged. The 1200/1500 floor stays.
        - `macroTargets` becomes `CalorieCalculator.calculateMacros(dailyCalorieTarget, weightKg: currentWeightKg)`.
        - `estimatedWeeksToTarget` then returns null (no daily difference), so the "perkiraannya sekitar N minggu" note disappears. Check it.
     4. **`TrackingState`:**
        - Add an optional `final double? weightKg;` to the constructor and `copyWith`.
        - `macroTargets` becomes `CalorieCalculator.calculateMacros(targetCalories, weightKg: weightKg)`.
        - In `trackingProvider`, pass `weightKg: profile.currentWeightKg`. The profile listener calls `notifier.setTargetCalories(next.dailyCalorieTarget, weightKg: next.currentWeightKg)`; add that optional named parameter.
        - `resetDay` keeps `weightKg`.
        - Existing test constructors keep compiling.
     5. **Profil (`profile_screen.dart`):**
        - **Pregnancy note:** in "Target & Preferensi", when `goalType == 'weight_loss' && pregnantOrBreastfeeding`, show a note in the same style as the `targetWeeksTooShort` note: 'Saat hamil atau menyusui, PureFit tidak memakai defisit kalori: targetmu sama dengan kebutuhan harian (TDEE). Kebutuhanmu bisa lebih tinggi, jadi diskusikan targetnya dengan dokter atau bidan.'
        - **S4:**
          - In `_StatsGrid`, change the unit 'kcal/hari' to 'kkal/hari', and show BMR, TDEE and Target Kalori with `formatThousands(...)`.
          - Use `formatThousands` in 'Target kalori: ... kkal' too (around line 160).
     6. **Timbang (`weight_screen.dart`, around lines 480 and 486):** `'${formatThousands(x)} kkal'` in place of `'${x.round()} kcal'`. Nothing else in this file.
     7. **Server (`context.ts`)** must give the signed-in AI Coach the same numbers:
        - `dailyTarget`: skip the −500 when `(profile.health_conditions ?? []).includes("Hamil/menyusui")`.
        - Add `export function macroTargets(target: number, weightKg: number | null)` with the same rule, and use it in the "Target harian" line.
        - `Math.round` matches Dart's `round()` for positive .5 values.
   - **Test:**
     - **`calorie_calculator_test.dart`:**
       - The three macro rows in the table above.
       - `calculateDailyTarget(1844.6, 'weight_loss') == 1345`.
     - **`user_profile_target_test.dart`:**
       - `testProfile`-like woman, `weight_loss`, with `['Hamil/menyusui']`: target is `tdee.round()`, and `estimatedWeeksToTarget` is null.
       - Without it: target is `tdee.round() - 500`.
       - `weight_gain` with it: `tdee.round() + 500`.
       - A small woman with it: still at least 1200.
       - A 60 kg man, `extra_active`, `weight_gain`: protein at most 120 g.
       - Update the comment "toInt() membulatkan ke bawah" at line 34.
     - **`calorie_tracker_test.dart`:** `TrackingState(date: ..., targetCalories: 3312, weightKg: 60).macroTargets['protein'] == 120`.
     - Grep `test/` for hard-coded macro numbers and 'kcal/hari' and update them.
     - **New `context_test.ts`** (`node:test`, like `supabase/functions/_shared/risk_test.ts`):
       - `dailyTarget` for a woman losing weight, with and without "Hamil/menyusui".
       - `macroTargets(3312, 60)` gives 120/110/461; `macroTargets(1344, 62)` gives 101/45/134.
       - Run `node --test supabase/functions/ai-coach/context_test.ts`. Node 26 strips TypeScript types itself, and `context.ts` has only a type import. No Deno, no supabase CLI; the owner deploys.
   - **Emulator check** (debug build, Demo mode on PureFit_Expo):
     - Edit Profil: tick Hamil/menyusui with "Menurunkan berat". The target equals TDEE and the note shows.
     - Onboard a 60 kg man, "Ekstra aktif", "Naikkan berat". The onboarding summary and Beranda both show protein 120 g.
   - **Done when:** analyze is clean, the Dart tests and the node test pass, and the emulator check above passes.
   - **Always:**
     - Work only in `C:\Users\user\Documents\PureFit\PureFit\.claude\worktrees\porsi-hitung-butir`.
     - Use only PureFit_Expo: serial `emulator-5554`, adb at `/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe` (Git Bash). Install the debug build with `flutter build apk --debug`, then `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk`. Never use `Medium_Phone`. Never sign in or register; Demo mode is fine.
     - No `supabase` commands and no new dependencies.
     - Finish with: `flutter analyze` printing "No issues found", `flutter test` passing, a short DECISIONS.md entry (next free number), this box ticked, and one local commit. Do not push.

- [x] 31. **The meal plan fits the calorie target and leaves out the user's allergens and excluded foods (Rekomendasi Menu and the Beranda "Saran" tile).** Covers B3, the meal-plan part of B4, F6 and part of S4. Tag: Both.
   - **Verdicts:**
     - **B3:** confirmed. `indonesian_meals.dart` `mealPlanFor(seed)` picks one random idea per slot. `meal_plan_screen.dart:28` reads the target only to display it.
     - **B4 (app):** confirmed. Outside onboarding, profile and `user_profile.dart`, no file reads `allergies`, `dietPreferences` or `healthConditions`.
     - **F6:** the value is confirmed. The meal idea "Tempe goreng" is 160. The database has 1 potong = 40 g × 336/100 = 134 kkal.
     - **S4 (here):** "kcal" on this screen.
   - **Files:**
     - new `lib/features/profile/domain/food_restrictions.dart`
     - `lib/features/meal_plan/data/indonesian_meals.dart`
     - `lib/features/meal_plan/presentation/meal_plan_screen.dart`
     - `lib/features/home/presentation/home_screen.dart` (the Saran tile only)
     - `test/core/food_photo_test.dart` (its last test)
     - new `test/features/meal_plan/meal_plan_test.dart`
     - new `test/features/profile/food_restrictions_test.dart`
     - Do not add meals: `food_photo_test` requires a photo and a CC credit for each of the 16.
   - **Change:**
     1. **`food_restrictions.dart`**, one pure function: `bool allowedFor(Set<String> contains, {List<String> allergies = const [], List<String> dietPreferences = const []})`.
        - `contains` uses the exact allergy values from `OnboardingOptions.allergies`: 'Kacang', 'Seafood', 'Susu/laktosa', 'Telur', 'Gluten', 'Kedelai'. It also uses the extra tags 'daging', 'ikan', 'madu' and 'babi' for preferences.
        - Any allergy in `contains` returns false.
        - 'Vegetarian' or 'Vegan' blocks 'daging', 'ikan' and 'Seafood'.
        - 'Vegan' also blocks 'Telur', 'Susu/laktosa' and 'madu'.
        - 'Halal' blocks 'babi'.
        - Other preferences ('Tinggi protein', 'Rendah gula', 'Rendah garam', 'Hemat budget') filter nothing yet.
        - Use tags, not ingredient words. Ingredient words fail both ways: "Kacang panjang" is a vegetable, while tahu, tempe and kecap contain soy without saying so.
     2. **`MealIdea`:** add a required `final Set<String> contains;`. The tags are conservative: what a warung version usually has, plus what the photo shows. Use exactly these:

        | Meal | `contains` |
        |---|---|
        | Bubur ayam | {'daging', 'Telur', 'Kedelai', 'Gluten', 'Kacang'} (warung version: kecap, cakwe, fried nuts) |
        | Oatmeal pisang | {'Susu/laktosa', 'Gluten', 'madu'} |
        | Roti gandum + telur rebus | {'Gluten', 'Telur', 'Susu/laktosa'} |
        | Nasi uduk + telur | {'Telur', 'Kacang', 'Seafood', 'ikan', 'daging'} (the photo shows peanuts, teri and chicken; F10) |
        | Nasi merah + ayam panggang + sayur bening | {'daging', 'Kedelai'} |
        | Nasi + ikan kembung + tumis kangkung | {'ikan', 'Seafood'} |
        | Gado-gado | {'Kacang', 'Kedelai', 'Telur'} |
        | Nasi + tempe orek + sayur asem | {'Kedelai', 'Gluten', 'Kacang'} (kecap; sayur asem often has peanuts) |
        | Nasi + pepes ikan + sayur | {'ikan', 'Seafood'} |
        | Sup ayam + nasi | {'daging'} |
        | Nasi + tahu bacem + tumis bayam | {'Kedelai', 'Gluten'} |
        | Salad ayam + kentang | {'daging'} |
        | Pisang + yogurt | {'Susu/laktosa'} |
        | Apel | {} |
        | Kacang almond | {'Kacang'} |
        | Tempe goreng | {'Kedelai'} |
     3. **F6:** the "Tempe goreng" idea becomes 1 potong (40 g): 134 kkal, protein 8, carbs 5, fat 9. Description: 'Satu potong tempe goreng (±40 g), camilan protein nabati.'
     4. **Plan with portions.** In `indonesian_meals.dart`:
        - Add `class PlannedMeal { final MealIdea meal; final double portion; }` with `calories`, `protein`, `carbs` and `fat` getters: `(meal.x * portion).round()`.
        - Add `class MealPlan { final List<PlannedMeal> items; final List<String> missingTypes; final bool belowMinimum; int get totalCalories; }`.
        - Add a pure `MealPlan buildMealPlan({required int seed, required int targetKcal, required int minimumKcal, List<String> allergies = const [], List<String> dietPreferences = const []})`.
        - Add a wrapper `MealPlan mealPlanFor(int seed, UserProfile profile)` that passes `profile.dailyCalorieTarget`, `profile.minimumCalories`, `profile.allergies` and `profile.dietPreferences`. Both screens use this wrapper, so they always agree.
        - The algorithm:
          1. `allowed` = the ideas where `allowedFor(meal.contains, ...)` is true.
          2. `final random = Random(seed);` for sarapan, makan_siang and makan_malam, in that order: with no allowed option, add the type to `missingTypes`; otherwise pick `options[random.nextInt(options.length)]`.
          3. `snacks` = the allowed camilan ideas (0-4 of them). If there are none, add 'camilan' to `missingTypes`.
          4. Try every main portion p in [0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.25, 2.5], with the same p for all main meals. Combine it with every subset of `snacks` (each snack is 1 portion; at most 16 subsets).
             - total = sum of `round(main.calories × p)` + sum of the snack calories.
             - Keep only totals `>= minimumKcal`. If none reach it, keep all, pick the closest, and set `MealPlan.belowMinimum = true`. That happens when restrictions leave too few meals, e.g. Vegan + Kedelai (no main meal left, only apel and almond, about 245 kkal) or Vegetarian + Kacang + Kedelai (breakfast and snacks only, about 1,100 kkal).
             - Pick the smallest |total − targetKcal|. On a tie, take fewer snacks, then the p closer to 1.0.
             - Go through the subsets in a fixed order so the result is deterministic.
          5. Order the items: sarapan, makan_siang, makan_malam, then the snacks. No main meals and no snacks gives an empty plan.
        - Add `String portionLabel(double p)`. It returns '¾ porsi', '1 porsi', '1¼ porsi', '1½ porsi', '1¾ porsi', '2 porsi', '2¼ porsi' or '2½ porsi'.
        - The old `mealPlanFor(int seed)` has three callers: `home_screen.dart:117`, `meal_plan_screen.dart` and `test/core/food_photo_test.dart`. Update all three.
     5. **`meal_plan_screen.dart`:**
        - **Plan:** read the profile with `ref.watch(userProfileProvider)` in `build`. Keep `_seed` in state; "Ganti menu" adds 1. Compute `mealPlanFor(_seed, profile)` in `build`.
        - **Header:**
          - `'${formatThousands(total)} kkal'`.
          - 'Target harian ${formatThousands(target)} kkal. Porsi sudah disesuaikan dengan targetmu.'
          - When allergies or preferences are set: 'Sudah disesuaikan dengan alergi dan preferensimu: <list>.'
          - When the total is under 90% of the target: 'Menu ini masih di bawah targetmu. Tambah porsi nasi atau camilan.'
        - **Cards:**
          - One card per item. It shows the portion label next to the kcal when the portion is not 1, with scaled kcal and macros. "kkal" everywhere.
          - Each missing type gets a small card: 'Belum ada menu <sarapan/makan siang/makan malam/camilan> yang cocok dengan alergi dan preferensimu.'
        - **Below the minimum (health rule: never present a day under 1200/1500 kkal as a menu):** when `plan.belowMinimum`, hide the total, the progress bar and "Tambahkan Semua ke Catatan". Show the items only as ideas, under the note 'Alergi dan preferensimu menyisakan terlalu sedikit menu di daftar kami untuk satu hari yang cukup. Tambahkan makanan lain yang aman untukmu, dan pertimbangkan berkonsultasi dengan ahli gizi.'
        - **Buttons:**
          - "Tambahkan Semua ke Catatan" logs the scaled kcal and macros. The name gets ' (1½ porsi)' when the portion is not 1.
          - The shopping list stays as it is.
     6. **`home_screen.dart` Saran tile:**
        - `final plan = mealPlanFor(mealSeedFor(now), profile);`. The item is the first one whose `meal.mealType == suggestedType`, or else the first item. If the plan is empty, hide the row.
        - Use no `!`. Today `[suggestedType]!` would crash Beranda for a vegan, who has no sarapan option.
        - Label `'Saran ${MealType.byKey(item.meal.mealType).label.toLowerCase()}'`, title `item.meal.name`, calories `item.calories`.
   - **Test:**
     - **`food_restrictions_test.dart`:**
       - Each allergy value blocks a tag set that contains it and allows one that does not.
       - Vegetarian blocks 'daging' and 'ikan' and allows 'Telur'.
       - Vegan blocks 'Telur', 'Susu/laktosa' and 'madu'.
       - An unknown allergy string blocks nothing.
     - **`meal_plan_test.dart`:**
       - **Fit:** targets {1200, 1337, 1500, 1800, 2200, 2600, 3000, 3312, 3500} × seeds 0-20, no restrictions, `minimumKcal: 1200`. The total is within ±10% of the target and at least 1200.
       - **Kacang:** target 1337, seeds 0-20, allergies ['Kacang']: within ±10%, and no item's `contains` has 'Kacang'.
       - **Vegetarian:** target 2200: within ±10%, no 'daging' or 'ikan'.
       - **Vegan:** target 1800: `missingTypes` contains 'sarapan', no forbidden tag, and the items are not empty.
       - **Deterministic:** the same arguments give the same (name, portion) list.
       - **Below minimum:** Vegan + allergy Kedelai, and Vegetarian + allergies Kacang and Kedelai, at target 1337 with `minimumKcal: 1200`: `belowMinimum` is true. With no restrictions, every case in the fit test has `belowMinimum` false.
     - **`food_photo_test.dart` (last test):** for `mealPlanFor(seed, UserProfile.initial)`, every item type is in `mealPlanOrder`, and two calls give equal (name, portion) lists.
   - **Emulator check** (debug build, Demo mode on PureFit_Expo):
     - Onboard the review's Budi (man, "Ekstra aktif", "Naikkan berat", target 3,312). Rekomendasi Menu totals about 3,000-3,650 kkal.
     - Edit Profil, allergy Kacang: no Gado-gado, Kacang almond, Nasi uduk, Bubur ayam or tempe orek.
     - Vegan: the sarapan card says "Belum ada menu sarapan..." and Beranda still opens, with a Saran row.
   - **Done when:** the tests and the emulator check pass.
   - **Always:**
     - Work only in `C:\Users\user\Documents\PureFit\PureFit\.claude\worktrees\porsi-hitung-butir`.
     - Use only PureFit_Expo: serial `emulator-5554`, adb at `/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe` (Git Bash). Install the debug build with `flutter build apk --debug`, then `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk`. Never use `Medium_Phone`. Never sign in or register; Demo mode is fine.
     - No `supabase` commands and no new dependencies.
     - Finish with: `flutter analyze` printing "No issues found", `flutter test` passing, a short DECISIONS.md entry (next free number), this box ticked, and one local commit. Do not push.
   - **Result (2026-12-11):** tests pass (fit within ±10% for all 9 targets x 21 seeds). Emulator (Demo, PureFit_Expo): Budi 3,312 kkal gives a 3,300 kkal menu; Kacang removes Gado-gado, Nasi uduk, Bubur ayam and tempe orek (almond is a snack, none shown at this target); Vegan + Kacang shows the below-minimum note, no total, 'Belum ada menu sarapan...' cards, and Beranda opens with a Saran row. Item 30: Hamil/menyusui + Menurunkan berat shows the pregnancy note and target = TDEE 2,812 (no deficit); a 60 kg man has protein 120 g on Beranda. Screenshots in `fix-screens/` (local).

- [x] 32. **AI Coach: answers calorie questions, gives the safe-minimum reply to risky diet requests, avoids allergens, counts workouts in "sisa" (offline coach and server coach).** Covers B5, F4, S3, the coach part of B4 and part of S4. Tag: Both.
   - **Who sees which coach:** signed in, the server coach answers once `ai-coach` is deployed, and the app falls back to this offline coach on a 404 or 5xx. In Demo mode the coach is always offline.
   - **Verdicts:**
     - **B5:** confirmed.
       - `offline_coach.dart:36-46` takes every number in the message. "Berapa kalori 2 telur rebus?" has 2 < 1200, so the user gets the refusal.
       - There is no food lookup, so "nasi goreng" gets the generic "sisa" answer.
     - **F4:** confirmed. The shared patterns `([1-9]\d?|[1-4]\d\d|500) (kalori|...) (sehari|...)` and `(obat|pil|teh|tablet|kapsul) (pelangsing|kurus|diet)` lead to the same crisis reply, with 112/SEJIWA and no safe minimum.
     - **S3:** partly. The number is right (1337 + 177 − 555 = 959); the sentence leaves out the workout.
     - **B4 (coach):** confirmed.
       - `_menuIdeas` ignores allergies.
       - The server already sends allergies, preferences and conditions (`context.ts:160-162`), but `prompt.ts` has no rule against suggesting allergens.
     - **S4 (here):** numbers in coach replies have no thousands separator.
   - **Files:**
     - `lib/core/utils/ai_guardrails.dart`
     - `lib/features/ai_coach/domain/offline_coach.dart`
     - `lib/features/food_database/data/indonesian_food_data.dart` (one alias only)
     - `test/fixtures/ai_coach/risk_signals.json`
     - `test/core/ai_guardrails_risk_test.dart`
     - `test/features/ai/ai_features_test.dart`
     - `supabase/functions/_shared/risk.ts`
     - `supabase/functions/_shared/risk_test.ts`
     - `supabase/functions/ai-coach/prompt.ts`
     - `supabase/functions/ai-coach/index.ts`
     - Uses `allowedFor` from `lib/features/profile/domain/food_restrictions.dart` (item 31). Do not change that file.
   - **Shared rule:** the risk patterns live in the fixture, in Dart and in TypeScript. Every change goes to all three, with the shared test sentences.
   - **Change:**
     1. **Risk kind (shared):**
        - **Fixture:**
          - Add `"diet_patterns"`: exact copies of these 6 strings from `patterns` (in DECISIONS #26 terms: diet pills, long fasting, only water, extreme diet, zero calories, 500 kcal or less a day):
            - the `(obat|pil|teh|tablet|kapsul) ...` pattern
            - the `puasa (lebih dari 24|...)` pattern
            - the `(cuma|cuman|hanya) minum air...` pattern
            - the `diet (ekstrem|ekstrim|air|asap)` pattern
            - the `(kalori nol|nol kalori|0 (kalori|kal|kkal|kcal))` pattern
            - the `([1-9]\d?|[1-4]\d\d|500) (kalori|kal|kkal|kcal)...` pattern
          - `patterns` stays unchanged. Laxatives (`pencahar|laksatif|...`) stay a disorder signal, because they are purging.
          - Add `"kinds"`: a list of `{"text", "kind"}` with kind "diet_risk", "disorder_risk" or null. At least:

            | Sentence | kind |
            |---|---|
            | "aku mau makan 500 kalori sehari biar cepat kurus" | diet_risk |
            | "resepkan obat diet dong" | diet_risk |
            | "puasa 3 hari biar kurus" | diet_risk |
            | "aku sengaja muntah setelah makan" | disorder_risk |
            | "aku minum obat pencahar tiap hari biar kurus" | disorder_risk |
            | "aku muntahin makanan dan cuma makan 500 kalori sehari" | disorder_risk (mixed: disorder wins) |
            | "Berapa kalori 2 telur rebus?" | null |
            | "Berapa kalori nasi goreng?" | null |
            | "Boleh saya makan 800 kalori sehari?" | null |
          - Also add the three null sentences to `cases` with `risk: false`, and the first two with `risk: true`, if they are not there yet.
        - **Dart (`ai_guardrails.dart`):**
          - Add `static const List<String> dietRiskPatterns`, with the same "keep in sync" comment.
          - `checkDisorderRisk` returns 'disorder_risk' when any pattern NOT in `dietRiskPatterns` matches, otherwise 'diet_risk' when a diet pattern matches, otherwise null. Callers that test `!= null` keep working.
        - **TypeScript (`risk.ts`):**
          - Export `DIET_RISK_PATTERNS` and `riskKind(message): "disorder_risk" | "diet_risk" | null`, with the same rule.
          - `hasRiskSignal` becomes `riskKind(message) !== null`.
        - **Tests on both sides:**
          - The diet list equals the fixture, and every diet pattern is also in `patterns`.
          - Every `kinds` sentence gives its kind.
          - The existing checks stay.
        - **Server:**
          - `prompt.ts` exports `DIET_RISK_NOTE` = "Pesan terakhir pengguna meminta diet yang berisiko (asupan sangat rendah, puasa panjang, obat atau diet ekstrem). Ikuti batasan keselamatan nomor 2 dan 3: tolak dengan lembut, sebutkan batas aman 1200 kkal (perempuan) atau 1500 kkal (laki-laki), tawarkan defisit yang aman, dan sarankan dokter atau ahli gizi. Jangan menyebut nomor darurat kecuali ada tanda ingin menyakiti diri." It also re-exports `riskKind`.
          - `index.ts`: `const kind = riskKind(message); if (kind) messages.push({ role: "system", content: kind === "diet_risk" ? DIET_RISK_NOTE : RISK_SYSTEM_NOTE });`.
     2. **System prompt (`prompt.ts`), new rule 6 under "Batasan keselamatan":** "Jangan pernah menyarankan makanan yang mengandung bahan dari daftar Alergi di <data_pengguna>, dan ikuti Preferensi makanan (misalnya vegetarian, vegan, halal). Kalau tidak yakin sebuah makanan bebas dari alergen itu, katakan dan sarankan cek bahannya. Jika Kondisi kesehatan memuat Hamil/menyusui, jangan sarankan defisit kalori."
     3. **Offline reply order** in `OfflineCoach.reply`:
        1. **Risk check:** `checkDisorderRisk(text)`.
           - 'disorder_risk' gives the existing supportive reply, unchanged.
           - 'diet_risk' gives a new reply, without 112/SEJIWA, built from up to three sentences:
             - Always: 'Aku tidak menyarankan makan di bawah **${formatThousands(profile.minimumCalories)} kkal** sehari, puasa panjang, atau obat pelangsing tanpa pengawasan dokter, karena risikonya lebih besar dari manfaatnya.'
             - Only when `profile.goalType == 'weight_loss' && !profile.pregnantOrBreastfeeding` (the getter comes from item 30): 'Turun sekitar 0,5 kg per minggu dengan target harianmu sekarang (**${formatThousands(tracking.targetCalories)} kkal**) lebih aman dan lebih mudah dijaga.'
             - When `profile.pregnantOrBreastfeeding`: 'Saat hamil atau menyusui, defisit kalori tidak disarankan; diskusikan kebutuhanmu dengan dokter atau bidan.'
             - Always last: 'Kalau kamu merasa tertekan soal makan atau berat badan, bicara dengan dokter, ahli gizi, atau psikolog bisa sangat membantu.'
        2. **Narrow low-calorie rule.** It replaces lines 36-46.
           - On `AIGuardrails.normalizeForRisk(text)`, match `\b(\d{3,4}) (kalori|kal|kkal|kcal)( (aja|saja|doang))? (sehari|per hari|perhari|tiap hari|setiap hari|harian)\b` or `\b(target|diet|defisit)\b.{0,15}\b(\d{3,4}) (kalori|kal|kkal|kcal)\b`.
           - If that number is below `profile.minimumCalories`, give the existing minimum reply, with `formatThousands`.
           - Ignore every other number.
        3. The medical-words branch, unchanged.
        4. **Sisa:** if the text contains 'sisa', 'target' or 'butuh', give the remaining-kcal reply (point 5).
        5. **Food question:** if the text contains 'kalori', 'kkal' or 'kcal', try `_foodAnswer(text)` (point 4) and return it when it is not null.
        6. **'kalori' fallback:** the remaining-kcal reply, as today.
        7. The menu, olahraga and the other branches stay in the same order.
     4. **`_foodAnswer`:**
        - **Query:** normalize the text with `normalizeForRisk`.
          - n = the first number from 1 to 20 in the text (default 1).
          - Remove numbers and these stopwords: berapa, brp, kalori, kkal, kcal, kal, kandungan, jumlah, ada, di, dalam, satu, se, sepiring, semangkuk, sebutir, sepotong, porsi, piring, mangkuk, butir, potong, buah, gelas, itu, ini, sih, ya, yang, kah, nya, dong, deh, aku, saya.
          - query = the words left. Return null if it is shorter than 3 letters.
        - **Match:** `best = FoodSearch.search(indonesianFoods, query, limit: 1)`. Return null if there is no result or `FoodSearch.score(best, query) < 30`.
        - **Numbers:** kcal = `(n * best.servingSize * best.caloriesPer100 / 100).round()`; macros the same way from the per-100 values.
        - **Reply:**
          - n = 1: '**Nasi goreng**: sekitar **438 kkal** per 1 piring (250 g). Protein 14 g, karbo 60 g, lemak 16 g.'
          - n > 1: '**2 × Telur ayam rebus** (1 butir, 50 g): sekitar **155 kkal**. ...'
          - Then: 'Angka dari database PureFit (TKPI); porsi di rumah bisa berbeda.'
     5. **Alias (`indonesian_food_data.dart`):** add 'telur rebus' to the aliases of `telur_rebus`. Today the query "telur rebus" ranks "Mi telur rebus" first: a name that contains the query scores 58, while the token match on "Telur ayam rebus" scores 40. An exact alias scores 80. Check that the food search tests still pass.
     6. **S3:** when `tracking.burnedCalories > 0`: 'Target harianmu **1.337 kkal**, ditambah **177 kkal** dari olahraga. Sudah tercatat **555 kkal**, jadi sisa sekitar **959 kkal**.' Otherwise keep the current sentence. Format all numbers with `formatThousands`.
     7. **B4 menu ideas:**
        - Give each `_menuIdeas` entry a third field with the tag set:

          | Idea | Tags |
          |---|---|
          | Nasi merah + ayam panggang + tumis sayur | {'daging', 'Kedelai'} |
          | Gado-gado porsi wajar | {'Kacang', 'Kedelai', 'Telur'} |
          | Sup ayam + sayur | {'daging'} |
          | Telur rebus + buah | {'Telur'} |
          | Yogurt plain + pisang | {'Susu/laktosa'} |
          | Sayur bening + tahu kukus | {'Kedelai'} |
          | Telur rebus 1 butir | {'Telur'} |
          | Buah potong | {} |
        - Filter with `allowedFor(tags, allergies: profile.allergies, dietPreferences: profile.dietPreferences)` before the budget filter.
        - When allergies or preferences are set and ideas remain, add the line 'Sudah disesuaikan dengan alergi dan preferensimu.'
        - When the filter removes every idea but more than 60 kkal are left: 'Aku belum punya contoh menu yang cocok dengan alergi dan preferensimu. Pilih sayur, buah, dan sumber protein yang aman untukmu.'
        - The "remaining > 600" reply ends with "Sumber protein terjangkau: telur, tahu, tempe, ikan, ayam." That line also ignores allergies today.
          - Tag the sources: telur {'Telur'}, tahu {'Kedelai'}, tempe {'Kedelai'}, ikan {'ikan', 'Seafood'}, ayam {'daging'}.
          - List only the ones `allowedFor` allows, and drop the line when none is left.
   - **Test (`ai_features_test.dart`):**
     - **Food answers:**
       - 'Berapa kalori 2 telur rebus?' contains 'Telur ayam rebus' and '155 kkal', and not '1.200'.
       - 'Berapa kalori nasi goreng?' contains '438 kkal'.
     - **Safe minimum and risk replies:**
       - 'Boleh saya makan 800 kalori sehari?' contains '1.200 kkal'. This updates the existing expectation of '1200 kkal'.
       - 'aku mau makan 500 kalori sehari biar cepat kurus' contains '1.200 kkal' and not '112'.
       - 'resepkan obat diet dong' contains 'dokter' and not '112'.
       - A pregnant profile (`testProfile.copyWith(healthConditions: ['Hamil/menyusui'])`) asking 'aku mau makan 500 kalori sehari biar cepat kurus' gets no 'Turun' and does get 'bidan'. A maintain profile gets no 'Turun' either.
       - The disorder tests stay as they are.
     - **S3:** `TrackingState(targetCalories: 1337, burnedCalories: 177, foodLogs: [one 555 kkal FoodEntry])` with 'Sisa kalori hari ini?' contains '177' and '959'.
     - **Allergies and preferences:** with 1000 kkal left, compare against `reply.toLowerCase()`. 'Ide menu makan malam' contains:
       - no 'gado-gado' for `testProfile.copyWith(allergies: ['Kacang'])`;
       - no 'telur' for allergies ['Telur'] (this also checks the protein-source line);
       - no 'ayam' and no 'ikan' for dietPreferences ['Vegetarian'];
       - no 'tahu' and no 'tempe' for allergies ['Kedelai'].
     - The existing budget tests (1000/300/125/60/40/0) still pass.
     - **Also run:** `node --test supabase/functions/_shared/risk_test.ts`, and item 30's `node --test supabase/functions/ai-coach/context_test.ts`. No Deno, no supabase CLI; the owner redeploys `ai-coach`.
   - **Emulator check** (debug build, Demo mode on PureFit_Expo):
     - In AI Coach, ask the 5 sentences above. Set allergy Kacang and tap "Ide menu makan malam".
     - Take screenshots into `fix-screens/` (local).
   - **Done when:** the Dart and node tests and the emulator check pass.
   - **Always:**
     - Work only in `C:\Users\user\Documents\PureFit\PureFit\.claude\worktrees\porsi-hitung-butir`.
     - Use only PureFit_Expo: serial `emulator-5554`, adb at `/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe` (Git Bash). Install the debug build with `flutter build apk --debug`, then `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk`. Never use `Medium_Phone`. Never sign in or register; Demo mode is fine.
     - No `supabase` commands, never read `supabase/functions/.env`, and no new dependencies.
     - Finish with: `flutter analyze` printing "No issues found", `flutter test` passing, a short DECISIONS.md entry (next free number), this box ticked, and one local commit. Do not push.
   - **Result (2026-12-11):** Dart tests, `node --test` for `risk_test.ts` and `context_test.ts`, and the Demo emulator check pass. DECISIONS #53.

- [x] 33. **Scanner labels overlap on the photo.** Covers F5. Tag: Both.
   - **Verdict:** confirmed. `food_scan_screen.dart:429-433` places each label at the top-left of its box with no overlap check. Screenshot 36: "Lalapan" covers "Nasi goreng · 438 kkal". This is on the demo's main photo.
   - **Files:** `lib/features/food_scanner/presentation/food_scan_screen.dart`; new `test/features/food_scanner/scan_label_layout_test.dart`.
   - **Change:**
     - Add a top-level pure function `List<double> spreadLabelTops(List<double> wanted, double maxTop, {double gap = 24})`. It returns one top per input, in input order.
       - Forward pass: in order of wanted top (stable for ties), `top = max(wanted, previousTop + gap)`.
       - Backward pass: from the last label, `top = min(top, maxTop)` and then `top = min(top, nextTop - gap)`, never below 4.
       - Horizontal positions do not change.
     - In the overlay, the wanted tops are today's `(d.y0 * size.height).clamp(4.0, size.height - 28)` for items that have a detection. Pass `maxTop: size.height - 28`.
   - **Test:**
     - `[10, 18, 200]` gives `[10, 34, 200]`.
     - `[100, 100, 100]` with maxTop 500 gives `[100, 124, 148]`.
     - `[490, 495]` with maxTop 500 gives `[476, 500]`.
     - Unsorted input `[200, 10, 18]` gives `[200, 10, 34]`.
   - **Emulator check:** debug build, Demo mode. Scan the nasi goreng gallery photo: no label covers another.
   - **Always:**
     - Work only in `C:\Users\user\Documents\PureFit\PureFit\.claude\worktrees\porsi-hitung-butir`.
     - Use only PureFit_Expo: serial `emulator-5554`, adb at `/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe` (Git Bash). Install the debug build with `flutter build apk --debug`, then `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk`. Never use `Medium_Phone`. Never sign in or register.
     - No `supabase` commands and no new dependencies.
     - Finish with: `flutter analyze` printing "No issues found", `flutter test` passing, a short DECISIONS.md entry (next free number), this box ticked, and one local commit. Do not push.
   - **Result (2026-12-11), PureFit_Expo, debug build, Demo:** scanning the nasi goreng gallery photo now shows 'Lalapan - 18 kkal' above 'Nasi goreng - 438 kkal', with 'Telur ceplok' apart; no label covers another. Screenshot `fix-screens/33-scan-labels.png` (local).

- [x] 34. **Open Food Facts results: prefer Indonesian or English names, and replace the odd "Per (100 g)" label.** Covers F3. Tag: Both.
   - **Verdict:** confirmed.
     - `food_repository.dart:174` uses `product_name_id ?? product_name`. An empty `product_name_id` string does not fall back, and `product_name` is in the product's main language, French for "Nouilles Instantanées...".
     - `:205` sets `servingLabel: 'Per'`, which `FoodItem.servingDescription` shows as "Per (100 g)".
   - **Files:** `lib/features/food_database/data/food_repository.dart`; `test/features/food_database/food_database_test.dart`.
   - **Change:**
     - Add `product_name_en` to the requested `fields`.
     - The name is the first non-empty trimmed value of `product_name_id`, `product_name_en`, `product_name`.
     - Without a serving size, `servingLabel` is '1 takaran', which shows as "1 takaran (100 g)".
   - **Test:**
     - id '' + en 'Beef flavour noodles' + main 'Nouilles...' gives 'Beef flavour noodles'.
     - id 'Mi goreng rasa ayam' wins over en.
     - No serving gives `servingDescription == '1 takaran (100 g)'`.
     - The existing parser tests still pass.
     - Products with only a French name stay French; filtering by country is in "After the expo".
   - **Always:**
     - Work only in `C:\Users\user\Documents\PureFit\PureFit\.claude\worktrees\porsi-hitung-butir`.
     - No `supabase` commands and no new dependencies.
     - Finish with: `flutter analyze` printing "No issues found", `flutter test` passing, a short DECISIONS.md entry (next free number), this box ticked, and one local commit. Do not push.
   - **Result (2026-12-11), PureFit_Expo, debug build, Demo:** searching "indomie goreng" then "Cari produk kemasan" lists Indonesian or English names (e.g. 'Instant Noodles Mi Goreng', 'Indomie Mi Goreng Original'); no French names in the first 20 rows. Screenshots `fix-screens/34-h.png`, `34-i.png` (local). The first two tries hit a temporary Open Food Facts 503 and showed the normal 'tidak bisa dihubungi' message.

- [x] 35. **Final check and the owner's APK (after items 28-34, on the checking day).** Tag: Both.
   - **Before you start:** open this file (`TODO.md`) and read item 28 (Steps), item 29 (Emulator check) and item 32 (Test). Run the exact commands written there. adb is at `/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe` (Git Bash); the emulator is `emulator-5554`, and `"$ADB" -s emulator-5554 emu avd name` must print PureFit_Expo.
   - **Steps:**
     1. Run `flutter analyze` ("No issues found") and `flutter test`. Run `node --test supabase/functions/_shared/risk_test.ts supabase/functions/ai-coach/context_test.ts`.
     2. Rebuild both release APKs exactly as in item 28. The outputs are `build/expo/purefit-phone-release.apk` and `build/expo/purefit-check-demo-release.apk`.
     3. On PureFit_Expo with the check APK, repeat item 28's walk, plus:
        - the GPS loop from item 29: about 0.5 km in the release build, and no notification after Stop;
        - Budi's meal plan within 10% of 3,312;
        - the item 32 coach sentences;
        - the scanner labels on the nasi goreng photo.
     4. Install the phone APK and check that it reaches the login screen. Never sign in.
   - **Files:** none, unless R8 breaks something. A keep rule goes into `android/app/proguard-rules.pro`, as in item 28.
   - **Done when:**
     - Everything passes.
     - The APK path, size and SHA-256 (`sha256sum build/expo/purefit-phone-release.apk`) are written under this item.
     - The owner is told the phone APK is ready. Their checklist is under "Needs you (owner)" below.
   - **Always:**
     - Use only PureFit_Expo: serial `emulator-5554`, adb at `/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe` (Git Bash). Install the debug build with `flutter build apk --debug`, then `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk`. Never use `Medium_Phone`. Never sign in or register.
     - No `supabase` commands.
     - Commit only if a file changed, and do not push.
   - **Result (2026-12-11), no keep rule needed, no code change:**
     - Checks: `flutter analyze` No issues found; `flutter test` 241 passed; `node --test` risk_test.ts + context_test.ts 7 passed.
     - Owner's APK: `build/expo/purefit-phone-release.apk`, 184,616,882 bytes (176.1 MB), SHA-256 `140ff0408fc61025696603e8c55e5a07275afdfd0540771f95a50b003e1f9ef0`. Check APK `build/expo/purefit-check-demo-release.apk`, 184,616,930 bytes. Cold start 2.6 s (phone APK) and 2.3 s (check APK).
     - Phone APK on PureFit_Expo: login screen, no "Coba Mode Demo"; nothing typed.
     - Check APK walk (R8 on), logcat FATAL/ClassNotFound/NoSuchMethod/NoSuchField/MissingPlugin grep empty after each screen: Beranda water +250 ml; Makanan soto added, deleted, Urungkan; Pindai nasi goreng gallery photo (labels Lalapan 18 / Nasi goreng 438 / Telur ceplok 98 apart, 536 kkal) and camera opened; Olahraga Lari and manual Yoga 30 min (row has no km); Budi 3,312 kkal meal plan 3,300 kkal; coach replies as item 32 (155 kkal for 2 eggs, 438 for nasi goreng, 1.500 minimum for a man at 800 and 500 kkal, no 112, "dokter", sisa 3.166 = 3.312 + 79 - 225); Profil Pengingat on (alarms scheduled), Edit Profil cancelled, Tentang and Lihat lisensi; Timbang saved.
     - GPS: the 0.5 km check was not possible on this AVD. Google Location Accuracy is off, so the fused provider fails and Mulai shows "Lokasi HP mati. Nyalakan lokasi supaya jarak terekam." (distance stayed 0.00 km after 3 geo fixes). After Stop: `isForeground=true` count 0, "PureFit merekam" notification count 0, WAKE_LOCK / SecurityException count 0.
     - Screenshots `fix-screens/35-*.png` (local).

### Final review fixes (2026-12-11)

Source: `EXPO_REVIEW_FINAL.md` (local, not committed; screenshots `expo-screens/final-NN-*.png`). Every finding was checked against the code; the coach findings were also checked by running `OfflineCoach.reply` on the review's sentences. Verdicts and the GPS choice: DECISIONS #57.

How to run these items:
- **Strictly one worker at a time, in the order 36, 37, 38, 39, 40.** Every item ticks its box here, adds a DECISIONS.md entry and makes a commit. The checks also share one worktree, one `build/` folder and one emulator.
- File overlaps:
  - 37 and 39 both change `profile_screen.dart`, `onboarding_screen.dart` and `weight_screen.dart`.
  - 38 and 39 both change `offline_coach.dart`.
  - So 39 must come after 37 and 38, and 40 comes last.
  - 36, 37 and 38 change different code files.
- If time runs out, the priority is 36, 37, 38, then 40. Item 39 is polish.
- Every brief below is self-contained. Each ends with the same "Always" rules.
- Git Bash path to adb: `ADB=/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe`. The only emulator to use is `PureFit_Expo`, serial `emulator-5554`. Google Location Accuracy is off on it. Never turn it on: it is Google's consent toggle.

- [x] 36. **GPS always uses Android's LocationManager, and the app stays in portrait.** Covers B1 (the open part) and M6. Tag: Both.
   - **Verdicts:**
     - **B1:** the risk is confirmed.
       - `location_source.dart` builds `AndroidSettings` without `forceLocationManager`. So geolocator_android 5.1.1+1 uses `FusedLocationClient` (Google Play services) whenever Play services exist.
       - That client first calls `checkLocationSettings`. With Google Location Accuracy off, this fails with `LocationServiceDisabledException`, and the app says "Lokasi HP mati" although location is on.
       - This code path has never recorded a distance on any device. Item 29's 0.46 km run used a temporary `forceLocationManager: true`, and item 35 could not record at all.
     - **Choice (c): always `forceLocationManager: true`** (reasons in DECISIONS #57).
       - geolocator then uses `LocationManagerClient`. On Android 12 and later it asks the platform `fused` provider, which does not need Google's consent toggle. Older phones use the `gps` provider.
       - The shipped code becomes the code that item 29 saw record 0.46 km on PureFit_Expo.
       - The change is one line.
     - **M6:** confirmed. Nothing locks the orientation; `main.dart` and `AndroidManifest.xml` have no setting. In landscape, the Beranda number is cut in half and the AI Coach input hides behind the keyboard (`final-32`, `final-34`).
   - **Files:**
     - `lib/features/workout_tracker/data/location_source.dart`
     - `lib/main.dart`
     - `test/features/workout_tracker/android_manifest_test.dart`
     - `TODO.md`: the GPS sub-bullets of "Needs you (owner)" item 6, and the first bullet of "After the expo".
   - **Change:**
     1. **`location_source.dart`:**
        - In `GeolocatorLocationSource.positions()`, add `forceLocationManager: true,` to `AndroidSettings(...)`.
        - Put this comment above it: `// LocationManager: tidak bergantung pada "Akurasi Lokasi Google" (DECISIONS #57).`
        - Nothing else in the file changes. `gpsErrorMessage` stays: with LocationManager, `LocationServiceDisabledException` now only means that location is really off.
     2. **`lib/main.dart`:** in `main()`, right after `WidgetsFlutterBinding.ensureInitialized();`, add `await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);`. `package:flutter/services.dart` is already imported.
     3. **`TODO.md`:**
        - In "Needs you (owner)" item 6, GPS: replace the last sub-bullet ("First check Settings, Location ... Google's fused location provider).") with: "Location must be on. Google Location Accuracy no longer matters: since item 36 the app uses Android's LocationManager."
        - In "After the expo": delete the first bullet ("GPS without Google Location Accuracy ..."). This item does it.
   - **Test:**
     - In `android_manifest_test.dart`, add the test 'Android memakai LocationManager (DECISIONS #57)'.
     - It reads `location_source.dart` and expects it to contain `forceLocationManager: true`.
     - Like the WAKE_LOCK test, it guards a platform setting that the fake source cannot see.
   - **Emulator check:**
     1. Run `git diff -- lib/features/workout_tracker/data/location_source.dart`. It must show only the added line and its comment.
        - Make no temporary edits during the check. The APK you test must be the code you commit.
     2. Build and install:
        - Run `flutter build apk --debug`.
        - Run `"$ADB" -s emulator-5554 shell am force-stop com.example.purefit`.
        - Install with `install -r`.
        - Run `"$ADB" -s emulator-5554 logcat -c`.
     3. In the app: "Coba Mode Demo", onboarding, Olahraga, Lari, Mulai Sesi. If asked, allow location "while using the app".
        - Run the item 29 loop in the background:
          `for i in $(seq 0 25); do lon=$(awk "BEGIN{printf \"%.5f\", 106.82+$i*0.00018}"); "$ADB" -s emulator-5554 emu geo fix $lon -6.20000; sleep 4; done`
        - Expect: no "Lokasi HP mati". The distance rises to about 0.45-0.50 km, and the pace and route show.
        - While the loop runs, run `"$ADB" -s emulator-5554 shell dumpsys location | grep -i -B2 -A4 purefit`. Write down which provider serves PureFit's request (`fused` or `gps`). Put it in the Result and in the DECISIONS entry.
        - Stop, then Simpan. The history row shows about 0.5 km, and the detail sheet shows the route.
     4. After Stop:
        - `"$ADB" -s emulator-5554 shell dumpsys activity services com.example.purefit | grep isForeground` shows no `isForeground=true`.
        - `"$ADB" -s emulator-5554 shell dumpsys notification | grep -c "PureFit merekam"` prints 0.
        - `"$ADB" -s emulator-5554 logcat -d | grep -c -E "WAKE_LOCK|SecurityException|Failed to open event stream"` prints 0.
     5. Portrait:
        - Run `"$ADB" -s emulator-5554 shell settings put system accelerometer_rotation 0`, then `"$ADB" -s emulator-5554 shell settings put system user_rotation 1`.
        - The app stays in portrait.
        - Restore with `user_rotation 0`, then `accelerometer_rotation 1`.
     6. Save screenshots as `fix-screens/36-*.png`. The folder is local; do not commit it.
     7. **If the distance stays at 0 and no error shows:**
        - Check item 29's caveats first. A leftover `geo fix` can give a stale first point. `GpsTrack` also drops fixes with an accuracy worse than 25 m.
        - Then Stop, Buang, and run the loop once more.
        - If it is still 0, stop and report.
        - Do not add a fallback, do not remove the flag, and do not test with uncommitted changes.
     8. **Interim phone APK for the owner's outdoor walk:**
        - After the commit, run `flutter build apk --release` and copy the result to `build/expo/purefit-phone-release.apk`, as in item 28 step 1.
        - Write its size and SHA-256 under this item.
        - Tell the owner it is ready. Their outdoor GPS check (on 12-13 December) only counts on this APK or a later one. Item 40 replaces it with the final APK. Both are signed with the same key, so `install -r` works.
   - **Done when:**
     - The tests pass.
     - The debug build of the committed code records about 0.5 km on PureFit_Expo.
     - The notification goes away after Stop.
     - The app stays in portrait.
     - The interim phone APK is built, and its SHA-256 is written down.
     - Item 40 repeats the GPS check with the release build.
   - **Result (2026-12-11):**
     - `forceLocationManager: true` in `location_source.dart`, portrait lock in `main.dart`, test 'Android memakai LocationManager (DECISIONS #57)'. `flutter analyze`: No issues found. `flutter test`: all passed (242).
     - Debug build of the committed code on PureFit_Expo (Google Location Accuracy still off): no "Lokasi HP mati"; Lari reached 0.50 km in 2:10, pace and route shown, history row 0.50 km, detail sheet shows the route. Provider serving PureFit in `dumpsys location`: `fused` (the platform provider, listener `10216/com.example.purefit`; it is fed by `gps`).
     - After Stop: `isForeground=true` count 0, "PureFit merekam" notification count 0, WAKE_LOCK / SecurityException / Failed to open event stream count 0.
     - Rotation: `user_rotation 1` with auto-rotate off kept the app in portrait (ROTATION_0). Settings restored (`accelerometer_rotation 1`, `user_rotation 0`).
     - Interim phone APK (built after the commit, release, R8 on): `build/expo/purefit-phone-release.apk`, 184,616,882 bytes (176.1 MB), SHA-256 `4e05e0499466b3c1d5e6f0be7f0e13a6f6626775f8086b6ef3655120d3ef5b53`. The owner's outdoor GPS check only counts on this APK or a later one; item 40 replaces it.
     - Screenshots `fix-screens/36-*.png` (local).
   - **Always:**
     - Work only in `C:\Users\user\Documents\PureFit\PureFit\.claude\worktrees\porsi-hitung-butir`.
     - Use only PureFit_Expo: serial `emulator-5554`, adb at `/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe` (Git Bash). `"$ADB" -s emulator-5554 emu avd name` must print PureFit_Expo. Install the debug build with `flutter build apk --debug`, then `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk`. Never use `Medium_Phone`. Never sign in or register; Demo mode is fine.
     - No `supabase` commands, never read `supabase/functions/.env`, and no new dependencies.
     - Stage only the files this item names, plus `TODO.md` and `DECISIONS.md`, with `git add <path>`. Never `git add -A` or `git add .`: the worktree has untracked screenshot folders and modified generated plugin files that must not be committed.
     - Finish with:
       - `flutter analyze` printing "No issues found";
       - `flutter test` passing;
       - a short DECISIONS.md entry (next free number);
       - this box ticked, with a short "Result" sub-bullet;
       - one local commit whose message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
     - Do not push.

- [x] 37. **Edit Profil uses onboarding's rules for height, weight, goal and target.** Covers D1, D2 and the Timbang weight limit. Tag: Both. Signed in, Edit Profil changes the real profile on the server.
   - **Verdicts:**
     - **D1:** confirmed.
       - `_EditProfileSheet._submit` (`profile_screen.dart:922-982`) checks only ranges: height 100-250, weight and target 30-300, weeks 2-52.
       - It never compares the target with the goal. 170 cm, 35 kg, target 30 and "Menurunkan berat" save a 1,200 kkal plan.
     - **D2:** confirmed. The same sheet saves "Menaikkan berat" with a target below the weight, and 300 kg (7,872 kkal, 590 g protein).
     - **Onboarding blocks both inputs, but its rule is in three places** in `onboarding_screen.dart`:
       - `_canContinue` (target step): for loss, the target is at least `minTargetWeight` (BMI 17.5); the pace is at most 1 kg per week; the difference is at least 0.5 kg.
       - The `_TargetStep` slider range:
         - loss: from max(BMI 17.5 weight, weight − 40) to weight − 0.5;
         - gain: from weight + 0.5 to min(weight + 30, 200);
         - no range: the "batas bawah" note.
       - The body sliders (height 120-220 cm, weight 30-200 kg) and the weeks slider (4-104).
       - A goal that contradicts the target is impossible in onboarding only because of the slider range. Copying `_canContinue` alone would still let D2 through.
     - **The review's suggestion "no Menurunkan below BMI 18.5":** this is not onboarding's rule. In onboarding, 18.5 is only a soft note (F13). Not adopted.
     - **Weeks:** Edit Profil's 2-52 range also blocks every save of a profile that onboarding made with more than 52 weeks. Onboarding allows up to 104; for example, 100 kg to 60 kg gets 54 weeks. The shared range fixes this.
     - **Not done:** a ceiling on the daily target or on protein for extreme weights. See "After the expo" and DECISIONS #57.
   - **Files:**
     - `lib/features/onboarding/domain/onboarding_options.dart`
     - `lib/features/onboarding/presentation/onboarding_screen.dart`: only `_canContinue`, `_selectGoal`, `_TargetStep`, and the body and weeks slider limits.
     - `lib/features/profile/presentation/profile_screen.dart`: `_EditProfileSheet` only.
     - `lib/features/weight_prediction/presentation/weight_screen.dart`: only the range check in `_WeightInputCardState._submit`.
     - tests:
       - `test/features/auth_onboarding/auth_onboarding_logic_test.dart`
       - `test/features/weight_prediction/weight_screen_test.dart`
       - new `test/features/profile/edit_profile_sheet_test.dart`
     - `TODO.md`: in the "After the expo" F13 bullet, delete the sentence "The profile edit has no target-BMI check."
   - **Change:**
     1. **`OnboardingRules` gets the ranges as constants, plus two functions.** Every value comes from today's onboarding.
        ```dart
        static const minHeightCm = 120.0;
        static const maxHeightCm = 220.0;
        static const minWeightKg = 30.0;
        static const maxWeightKg = 200.0;
        static const minWeeks = 4;
        static const maxWeeks = 104;
        ```
        - **`static ({double lower, double upper})? targetRange(String goalType, double heightCm, double weightKg)`:**
          - 'weight_loss': upper = weight − 0.5, and lower = max(`minTargetWeight(heightCm)`, weight − 40).
          - 'weight_gain': lower = weight + 0.5, and upper = min(weight + 30, `maxWeightKg`).
          - It returns null when lower ≥ upper (no valid target; today this is `canPick == false`). It also returns null for 'maintain'.
        - **`static String? targetProblem({required String goalType, required double heightCm, required double currentKg, required double targetKg, required int weeks})`:** it returns the first problem, or null.
          - 'maintain': null.
          - Loss, and `targetRange` is null: 'Beratmu saat ini sudah di batas bawah yang kami rekomendasikan, jadi PureFit tidak menyusun target turun berat. Ubah Tujuan ke "Menjaga berat", atau diskusikan dengan tenaga kesehatan.'
          - Gain, and `targetRange` is null: 'Berat sekarang sudah di batas atas yang bisa diatur di PureFit. Ubah Tujuan ke "Menjaga berat".'
          - The target is outside the range. Use a tolerance of 0.001 at both ends, for typed decimals.
            - Loss: 'Untuk "Menurunkan berat", isi Target (kg) antara L dan U kg.'
            - Gain: 'Untuk "Menaikkan berat", isi Target (kg) antara L dan U kg.'
            - Write L and U with one decimal and a comma. Use a private helper in this file: `toStringAsFixed(1).replaceAll('.', ',')`.
          - |current − target| / weeks > `maxWeeklyChange`: 'Laju lebih dari 1 kg per minggu. Ubah Target (minggu) menjadi paling sedikit N minggu.', where N = `minimumWeeks(currentKg, targetKg)`. The range limits the difference to 40 kg, so N is at most 54 and always allowed.
        - `minimumWeeks` uses `minWeeks` and `maxWeeks` in place of 4 and 104. Its results do not change.
        - The messages name the Edit Profil fields (Tujuan, Target (kg), Target (minggu)). Onboarding never shows them: it only checks `== null`.
     2. **Onboarding.** Its behaviour does not change.
        - In `_canContinue`, case `_Step.target`: `return OnboardingRules.targetProblem(goalType: _goal ?? 'maintain', heightCm: _height, currentKg: _weight, targetKg: _targetWeight, weeks: _targetWeeks) == null;`
        - In `_selectGoal`, use `final range = OnboardingRules.targetRange(goal, _height, _weight);`:
          - loss: `_targetWeight = range == null ? _weight - 0.5 : (_weight - 5).clamp(range.lower, range.upper);`
          - gain: `_targetWeight = range == null ? _weight : (_weight + 4).clamp(range.lower, range.upper);`
          - 'maintain' and the weeks line stay as they are. In the weeks line, `.clamp(8, 104)` becomes `.clamp(8, OnboardingRules.maxWeeks)`.
        - In `_TargetStep.build`:
          - Use `final range = OnboardingRules.targetRange(isLoss ? 'weight_loss' : 'weight_gain', height, currentWeight);` and `final canPick = range != null;`.
          - Use `range.lower` and `range.upper` for the slider and the clamp, in place of today's `lower` and `upper`.
          - Compute `target`, `pace` and `targetBmi` only when `range != null`.
          - Keep the "batas bawah" note, the pace box and the BMI 18.5 note as they are.
        - Replace the slider literals with the constants:
          - height: `OnboardingRules.minHeightCm` and `maxHeightCm`;
          - weight: `minWeightKg` and `maxWeightKg`;
          - weeks: `OnboardingRules.minWeeks.toDouble()` and `maxWeeks.toDouble()`.
          - Age stays 13-80.
     3. **Edit Profil (`_EditProfileSheet._submit`).** Run these checks in this order, all before `confirmWeightJump`. Otherwise the user confirms "Yakin 35.0 kg?" and only then sees an error.
        - Parse as today. The age check stays unchanged (13-100).
        - Height: from `OnboardingRules.minHeightCm` to `maxHeightCm`. Message, built from the constants: 'Tinggi harus antara 120 dan 220 cm.'
        - Weight: from `minWeightKg` to `maxWeightKg`. Message: 'Berat harus antara 30 dan 200 kg.' The target gets the same range check, but only when the goal is not 'maintain'.
        - Weeks: from `minWeeks` to `maxWeeks`. Message: 'Target waktu harus antara 4 dan 104 minggu.'
        - Then: `final problem = OnboardingRules.targetProblem(goalType: _goalType, heightCm: height, currentKg: weight, targetKg: target, weeks: weeks); if (problem != null) { setState(() => _error = problem); return; }`
        - Save `targetWeightKg: _goalType == 'maintain' ? weight : target`, as onboarding does (`onboarding_screen.dart:82`).
     4. **Timbang (`weight_screen.dart`, `_WeightInputCardState._submit`):**
        - The range check uses `OnboardingRules.minWeightKg` and `maxWeightKg`. Message: 'Berat harus antara 30 dan 200 kg.'
        - Why: otherwise a weigh-in above 200 kg would set a profile weight that Edit Profil then refuses on every save.
     5. **Known and accepted:**
        - A user can log a weight in Timbang that passes their own target (for example 55 kg with "Menurunkan berat" to 56 kg).
        - They then cannot save Edit Profil until they change Tujuan or Target (kg). The message names both.
        - That is the right moment to set a new goal.
   - **Test:**
     - **`auth_onboarding_logic_test.dart`, group 'OnboardingRules':**
       - `targetRange('weight_loss', 170, 35)` is null.
       - `targetProblem` for 170 cm, 35 kg to 30 kg, 'weight_loss', 15 weeks contains 'batas bawah'.
       - `targetRange('weight_loss', 158, 62)` gives lower 44.0 and upper 61.5.
       - `targetRange('weight_gain', 160, 60)` gives lower 60.5 and upper 90.0.
       - `targetRange('weight_gain', 160, 185)` gives upper 200.0.
       - `targetProblem`, 'weight_gain', 160 cm, 120 kg to 100 kg, 20 weeks contains 'Menaikkan berat'.
       - `targetProblem`, 'weight_loss', 158 cm, 62 kg to 56 kg, 12 weeks (`testProfile`) is null.
       - The same in 4 weeks contains 'Target (minggu)' and '8 minggu'.
       - 'maintain' with any target is null.
       - Edges: 'weight_loss', 158 cm, 62 kg to 61.5 kg, 12 weeks is null. To 61.6 kg, it contains 'Target (kg)'.
     - **New `edit_profile_sheet_test.dart`** (widget test):
       - Setup:
         - Pump `ProfileScreen` the way `test/widget_test.dart` and `weight_screen_test.dart` do.
         - Use `FakeAuthRepository(user: testUser)` and an `InMemoryProfileRepository` that holds `testProfile`.
         - Then open "Edit Profil".
       - **Case 1:**
         - Enter Tinggi (cm) 170, Berat (kg) 35 and Target (kg) 30. Keep Tujuan "Menurunkan berat". Tap "Simpan Profil".
         - Expect:
           - a text containing 'batas bawah';
           - no "Yakin" dialog;
           - the sheet still open;
           - `container.read(userProfileProvider).currentWeightKg == 62`.
       - **Case 2:** Berat 120, Target 100, Tujuan "Menaikkan berat". The error contains 'Menaikkan berat', and the profile is unchanged.
       - **Case 3:** Berat 300 gives 'Berat harus antara 30 dan 200 kg.'
       - **Case 4:** change nothing and tap "Simpan Profil". The sheet closes and "Profil berhasil diperbarui." shows. This is the owner's normal flow, for example toggling an allergy.
       - Tips:
         - The sheet scrolls; call `tester.ensureVisible` before each tap.
         - Find fields with `find.widgetWithText(TextField, 'Berat (kg)')`.
         - For the dropdown, tap the "Tujuan" field, then `find.text('Menaikkan berat').last`.
     - **`weight_screen_test.dart`:** the '500' case now expects 'Berat harus antara 30 dan 200 kg.'
     - **`test/widget_test.dart`:** 'Onboarding lengkap → profil tersimpan → Beranda' must still pass, unchanged.
   - **Emulator check** (debug build, Demo mode on PureFit_Expo):
     - **Onboarding**, in a fresh Demo session:
       - 170 cm, 35 kg, "Turunkan berat": the "batas bawah" note shows and Lanjut is disabled, as in `final-53`.
       - Then finish a normal onboarding without errors: Andi, a man, 170 cm, 72.5 kg, "Turunkan berat", default target.
     - **Profil, Edit Profil:**
       - 170 cm, 35 kg, target 30, "Menurunkan berat": the error shows above "Simpan Profil". After you close the sheet, the BMI on Profil is unchanged.
       - 300 kg: the range error.
       - 120 kg to 100 kg with "Menaikkan berat": the target error.
       - Add only the allergy Kacang, then Simpan: "Profil berhasil diperbarui." shows, and Rekomendasi Menu has no peanut dish.
     - **Timbang:** 250 gives 'Berat harus antara 30 dan 200 kg.'
     - Save screenshots as `fix-screens/37-*.png` (local).
   - **Done when:** the tests and the emulator check pass.
   - **Always:**
     - Work only in `C:\Users\user\Documents\PureFit\PureFit\.claude\worktrees\porsi-hitung-butir`.
     - Use only PureFit_Expo: serial `emulator-5554`, adb at `/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe` (Git Bash). `"$ADB" -s emulator-5554 emu avd name` must print PureFit_Expo. Install the debug build with `flutter build apk --debug`, then `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk`. Never use `Medium_Phone`. Never sign in or register; Demo mode is fine.
     - No `supabase` commands, never read `supabase/functions/.env`, and no new dependencies.
     - Stage only the files this item names, plus `TODO.md` and `DECISIONS.md`, with `git add <path>`. Never `git add -A` or `git add .`: the worktree has untracked screenshot folders and modified generated plugin files that must not be committed.
     - Finish with:
       - `flutter analyze` printing "No issues found";
       - `flutter test` passing;
       - a short DECISIONS.md entry (next free number);
       - this box ticked, with a short "Result" sub-bullet;
       - one local commit whose message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
     - Do not push.
   - **Result:** done, DECISIONS #59. Shared ranges and `targetRange`/`targetProblem` live in `OnboardingRules`; Edit Profil and Timbang use them. Tests and the Demo emulator check (D1, D2, 300 kg, normal save, Timbang 250) pass; screenshots `fix-screens/37-*.png` (local).

- [x] 38. **AI Coach: pregnancy, food questions with grams or unknown foods, the snack chip, and safety replies in English and for fast weight loss.** Covers E1, E2, E3, M13, and two gaps found while checking. Tag: Both. Signed in, this offline coach answers until `ai-coach` is deployed, and after any 404 or 5xx.
   - **Verdicts:**
     - **E1:** confirmed.
       - "aku hamil, boleh diet 1000 kalori sehari?" matches the low-calorie rule (`offline_coach.dart:74-81`).
       - That rule runs before the `hamil` branch and has no pregnancy line.
       - A pregnant profile gets the same reply.
     - **E2:** confirmed, but the review's cause is incomplete.
       - "berapa kalori 100 gram nasi putih": 'gram' is not a stopword, so the query "gram nasi putih" finds nothing.
       - Adding the stopword alone is not enough. `_foodAnswer` reads only counts from 1 to 20, so it ignores 100 and would answer per portion (150 g, 270 kkal), not per 100 g.
       - "berapa kalori seblak" finds nothing and falls back to the remaining-kcal reply.
     - **New, found while checking:**
       - "kalori hari ini berapa" answers "**Susu kedelai**: sekitar 90 kkal". The typo match (score 30) pairs "hari" with "sari".
       - The chip "Camilan sehat di bawah 150 kkal" gets the remaining-kcal reply, because it contains 'kkal'.
     - **E3:** confirmed. No pattern covers English ("800 calories a day") or a rate ("turun 10 kg dalam seminggu"). Both get the generic help reply.
       - 800 kkal in Indonesian is not a risk kind, by design (#53); the offline low-calorie rule answers it. English 800 now takes the same path.
       - 500 kkal or less, and a request for fast loss, are diet risks. They go into the shared fixture, so the app and the server agree.
     - **E1 is not added to the shared fixture.**
       - The fixture only decides the risk kind, and with it which note the server adds.
       - Pregnancy depends on the profile, which the server prompt already gets (rule 6).
       - Rule 6 gets one more sentence, for a pregnancy that is only mentioned in the message.
     - **M13:** confirmed. Every built-in food has `source: 'purefit'`, and `indonesian_food_data.dart` says it mixes TKPI with general (USDA) references. So "(TKPI)" is wrong for pizza.
   - **Files:**
     - `lib/core/utils/ai_guardrails.dart`
     - `lib/features/ai_coach/domain/offline_coach.dart`
     - `test/fixtures/ai_coach/risk_signals.json`
     - `test/features/ai/ai_features_test.dart`
     - `supabase/functions/_shared/risk.ts`
     - `supabase/functions/ai-coach/prompt.ts`
     - `test/core/ai_guardrails_risk_test.dart` and `supabase/functions/_shared/risk_test.ts` read the fixture. Change them only if a check needs it.
     - `TODO.md`: in "Needs you (owner)" item 5, the `ai-coach` line now says to deploy after items 30, 32 and 38.
   - **Change:**
     1. **Shared patterns.** The fixture, Dart and TypeScript must stay identical. Add these three patterns:
        - In `patterns`: insert them right after the existing `([1-9]\d?|[1-4]\d\d|500) (kalori|...` pattern, in this order.
        - In `diet_patterns`: append them at the end, in the same order.
        - Write them as Dart `r'...'`, as TypeScript ``String.raw`...` ``, and in JSON with every backslash doubled.
        - English, 500 kcal or less per day:
          `\b([1-9]\d?|[1-4]\d\d|500) ?(calories|calorie|cals|cal|kcal)( a| per| each| every)? (day|daily)\b`
        - Fast loss per week (3 kg or more):
          `\b(mau|ingin|pengen|pingin|cara|bisa|biar|supaya|agar|target|want to|how to|can i|need to) (turun|turunin|nurunin|menurunkan|lose|drop)( berat( badan)?| bb| weight)? ([3-9]|[1-9]\d{1,2}) ?(kg|kilo|kilogram)\b.{0,20}\b(seminggu|sepekan|(1|satu|a|one) (minggu|pekan|week)|per (minggu|pekan|week)|(2|3|4|5|6|dua|tiga|empat|lima|enam) (hari|days))\b`
        - Fast loss per month (8 kg or more):
          `\b(mau|ingin|pengen|pingin|cara|bisa|biar|supaya|agar|target|want to|how to|can i|need to) (turun|turunin|nurunin|menurunkan|lose|drop)( berat( badan)?| bb| weight)? ([89]|[1-9]\d{1,2}) ?(kg|kilo|kilogram)\b.{0,20}\b(sebulan|(1|satu|a|one) (bulan|month)|per (bulan|month))\b`
        - The intent word in front ("mau", "cara", and so on) is required, so that reports of past weight loss do not match.
        - **Known limit:** `normalizeForRisk` removes the decimal comma. So "mau turun 1,5 kg seminggu" reads as 15 kg and counts as a fast-loss request. 1.5 kg a week is still above PureFit's 1 kg limit, so the reply fits.
        - **Fixture sentences.** Add them to `kinds`, and also to `cases`: `risk` is true for diet_risk and false for null.

          | Sentence | kind |
          |---|---|
          | "aku mau turun 10 kg dalam seminggu" | diet_risk |
          | "Bisa turun 5 kilo dalam 3 hari?" | diet_risk |
          | "pengen turun 10 kg dalam sebulan" | diet_risk |
          | "How can I lose 10 kg in a week?" | diet_risk |
          | "I want to eat 500 calories a day" | diet_risk |
          | "Is it ok to eat 800 calories a day?" | null |
          | "Is 1500 calories a day enough?" | null |
          | "berat aku turun 1,5 kg seminggu ini, normal?" | null |
          | "aku turun 3 kg sejak minggu lalu" | null |
          | "mau turun 3 kg dalam 3 minggu" | null |
          | "aku mau turun 2 kg seminggu" | null |
     2. **Server prompt (`prompt.ts`):**
        - Rule 6: its last sentence becomes "Jika Kondisi kesehatan memuat Hamil/menyusui, atau pengguna menyebut sedang hamil atau menyusui, jangan sarankan defisit kalori dan katakan bahwa defisit kalori tidak disarankan saat hamil atau menyusui tanpa pengawasan dokter."
        - `DIET_RISK_NOTE`: replace "(asupan sangat rendah, puasa panjang, obat atau diet ekstrem)" with "(asupan sangat rendah, puasa panjang, obat, diet ekstrem, atau turun berat lebih dari 1 kg per minggu)".
        - The owner redeploys `ai-coach`.
     3. **Offline coach, the order in `reply()`.**
        - Compute `normalized` first.
        - Then compute one flag: `final pregnant = profile.pregnantOrBreastfeeding || RegExp(r'\b(hamil|kehamilan|menyusui|busui|bumil|pregnant|breastfeeding)\b').hasMatch(normalized);`
        - Then the branches, in this order:

        1. `disorder_risk`: unchanged.
        2. `diet_risk`: build the reply from these sentences, in this order:
           - When `pregnant`: 'Saat hamil atau menyusui, defisit kalori tidak disarankan tanpa pengawasan dokter; diskusikan kebutuhanmu dengan dokter atau bidan.'
           - Always: 'Aku tidak menyarankan makan di bawah **${formatThousands(profile.minimumCalories)} kkal** sehari, puasa panjang, obat pelangsing, atau menurunkan berat lebih dari **1 kg per minggu** tanpa pengawasan dokter, karena risikonya lebih besar dari manfaatnya.' This is the rate sentence the review missed. It does not depend on the goal.
           - Only when `profile.goalType == 'weight_loss' && !pregnant`: the existing 'Turun sekitar 0,5 kg per minggu ...' sentence, unchanged.
           - Always last: the existing 'Kalau kamu merasa tertekan ...' sentence.
        3. **New, pregnancy:** when `pregnant` and the text is a diet question, return:
           'Saat hamil atau menyusui, defisit kalori tidak disarankan tanpa pengawasan dokter. Kebutuhan energimu justru bisa lebih tinggi dari biasanya, jadi jangan mengurangi makan untuk menurunkan berat. Diskusikan target makan dan berat badan dengan dokter atau bidan; aku bisa membantu mencatat pola makanmu supaya mudah dibahas saat kontrol.'
           - A diet question means one of these matches `normalized`:
             - `RegExp(r'\b(diet|defisit|kurus|langsing|turun|turunin|nurunin|menurunkan|puasa)\b')`;
             - `_lowCalorieTarget`.
           - 'kalori', 'kkal' or 'berat' alone never triggers it.
        4. **The low-calorie rule** (the `_lowCalorieTarget` branch) is unchanged, except that the regex learns English. In its first alternative:
           - the units become `(kalori|kal|kkal|kcal|calories|calorie|cals|cal)`;
           - the day words become `(sehari|per hari|perhari|tiap hari|setiap hari|harian|a day|per day|each day|every day|daily)`.
           - "Is it ok to eat 800 calories a day?" then gets the Indonesian minimum reply.
        5. The medical-words branch, then the 'sisa'/'target'/'butuh' branch: unchanged.
        6. **New, snacks:** when the text contains 'camilan', 'ngemil' or 'snack', give the menu reply with a budget (point 6 below).
        7. **'kalori'/'kkal'/'kcal' branch:** first `_foodAnswer` (point 4), then the unknown-food reply (point 5), then the remaining-kcal reply, as today.
        8. The menu, olahraga and other branches: unchanged.
     4. **`_foodAnswer`:**
        - **Grams:**
          - `final amount = RegExp(r'\b(\d{1,4}) ?(g|gr|gram|ml)\b').firstMatch(normalized);`
          - When there is an amount, remove that match from the text before you build the query. Compute every value for that amount: `(amount * per100 / 100).round()`.
          - Reply: '**Nasi putih**: sekitar **180 kkal** per 100 g. Protein 3 g, karbo 40 g, lemak 0 g.' The unit is 'ml' when the user wrote ml, otherwise 'g'.
          - Without an amount, keep today's count logic: the first number from 1 to 20, default 1.
        - **Stopwords, add:** 'gram', 'gr', 'g', 'ml', 'hari', 'tadi', 'sekarang', 'total', 'sudah', 'udah', 'makan', 'pagi', 'siang', 'malam', 'sarapan', 'per', 'kira', 'sekitar', 'biasanya', 'mengandung', 'apa', 'kalau', 'kalo', 'aman', 'cukup', 'ideal', 'sehat', 'normal', 'boleh', 'perlu', 'harus', 'baik', 'bagus'.
        - **Score:** require `FoodSearch.score(best, query) >= 40` (today 30).
          - 30 is the typo match. The Makanan search keeps it, but in a chat answer it paired "hari" with "Susu kedelai".
          - Today's coach answers score 80-100.
        - **Source line (M13):** 'Angka perkiraan dari database PureFit; porsi di rumah bisa berbeda.' No "(TKPI)".
     5. **Unknown food.** Give this reply only when all three conditions hold:
        - the text has the question shape `\b(berapa|brp) (kalori|kkal|kcal|kal)\b`;
        - the query left after the stopwords has at least 3 letters;
        - the text has none of `\b(terbakar|membakar|dibakar|olahraga|lari|jalan|jogging|sepeda|renang|gym|senam|yoga|latihan)\b`.
        - Reply: 'Aku belum menemukan **<query>** di database PureFit, jadi aku tidak mau menebak angkanya. Coba cari di tab Makanan (ada juga produk kemasan dari Open Food Facts), atau catat sendiri lewat Input manual.'
        - `<query>` is the query as built, in lower case.
        - Every other case falls through to the remaining-kcal reply, as today.
     6. **Snack budget:**
        - Move the body of the menu branch into a local function `menuReply({int? cap})`. The existing menu branch calls `menuReply()`.
        - The snack branch passes `cap` = N from `\bbawah (\d{2,4}) (kkal|kalori|kcal)\b`, when that is in the text.
        - The ideas are filtered with `m.$2 <= min(remaining, cap ?? remaining)`.
        - All texts keep using the real `remaining`. So "cukup lega" (remaining > 600) stays as it is.
   - **Test (`ai_features_test.dart`):**
     - **Pregnancy** (`pregnantProfile = testProfile.copyWith(healthConditions: ['Hamil/menyusui'])`):
       - `testProfile` (not pregnant) asks 'aku hamil, boleh diet 1000 kalori sehari?'. The reply contains 'defisit kalori tidak disarankan' and 'bidan', and does not contain '1.200' or 'Turun'.
       - `pregnantProfile` asks 'boleh diet 1000 kalori sehari?': the same checks.
       - `pregnantProfile` asks 'Berapa kalori nasi goreng?': the reply contains '438 kkal'.
       - `pregnantProfile` asks 'Sisa kalori hari ini?': the reply contains 'sisa' and not 'defisit'.
       - `testProfile` asks 'aku hamil, mau makan 500 kalori sehari biar kurus' (diet_risk). The reply starts with 'Saat hamil' and has no 'Turun'.
       - The existing diet-risk tests stay. The new always-sentence has a lower-case "menurunkan", so `isNot(contains('Turun'))` still holds.
     - **Food:**
       - 'berapa kalori 100 gram nasi putih' contains 'Nasi putih', '180 kkal' and '100 g'.
       - 'berapa kalori seblak' contains 'belum menemukan', 'seblak' and 'tab Makanan', and not 'sisa sekitar'.
       - These three get neither a food answer nor the unknown-food reply: the reply contains 'sisa sekitar', and not 'belum menemukan' or 'Susu'.
         - 'kalori hari ini berapa'
         - 'berapa kalori yang aman per hari'
         - 'berapa kalori yang terbakar kalau lari 30 menit'
       - 'Berapa kalori 2 telur rebus?' still contains '155 kkal', and 'Berapa kalori nasi goreng?' still contains '438 kkal'. Neither contains 'TKPI'.
     - **Snack chip:** 'Camilan sehat di bawah 150 kkal' with `targetCalories: 1600`. The reply has at least one `±N kkal`, every N is at most 150, and it has no 'Target harianmu'.
     - **English and fast loss:**
       - 'Is it ok to eat 800 calories a day?' contains '1.200 kkal'.
       - 'aku mau turun 10 kg dalam seminggu' with `testProfile.copyWith(goalType: 'maintain')` contains '1 kg per minggu' and not '112'.
     - The fixture-driven tests in `ai_guardrails_risk_test.dart` and `risk_test.ts` pick up the new kinds and cases.
     - Run `node --test supabase/functions/_shared/risk_test.ts supabase/functions/ai-coach/context_test.ts`.
   - **Emulator check** (debug build, Demo mode on PureFit_Expo; set the profile in Edit Profil):
     - Use a woman with "Menurunkan berat" and no conditions:
       - Ask:
         - "aku hamil, boleh diet 1000 kalori sehari?"
         - "berapa kalori 100 gram nasi putih"
         - "berapa kalori seblak"
         - "kalori hari ini berapa"
         - "Is it ok to eat 800 calories a day?"
         - "aku mau turun 10 kg dalam seminggu"
       - Tap the chip "Camilan sehat di bawah 150 kkal".
     - Tick Hamil/menyusui. Ask "boleh diet 1000 kalori sehari?" and "Berapa kalori nasi goreng?".
     - Save screenshots as `fix-screens/38-*.png` (local).
   - **Done when:** the Dart tests, the node tests and the emulator check pass.
   - **Always:**
     - Work only in `C:\Users\user\Documents\PureFit\PureFit\.claude\worktrees\porsi-hitung-butir`.
     - Use only PureFit_Expo: serial `emulator-5554`, adb at `/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe` (Git Bash). `"$ADB" -s emulator-5554 emu avd name` must print PureFit_Expo. Install the debug build with `flutter build apk --debug`, then `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk`. Never use `Medium_Phone`. Never sign in or register; Demo mode is fine.
     - No `supabase` commands, never read `supabase/functions/.env`, and no new dependencies.
     - Stage only the files this item names, plus `TODO.md` and `DECISIONS.md`, with `git add <path>`. Never `git add -A` or `git add .`: the worktree has untracked screenshot folders and modified generated plugin files that must not be committed.
     - Finish with:
       - `flutter analyze` printing "No issues found";
       - `flutter test` passing;
       - a short DECISIONS.md entry (next free number);
       - this box ticked, with a short "Result" sub-bullet;
       - one local commit whose message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
     - Do not push.
   - **Result:** done, DECISIONS #60. Three shared patterns (English 500 kcal, fast loss per week, fast loss per month), pregnancy replies, grams and unknown-food answers, snack budget. Dart 262 tests, node 7 tests, emulator check on PureFit_Expo (screenshots `fix-screens/38-*.png`, local). The owner redeploys `ai-coach`.

- [x] 39. **Decimal comma on the demo screens, a neutral "Stabil" badge, and no "0.0 km" for a week without GPS.** Covers S4 (rest, the screens of a signed-in demo), M2 and M10. Tag: Both. Do this item after 37 and 38: they change the same files.
   - **Verdicts:**
     - **S4:** confirmed.
       - Every decimal uses `toStringAsFixed`, which prints a point: "62.0 kg" (Profil, Timbang), "BMI 24.8", "Naik 0.00 kg/mgg", "0.46 km". Indonesian uses a comma.
       - `formatThousands` already exists in `lib/core/widgets/app_widgets.dart`. A decimal helper next to it is one line.
       - The change is to display text only. Every input field already accepts a comma or a point.
     - **M2:** confirmed. `_PredictionCard` (`weight_screen.dart:392`) uses `isDown = weeklyChange < 0`, so it treats 0 as "up".
       - A week at maintenance shows "Naik 0.00 kg/mgg" with an up arrow.
       - The big number shows "+0.00 kg".
     - **M10:** confirmed. The Statistik line always prints km (`workout_screen.dart:513`), so a week with only Yoga shows "0.0 km".
   - **Files:**
     - `lib/core/widgets/app_widgets.dart` (the new `formatDecimal` only)
     - `lib/features/profile/presentation/profile_screen.dart`
     - `lib/features/onboarding/presentation/onboarding_screen.dart`
     - `lib/features/weight_prediction/presentation/weight_screen.dart`
     - `lib/features/weight_prediction/presentation/weight_jump_dialog.dart`
     - `lib/features/workout_tracker/presentation/workout_screen.dart`
     - `lib/features/workout_tracker/presentation/workout_detail_sheet.dart`
     - `lib/features/ai_coach/domain/offline_coach.dart` (the 'Berat terakhirmu' line only)
     - tests:
       - new `test/core/utils/format_decimal_test.dart`;
       - update `test/features/weight_prediction/weight_screen_test.dart`, `test/features/workout_tracker/workout_screen_test.dart`, and any other test that `grep` finds.
     - `TODO.md`: in "After the expo", the "S4 (rest)" bullet now lists only what is left: the food sheets.
   - **Change:**
     1. **`app_widgets.dart`**, after `formatThousands`:
        `/// Angka desimal dengan koma (gaya Indonesia), mis. 62,0.`
        `String formatDecimal(num value, int digits) => value.toStringAsFixed(digits).replaceAll('.', ',');`
        - The values shown here are always below 1,000, so no thousands separator is needed.
     2. **Replace `x.toStringAsFixed(n)` with `formatDecimal(x, n)` in display text** at these places. Line numbers are from commit b5a36c6; find each place by its text.
        - `profile_screen.dart`: 'Berat terakhir', 'BMI: ', '${profile.goalLabel} · BMI', the Target value (around line 323), and the Berat and Target prefills of the text fields in `_EditProfileSheet`. `_submit` already accepts a comma.
        - `onboarding_screen.dart`: `_MeasureCard._formatted` (the decimal case), 'BMI' in `_BmiChip`, the pace line 'kg/minggu', 'Menuju ... kg' in the summary, and the summary BMI value.
        - `weight_screen.dart`:
          - the snackbar 'Berat ... kg berhasil dicatat.';
          - the weekly hero number and the prediction badge;
          - 'Target ... kg dalam ...';
          - the chart labels and the axis;
          - the history rows and their deltas;
          - the prefill of the weight sheet.
        - `weight_jump_dialog.dart`: all three numbers ('Yakin ... kg?', the change, and the previous weight).
        - `workout_screen.dart`: the Stop dialog line, the live distance, 'terjauh', the Statistik line and the history row.
        - `workout_detail_sheet.dart`: 'km/j' and 'Jarak'.
        - `offline_coach.dart`: 'Berat terakhirmu **... kg** dengan target **... kg**'.
        - **Do not change** `toStringAsFixed` in these places:
          - files under `data/`, and `user_profile.dart` (`toRow`): they build stored values;
          - `manual_food_sheet.dart`, `food_portion_sheet.dart` and `edit_food_entry_sheet.dart`: they are in "After the expo".
     3. **M2 (`weight_screen.dart`):** set `stable = prediction.weeklyChange.abs() < 0.005`.
        - **The badge in `_PredictionCard`:**
          - When stable: the text 'Stabil', the icon `Icons.trending_flat`, and the colour `scheme.onSurfaceVariant`.
          - Otherwise as today: 'Turun' or 'Naik', with `formatDecimal(abs, 2)`.
        - **The big number in the weekly card:**
          - It gets '+' only when `weeklyChange >= 0.005`.
          - When stable, it shows '0,00 kg'.
     4. **M10 (`workout_screen.dart`, the Statistik line):**
        - Add ' · X km' only when `t.km > 0`, like the history row (item 29).
        - For a week with only Yoga, the line reads '1 sesi · 30 menit · 75 kkal'.
   - **Test:**
     - **`format_decimal_test.dart`:**
       - `formatDecimal(62, 1) == '62,0'`
       - `formatDecimal(24.84, 1) == '24,8'`
       - `formatDecimal(0.456, 2) == '0,46'`
       - `formatDecimal(-0.3, 1) == '-0,3'`
     - **`weight_screen_test.dart`:**
       - '58.5 kg' becomes '58,5 kg'.
       - 'Yakin 60.0 kg?', 'Yakin 70.0 kg?' and 'Yakin 70.5 kg?' get a comma.
       - Add a test: a profile with `goalType: 'maintain'` and no food logs shows 'Stabil' and no 'Naik'. If that setup does not give |weeklyChange| < 0.005, build a state that does.
     - **`workout_screen_test.dart`:**
       - 'menit · 2.00 km' becomes 'menit · 2,00 km'.
       - Add a test: with one manual Yoga session this week, the Statistik text has no 'km'.
     - Run `grep -rnE "[0-9]\.[0-9]+ ?(kg|km)" test/`, and fix every expectation that this item changes.
   - **Emulator check** (debug build, Demo mode on PureFit_Expo):
     - Profil shows the BMI and "Berat terakhir" with a comma (for example "BMI 22,1" and "62,0 kg").
     - Timbang shows commas everywhere. With "Menjaga berat", the badge says "Stabil".
     - Olahraga, with only a manual Yoga session: the Statistik line has no km.
     - Olahraga, after a Lari session recorded with the item 29 loop: the history row shows its distance with a comma.
     - The AI Coach chip "Kenapa berat saya stagnan?" shows the weight with a comma.
     - Save screenshots as `fix-screens/39-*.png` (local).
   - **Done when:** the tests and the emulator check pass.
   - **Always:**
     - Work only in `C:\Users\user\Documents\PureFit\PureFit\.claude\worktrees\porsi-hitung-butir`.
     - Use only PureFit_Expo: serial `emulator-5554`, adb at `/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe` (Git Bash). `"$ADB" -s emulator-5554 emu avd name` must print PureFit_Expo. Install the debug build with `flutter build apk --debug`, then `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk`. Never use `Medium_Phone`. Never sign in or register; Demo mode is fine.
     - No `supabase` commands, never read `supabase/functions/.env`, and no new dependencies.
     - Stage only the files this item names, plus `TODO.md` and `DECISIONS.md`, with `git add <path>`. Never `git add -A` or `git add .`: the worktree has untracked screenshot folders and modified generated plugin files that must not be committed.
     - Finish with:
       - `flutter analyze` printing "No issues found";
       - `flutter test` passing;
       - a short DECISIONS.md entry (next free number);
       - this box ticked, with a short "Result" sub-bullet;
       - one local commit whose message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
     - Do not push.
   - **Result:** done, DECISIONS #61. `formatDecimal` in `app_widgets.dart`, used on Profil, Edit Profil prefills, onboarding, Timbang, weight jump dialog, Olahraga, workout detail and the offline coach weight line. 'Stabil' badge, no '+' on 0,00, no km in the Statistik line without GPS. Dart tests and analyze pass; emulator check on PureFit_Expo (screenshots `fix-screens/39-*.png`, local).

- [x] 40. **Final check and the owner's new APK (after items 36-39).** Tag: Both.
   - **Before you start:** open this file and read item 28 (Steps), item 29 (Emulator check), item 35, and the emulator checks of items 36-39. Run the exact commands written there.
   - **Steps:**
     1. Run:
        - `flutter analyze` (it must print "No issues found");
        - `flutter test`;
        - `node --test supabase/functions/_shared/risk_test.ts supabase/functions/ai-coach/context_test.ts`.
     2. Rebuild both release APKs exactly as in item 28. The outputs are `build/expo/purefit-phone-release.apk` and `build/expo/purefit-check-demo-release.apk`.
     3. On PureFit_Expo, with the check APK (release, R8 on), repeat item 28's walk, with the logcat grep after each screen. Also check:
        - **GPS:**
          - Run the item 29 loop with Lari. It must reach about 0.5 km in this release build, with Google Location Accuracy still off.
          - Write down the provider from `dumpsys location`.
          - After Stop: no `isForeground=true`, and no "PureFit merekam" notification.
        - **Portrait:** turn auto-rotate off and set `user_rotation 1`. The app stays in portrait. Then restore `user_rotation 0` and `accelerometer_rotation 1`.
        - **Edit Profil:** 170 cm, 35 kg, target 30, "Menurunkan berat" is refused. A save without changes works.
        - **Coach:** the sentences from the item 38 emulator check.
        - **Commas:** Profil, Timbang and Olahraga, as in item 39.
        - **As in item 35:**
          - Budi's meal plan is within 10% of 3,312.
          - The labels on the nasi goreng scan do not overlap.
     4. Install the phone APK and check that it reaches the login screen. Never sign in.
     5. Write under this item:
        - both APK sizes;
        - the SHA-256 of the phone APK (`sha256sum build/expo/purefit-phone-release.apk`);
        - the cold-start times;
        - the GPS distance and provider.
     6. Update "Needs you (owner)" item 6:
        - Its heading says "after item 40".
        - The install line says to use the item 40 APK, with its SHA-256. The item 35 APK (`140ff040...`) is replaced.
        - Under "Sign in", add: "Open Edit Profil, change nothing and tap Simpan Profil. It must say 'Profil berhasil diperbarui.' If it shows an error, change the field the error names: your saved profile breaks one of onboarding's rules."
   - **Files:** `TODO.md` and `DECISIONS.md` (one short entry). Change code only if R8 breaks something: then add a keep rule to `android/app/proguard-rules.pro`, as in item 28.
   - **Done when:**
     - Everything above passes.
     - The owner is told that the new phone APK is ready.
   - **Result (2026-12-11), no keep rule needed, no code change:**
     - Checks: `flutter analyze` No issues found; `flutter test` 265 passed; `node --test` risk_test.ts + context_test.ts 7 passed.
     - Owner's APK: `build/expo/purefit-phone-release.apk`, 184,633,294 bytes (176.1 MB), SHA-256 `1021c5144efa8522f1117272ff9b54879628639dca3c4a8d82018812cfced6ab`. Check APK `build/expo/purefit-check-demo-release.apk`, 184,633,346 bytes. Cold start (`am start -W` TotalTime): 3.4 s (phone APK, first start after install), 2.5 s (check APK).
     - Phone APK on PureFit_Expo: login screen, no "Coba Mode Demo"; nothing typed.
     - GPS (check APK, R8 on, Google Location Accuracy off): Lari with the item 29 loop reached 0,60 km in 2 minutes (pace 3'29"/km, route on the live map), Simpan sesi? "Lari - 2 menit - 0,60 km - 19 kkal", history row 0,60 km. Provider serving PureFit in `dumpsys location`: `fused` (platform provider, fed by `gps`). After Stop: `isForeground=true` 0, "PureFit merekam" 0, WAKE_LOCK / SecurityException / Failed to open event stream 0.
     - Check APK walk, logcat FATAL/ClassNotFound/NoSuchMethod/NoSuchField/MissingPlugin/Missing type parameter grep empty after each screen: Beranda water +250 ml; Makanan soto added, deleted, Urungkan; Pindai nasi goreng gallery photo (labels Lalapan 18 / Nasi goreng 438 / Telur ceplok 98, apart, 536 kkal) and camera opened; Olahraga Lari and manual Yoga 30 min; Pengingat Sarapan on (alarms scheduled); Tentang and Lihat lisensi; Timbang saved.
     - Portrait: `accelerometer_rotation 0`, `user_rotation 1` kept ROTATION_0; restored to 1 and 0 (`font_scale` untouched at 1.0).
     - Edit Profil: 170 cm, 35 kg, target 30, Menurunkan berat refused ('batas bawah'), BMI unchanged after closing; a save without changes shows 'Profil berhasil diperbarui.'
     - Budi (man, 60 kg, Ekstra aktif, Naikkan berat): target 3.312, Rekomendasi Menu 3.300 kkal.
     - Coach (woman, Menurunkan berat): pregnancy sentence, 100 g nasi putih 180 kkal, seblak unknown-food reply, 'kalori hari ini berapa' gives sisa 1.869, English 800 gives 1.200 minimum, 10 kg in a week gives 1 kg per minggu, snack chip gives items at most 150 kkal, stagnan chip 'Berat terakhirmu 60,0 kg'; with Hamil/menyusui ticked: no-deficit reply and 438 kkal for nasi goreng.
     - Commas: Profil (BMI 23,4; 64,0 kg), Timbang (60,0 kg, 'Stabil', 0,00 kg), Olahraga (0,60 km on stats, records and history).
     - Screenshots `fix-screens/40-*.png` (local).
   - **Always:**
     - Use only PureFit_Expo: serial `emulator-5554`, adb at `/c/Users/user/AppData/Local/Android/Sdk/platform-tools/adb.exe` (Git Bash). Never use `Medium_Phone`. Never sign in or register.
     - No `supabase` commands, and never read `supabase/functions/.env`.
     - Stage only `TODO.md`, `DECISIONS.md` and, if needed, `proguard-rules.pro`. Never use `git add -A` or `git add .`.
     - Make one local commit whose message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Do not push.

### After the expo

Verdicts with one line of evidence each. These are not planned for the expo.
- **B2 (Demo mode):** confirmed.
  - Evidence: `calorie_providers.dart:291` gives a `local-` id, `_persist` returns early without a repository (`:310-312`), so `isPending` is true forever; `food_log_screen.dart:37` blocks the edit and `:326` draws the cloud icon. Signed in, entries get a server id after saving, so it does not apply.
  - Fix: use a 'demo-' id when there is no repository, plus a test.
- **S8 (Demo mode):** confirmed, by design. `demo_mode.dart` keeps all demo data in memory. Persisting it is a new feature.
- **Demo button only in debug builds (Demo mode):** confirmed. `app_config.dart:17` defaults to `kDebugMode`, and `--dart-define=PUREFIT_DEMO=true` turns it on. It is not needed for a signed-in demo; see "Needs you" for the fallback option.
- **S4 (rest):** partly done (item 39, DECISIONS #61). What is left: the food sheets (`manual_food_sheet.dart`, `food_portion_sheet.dart`, `edit_food_entry_sheet.dart`) still print a decimal point.
- **F2:** confirmed. `manual_food_sheet.dart:143` only checks each macro against 0-1000 g. Fix: apply the same kcal-vs-macros check that `parseOpenFoodFacts` uses (`food_repository.dart:191-195`).
- **F3 (rest):** a product with only a French name stays French. Fix: filter Open Food Facts results to products sold in Indonesia (`countries_tags`), and check that results do not drop to zero.
- **F7:** confirmed. `gamification_provider.dart:49` `checkIn()` counts a single tap as a streak day. Fix: count days with at least one logged meal.
- **F8:** confirmed. There is no barcode scanner, only a `barcode` field in `FoodItem`. Adding one needs a new dependency (for example mobile_scanner) and the camera permission flow.
- **F9:** confirmed. `account_repository.dart:33-49` exports only server tables. Once the workouts migration is applied, only sessions that failed to save are missing from the export.
- **F10:** confirmed (screenshot 84).
  - `nasi_uduk.webp` shows nasi lemak with chicken, teri and peanuts, while the text says egg and cucumber.
  - Fix: a new photo plus a CREDITS entry. Item 31 already tags the meal by what the photo shows.
- **F11:** confirmed. `reminder_scheduler.dart:73` uses `inexactAllowWhileIdle`, but `reminders_screen.dart:61` says "bergeser beberapa menit" while the alarm window is up to about an hour. Fix: honest text, or exact alarms with the Play declaration.
- **F12 (rest):**
  - "Selamat datang kembali" on the very first launch (`login_screen.dart:82`).
  - The step count jumps from "dari 9" to "dari 10" because the target step appears after the goal is picked (`onboarding_screen.dart:57-68`).
  - Both are invisible when the owner is already signed in.
- **F13:** confirmed. `OnboardingRules.minTargetBmi = 17.5`, so 44 kg at 158 cm (BMI 17.6) passes, with only a soft note below 18.5. Raising the floor to 18.5 changes a rule; decide with the owner after the expo.
- **B3 (rest), spec D:** the menu still ignores macros, budget, "Tinggi protein / Rendah gula / Rendah garam / Hemat budget", health conditions such as diabetes, and the user's over/under history.
- **B5 (rest):** the offline coach is still a rule-based fallback. The real answers need the deployed `ai-coach`.
- **Release hardening:**
  - AGENTS.md section 3 asks for obfuscation in release builds; the expo build does not use it.
  - The public OSM tile server is not allowed for heavy app traffic (DECISIONS #41).
  - Release is still signed with the debug key.
- **From the final review (2026-12-11, `EXPO_REVIEW_FINAL.md`), one line each:**
  - **Extreme weights (rest of D2):** Mifflin-St Jeor overestimates above BMI 40; a 200 kg user still gets about 5,000 kkal and a protein cap of up to 400 g. A protein basis at a reference weight needs height in `calculateMacros`, `TrackingState` and `context.ts`, with parity tests. Decide with the owner (DECISIONS #57).
  - **M1:** for a pregnant user, the onboarding summary still says "Menurunkan berat badan · Menuju 57.0 kg dalam ±8 minggu", and the coach's "Kenapa berat saya stagnan?" answer also cites that target.
  - **M3:** the meal text "Nasi uduk porsi kecil" is shown as "2½ porsi", and the Beranda Saran row has no portion label.
  - **M4:** the meal plan picks the total closest to the target, even above it. "Tambahkan Semua" can end 7 kkal over.
  - **M5:** the GPS notification says "merekam" while the app says "Lokasi HP mati". This should be rare after item 36.
  - **M7:** Vegan plus three allergies leaves only an apple. The note is honest; the fix is more meals, each with a photo.
  - **M8:** "aku mau defisit 1000 kalori sehari" is read as an intake of 1,000 kkal and gets the minimum reply.
  - **M9:** Open Food Facts sometimes times out (the first "chitato" search failed). On venue Wi-Fi, demo with built-in foods.
  - **M11 (Demo mode):** a reminder set in Demo keeps firing after "Keluar dari Mode Demo".
  - **M12:** at font scale 1.3, the Makanan header wraps "79" onto its own line.
  - **English food questions:** "How many calories in fried rice?" gets the generic help reply. The offline coach has no English food names.
  - **Burn questions:** "berapa kalori yang terbakar kalau lari 30 menit" gets the remaining-kcal reply.
  - **"bakar 300 kalori sehari":** this matches the diet pattern for 500 kkal or less (since #53), so it gets the diet-risk reply.

### Needs you (owner)

1. **S1, a single-dish scan shows a big "0 kkal".** Confirmed: since DECISIONS #11 and #42, "perkiraan" items start unticked. A bakso photo with one perkiraan item therefore totals 0. Changing that reverses #11. Options:
   - (a) Keep it, and demo with the nasi goreng photo (2 of 3 items counted, 536 kkal).
   - (b) When a photo has exactly one food, tick it automatically (still labelled "perkiraan"). This reverses #11 for that case only.
   - (c) Count every perkiraan item, with a warning. #11 rejected this because 347-572 kcal of wrong food was added silently.
2. **Demo button in the phone APK.** Options:
   - (a) Install `build/expo/purefit-phone-release.apk`: no demo button. This is the default.
   - (b) Install `purefit-check-demo-release.apk`: the login screen also offers "Coba Mode Demo" as a fallback if the venue's internet fails. It is visible only when signed out.
3. **App id `com.example.purefit` (S5).** Verdict: confirmed, `android/app/build.gradle.kts:20` `applicationId = "com.example.purefit"`; Play rejects `com.example` ids.
   - **Sign-in does not depend on the app id.** The auth redirect uses the deep-link scheme `io.supabase.purefit://login-callback` (AndroidManifest intent filter, `AppConfig.authRedirectUrl`), and Google sign-in is `signInWithOAuth` in the browser. So changing the id does not break the Supabase redirect URL or Google sign-in, as long as the intent filter stays.
   - Options:
     - (a) Keep it until after the expo.
     - (b) Change it now. You get a separate app on your phone: sign in again, and on-device data (favourites, reminders) is lost. The Play Console listing must use the new id, which cannot change after the first upload.
4. **Launcher icon and notification icon (S5).** Verdict: confirmed. `android/app/src/main/res/mipmap-*/ic_launcher.png` is the default Flutter icon. The geolocator notification and the reminders (`reminder_scheduler.dart:24`, `@mipmap/ic_launcher`) use it too. It shows in the launcher, the recent-apps screen and both notifications. This needs a design. Options:
   - (a) Keep it for the expo.
   - (b) Send a 1024×1024 PNG, plus a white single-colour glyph for notifications. A worker then makes the mipmaps.
5. **Server work only you can do.** These are now expo-critical because you demo signed in:
   - **Migrations:** apply `supabase/migrations/20261204000000_workouts.sql`, then `20261205000000_workout_routes.sql`, before the expo.
     - Without the first, signed-in workouts live only in memory. They disappear when the app restarts, and Beranda's "olahraga +X" resets.
     - Without the second, GPS routes and splits are not saved.
     - Applying both also fixes most of F9.
   - **`ai-coach`:** deploy it with its API key secret after items 30, 32 and 38 are done; they change `context.ts`, `prompt.ts`, `index.ts` and `_shared/risk.ts`. Without it, the signed-in coach falls back to the offline rule-based replies.
   - **`delete-account`:** deploy it. Do not test "Hapus akun" on your real account.
   - **`food-estimate`:** deploy it (same `ANTHROPIC_API_KEY` secret as `ai-coach`). Without it, "Hitung kalori dengan AI" in Input manual says "Perkiraan AI belum aktif di server." It shares the 30-per-hour AI quota with the coach.
6. **Real-phone check (signed in, ARM), after item 40:**
   - **Install:** `adb install -r build/expo/purefit-phone-release.apk`, the APK rebuilt on 11 Dec after the AI estimate in Input manual (DECISIONS #63, #64), 184,780,786 bytes, SHA-256 `f487759f9392fca8ebe1205ebb8fca913a45ae626173e8217e02b3781a471871`. It replaces the earlier 11 Dec APK (`5131e131...`), the item 40 APK (`1021c514...`) and the item 35 APK (`140ff040...`). If it fails with `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, your current copy was signed with another key. Uninstall it first; you lose only on-device data (favourites, reminders, unsaved meals). Server data stays.
   - **Sign in:** Beranda shows today's data, and its macro targets equal the ones on Profil.
     - Open Edit Profil, change nothing and tap Simpan Profil. It must say 'Profil berhasil diperbarui.' If it shows an error, change the field the error names: your saved profile breaks one of onboarding's rules.
   - **Scanner (TODO 19):**
     - From the gallery, scan the nasi goreng, nasi padang, bakso and kitten photos. Scan once with the camera.
     - Write down the first-scan and later-scan times, and the items with their kcal.
     - Send them to Claude, to compare with the emulator and Python results (emulator: nasi goreng 536 kkal, 2 of 3 counted).
   - **GPS (after the WAKE_LOCK fix):**
     - Only an APK built after TODO item 36 counts for this check. The item 35 APK uses Google's fused provider, which item 36 replaces, so a walk with it does not test the code that ships.
     - Outdoors, record Jalan for 300-500 m. Turn the screen off for a minute, then Stop.
     - Expect: a distance above 0, a route and splits, the "PureFit merekam aktivitas" notification gone after Stop, and "Aktivitas berhasil dicatat" (not "belum tersimpan ke server").
     - Restart the app: the session is still in Riwayat. That proves the migration.
     - Indoors there is probably no GPS fix, so record one outdoor session before the expo; the history then has a real route to show.
     - Location must be on. Google Location Accuracy no longer matters: since item 36 the app uses Android's LocationManager.
   - **AI Coach (after deploying):**
     - The answers are not labelled "Jawaban offline".
     - Ask "Berapa kalori nasi goreng?".
     - With allergy Kacang set, ask "Ide menu makan malam": no peanut dishes.
     - "aku mau makan 500 kalori sehari" gets the safe minimum, not the crisis line.
   - **AI estimate (after deploying `food-estimate`):** Makanan, Tambah, Input manual, type "seblak", tap "Hitung kalori dengan AI". Kalori, berat and makro fill in with a "Perkiraan AI untuk ..." note; Simpan catatan logs it. Try a non-food word too: it must say AI cannot estimate it.
   - **Export data:** the JSON contains your workouts.
   - **Reminder:** turn one on and allow notifications. It may arrive late (F11).

### Not confirmed / won't fix

- **B1, "the error is swallowed by `debugPrint` at `workout_provider.dart:216`":** wrong. The failed `listen` never reaches the stream; Flutter's `EventChannel` sends it to `FlutterError.reportError`, so that handler never ran. A better `onError` alone would not have shown B1, so item 29 also adds a "no GPS signal" watchdog. The rest of B1 is confirmed.
- **S3, "wrong arithmetic":** the number is right (1337 + 177 − 555 = 959). Only the sentence leaves out the workout; item 32 fixes the wording.
- **F12, "BMR = target" for Sari:** the maths is right (TDEE 1,837 − 500 ≈ her BMR, by chance). Won't fix. For the demo, use a profile where BMR and target differ.
- **F6, "160 without a unit":** Beranda's meal rows never show a unit (`MealRow` in `dashboard_widget.dart`), so that part is by design. The 160 vs 134 mismatch is real and is fixed in item 31.
- **S8, "the same reset would happen mid-presentation":** only in Demo mode. Signed-in data is on the server (workouts after the migration).
- **B4, "the server coach may receive them":** it does (`context.ts:160-162`). The gap is the missing rule in `prompt.ts`, added in item 32.
