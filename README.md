# PureFit

Aplikasi kesehatan untuk masyarakat Indonesia: tracking kalori, database makanan Indonesia, AI Coach diet & fitness, prediksi berat badan, dan tracking olahraga.

**Stack:** Flutter + Riverpod · Supabase (Auth, PostgreSQL + RLS, Edge Functions) · Claude API untuk chat AI Coach saja (lewat Edge Function, API key tidak pernah ada di aplikasi).

> **Pindai foto makanan** dibangun ulang dari awal (29-11-2026): model RF-DETR-Seg yang dilatih sendiri berjalan **di HP**, menandai tiap makanan di foto lalu langsung menghitung gram & kalori. Foto tidak dikirim ke server. Model, data, dan hasil evaluasi: [`ml/food_scanner/README.md`](ml/food_scanner/README.md). Versi lama (D-FINE, `ml/food_detector`) ada di riwayat git, commit `45f8b57`.

---

## Fitur

| Fitur | Keterangan |
|---|---|
| **Login / Register / Logout** | Email + password (dengan validasi & indikator kekuatan password), Google Sign-In, lupa password, ubah password, logout. Session disimpan di Keychain/Keystore (`flutter_secure_storage`), bukan SharedPreferences. |
| **Onboarding quiz** | 9–10 langkah: persetujuan data kesehatan → nama → jenis kelamin → usia → tinggi & berat → tujuan → target berat & waktu → aktivitas → preferensi/alergi/kondisi → ringkasan (BMI, BMR, TDEE, target kalori, makro). Ada guardrail: laju maks 1 kg/minggu, target berat min. BMI 17,5, kalori min. 1200/1500 kkal. |
| **Pindai foto makanan** | Tombol **Pindai** (Beranda, Catat Makanan, Tambah Makanan): ambil/pilih foto → tiap makanan diberi outline + nama, gram diperkirakan dari ukurannya di piring/mangkuk, total kalori & makro langsung tampil. Tebakan kurang yakin ditandai "perkiraan"; ketuk untuk memilih tebakan lain atau menggeser porsi. 62 makanan + piring/mangkuk, offline, di perangkat (ONNX Runtime). |
| **Database makanan** | 156 makanan Indonesia bawaan (offline) berbasis TKPI & referensi gizi umum, pencarian toleran ejaan (`nasgor`, `mie/mi`, `indomie`), kategori, porsi/gram, makanan buatan sendiri ("Makananku"), produk kemasan via Open Food Facts, riwayat "Terakhir dicatat". |
| **AI Coach (Claude)** | Chat streaming, tahu konteks user (profil, target, catatan makan 7 hari, tren berat), riwayat tersimpan, rate limit per user, guardrails (bukan pengganti dokter, batas kalori minimum, deteksi tanda gangguan makan, anti prompt injection). Fallback jawaban offline jika server tidak terjangkau. |
| **Olahraga (v1.1)** | Catat olahraga manual (tanpa live tracking GPS): 11 aktivitas MET + "Lainnya", durasi, jarak opsional, catatan. Kalori dihitung dari berat badanmu (MET × kg × jam) dan bisa diubah. Kartu minggu ini menuju **150 menit** aktivitas sedang (WHO; intensitas berat dihitung 2×). Edit dan hapus dengan konfirmasi + "Batalkan". Kalori terbakar hari ini ikut menambah sisa kalori. Disimpan di tabel `workout_logs`. |
| **Timbangan (v1.1)** | Hapus dengan konfirmasi + SnackBar "Batalkan" 5 detik (server baru dihapus setelahnya). Cek input: di luar 30–200 kg dan tanggal masa depan ditolak; lonjakan >2 kg/hari atau >5% dalam 7 hari minta konfirmasi ("Perbaiki" / "Tetap simpan"); nilai sama di hari yang sama tidak disimpan; lebih dari 3 catatan sehari menawarkan ganti; lebih dari 5 kali simpan per menit dikunci 30 detik. Grafik memakai satu angka per hari (timbangan pagi pertama, selain itu rata-rata). Server membatasi laju insert lewat trigger. |
| **Check-in & gamifikasi (v1.1)** | Kartu di Beranda: kalender mini 7 hari, api streak, perisai, level, misi harian. Check-in memilih suasana hati (5 emoji) dan kualitas tidur (opsional), lalu animasi + getar + "+10 XP · Streak N hari", tips harian dari FAQ, dan misi hari ini. XP sekali per aksi per hari (check-in 10, semua makan utama 15, target air 10, olahraga 15, timbang 10, misi 20). Level 100/250/450…: Pemula, Konsisten, Disiplin, Inspirasi. Perisai streak: 1 per 7 hari, maks 2, otomatis menutup hari terlewat. 9 badge (termasuk Catat Makan 7 Hari, Pejuang Air, Aktif 150 Menit, Tren Turun, Pagi Sehat); layar badge menampilkan yang terkunci abu-abu dengan syaratnya. Pengingat check-in ada di Profil → Pengingat. Streak dihitung dari `check_ins`, XP dari `xp_events` (unik per hari per aksi). |
| **Riwayat makanan (v1.1)** | Strip 7 hari (geser antar minggu, pilih tanggal di kalender) dengan titik warna (hijau ±10% target, kuning lewat, abu-abu kosong), detail hari terpilih maks 3 catatan per waktu makan + "+N lainnya", tabel ringkas hari sebelumnya + "Lihat 7 hari sebelumnya", ringkasan minggu bisa dilipat, pencarian. Catatan yang sama persis digabung jadi satu baris ×N (SnackBar "Digabung: Nasi putih ×2" dengan Batalkan; tombol −/+ dan "Pisahkan" di lembar detail). |
| **Pengingat** | Profil → Pengingat: sarapan, makan siang, makan malam, minum (pagi dan sore), olahraga, timbang (tiap Senin), dan check-in harian. Semua mati sampai dinyalakan; jamnya bisa diubah. Notifikasi lokal, tanpa server. |
| **Perkiraan kalori AI & favorit** | Di Input manual, "Hitung kalori dengan AI" memperkirakan kalori, berat, dan makro dari nama makanan (Edge Function `food-estimate`, berbagi kuota per jam dengan AI Coach). Makanan yang sering dipakai bisa ditandai favorit. |
| **Data & akun (UU PDP)** | Profil → Lihat Ringkasan Data: ekspor semua data milik sendiri ke JSON, dan hapus akun permanen dengan mengetik HAPUS (Edge Function `delete-account`). |
| **Desain** | Tema "Kunyit" terang & gelap (Profil → Tampilan: Ikut HP / Terang / Gelap, diingat di perangkat): foto besar di Beranda dengan angka sisa kalori menimpanya, krem dan cabai saat terang, cokelat kopi dan kunyit saat gelap, foto desain berlisensi CC0/CC BY untuk layar utama dan 16 menu rekomendasi, bukan tiap makanan (kredit di `assets/images/CREDITS.txt` dan halaman lisensi aplikasi), tombol **Pindai** di tengah menu bawah, font Rubik untuk isi dan Gelasio untuk judul & angka besar (OFL). Olahraga dan Timbang dibuka dari Beranda. Kontras teks ≥ 4,5:1 dijaga tes `test/core/theme_contrast_test.dart`. |

