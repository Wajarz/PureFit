# Backend PureFit (Supabase)

Folder ini berisi seluruh backend PureFit dalam bentuk kode: skema database, aturan keamanan (RLS), trigger, dan fungsi RPC. Jangan mengubah struktur tabel lewat klik di Dashboard. Buat file migration baru supaya semua anggota tim punya database yang sama.

## Struktur

| File | Isi |
|---|---|
| `config.toml` | Konfigurasi Supabase lokal |
| `migrations/20261203100000_core_schema.sql` | Tabel `profiles`, `foods`, `food_logs`, `workouts`, `weight_logs` |
| `migrations/20261203100100_auth_and_targets.sql` | Trigger: profil otomatis saat sign up, hitung target kalori, isi gizi otomatis, sinkron berat badan |
| `migrations/20261203100200_rls_policies.sql` | Row Level Security: user hanya bisa mengakses datanya sendiri |
| `migrations/20261203100300_rpc_functions.sql` | Fungsi RPC: `get_daily_summary`, `get_calorie_history`, `search_foods` |
| `migrations/20261203100400_seed_foods.sql` | 44 makanan awal (nilai gizi masih perkiraan) |
| `migrations/20261203110000_storage_buckets.sql` | Bucket foto `avatars` & `food-photos`, aturan folder per user, kolom `food_logs.photo_path` |
| `functions/delete-account/` | Edge Function untuk menghapus akun beserta semua data & fotonya |
| `tests/database/*.test.sql` | Tes otomatis (pgTAP) untuk trigger, RPC, RLS, dan Storage |
| `seed.sql` | Data contoh khusus lokal (belum ada isinya) |

Workflow GitHub Actions ada di `.github/workflows/`:

| Workflow | Kapan jalan | Isi |
|---|---|---|
| `flutter-ci.yml` | Setiap PR & push ke `main` | `flutter analyze` + `flutter test` |
| `supabase-ci.yml` | PR/push yang mengubah `supabase/` | Jalankan semua migration, lint skema, tes pgTAP, cek Edge Functions |
| `supabase-deploy.yml` | **Manual** (tab Actions → Run workflow) | Kirim migration & Edge Functions ke project cloud |

## Tabel

```
auth.users (dikelola Supabase Auth)
   │ 1:1
profiles ─────────────┬──────────────┬───────────────┐
   │ 1:N              │ 1:N          │ 1:N           │ 1:N
food_logs ──N:1──> foods       workouts       weight_logs
                (global / custom)
```

- **profiles**: data tubuh, tujuan, dan target harian. Baris dibuat otomatis saat sign up. Kolom `daily_calorie_target`, `protein_target_g`, `carbs_target_g`, `fat_target_g` **dihitung oleh server** dengan rumus yang sama seperti `lib/core/utils/calorie_calculator.dart`. Target terisi begitu `gender`, `birth_date`, `height_cm`, `weight_kg`, `activity_level`, dan `goal_type` lengkap. Nilai target yang dikirim aplikasi akan diabaikan.
- **foods**: katalog makanan. `created_by = null` berarti katalog global (dibaca semua user), sedangkan yang berisi id user adalah makanan custom milik user tersebut.
- **food_logs**: catatan makan. Kalau `food_id` diisi, cukup kirim `food_id`, `meal_type`, dan `servings`; nama dan gizi diisi otomatis (gizi per porsi × servings). Untuk input manual, kosongkan `food_id` lalu kirim `food_name` dan `calories`.
- **workouts**: olahraga. `route` berisi array titik GPS, contohnya `[{"lat": -6.2, "lng": 106.8, "t": "..."}]`, untuk digambar dengan `flutter_map`.
- **weight_logs**: berat badan, maksimal satu catatan per hari. Catatan terbaru otomatis memperbarui `profiles.weight_kg`, lalu target kalori dihitung ulang.

Nilai yang diterima:

| Kolom | Nilai |
|---|---|
| `gender` | `male`, `female` |
| `activity_level` | `sedentary`, `lightly_active`, `moderately_active`, `very_active`, `extra_active` |
| `goal_type` | `weight_loss`, `maintain`, `weight_gain` |
| `meal_type` | `breakfast`, `lunch`, `dinner`, `snack` |
| `activity_type` | `running`, `walking`, `cycling`, `hiking`, `swimming`, `gym`, `other` |
| `timezone` | `Asia/Jakarta`, `Asia/Makassar`, `Asia/Jayapura` |

Kolom `log_date` dan `logged_on` otomatis berisi tanggal hari ini menurut zona waktu user, jadi tidak wajib dikirim.

## Contoh pemakaian dari Flutter

