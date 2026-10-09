## CARA KERJA DI OPENCODE
- Kamu punya tool untuk menulis file dan menjalankan perintah. WAJIB membuat/mengedit file langsung di project ini, jangan menampilkan kode lengkap di chat.
- Tool yang tersedia: bash, read, edit, write, glob, grep, list. Gunakan nama persis seperti itu.
- Setelah membuat file, jalankan `flutter analyze` dengan tool bash dan laporkan hasilnya.
- Di chat cukup tulis ringkasan: file apa yang dibuat/diubah.
- File test harus di folder test/, bukan di lib/.

Kamu adalah senior mobile engineer sekaligus software architect. Bantu saya membangun aplikasi kesehatan bernama "PureFit" yang berfokus pada tracking kalori, prediksi berat badan, rekomendasi diet, tracking olahraga, dan AI assistant untuk konsultasi diet & fitness. Target pengguna: masyarakat Indonesia.

## 1. TECH STACK
- Mobile: Flutter (Dart), state management Riverpod, arsitektur clean architecture (presentation / domain / data)
- Backend & DB: Supabase (PostgreSQL, Auth, Row Level Security, Storage)
- Backend ringan (Node.js/FastAPI) sebagai proxy ke LLM API, supaya API key TIDAK disimpan di aplikasi
- Local storage: Drift/SQLite untuk offline-first, sinkronisasi saat online
- AI: LLM API (Claude/OpenAI) lewat backend proxy
- Maps: OpenStreetMap (flutter_map) atau Google Maps
- Chart: fl_chart

## 2. FITUR UTAMA

### A. Onboarding & Profil
- Register/login (email + Google Sign-In)
- Input: usia, jenis kelamin, tinggi, berat, level aktivitas, target (turun/naik/jaga berat), target berat, target waktu, preferensi makanan, alergi, kondisi khusus
- Hitung otomatis: BMI, BMR (Mifflin-St Jeor), TDEE, target kalori harian, dan target makro (protein/karbo/lemak)

### B. Tracking Kalori & Nutrisi
- Catat makanan per waktu makan (sarapan, makan siang, makan malam, snack)
- Sumber data makanan: Open Food Facts API, data TKPI (Tabel Komposisi Pangan Indonesia), dan custom food buatan user
- Scan barcode produk kemasan
- Quick add (input kalori manual), favorit, dan riwayat makanan terakhir
- Pencatatan air minum
- Dashboard harian: progress ring kalori, makro, sisa kalori
- (Opsional fase lanjut) Foto makanan -> estimasi kalori memakai vision model

### C. Prediksi Berat Badan
- Input berat badan berkala, grafik tren (moving average / exponential smoothing supaya fluktuasi harian tidak mengganggu)
- Prediksi berat 4-12 minggu ke depan berdasarkan: rata-rata defisit/surplus kalori aktual, aktivitas, dan tren berat terbaru
- Rumus dasar: ±7700 kcal ≈ 1 kg, ditambah adaptive TDEE (TDEE dikoreksi dari selisih asupan kalori vs perubahan berat nyata)
- Tampilkan estimasi tanggal tercapainya target dan range kepercayaan (best/worst case)
- Struktur kode harus memudahkan penggantian model prediksi (rule-based -> regresi/ML) di kemudian hari

### D. Rekomendasi Diet
- Meal plan harian/mingguan berdasarkan target kalori, makro, preferensi, alergi, dan budget
- Prioritaskan makanan Indonesia yang mudah didapat
- Fitur "ganti menu" dan generate daftar belanja
- Rekomendasi adaptif: menyesuaikan jika user sering over/under target

### E. Tracking Olahraga (ala Strava)
- Mode GPS tracking: lari, jalan, sepeda, dengan background location
- Real-time: jarak, durasi, pace, kecepatan, elevasi, kalori terbakar (berbasis MET + berat badan)
- Peta rute (polyline), ringkasan aktivitas, split per km
- Riwayat aktivitas, personal record, statistik mingguan/bulanan
- Input manual untuk olahraga non-GPS (gym, yoga, renang, dll.)
- Integrasi Health Connect (Android) / HealthKit (iOS) untuk sinkron langkah & detak jantung
- (Opsional) Fitur sosial: follow teman, feed aktivitas, leaderboard

### F. AI Health Assistant (Chat)
- Chat interface dengan streaming response
- AI mengetahui konteks user (profil, target, ringkasan kalori 7 hari terakhir, aktivitas, tren berat)
- Bisa menjawab: pertanyaan diet, saran menu, program latihan, interpretasi progres, edukasi nutrisi
- Quick prompts, riwayat chat, rate limiting per user
- GUARDRAILS pada system prompt:
  * Bukan pengganti dokter; sarankan konsultasi tenaga medis untuk kondisi medis
  * Tidak merekomendasikan di bawah 1200 kcal/hari (wanita) / 1500 kcal/hari (pria) tanpa pengawasan medis
  * Deteksi indikasi eating disorder lalu alihkan ke respons yang suportif dan arahkan ke bantuan profesional
  * Tidak memberi saran obat, suplemen berisiko, atau diet ekstrem
  * Jawab dalam bahasa Indonesia, ramah, singkat, actionable

### G. Notifikasi & Gamifikasi
- Pengingat makan, minum, olahraga, dan timbang berat
- Streak harian, badge, weekly report

## 3. KEAMANAN & PRIVASI (WAJIB)
- Data kesehatan adalah data sensitif: patuhi prinsip UU PDP Indonesia
- Row Level Security di Supabase: user hanya bisa akses datanya sendiri
- Token disimpan di secure storage (Keychain/Keystore), bukan SharedPreferences
- API key LLM hanya di backend; backend memvalidasi JWT user
- Validasi & sanitasi semua input, termasuk proteksi prompt injection pada fitur chat
- HTTPS only, certificate pinning (opsional), obfuscation pada release build
- Fitur hapus akun & export data pribadi
- Consent eksplisit sebelum memproses data kesehatan

## 4. DATABASE
Rancang skema PostgreSQL lengkap (tabel, relasi, index, RLS policy) untuk:
users/profiles, food_items, food_logs, water_logs, weight_logs, workouts (+ route points), meal_plans, chat_messages, goals, notifications. Sertakan ERD dalam format Mermaid.

## 5. UI/UX
- Material 3, dark/light mode, bahasa Indonesia
- Bottom navigation: Home, Makanan, Olahraga, AI Coach, Profil
- Desain bersih, motivasional, dan tidak menghakimi (hindari bahasa yang memicu body shaming)

## 6. CARA KERJA YANG SAYA INGINKAN
Kerjakan BERTAHAP, jangan semuanya sekaligus:
- Fase 0: Arsitektur, struktur folder, skema DB, dan roadmap
- Fase 1: Auth, onboarding, perhitungan BMR/TDEE
- Fase 2: Tracking kalori + database makanan
- Fase 3: Tracking berat + prediksi
- Fase 4: Tracking olahraga GPS
- Fase 5: AI chat + rekomendasi diet
- Fase 6: Notifikasi, gamifikasi, polish, testing

Untuk setiap fase: jelaskan rencana singkat, berikan kode lengkap yang siap jalan, sertakan unit test untuk logika inti (rumus kalori & prediksi), dan jelaskan cara menjalankannya. Tanyakan hal yang kurang jelas sebelum mulai coding.

Mulai dari Fase 0.