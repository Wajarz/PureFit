# PureFit

Aplikasi kesehatan untuk masyarakat Indonesia: tracking kalori, database makanan Indonesia, deteksi makanan dari foto (model di perangkat, tanpa server), AI Coach diet & fitness, prediksi berat badan, dan tracking olahraga.

**Stack:** Flutter + Riverpod · Supabase (Auth, PostgreSQL + RLS, Edge Functions) · Claude API untuk chat AI Coach saja (lewat Edge Function, API key tidak pernah ada di aplikasi) · pengenalan foto makanan memakai model D-FINE di perangkat (`ml/food_detector`), bukan Claude.

---

## Fitur

| Fitur | Keterangan |
|---|---|
| **Login / Register / Logout** | Email + password (dengan validasi & indikator kekuatan password), Google Sign-In, lupa password, ubah password, logout. Session disimpan di Keychain/Keystore (`flutter_secure_storage`), bukan SharedPreferences. |
| **Onboarding quiz** | 9–10 langkah: persetujuan data kesehatan → nama → jenis kelamin → usia → tinggi & berat → tujuan → target berat & waktu → aktivitas → preferensi/alergi/kondisi → ringkasan (BMI, BMR, TDEE, target kalori, makro). Ada guardrail: laju maks 1 kg/minggu, target berat min. BMI 17,5, kalori min. 1200/1500 kkal. |
| **Database makanan** | 151 makanan Indonesia bawaan (offline) berbasis TKPI & referensi gizi umum, pencarian toleran ejaan (`nasgor`, `mie/mi`, `indomie`), kategori, porsi/gram, makanan buatan sendiri ("Makananku"), produk kemasan via Open Food Facts, riwayat "Terakhir dicatat". |
| **AI Coach (Claude)** | Chat streaming, tahu konteks user (profil, target, catatan makan 7 hari, tren berat), riwayat tersimpan, rate limit per user, guardrails (bukan pengganti dokter, batas kalori minimum, deteksi tanda gangguan makan, anti prompt injection). Fallback jawaban offline jika server tidak terjangkau. |
| **Foto makanan (di perangkat)** | Kamera/galeri → model D-FINE di HP mengenali 19 makanan (13 hidangan + nasi putih, tempe, tahu, telur) tanpa internet → porsi standar database, user mengoreksi porsi (slider) → simpan ke catatan. Belum dikenali (atau nasi padang) → user memilih dari database makanan. Foto tidak pernah dikirim ke server. Detail: `ml/food_detector/README.md`. |
| **Desain** | Tema Material 3 baru (light/dark), progress ring bergradien, Beranda, Catat Makanan, Profil, AI Coach, dan layar auth didesain ulang. |

---

## Setup backend (Supabase) — wajib sekali