```dart
final supabase = Supabase.instance.client;

// Sign up (profil dibuat otomatis)
await supabase.auth.signUp(
  email: email, password: password, data: {'full_name': 'Budi'});

// Lengkapi profil -> target kalori langsung terhitung
final profile = await supabase.from('profiles').update({
  'gender': 'male',
  'birth_date': '2003-05-10',
  'height_cm': 170,
  'weight_kg': 70,
  'activity_level': 'moderately_active',
  'goal_type': 'weight_loss',
  'onboarding_completed': true,
}).eq('id', supabase.auth.currentUser!.id).select().single();
print(profile['daily_calorie_target']);

// Cari makanan
final foods = await supabase.rpc('search_foods', params: {'p_query': 'nasi'});

// Catat makan (gizi diisi otomatis)
await supabase.from('food_logs').insert({
  'food_id': foods[0]['id'], 'meal_type': 'lunch', 'servings': 1.5,
});

// Ringkasan hari ini (untuk dashboard)
final summary = await supabase.rpc('get_daily_summary');
// summary['remaining_calories'], summary['consumed']['protein_g'], ...

// Data grafik 7 hari
final history = await supabase.rpc('get_calorie_history',
  params: {'p_start': '2026-11-27', 'p_end': '2026-12-03'});
```

`remaining_calories` = target − kalori dimakan + kalori terbakar olahraga.

### Foto (Storage)

File **wajib** disimpan di folder bernama id user. Kalau tidak, upload akan ditolak.

```dart
final uid = supabase.auth.currentUser!.id;

// Foto profil (bucket public, maks 2 MB, jpg/png/webp)
await supabase.storage.from('avatars').upload('$uid/avatar.jpg', file,
    fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'));
final url = supabase.storage.from('avatars').getPublicUrl('$uid/avatar.jpg');
await supabase.from('profiles').update({'avatar_url': url}).eq('id', uid);

// Foto makanan (bucket private, maks 5 MB) -> simpan path-nya di food_logs
final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.jpg';
await supabase.storage.from('food-photos').upload(path, file);
await supabase.from('food_logs').insert({
  'food_id': 9, 'meal_type': 'lunch', 'photo_path': path,
});
// Menampilkan foto private: buat link sementara (berlaku 1 jam)
final signedUrl = await supabase.storage.from('food-photos').createSignedUrl(path, 3600);
```

### Hapus akun

Google Play mewajibkan fitur hapus akun di dalam aplikasi. Fungsi ini menghapus akun, semua data tabel, dan semua foto milik user:

```dart
await supabase.functions.invoke('delete-account', body: {'confirm': true});
await supabase.auth.signOut();
```

## Tes otomatis

Tes ada di `tests/database/`, ditulis dengan [pgTAP](https://pgtap.org/). Setiap tes berjalan di dalam transaksi yang di-rollback, jadi tidak meninggalkan data.

```powershell
supabase db start   # atau supabase start
supabase test db
```

Tes yang sama dijalankan otomatis oleh GitHub Actions (`supabase-ci.yml`) setiap ada PR yang mengubah folder `supabase/`. Kalau kamu menambah fitur backend, tambahkan juga tesnya.

## Menjalankan di lokal

Yang dibutuhkan: Docker Desktop dan [Supabase CLI](https://supabase.com/docs/guides/local-development/cli/getting-started).

```powershell
supabase start        # menyalakan Supabase lokal + menjalankan semua migration
supabase db reset     # hapus & bangun ulang database lokal dari migration
supabase stop
```

Studio lokal tersedia di http://127.0.0.1:54323. Untuk menghubungkan aplikasi ke Supabase lokal dari emulator Android, isi `SUPABASE_URL=http://10.0.2.2:54321` di `.env`.

## Deploy ke project cloud

### Lewat GitHub Actions (disarankan)

1. Isi 3 secrets di GitHub: **Settings → Secrets and variables → Actions → New repository secret**
   - `SUPABASE_ACCESS_TOKEN`: dashboard Supabase → avatar kanan atas → **Account → Access Tokens**
   - `SUPABASE_PROJECT_ID`: project ref, yaitu bagian `xxxx` dari `https://xxxx.supabase.co`
   - `SUPABASE_DB_PASSWORD`: password database yang dibuat saat membuat project
2. Buka tab **Actions → Supabase Deploy → Run workflow**.
   - Biarkan `dry_run` tercentang dulu untuk melihat migration apa saja yang akan dikirim, tanpa mengubah apa pun.
   - Kalau sudah yakin, jalankan lagi dengan `dry_run` tidak dicentang.

### Lewat laptop

```powershell
supabase login
supabase link --project-ref <project-ref>   # project-ref ada di URL dashboard
supabase db push                            # kirim migration baru ke cloud
supabase functions deploy                   # kirim Edge Functions
```

Sebelum `db push` pertama, pastikan project cloud belum punya tabel dengan nama yang sama. Kalau sudah ada tabel buatan manual, diskusikan dulu dengan tim.

## Mengubah skema

1. `supabase migration new nama_perubahan`
2. Tulis SQL di file baru tersebut. Jangan mengedit migration lama yang sudah di-push.
3. `supabase db reset` untuk mengetes di lokal.
4. Commit, lalu `supabase db push`.

## Yang masih perlu dikerjakan

- Verifikasi nilai gizi katalog makanan dengan TKPI, lalu set `is_verified = true`.
- Proxy API nutrisi eksternal (perlu memilih penyedia API dulu).
- Notifikasi pengingat (perlu project Firebase Cloud Messaging).