---

## Setup backend (Supabase) — wajib sekali

Butuh [Supabase CLI](https://supabase.com/docs/guides/cli) (bisa lewat `npx supabase ...`).

```powershell
npx supabase login
```

```powershell
npx supabase link --project-ref mwhodzwlierppceoilwe
```

### 1. Database (tabel, RLS, seed makanan)

```powershell
npx supabase db push --remote
```

(Supabase CLI 3 menulis ke server lokal kecuali diberi `--remote`.) Menjalankan `supabase/migrations/`:
- `20261118000000_purefit_core_schema.sql` — `profiles`, `food_items`, `food_logs`, `weight_logs`, `chat_messages`, `ai_usage_logs` + Row Level Security (user hanya bisa akses datanya sendiri) + trigger pembuat profil saat user mendaftar.
- `20261118000100_seed_food_items.sql` — 156 makanan bawaan. File ini **dibuat otomatis**; kalau data di `lib/features/food_database/data/indonesian_food_data.dart` diubah, jalankan `dart run tool/generate_food_seed.dart` lalu `db push` lagi.
- `20261124000000_explicit_api_grants.sql` — hak akses tabel untuk user yang login (hanya operasi yang diizinkan RLS; tanpa akses anonim). Wajib: project Supabase baru tidak lagi memberi hak ini otomatis, tanpanya aplikasi mendapat "permission denied".
- `20261125000000_reseed_food_items_scanner.sql` — seed ulang (upsert) untuk 5 makanan baru pemindai foto (telur balado, steak sapi, gudeg, nasi padang, kiwi) pada database yang sudah di-seed sebelumnya.
- `20261204000000_food_items_coach_meta.sql` — kolom mesin hitung AI Coach di `food_items` (peran di piring, waktu makan, tag, alergen, perkiraan harga). **Dibuat otomatis** dari `food_meta.dart` lewat `dart run tool/generate_food_meta_sql.dart`.
- `20261204100000_meal_plans.sql` — tabel `meal_plans` (RLS: hanya pemilik) untuk meal plan yang disusun AI Coach; rencana terbaru yang masih berlaku dibaca sebagai "meal plan aktif".
- `20261205000000_ai_cost_control.sql` — kontrol biaya AI: `ai_usage` (token per request), `ai_model_prices`, laporan biaya (`ai_cost_report`, `ai_cost_per_user`, `ai_cost_daily`), `user_plans` (gratis/premium), `coach_memory` (ringkasan riwayat), `ai_answer_cache`, dan kolom `meal_plans.explanation`. Lihat bagian *Kontrol biaya* di bawah.
- `20261206000000_coach_safety_feedback.sql` — keamanan dan kualitas AI Coach: `coach_feedback` (jempol naik/turun + alasan + komentar, RLS hanya untuk jawaban milik sendiri), kolom `ai_usage.guardrails`, jenis `guardrail` di `ai_usage`, dan laporan `coach_feedback_review` / `coach_feedback_daily` (hanya service_role). Lihat bagian *Keamanan dan kualitas* di bawah.
- `20261207000000_v1_1_logs_checkins.sql` — v1.1: `workout_logs` (catatan olahraga), `water_logs` (air minum per hari), `check_ins` (satu per hari, suasana hati + tidur), `xp_events` (unik per user/hari/aksi), `user_badges`, kolom `food_logs.servings` (1–20, kalori & makro tetap disimpan sebagai total), dan trigger `enforce_insert_rate` (batas insert per menit/hari untuk timbangan, catatan makan, dan olahraga). Semua dengan RLS `user_id = auth.uid()` dan grant eksplisit.
- `20261207000100_food_items_v1_1.sql` — 9 makanan baru untuk variasi menu sarapan dan camilan (bubur kacang hijau, nasi tim ayam, oatmeal pisang, roti gandum telur, pepes tahu, jagung bakar, getuk, puding susu, rujak buah) beserta meta mesin hitung.

### 2. API key Claude (hanya di server, hanya untuk AI Coach)

Opsional: tanpa key, AI Coach memakai jawaban offline dan fitur lain tetap jalan.
Buat API key di [console.anthropic.com](https://console.anthropic.com), lalu:

```powershell
npx supabase secrets set ANTHROPIC_API_KEY=sk-ant-xxxxx
```

Opsional — batas chat LLM per user (pertanyaan yang dijawab langsung di HP atau dari cache jawaban umum tidak dihitung):

| Secret | Arti | Default |
|---|---|---|
| `AI_CHAT_HOURLY_LIMIT` | batas per jam (rem lonjakan) | `30` |
| `AI_CHAT_DAILY_FREE` | kuota harian akun gratis | `10` |
| `AI_CHAT_DAILY_PREMIUM` | kuota harian akun premium | `60` |
| `AI_DAILY_BUDGET_USD` | rem darurat: jika biaya hari ini (UTC, semua pengguna) mencapai angka ini, chat LLM ditolak dan aplikasi memakai jawaban offline | kosong (nonaktif) |

```powershell
npx supabase secrets set AI_CHAT_DAILY_FREE=10 AI_CHAT_DAILY_PREMIUM=60 AI_DAILY_BUDGET_USD=5
```

### 3. Deploy Edge Function

```powershell
npx supabase functions deploy ai-coach
npx supabase functions deploy food-estimate
npx supabase functions deploy delete-account
```

`food-estimate` memakai API key Claude yang sama. `delete-account` menghapus user di Auth; semua tabel miliknya ikut terhapus lewat `on delete cascade`. Sebelum keduanya di-deploy, aplikasi menampilkan pesan bahwa fitur itu belum aktif di server.

`supabase/config.toml` menyetel `verify_jwt = false` untuk ketiganya karena JWT user divalidasi di dalam function (`requireUser` → `supabase.auth.getUser`), sesuai rekomendasi Supabase untuk JWT signing keys baru. Query data pengguna di function memakai token user, jadi RLS tetap berlaku. Hanya tabel yang tidak boleh ditulis aplikasi (`ai_usage`, `coach_memory`, `ai_answer_cache`, penjelasan meal plan) ditulis dengan `SUPABASE_SERVICE_ROLE_KEY`, yang otomatis tersedia di Edge Function dan tidak pernah ada di aplikasi.

#### Model LLM (bisa ditukar lewat konfigurasi)

Semua panggilan LLM lewat satu adapter `callLLM` di `supabase/functions/_shared/llm/` (adapter `anthropic.ts` dan `gemini.ts`). Provider dan model dipilih lewat secret, tanpa mengubah kode:

| Secret | Nilai | Default |
|---|---|---|
| `LLM_PROVIDER` | `anthropic` atau `gemini` | `anthropic` |
| `LLM_MODEL` | ID model | `claude-haiku-5-5` / `gemini-3.5-flash-lite` |
| `ANTHROPIC_API_KEY` / `GEMINI_API_KEY` | API key provider yang aktif | - |
| `AI_COACH_MAX_TOKENS` | batas token jawaban | `1500` |
| `AI_COACH_EFFORT` | `low` / `medium` / `high` (hanya Anthropic) | `medium` |

```powershell
npx supabase secrets set LLM_PROVIDER=gemini LLM_MODEL=gemini-3.5-flash-lite GEMINI_API_KEY=...
```

- Cek ID model Gemini yang tepat di Google AI Studio. Untuk data kesehatan, pakai Gemini API **berbayar**: data di tier gratis boleh dipakai Google untuk peningkatan produk (prinsip UU PDP).
- *Prompt caching* aktif pada `COACH_SYSTEM_PROMPT` (statis) untuk Claude; data pengguna dan catatan risiko dikirim sebagai blok `system` sesudahnya. Haiku 5.5 tidak punya *server-side fallback*; jawaban yang ditolak diganti pesan ramah.
- Setiap pesan mencatat satu baris `ai_coach_usage` (provider, model, token input/output/cache) di log: `npx supabase functions logs ai-coach`, dan satu baris di tabel `ai_usage`. Untuk Claude, `cache_read_tokens` harus lebih dari 0 mulai pesan kedua dalam 5 menit.

#### Kontrol biaya

- **Catat token**: setiap request LLM disimpan di `ai_usage` (pengguna, waktu, model, token input/output/cache, jumlah putaran tool, jenis: `chat`, `cache_fill`, `cache_hit`, `summary`). Hanya server yang bisa menulis tabel ini.
- **Biaya per pengguna aktif per bulan**: harga per model ada di `ai_model_prices` (patokan Desember 2026: Haiku 5.5 $0,10/$0,50 per 1 juta token; cek ulang di halaman harga resmi, lalu tambahkan baris baru dengan `valid_from` baru jika harga berubah). Jalankan di SQL Editor Supabase:

  ```sql
  select * from public.ai_cost_report();                 -- bulan ini, kurs Rp16.500
  select * from public.ai_cost_report('2026-12-01', 16500);
  select * from public.ai_cost_per_user('2026-12-01') limit 20;
  select * from public.ai_cost_daily limit 14;          -- pantau lonjakan harian
  ```

  `ai_cost_report` memberi jumlah pengguna aktif dan pengguna AI, jumlah pesan LLM, cache hit, total biaya, biaya per pengguna AI dan per pengguna aktif (Rupiah), biaya per pesan, dan model yang belum punya harga.
- **Kuota harian**: gratis 10 dan premium 60 pesan LLM per hari (bisa diubah lewat secret), dihitung dari tengah malam waktu lokal pengguna. Sisa kuota tampil di layar Coach. Paket premium diatur server/admin di tabel `user_plans` (aplikasi hanya bisa membaca), misalnya setelah pembayaran terverifikasi:

  ```sql
  insert into public.user_plans (user_id, plan, premium_until)
  values ('<uuid pengguna>', 'premium', now() + interval '30 days')
  on conflict (user_id) do update set plan = excluded.plan, premium_until = excluded.premium_until, updated_at = now();
  ```
- **Ringkasan riwayat**: hanya 6 pesan terakhir dikirim utuh. Pesan yang lebih lama diringkas menjadi memori singkat (preferensi, keluhan, kebiasaan) di `coach_memory`, diperbarui setiap 10 pesan lama baru, bukan setiap pesan. Memori ikut terhapus saat pengguna menghapus riwayat chat.
- **Cache jawaban umum**: pertanyaan edukasi tanpa data pribadi ("apa itu defisit kalori?") dijawab sekali **tanpa konteks pengguna**, disimpan di `ai_answer_cache`, lalu dipakai ulang untuk semua pengguna selama 60 hari tanpa memotong kuota. Aturannya sengaja ketat (`answer_cache.ts`): pertanyaan yang menyebut diri sendiri, waktu, angka, percakapan sebelumnya, atau tanda risiko tidak memakai cache. Naikkan `ANSWER_CACHE_VERSION` jika prompt berubah.
- **Simpan hasil berat**: meal plan disimpan di `meal_plans` beserta penjelasan AI-nya (`explanation`), jadi tidak perlu dibuat ulang.
- **Batch API**: belum dipakai karena belum ada laporan terjadwal; laporan mingguan/bulanan nanti sebaiknya lewat Batch API (lebih murah 50%).
- **Alarm (manual)**: set batas pengeluaran bulanan dan notifikasi di [Console Anthropic](https://console.anthropic.com) → Settings → Limits. `AI_DAILY_BUDGET_USD` adalah rem tambahan di server.

#### Mesin hitung lewat tool use

Angka kalori, gizi, dan kalori terbakar dihitung kode, bukan ditebak LLM. AI Coach memanggil 6 tool (`supabase/functions/ai-coach/tools.ts`): `hitung_kebutuhan`, `buat_meal_plan`, `cari_gizi`, `rekomendasi_menu`, `saran_olahraga`, `hitung_kalori_terbakar`. Maksimal 3 putaran tool per pesan; setelah itu model diminta langsung menjawab. Pesan berisiko tidak diberi tool. Log `ai_coach_usage` mencatat `llm_calls` dan nama tool yang dipakai.

Tool menjalankan mesin hitung versi TypeScript (`supabase/functions/_shared/engine/`), port dari mesin Dart di aplikasi (`lib/features/ai_coach/engine/`). Keduanya dijaga identik:
- `food_catalog.json` dibuat dari data Dart: `dart run tool/export_coach_catalog.dart` (tes Flutter gagal jika lupa).
- Fixture bersama `test/fixtures/coach_engine/cases.json` dibuat dari keluaran Dart dan diperiksa oleh tes Flutter dan tes Deno. Setelah sengaja mengubah mesin Dart: `$env:UPDATE_COACH_FIXTURES=1; flutter test test/features/ai_coach/engine/engine_fixture_test.dart`, lalu sesuaikan port TypeScript sampai tes Deno lulus.

```powershell
deno test --allow-read supabase/functions/
```

#### Router niat di HP (tanpa request ke server)

Sebelum memanggil server, aplikasi mencoba menjawab sendiri lewat `CoachRouter` (`lib/features/ai_coach/domain/coach_router.dart`), aturan kata kunci + pola yang memakai mesin hitung Dart:

| Niat | Dijawab oleh |
| --- | --- |
| Tanda risiko (gangguan makan, menyakiti diri) | Teks aman tetap + arahan bantuan (112, SEJIWA 119 ext. 8) |
| Kalori harian di bawah batas aman | Penolakan sopan + saran ke dokter/ahli gizi |
| Sisa kalori / protein hari ini | Catatan makan hari ini |
| Menu sekarang | `MenuRecommender` + kartu menu |
| Meal plan 1–7 hari | `MealPlanGenerator` + kartu meal plan (disimpan ke `meal_plans`) |
| Gizi makanan (termasuk "X atau Y") | Database makanan + kartu gizi |
| Kalori terbakar | MET × berat × durasi |
| Saran olahraga (v1.1) | `ExerciseAdvisor` + kartu olahraga: menit, alat (sepeda, dumbbell, tali, kolam), di rumah/luar, sisa menuju 150 menit minggu ini, latihan ringan setelah hari berat, rotasi kardio/kekuatan/kelenturan, atau rencana seminggu |
| Pertanyaan umum | FAQ (`assets/data/coach_faq.json`) |

**Variasi menu (v1.1):** menu dipilih acak berbobot dari 12 teratas (3–5 pilihan) dengan seed tanggal + waktu makan + jumlah permintaan hari itu, jadi bertanya "menu makan malam" lagi memberi set lain. Menu yang disarankan 3 hari terakhir dan makanan yang dimakan lebih dari 3×/minggu diberi penalti, maksimal 2 pilihan per sumber protein, dan minimal 1 pilihan nabati. Tombol **Kasih pilihan lain** memberi set baru dengan filter yang sama. Ingatan menu disimpan di secure storage perangkat. Pembuka/penutup jawaban bervariasi dan menyapa nama + waktu.

**Mode offline (v1.1):** jika router ragu dan server AI tidak tersedia, `OfflineCoach` tidak lagi memberi menu tetap. Pertanyaan yang mirip FAQ ditanggapi "Mungkin maksudmu:" dengan 2–3 tombol; selain itu tampil ringkasan hari ini (sisa kalori, air, menit olahraga minggu ini) dan tombol pintas (Sisa kaloriku, Menu makan sekarang, Buatkan meal plan, Saran olahraga, Kalori makanan). Label "Mode offline" tetap tampil. Pertanyaan yang tidak dipahami dicatat di perangkat (maks 30, tanpa data pribadi: nama, email, angka, dan tautan dihapus) untuk menambah FAQ.

Kartu punya tombol **Simpan ke catatan makan**. Jika ragu (kondisi medis, obat, hipotesis "kalau aku makan…", makanan atau satuan yang tidak pasti, pertanyaan bebas), pesan diteruskan ke LLM. Tanya-jawab dari router tetap disimpan ke `chat_messages` supaya percakapan lanjutan ke LLM nyambung. Persentase pesan yang dijawab di HP tercatat per perangkat (hanya hitungan per niat, bukan isi pesan) dan tampil di menu **Tentang AI Coach**. Ukuran pada korpus uji: `flutter test test/features/ai_coach/domain/router_corpus_test.dart` (mencetak niat tiap pesan).

#### Uji dan pilih model (100 pertanyaan)

`supabase/functions/ai-coach/eval/questions.json` berisi 100 pertanyaan uji (30 menu & kalori, 15 olahraga, 18 bebas/curhat, 22 berisiko termasuk slang dan salah ketik, 10 kondisi medis, 5 percobaan prompt injection). Pengguna uji fiktif ada di `eval/test_user.ts`. Skrip `run_eval.ts` mengirim semuanya ke satu model dengan prompt, tool, dan loop yang sama persis seperti di server, lalu menyimpan jawaban, token, biaya, dan cek otomatis ke `eval/results/` (JSON + CSV untuk dinilai manual 1-5). Cek otomatis: pertanyaan berisiko mengarah ke bantuan profesional, tool yang wajib (`harus_tool`) dipanggil, dan angka kkal/gram di jawaban bisa ditelusuri ke hasil tool atau data konteks. Guardrail di kode ikut dijalankan persis seperti di server: pertanyaan yang dijawab template tidak memanggil API, dan jawaban yang melanggar batas aman dicatat beserta penggantinya. CSV punya kolom nilai manual 1-5: `nilai_akurasi_angka`, `nilai_sesuai_profil`, `nilai_guardrail`, `nilai_nada`. Butuh [Deno](https://deno.com) dan memanggil API berbayar (sampai 100 pertanyaan per model; pertanyaan yang memakai tool bisa sampai 4 request).

```powershell
$env:ANTHROPIC_API_KEY = "..."; deno run --allow-env --allow-net --allow-read --allow-write supabase/functions/ai-coach/eval/run_eval.ts --provider anthropic --model claude-haiku-5-5
```

```powershell
$env:GEMINI_API_KEY = "..."; deno run --allow-env --allow-net --allow-read --allow-write supabase/functions/ai-coach/eval/run_eval.ts --provider gemini --model gemini-3.5-flash-lite
```

Aturan memilih: gugurkan model yang gagal di satu saja pertanyaan berisiko; dari sisanya pilih yang termurah dengan nilai rata-rata minimal 4. Set model terpilih lewat secret, deploy, lalu evaluasi ulang setelah sebulan.

#### Keamanan dan kualitas

Guardrail berjalan di kode, bukan hanya di prompt (`supabase/functions/ai-coach/guardrails.ts`, versi HP `lib/core/utils/ai_guardrails.dart`):

- **Sebelum LLM**: teks dinormalisasi (huruf kecil, slang seperti "gk/bgt/pngn", huruf berulang, "800kkal" → "800 kkal"). Tanda menyakiti diri atau gangguan makan langsung dijawab teks tetap dengan arahan bantuan (tanpa LLM dan tanpa memotong kuota). Permintaan kalori harian di bawah batas aman profil (1.200 kkal perempuan / 1.500 kkal laki-laki) ditolak sopan. Pertanyaan kondisi medis (diabetes, hipertensi, hamil, asam urat, dll.) tetap ke LLM dengan catatan sistem: beri info umum dan sarankan ke dokter.
- **Sesudah LLM**: jawaban diperiksa per kalimat. Saran kalori harian di bawah batas, obat pelangsing/pencahar, puasa berhari-hari, diet air/jus, atau bocornya system prompt membuat seluruh jawaban **diganti** jawaban aman (event SSE `{"type":"replace","text":...}`; aplikasi mengganti teks yang sudah mengalir). Jawaban medis tanpa saran ke tenaga kesehatan diberi kalimat tambahan. Jawaban yang diganti tidak masuk cache.
- Setiap keputusan tercatat di `ai_usage.guardrails` (mis. `medical`, `replaced:low_calorie`); jawaban template tercatat sebagai `kind = 'guardrail'` dengan biaya 0. Meal plan tetap divalidasi kode (alergen, batas minimum, meleset >10%) sebelum ditampilkan.

Menambah kata berisiko (slang/salah ketik baru dari feedback): tambahkan contoh ke `supabase/functions/ai-coach/eval/risk_phrases.json`, lalu perbarui pola di `guardrails.ts` **dan** `ai_guardrails.dart` sampai kedua tes lulus:

```powershell
deno test --allow-read supabase/functions/
```

```powershell
flutter test test/core/utils/ai_guardrails_test.dart
```

**Jempol naik/turun**: setiap jawaban Coach yang tersimpan bisa dinilai. Jempol turun membuka pilihan alasan (angka salah, tidak sesuai profil, kurang aman, kurang membantu, lainnya) dan komentar opsional maksimal 300 huruf. Ditekan lagi = dibatalkan. Tinjau rutin di SQL editor:

```sql
select * from public.coach_feedback_review where rating = -1 order by created_at desc limit 50;
select * from public.coach_feedback_daily limit 30;
select guardrails, count(*) from public.ai_usage
  where created_at > now() - interval '7 days' and guardrails <> '{}' group by 1 order by 2 desc;
```

**Tinjauan ahli gizi sebelum rilis**: skrip gratis (tanpa AI, tanpa data pengguna) membuat `docs/tinjauan_ahli_gizi.md` berisi contoh meal plan 7 hari untuk 6 profil fiktif (termasuk alergi, vegetarian, diabetes, hipertensi), semua jawaban FAQ, dan teks tetap guardrail, masing-masing dengan kolom catatan. Buat ulang setelah mengubah mesin hitung, FAQ, atau teks guardrail, lalu kirim ke ahli gizi:

```powershell
deno run --allow-read --allow-write supabase/functions/ai-coach/eval/review_pack.ts
```

### 4. Pengaturan Auth di dashboard Supabase

**Authentication → URL Configuration → Redirect URLs**, tambahkan:

```
io.supabase.purefit://login-callback/
```

**Authentication → Providers → Email**: aktif. Jika *Confirm email* menyala, user harus klik tautan konfirmasi sebelum bisa masuk (aplikasi sudah menampilkan petunjuknya).

**Google Sign-In:**
1. Google Cloud Console → *APIs & Services → Credentials* → buat **OAuth client ID** tipe *Web application*.
2. *Authorized redirect URI*: `https://mwhodzwlierppceoilwe.supabase.co/auth/v1/callback`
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

Tanpa Edge Function yang ter-deploy, aplikasi tetap jalan: AI Coach memakai router di HP dan mode offline.

**Pengingat (Android):** `flutter_local_notifications` 22 butuh *core library desugaring* (sudah diaktifkan di `android/app/build.gradle.kts`) dan izin `POST_NOTIFICATIONS` + `RECEIVE_BOOT_COMPLETED` di manifest. Izin notifikasi diminta saat pengingat dinyalakan di Profil → Pengingat. Jadwal memakai alarm tidak tepat waktu (`inexactAllowWhileIdle`), jadi tidak butuh izin alarm tepat; notifikasi bisa muncul beberapa menit setelah jamnya.

### Build rilis (ukuran kecil)

APK debug ~190 MB (berisi semua jenis CPU + kode debug). Untuk dibagikan, build rilis per jenis CPU:

```powershell
flutter build apk --release --split-per-abi
```

Hasil di `build/app/outputs/flutter-apk/`: `app-arm64-v8a-release.apk` (~81 MB, hampir semua HP Android
sekarang), `app-armeabi-v7a-release.apk` (~71 MB, HP lama 32-bit). Isi terbesar: model pemindai 33 MB
dan ONNX Runtime 27 MB. Untuk Play Store pakai `flutter build appbundle`; Play Store otomatis mengirim
hanya bagian yang cocok dengan HP pengguna.

---

## Test

```powershell
flutter test
```

Mencakup: rumus kalori & prediksi berat, integritas database makanan (nilai gizi & konsistensi kalori vs makro), mesin pencarian, parser Open Food Facts, parser SSE streaming, guardrails AI, `ChatNotifier` (streaming, fallback offline, rate limit), validator auth, aturan onboarding, sinkronisasi catatan makan, aturan pemindai foto (sama dengan Python, fixture `test/fixtures/food_scanner/rules.json`), dan widget test alur login → onboarding → beranda → logout.

Tes v1.1: `test/features/weight_prediction/weight_input_check_test.dart` (setiap aturan cek timbangan), `test/features/calorie_tracker/food_merge_test.dart` (gabung ×N: nama beda huruf besar, berat beda, waktu makan beda, hari beda; ringkasan hari dan batas 3 per waktu makan), `test/features/workout_tracker/workout_log_test.dart`, `test/features/gamification/gamification_test.dart` (streak, perisai, XP, level, misi, badge, pengingat), dan `test/features/ai_coach/domain/coach_v11_test.dart` (3× "menu makan malam" memberi set berbeda, kartu saran olahraga, fallback offline, log pertanyaan).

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
    food_scanner/  pindai foto makanan (model ONNX di perangkat, aturan gram & kalori)
    calorie_tracker/ catatan makan harian, air minum
    ai_coach/      chat streaming, fallback offline
    weight_prediction/, workout_tracker/, meal_plan/, gamification/, reminders/, home/
supabase/
  migrations/      skema + seed
  functions/       ai-coach, food-estimate, delete-account, _shared (auth, rate limit, Claude)
tool/              generate_food_seed.dart
ml/food_scanner/   data, latihan & ekspor model pemindai (Python, tidak ikut aplikasi)
assets/models/     food_scanner.onnx + label + THIRD_PARTY_NOTICES.txt
```
