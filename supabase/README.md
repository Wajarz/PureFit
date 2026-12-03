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
| `seed.sql` | Data contoh khusus lokal (belum ada isinya) |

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

## Menjalankan di lokal

Yang dibutuhkan: Docker Desktop dan [Supabase CLI](https://supabase.com/docs/guides/local-development/cli/getting-started).

```powershell
supabase start        # menyalakan Supabase lokal + menjalankan semua migration
supabase db reset     # hapus & bangun ulang database lokal dari migration
supabase stop
```

Studio lokal tersedia di http://127.0.0.1:54323. Untuk menghubungkan aplikasi ke Supabase lokal dari emulator Android, isi `SUPABASE_URL=http://10.0.2.2:54321` di `.env`.

## Deploy ke project cloud

```powershell
supabase login
supabase link --project-ref <project-ref>   # project-ref ada di URL dashboard
supabase db push                            # kirim migration baru ke cloud
```

Sebelum `db push` pertama, pastikan project cloud belum punya tabel dengan nama yang sama. Kalau sudah ada tabel buatan manual, diskusikan dulu dengan tim.

## Mengubah skema

1. `supabase migration new nama_perubahan`
2. Tulis SQL di file baru tersebut. Jangan mengedit migration lama yang sudah di-push.
3. `supabase db reset` untuk mengetes di lokal.
4. Commit, lalu `supabase db push`.

## Yang masih perlu dikerjakan

- Verifikasi nilai gizi katalog makanan dengan TKPI, lalu set `is_verified = true`.
- Storage bucket untuk foto profil dan foto makanan.
- Edge Functions (misalnya proxy API nutrisi, notifikasi pengingat).
- CI/CD GitHub Actions untuk tes dan deploy migration otomatis.