Butuh [Supabase CLI](https://supabase.com/docs/guides/cli) (bisa lewat `npx supabase ...`).

```powershell
npx supabase login
```

```powershell
npx supabase link --project-ref razejygemethrskkymlz
```

### 1. Database (tabel, RLS, seed makanan)

```powershell
npx supabase db push --remote
```

(Supabase CLI 3 menulis ke server lokal kecuali diberi `--remote`.) Menjalankan `supabase/migrations/`:
- `20261118000000_purefit_core_schema.sql` — `profiles`, `food_items`, `food_logs`, `weight_logs`, `chat_messages`, `ai_usage_logs` + Row Level Security (user hanya bisa akses datanya sendiri) + trigger pembuat profil saat user mendaftar.
- `20261118000100_seed_food_items.sql` — 151 makanan bawaan. File ini **dibuat otomatis**; kalau data di `lib/features/food_database/data/indonesian_food_data.dart` diubah, jalankan `dart run tool/generate_food_seed.dart` lalu `db push` lagi.
- `20261124000000_explicit_api_grants.sql` — hak akses tabel untuk user yang login (hanya operasi yang diizinkan RLS; tanpa akses anonim). Wajib: project Supabase baru tidak lagi memberi hak ini otomatis, tanpanya aplikasi mendapat "permission denied".

### 2. API key Claude (hanya di server, hanya untuk AI Coach)

Opsional: tanpa key, AI Coach memakai jawaban offline dan fitur lain tetap jalan.
Foto makanan tidak memakai Claude. Buat API key di [console.anthropic.com](https://console.anthropic.com), lalu:

```powershell
npx supabase secrets set ANTHROPIC_API_KEY=sk-ant-xxxxx
```

Opsional — batas chat per user per jam (default 30):

```powershell
npx supabase secrets set AI_CHAT_HOURLY_LIMIT=30
```

### 3. Deploy Edge Function

```powershell
npx supabase functions deploy ai-coach
```

`supabase/config.toml` menyetel `verify_jwt = false` karena JWT user divalidasi di dalam function (`requireUser` → `supabase.auth.getUser`), sesuai rekomendasi Supabase untuk JWT signing keys baru. Semua query di function memakai token user, jadi RLS tetap berlaku.

Model: **Claude Opus 5.5** (`claude-opus-5-5`) — chat memakai `effort: "low"` agar respons cepat. *Server-side refusal fallback* (beta `server-side-fallback-2026-07-01`) aktif: jika model menolak karena klasifikasi keamanan, API otomatis mencoba model fallback. Ganti model di `supabase/functions/_shared/anthropic.ts`.

### 4. Pengaturan Auth di dashboard Supabase

**Authentication → URL Configuration → Redirect URLs**, tambahkan:

```
io.supabase.purefit://login-callback/
```

**Authentication → Providers → Email**: aktif. Jika *Confirm email* menyala, user harus klik tautan konfirmasi sebelum bisa masuk (aplikasi sudah menampilkan petunjuknya).

**Google Sign-In:**
1. Google Cloud Console → *APIs & Services → Credentials* → buat **OAuth client ID** tipe *Web application*.
2. *Authorized redirect URI*: `https://razejygemethrskkymlz.supabase.co/auth/v1/callback`
3. Supabase → *Authentication → Providers → Google* → aktifkan, isi Client ID & Client Secret.

Deep link sudah dikonfigurasi di `android/app/src/main/AndroidManifest.xml` dan `ios/Runner/Info.plist` (skema `io.supabase.purefit`).

---

## Menjalankan aplikasi

```powershell
flutter pub get
```

```powershell
flutter run
```

Untuk project Supabase lain:

```powershell
flutter run --dart-define=SUPABASE_URL=https://xxx.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_xxx
```

> Constraint SDK di `pubspec.yaml` adalah `^3.12.0` (Flutter 3.44+). Sebelumnya `^3.13.5`, yang membuat `pub get` gagal di Flutter 3.44.

Tanpa Edge Function yang ter-deploy, aplikasi tetap jalan: AI Coach memakai jawaban offline sederhana. Foto makanan selalu dikenali di perangkat (tidak butuh server).

---

## Test

```powershell
flutter test
```

Mencakup: rumus kalori & prediksi berat, integritas database makanan (nilai gizi & konsistensi kalori vs makro), mesin pencarian, parser Open Food Facts, parser SSE streaming, guardrails AI, `ChatNotifier` (streaming, fallback offline, rate limit), detektor makanan di perangkat (pra-proses & post-processing sama dengan Python, threshold per kelas, aturan hidangan komposit), validator auth, aturan onboarding, sinkronisasi catatan makan, dan widget test alur login → onboarding → beranda → logout.

---

## Struktur folder

```
lib/
  core/            config, tema, widget bersama, Supabase client & secure storage
  features/
    auth/          login, register, lupa password, AuthGate
    onboarding/    onboarding quiz
    profile/       model profil, repository, layar profil
    food_database/ data makanan, pencarian, layar Tambah Makanan
    calorie_tracker/ catatan makan harian, air minum
    food_vision/   foto makanan → deteksi di perangkat (D-FINE, ONNX)
    ai_coach/      chat streaming, fallback offline
    weight_prediction/, workout_tracker/, meal_plan/, gamification/, home/
supabase/
  migrations/      skema + seed
  functions/       ai-coach, _shared (auth, rate limit, Claude untuk chat)
tool/              generate_food_seed.dart
```
