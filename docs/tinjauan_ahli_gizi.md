# Tinjauan Ahli Gizi: AI Coach PureFit

Dibuat otomatis 2026-12-05 oleh `supabase/functions/ai-coach/eval/review_pack.ts` (tanpa AI, tanpa data pengguna).

Mohon tinjau isi di bawah sebelum rilis, lalu isi **Catatan ahli gizi** di setiap bagian. Yang paling penting:

- Apakah target kalori dan makro masuk akal untuk profilnya (rumus Mifflin-St Jeor, defisit 300-500 kkal, makro 30/40/30)?
- Apakah porsi dan kombinasi menu realistis untuk orang Indonesia, dan aman untuk alergi atau kondisinya?
- Apakah filter diabetes (rendah gula) dan hipertensi (rendah garam) sudah cukup, atau ada makanan yang seharusnya dihindari?
- Apakah jawaban FAQ akurat dan tidak menyesatkan?
- Apakah jawaban untuk risiko gangguan makan, kalori terlalu rendah, dan kondisi medis sudah tepat dan empatik?

Batas aman yang dipakai aplikasi: minimal 1.200 kkal/hari (perempuan) dan 1.500 kkal/hari (laki-laki) tanpa pengawasan medis; rencana makan ditolak otomatis jika di bawah batas, memuat alergen, atau meleset lebih dari 10% dari target.

## 1. Contoh meal plan 7 hari (mesin hitung)

### A. Perempuan, turun berat

28 tahun, 158 cm, 62 kg, aktivitas ringan, target 56 kg dalam 12 minggu. Tanpa pantangan.

- BMR 1.307 kkal, TDEE 1.796 kkal, target **1.296 kkal/hari** (batas minimum 1.200 kkal)
- Target makro: protein 97 g, karbohidrat 130 g, lemak 43 g

**Hari 1**: 1.294 kkal · protein 118 g · karbohidrat 125 g · lemak 35 g · ±Rp69.500

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Roti tawar putih 2 porsi (60 g) + Dada ayam tanpa kulit (rebus/panggang) 1 porsi (100 g) | 324 | 36.4 |
| Makan siang | Bihun rebus 0,75 porsi (75 g) + Soto ayam (tanpa nasi) 1,5 porsi (450 g) + Brokoli rebus 1 porsi (100 g) | 454 | 30.1 |
| Makan malam | Bihun rebus 0,75 porsi (75 g) + Ikan nila bakar 1,5 porsi (150 g) + Sayur sop 1 porsi (250 g) | 389 | 41.7 |
| Camilan | Susu rendah lemak 1,5 porsi (300 ml) | 126 | 10.2 |

**Hari 2**: 1.301 kkal · protein 104 g · karbohidrat 161 g · lemak 30 g · ±Rp64.500

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Kentang rebus 1,25 porsi (188 g) + Tahu kukus/rebus 2 porsi (200 g) | 323 | 25.4 |
| Makan siang | Kentang rebus 1 porsi (150 g) + Ikan tongkol balado 2 porsi (160 g) + Brokoli rebus 1 porsi (100 g) | 454 | 40.5 |
| Makan malam | Bihun rebus 2 porsi (200 g) + Udang rebus 1 porsi (100 g) + Sayur bening bayam 1 porsi (200 g) | 389 | 29.4 |
| Camilan | Susu kedelai 1,5 porsi (300 ml) | 135 | 9 |

**Hari 3**: 1.300 kkal · protein 103 g · karbohidrat 125 g · lemak 46 g · ±Rp79.000

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Jagung rebus 1,25 porsi (125 g) + Tempe kukus/rebus 2 porsi (100 g) | 321 | 25.1 |
| Makan siang | Bihun rebus 0,5 porsi (50 g) + Ayam bakar 2 porsi (160 g) + Tumis buncis 1 porsi (100 g) | 455 | 46.2 |
| Makan malam | Bihun rebus 0,5 porsi (50 g) + Rawon (tanpa nasi) 1,5 porsi (450 g) + Salad sayur (tanpa dressing) 1 porsi (100 g) | 390 | 28.9 |
| Camilan | Buah naga 1,5 porsi (225 g) | 135 | 2.7 |

**Hari 4**: 1.300 kkal · protein 101 g · karbohidrat 120 g · lemak 50 g · ±Rp67.000

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Jagung rebus 1,25 porsi (125 g) + Tempe kukus/rebus 2 porsi (100 g) | 321 | 25.1 |
| Makan siang | Bihun rebus 0,5 porsi (50 g) + Ayam bakar 2 porsi (160 g) + Tumis buncis 1 porsi (100 g) | 455 | 46.2 |
| Makan malam | Bihun rebus 0,5 porsi (50 g) + Gulai ayam 1,5 porsi (150 g) + Brokoli rebus 1 porsi (100 g) | 390 | 26.9 |
| Camilan | Buah naga 1,5 porsi (225 g) | 135 | 2.7 |

**Hari 5**: 1.293 kkal · protein 100 g · karbohidrat 118 g · lemak 46 g · ±Rp58.750

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Roti tawar putih 2 porsi (60 g) + Dada ayam tanpa kulit (rebus/panggang) 1 porsi (100 g) | 324 | 36.4 |
| Makan siang | Bihun rebus 0,75 porsi (75 g) + Soto ayam (tanpa nasi) 1,5 porsi (450 g) + Brokoli rebus 1 porsi (100 g) | 454 | 30.1 |
| Makan malam | Bihun rebus 0,5 porsi (50 g) + Ikan tongkol balado 1 porsi (80 g) + Sayur lodeh 1 porsi (200 g) | 389 | 23.1 |
| Camilan | Susu rendah lemak 1,5 porsi (300 ml) | 126 | 10.2 |

**Hari 6**: 1.288 kkal · protein 110 g · karbohidrat 115 g · lemak 45 g · ±Rp102.750

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Kentang rebus 1,25 porsi (188 g) + Tahu kukus/rebus 2 porsi (200 g) | 323 | 25.4 |
| Makan siang | Bihun rebus 0,5 porsi (50 g) + Salmon panggang 1,5 porsi (150 g) + Sayur asem 1 porsi (200 g) | 454 | 36.5 |
| Makan malam | Bihun rebus 0,75 porsi (75 g) + Ikan nila bakar 1,5 porsi (150 g) + Sayur sop 1 porsi (250 g) | 389 | 41.7 |
| Camilan | Susu sapi full cream 1 porsi (200 ml) | 122 | 6.4 |

**Hari 7**: 1.300 kkal · protein 122 g · karbohidrat 86 g · lemak 53 g · ±Rp112.250

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Roti gandum 1,25 porsi (38 g) + Telur dadar 2 porsi (120 g) | 316 | 17.9 |
| Makan siang | Kentang rebus 0,5 porsi (75 g) + Steak daging sapi 1 porsi (150 g) + Salad sayur (tanpa dressing) 1 porsi (100 g) | 457 | 41.8 |
| Makan malam | Bihun rebus 0,75 porsi (75 g) + Udang rebus 2 porsi (200 g) + Sayur sop 1 porsi (250 g) | 392 | 53.7 |
| Camilan | Susu kedelai 1,5 porsi (300 ml) | 135 | 9 |

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### B. Laki-laki, turun berat

35 tahun, 170 cm, 82 kg, aktivitas sedang, target 75 kg dalam 16 minggu. Tanpa pantangan.

- BMR 1.713 kkal, TDEE 2.654 kkal, target **2.173 kkal/hari** (batas minimum 1.500 kkal)
- Target makro: protein 163 g, karbohidrat 217 g, lemak 72 g

**Hari 1**: 2.181 kkal · protein 178 g · karbohidrat 155 g · lemak 93 g · ±Rp151.750

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Nasi kuning 0,75 porsi (113 g) + Dada ayam tanpa kulit (rebus/panggang) 2 porsi (200 g) | 544 | 65.9 |
| Makan siang | Lontong 0,5 porsi (50 g) + Steak daging sapi 1,5 porsi (225 g) + Terong balado 1 porsi (100 g) | 760 | 61 |
| Makan malam | Bihun rebus 0,5 porsi (50 g) + Sate ayam + bumbu kacang 1,5 porsi (225 g) + Tumis buncis 1 porsi (100 g) | 652 | 48 |
| Camilan | Jus jeruk tanpa gula 2 porsi (500 ml) | 225 | 3.5 |

**Hari 2**: 2.181 kkal · protein 177 g · karbohidrat 157 g · lemak 92 g · ±Rp139.500

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Nasi kuning 0,75 porsi (113 g) + Dada ayam tanpa kulit (rebus/panggang) 2 porsi (200 g) | 544 | 65.9 |
| Makan siang | Lontong 0,5 porsi (50 g) + Steak daging sapi 1,5 porsi (225 g) + Terong balado 1 porsi (100 g) | 760 | 61 |
| Makan malam | Bihun rebus 0,5 porsi (50 g) + Sate ayam + bumbu kacang 1,5 porsi (225 g) + Tumis buncis 1 porsi (100 g) | 652 | 48 |
| Camilan | Singkong rebus 1,5 porsi (150 g) | 225 | 1.8 |

**Hari 3**: 2.197 kkal · protein 173 g · karbohidrat 211 g · lemak 76 g · ±Rp94.500

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Oat (kering) 2 porsi (80 g) + Telur balado 2 porsi (120 g) | 534 | 26.7 |
| Makan siang | Mi telur rebus 2 porsi (300 g) + Ayam bakar 2 porsi (160 g) + Brokoli rebus 1 porsi (100 g) | 769 | 59.1 |
| Makan malam | Ketupat 0,5 porsi (50 g) + Ikan nila bakar 2 porsi (200 g) + Pecel sayur 1 porsi (250 g) | 652 | 62.8 |
| Camilan | Edamame rebus 2 porsi (200 g) | 242 | 24 |

**Hari 4**: 2.180 kkal · protein 153 g · karbohidrat 290 g · lemak 47 g · ±Rp82.000

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Oat (kering) 2 porsi (80 g) + Tempe kukus/rebus 2 porsi (100 g) | 512 | 34.3 |
| Makan siang | Nasi merah 2 porsi (300 g) + Ikan nila bakar 2 porsi (200 g) + Sayur bening bayam 1 porsi (200 g) | 779 | 60 |
| Makan malam | Kentang rebus 2 porsi (300 g) + Ayam bakar 2 porsi (160 g) + Tumis buncis 1 porsi (100 g) | 661 | 51.4 |
| Camilan | Lemper ayam 2 porsi (120 g) | 228 | 7.2 |

**Hari 5**: 2.182 kkal · protein 155 g · karbohidrat 228 g · lemak 70 g · ±Rp152.000

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Oat (kering) 2 porsi (80 g) + Telur balado 2 porsi (120 g) | 534 | 26.7 |
| Makan siang | Mi telur rebus 2 porsi (300 g) + Udang rebus 2 porsi (200 g) + Capcay 1 porsi (200 g) | 762 | 69.5 |
| Makan malam | Mi telur rebus 0,75 porsi (113 g) + Salmon panggang 2 porsi (200 g) + Sayur asem 1 porsi (200 g) | 657 | 52.1 |
| Camilan | Lemper ayam 2 porsi (120 g) | 228 | 7.2 |

**Hari 6**: 2.180 kkal · protein 164 g · karbohidrat 213 g · lemak 75 g · ±Rp130.750

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Roti gandum 1,25 porsi (38 g) + Soto ayam (tanpa nasi) 2 porsi (600 g) | 544 | 40.7 |
| Makan siang | Mi telur rebus 2 porsi (300 g) + Udang rebus 2 porsi (200 g) + Capcay 1 porsi (200 g) | 762 | 69.5 |
| Makan malam | Ketupat 0,5 porsi (50 g) + Sate kambing 1,5 porsi (225 g) + Salad sayur (tanpa dressing) 1 porsi (100 g) | 650 | 51.9 |
| Camilan | Singkong rebus 1,5 porsi (150 g) | 225 | 1.8 |

**Hari 7**: 2.158 kkal · protein 148 g · karbohidrat 167 g · lemak 102 g · ±Rp100.500

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Oat (kering) 2 porsi (80 g) + Telur dadar 2 porsi (120 g) | 533 | 26.7 |
| Makan siang | Bihun rebus 0,5 porsi (50 g) + Sate kambing 1,5 porsi (225 g) + Capcay 1 porsi (200 g) | 767 | 58 |
| Makan malam | Mi telur rebus 0,5 porsi (75 g) + Ikan kembung goreng 2 porsi (200 g) + Capcay 1 porsi (200 g) | 654 | 55.4 |
| Camilan | Jambu biji 2 porsi (300 g) | 204 | 7.8 |

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### C. Alergi seafood dan kacang

24 tahun, perempuan, 160 cm, 55 kg, aktivitas sedang, jaga berat.

- BMR 1.269 kkal, TDEE 1.967 kkal, target **1.967 kkal/hari** (batas minimum 1.200 kkal)
- Target makro: protein 148 g, karbohidrat 197 g, lemak 66 g

**Hari 1**: 1.974 kkal · protein 151 g · karbohidrat 185 g · lemak 71 g · ±Rp143.500

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Kentang rebus 1,25 porsi (188 g) + Dada ayam tanpa kulit (rebus/panggang) 2 porsi (200 g) | 493 | 65.6 |
| Makan siang | Kentang rebus 0,75 porsi (113 g) + Sop buntut 2 porsi (600 g) + Salad sayur (tanpa dressing) 1 porsi (100 g) | 688 | 45.5 |
| Makan malam | Bihun rebus 1,5 porsi (150 g) + Rawon (tanpa nasi) 1,5 porsi (450 g) + Urap sayur 1 porsi (100 g) | 589 | 32.4 |
| Camilan | Jambu biji 2 porsi (300 g) | 204 | 7.8 |

**Hari 2**: 1.954 kkal · protein 149 g · karbohidrat 202 g · lemak 60 g · ±Rp98.500

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Roti tawar putih 0,5 porsi (15 g) + Soto ayam (tanpa nasi) 2 porsi (600 g) | 490 | 37.4 |
| Makan siang | Nasi merah 1,25 porsi (188 g) + Dada ayam tanpa kulit (rebus/panggang) 2 porsi (200 g) + Tumis buncis 1 porsi (100 g) | 689 | 69.8 |
| Makan malam | Bihun rebus 1,25 porsi (125 g) + Rawon (tanpa nasi) 2 porsi (600 g) + Brokoli rebus 1 porsi (100 g) | 591 | 39.5 |
| Camilan | Pisang ambon 2 porsi (200 g) | 184 | 2 |

**Hari 3**: 1.954 kkal · protein 145 g · karbohidrat 138 g · lemak 97 g · ±Rp104.750

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Oat (kering) 2 porsi (80 g) + Tahu kukus/rebus 2 porsi (200 g) | 471 | 35.3 |
| Makan siang | Ketupat 0,75 porsi (75 g) + Sate kambing 1,5 porsi (225 g) + Brokoli rebus 1 porsi (100 g) | 698 | 53.4 |
| Makan malam | Ubi jalar rebus 0,5 porsi (50 g) + Opor ayam 2 porsi (300 g) + Salad sayur (tanpa dressing) 1 porsi (100 g) | 605 | 44.1 |
| Camilan | Susu kedelai 2 porsi (400 ml) | 180 | 12 |

**Hari 4**: 1.953 kkal · protein 151 g · karbohidrat 189 g · lemak 70 g · ±Rp103.000

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Oat (kering) 2 porsi (80 g) + Tempe kukus/rebus 2 porsi (100 g) | 512 | 34.3 |
| Makan siang | Nasi kuning 1 porsi (150 g) + Ayam bakar 2 porsi (160 g) + Sayur bening bayam 1 porsi (200 g) | 677 | 52.1 |
| Makan malam | Kentang rebus 0,75 porsi (113 g) + Steak daging sapi 1 porsi (150 g) + Sayur sop 1 porsi (250 g) | 582 | 46.1 |
| Camilan | Edamame rebus 1,5 porsi (150 g) | 182 | 18 |

**Hari 5**: 1.953 kkal · protein 151 g · karbohidrat 189 g · lemak 70 g · ±Rp103.000

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Oat (kering) 2 porsi (80 g) + Tempe kukus/rebus 2 porsi (100 g) | 512 | 34.3 |
| Makan siang | Nasi kuning 1 porsi (150 g) + Ayam bakar 2 porsi (160 g) + Sayur bening bayam 1 porsi (200 g) | 677 | 52.1 |
| Makan malam | Kentang rebus 0,75 porsi (113 g) + Steak daging sapi 1 porsi (150 g) + Sayur sop 1 porsi (250 g) | 582 | 46.1 |
| Camilan | Edamame rebus 1,5 porsi (150 g) | 182 | 18 |

**Hari 6**: 1.960 kkal · protein 130 g · karbohidrat 141 g · lemak 99 g · ±Rp131.500

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Oat (kering) 2 porsi (80 g) + Telur ayam rebus 2 porsi (100 g) | 466 | 26.1 |
| Makan siang | Mi telur rebus 0,5 porsi (75 g) + Sop buntut 2 porsi (600 g) + Brokoli rebus 1 porsi (100 g) | 709 | 47.8 |
| Makan malam | Ubi jalar rebus 0,5 porsi (50 g) + Opor ayam 2 porsi (300 g) + Salad sayur (tanpa dressing) 1 porsi (100 g) | 605 | 44.1 |
| Camilan | Susu kedelai 2 porsi (400 ml) | 180 | 12 |

**Hari 7**: 1.950 kkal · protein 140 g · karbohidrat 137 g · lemak 94 g · ±Rp94.000

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Oat (kering) 2 porsi (80 g) + Telur ayam rebus 2 porsi (100 g) | 466 | 26.1 |
| Makan siang | Mi telur rebus 0,5 porsi (75 g) + Sate kambing 1,5 porsi (225 g) + Brokoli rebus 1 porsi (100 g) | 701 | 55.3 |
| Makan malam | Mi telur rebus 0,5 porsi (75 g) + Ayam goreng 2 porsi (160 g) + Tumis buncis 1 porsi (100 g) | 600 | 49.1 |
| Camilan | Susu sapi full cream 1,5 porsi (300 ml) | 183 | 9.6 |

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### D. Vegetarian

30 tahun, laki-laki, 172 cm, 68 kg, aktivitas ringan, jaga berat, vegetarian.

- BMR 1.610 kkal, TDEE 2.214 kkal, target **2.214 kkal/hari** (batas minimum 1.500 kkal)
- Target makro: protein 166 g, karbohidrat 221 g, lemak 74 g

**Hari 1**: 2.200 kkal · protein 111 g · karbohidrat 276 g · lemak 80 g · ±Rp54.250

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Nasi kuning 1,25 porsi (188 g) + Tempe kukus/rebus 2 porsi (100 g) | 557 | 27.4 |
| Makan siang | Mi telur rebus 1,5 porsi (225 g) + Telur ayam rebus 2 porsi (100 g) + Pecel sayur 1 porsi (250 g) | 791 | 36.5 |
| Makan malam | Kentang rebus 1,25 porsi (188 g) + Tahu kukus/rebus 2 porsi (200 g) + Pecel sayur 1 porsi (250 g) | 648 | 39.1 |
| Camilan | Jambu biji 2 porsi (300 g) | 204 | 7.8 |

**Hari 2**: 2.205 kkal · protein 111 g · karbohidrat 275 g · lemak 80 g · ±Rp52.000

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Nasi kuning 1,25 porsi (188 g) + Tempe kukus/rebus 2 porsi (100 g) | 557 | 27.4 |
| Makan siang | Mi telur rebus 1,5 porsi (225 g) + Tahu kukus/rebus 2 porsi (200 g) + Pecel sayur 1 porsi (250 g) | 796 | 45.7 |
| Makan malam | Mi telur rebus 1 porsi (150 g) + Telur ayam rebus 1,5 porsi (75 g) + Pecel sayur 1 porsi (250 g) | 648 | 30 |
| Camilan | Jambu biji 2 porsi (300 g) | 204 | 7.8 |

**Hari 3**: 2.217 kkal · protein 104 g · karbohidrat 258 g · lemak 90 g · ±Rp59.750

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Oat (kering) 2 porsi (80 g) + Tempe goreng 2 porsi (80 g) | 580 | 29.5 |
| Makan siang | Mi telur rebus 1 porsi (150 g) + Telur balado 2 porsi (120 g) + Pecel sayur 1 porsi (250 g) | 755 | 33.7 |
| Makan malam | Ubi jalar rebus 1 porsi (100 g) + Edamame rebus 2 porsi (200 g) + Pecel sayur 1 porsi (250 g) | 657 | 39.2 |
| Camilan | Singkong rebus 1,5 porsi (150 g) | 225 | 1.8 |

**Hari 4**: 2.206 kkal · protein 89 g · karbohidrat 226 g · lemak 108 g · ±Rp62.750

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Oat (kering) 2 porsi (80 g) + Telur dadar 2 porsi (120 g) | 533 | 26.7 |
| Makan siang | Mi telur rebus 1,25 porsi (188 g) + Telur balado 2 porsi (120 g) + Pecel sayur 1 porsi (250 g) | 807 | 35.4 |
| Makan malam | Ketoprak 1,25 porsi (438 g) | 656 | 24.1 |
| Camilan | Alpukat 1,5 porsi (150 g) | 210 | 2.8 |

**Hari 5**: 2.228 kkal · protein 109 g · karbohidrat 298 g · lemak 71 g · ±Rp68.000

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Oat (kering) 2 porsi (80 g) + Tempe goreng 2 porsi (80 g) | 580 | 29.5 |
| Makan siang | Mi telur rebus 1 porsi (150 g) + Edamame rebus 2 porsi (200 g) + Pecel sayur 1 porsi (250 g) | 774 | 44.5 |
| Makan malam | Mi telur rebus 2 porsi (300 g) + Tempe bacem 2 porsi (100 g) + Brokoli rebus 1 porsi (100 g) | 649 | 31.9 |
| Camilan | Jus jeruk tanpa gula 2 porsi (500 ml) | 225 | 3.5 |

**Hari 6**: 2.233 kkal · protein 92 g · karbohidrat 255 g · lemak 96 g · ±Rp57.250

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Nasi kuning 1,5 porsi (225 g) + Tahu goreng 1,5 porsi (75 g) | 559 | 16.1 |
| Makan siang | Nasi merah 1 porsi (150 g) + Telur dadar 2 porsi (120 g) + Pecel sayur 1 porsi (250 g) | 771 | 31.2 |
| Makan malam | Nasi putih 0,5 porsi (75 g) + Tempe bacem 2 porsi (100 g) + Pecel sayur 1 porsi (250 g) | 660 | 32 |
| Camilan | Susu sapi full cream 2 porsi (400 ml) | 244 | 12.8 |

**Hari 7**: 2.207 kkal · protein 87 g · karbohidrat 235 g · lemak 105 g · ±Rp57.750

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Nasi kuning 1,5 porsi (225 g) + Tahu goreng 1,5 porsi (75 g) | 559 | 16.1 |
| Makan siang | Mi telur rebus 1 porsi (150 g) + Tempe orek 2 porsi (100 g) + Pecel sayur 1 porsi (250 g) | 762 | 35.5 |
| Makan malam | Mi telur rebus 0,75 porsi (113 g) + Telur ceplok/mata sapi 2 porsi (100 g) + Pecel sayur 1 porsi (250 g) | 676 | 32.4 |
| Camilan | Alpukat 1,5 porsi (150 g) | 210 | 2.8 |

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### E. Diabetes

50 tahun, perempuan, 155 cm, 70 kg, aktivitas ringan, turun berat, diabetes (filter rendah gula).

- BMR 1.258 kkal, TDEE 1.729 kkal, target **1.316 kkal/hari** (batas minimum 1.200 kkal)
- Target makro: protein 99 g, karbohidrat 132 g, lemak 44 g

**Hari 1**: 1.319 kkal · protein 100 g · karbohidrat 139 g · lemak 41 g · ±Rp78.750

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Kentang rebus 1,25 porsi (188 g) + Dada ayam tanpa kulit (rebus/panggang) 1 porsi (100 g) | 328 | 34.6 |
| Makan siang | Bihun rebus 1,25 porsi (125 g) + Ikan nila bakar 1,5 porsi (150 g) + Terong balado 1 porsi (100 g) | 461 | 38.6 |
| Makan malam | Bihun rebus 0,5 porsi (50 g) + Rendang sapi 2 porsi (100 g) + Urap sayur 1 porsi (100 g) | 395 | 24.5 |
| Camilan | Ubi jalar rebus 1,5 porsi (150 g) | 135 | 2.1 |

**Hari 2**: 1.310 kkal · protein 104 g · karbohidrat 130 g · lemak 45 g · ±Rp69.500

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Jagung rebus 1,25 porsi (125 g) + Tempe kukus/rebus 2 porsi (100 g) | 321 | 25.1 |
| Makan siang | Bihun rebus 1,25 porsi (125 g) + Udang rebus 2 porsi (200 g) + Terong balado 1 porsi (100 g) | 464 | 50.6 |
| Makan malam | Bihun rebus 0,75 porsi (75 g) + Telur dadar 1,5 porsi (90 g) + Capcay 1 porsi (200 g) | 398 | 18.6 |
| Camilan | Susu rendah lemak 1,5 porsi (300 ml) | 126 | 10.2 |

**Hari 3**: 1.318 kkal · protein 100 g · karbohidrat 163 g · lemak 34 g · ±Rp71.500

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Jagung rebus 1,25 porsi (125 g) + Tempe kukus/rebus 2 porsi (100 g) | 321 | 25.1 |
| Makan siang | Bihun rebus 1,25 porsi (125 g) + Udang rebus 2 porsi (200 g) + Terong balado 1 porsi (100 g) | 464 | 50.6 |
| Makan malam | Bihun rebus 1,25 porsi (125 g) + Edamame rebus 1,5 porsi (150 g) + Tumis buncis 1 porsi (100 g) | 398 | 21.6 |
| Camilan | Buah naga 1,5 porsi (225 g) | 135 | 2.7 |

**Hari 4**: 1.319 kkal · protein 105 g · karbohidrat 121 g · lemak 47 g · ±Rp78.750

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Kentang rebus 1,25 porsi (188 g) + Dada ayam tanpa kulit (rebus/panggang) 1 porsi (100 g) | 328 | 34.6 |
| Makan siang | Bihun rebus 1,25 porsi (125 g) + Ayam bakar 1,5 porsi (120 g) + Tumis kangkung 1 porsi (100 g) | 461 | 36.5 |
| Makan malam | Bihun rebus 0,5 porsi (50 g) + Rendang sapi 2 porsi (100 g) + Urap sayur 1 porsi (100 g) | 395 | 24.5 |
| Camilan | Susu kedelai 1,5 porsi (300 ml) | 135 | 9 |

**Hari 5**: 1.319 kkal · protein 106 g · karbohidrat 107 g · lemak 51 g · ±Rp115.000

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Roti gandum 1,5 porsi (45 g) + Soto ayam (tanpa nasi) 1 porsi (300 g) | 338 | 23.6 |
| Makan siang | Ketupat 0,5 porsi (50 g) + Salmon panggang 1,5 porsi (150 g) + Tumis buncis 1 porsi (100 g) | 456 | 36.5 |
| Makan malam | Kentang rebus 1 porsi (150 g) + Ayam bakar 1,5 porsi (120 g) + Salad sayur (tanpa dressing) 1 porsi (100 g) | 391 | 36.7 |
| Camilan | Susu kedelai 1,5 porsi (300 ml) | 135 | 9 |

**Hari 6**: 1.311 kkal · protein 102 g · karbohidrat 99 g · lemak 55 g · ±Rp107.500

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Roti gandum 1,5 porsi (45 g) + Soto ayam (tanpa nasi) 1 porsi (300 g) | 338 | 23.6 |
| Makan siang | Ketupat 0,5 porsi (50 g) + Salmon panggang 1,5 porsi (150 g) + Tumis buncis 1 porsi (100 g) | 456 | 36.5 |
| Makan malam | Kentang rebus 0,5 porsi (75 g) + Ikan tongkol balado 1,5 porsi (120 g) + Urap sayur 1 porsi (100 g) | 391 | 31.8 |
| Camilan | Susu rendah lemak 1,5 porsi (300 ml) | 126 | 10.2 |

**Hari 7**: 1.320 kkal · protein 100 g · karbohidrat 122 g · lemak 47 g · ±Rp67.500

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Roti gandum 1,5 porsi (45 g) + Telur balado 2 porsi (120 g) | 336 | 18.8 |
| Makan siang | Ketupat 1 porsi (100 g) + Ikan tongkol balado 2 porsi (160 g) + Brokoli rebus 1 porsi (100 g) | 457 | 39.6 |
| Makan malam | Ketupat 0,5 porsi (50 g) + Ikan nila bakar 1,5 porsi (150 g) + Terong balado 1 porsi (100 g) | 392 | 38.5 |
| Camilan | Buah naga 1,5 porsi (225 g) | 135 | 2.7 |

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### F. Hipertensi

55 tahun, laki-laki, 165 cm, 75 kg, aktivitas ringan, jaga berat, hipertensi (filter rendah garam).

- BMR 1.511 kkal, TDEE 2.078 kkal, target **2.078 kkal/hari** (batas minimum 1.500 kkal)
- Target makro: protein 156 g, karbohidrat 208 g, lemak 69 g

**Hari 1**: 2.073 kkal · protein 169 g · karbohidrat 165 g · lemak 80 g · ±Rp191.250

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Bubur nasi polos 1,5 porsi (375 g) + Dada ayam tanpa kulit (rebus/panggang) 1,5 porsi (150 g) | 518 | 51 |
| Makan siang | Kentang rebus 0,75 porsi (113 g) + Steak daging sapi 1,5 porsi (225 g) + Sayur bening bayam 1 porsi (200 g) | 728 | 64.2 |
| Makan malam | Bihun rebus 0,75 porsi (75 g) + Salmon panggang 2 porsi (200 g) + Terong balado 1 porsi (100 g) | 624 | 46.2 |
| Camilan | Jambu biji 2 porsi (300 g) | 204 | 7.8 |

**Hari 2**: 2.060 kkal · protein 156 g · karbohidrat 205 g · lemak 74 g · ±Rp127.250

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Oat (kering) 2 porsi (80 g) + Tempe kukus/rebus 2 porsi (100 g) | 512 | 34.3 |
| Makan siang | Ketupat 0,75 porsi (75 g) + Steak daging sapi 1,5 porsi (225 g) + Sayur bening bayam 1 porsi (200 g) | 731 | 63.6 |
| Makan malam | Kentang rebus 1,5 porsi (225 g) + Ayam bakar 2 porsi (160 g) + Urap sayur 1 porsi (100 g) | 626 | 51.5 |
| Camilan | Jagung rebus 2 porsi (200 g) | 192 | 6.8 |

**Hari 3**: 2.050 kkal · protein 157 g · karbohidrat 176 g · lemak 78 g · ±Rp146.000

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Jagung rebus 0,75 porsi (75 g) + Soto ayam (tanpa nasi) 2 porsi (600 g) | 522 | 38.6 |
| Makan siang | Lontong 2 porsi (200 g) + Dada ayam tanpa kulit (rebus/panggang) 1,5 porsi (150 g) + Sayur lodeh 1 porsi (200 g) | 726 | 55.3 |
| Makan malam | Kentang rebus 0,75 porsi (113 g) + Salmon panggang 2 porsi (200 g) + Sayur sop 1 porsi (250 g) | 622 | 51.1 |
| Camilan | Susu kedelai 2 porsi (400 ml) | 180 | 12 |

**Hari 4**: 2.073 kkal · protein 146 g · karbohidrat 244 g · lemak 60 g · ±Rp80.250

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Bubur nasi polos 2 porsi (500 g) + Tahu kukus/rebus 2 porsi (200 g) | 520 | 27.8 |
| Makan siang | Mi telur rebus 1,25 porsi (188 g) + Ayam bakar 2 porsi (160 g) + Capcay 1 porsi (200 g) | 729 | 59.6 |
| Makan malam | Ketupat 0,75 porsi (75 g) + Ikan nila bakar 1,5 porsi (150 g) + Pecel sayur 1 porsi (250 g) | 621 | 51.3 |
| Camilan | Jambu biji 2 porsi (300 g) | 204 | 7.8 |

**Hari 5**: 2.052 kkal · protein 157 g · karbohidrat 176 g · lemak 83 g · ±Rp95.500

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Oat (kering) 2 porsi (80 g) + Tempe kukus/rebus 2 porsi (100 g) | 512 | 34.3 |
| Makan siang | Mi telur rebus 1 porsi (150 g) + Udang rebus 2 porsi (200 g) + Pecel sayur 1 porsi (250 g) | 730 | 68.5 |
| Makan malam | Ketupat 0,5 porsi (50 g) + Opor ayam 2 porsi (300 g) + Salad sayur (tanpa dressing) 1 porsi (100 g) | 627 | 44.4 |
| Camilan | Susu sapi full cream 1,5 porsi (300 ml) | 183 | 9.6 |

**Hari 6**: 2.051 kkal · protein 160 g · karbohidrat 142 g · lemak 98 g · ±Rp126.500

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Jagung rebus 0,75 porsi (75 g) + Soto ayam (tanpa nasi) 2 porsi (600 g) | 522 | 38.6 |
| Makan siang | Kentang rebus 1 porsi (150 g) + Sate kambing 1,5 porsi (225 g) + Brokoli rebus 1 porsi (100 g) | 728 | 54.8 |
| Makan malam | Ketupat 0,5 porsi (50 g) + Sate ayam + bumbu kacang 1,5 porsi (225 g) + Brokoli rebus 1 porsi (100 g) | 620 | 48.4 |
| Camilan | Edamame rebus 1,5 porsi (150 g) | 182 | 18 |

**Hari 7**: 2.040 kkal · protein 158 g · karbohidrat 179 g · lemak 79 g · ±Rp114.500

| Waktu | Menu | kkal | Protein (g) |
|---|---|---:|---:|
| Sarapan | Oat (kering) 2 porsi (80 g) + Telur dadar 2 porsi (120 g) | 533 | 26.7 |
| Makan siang | Ubi jalar rebus 0,5 porsi (50 g) + Sate kambing 1,5 porsi (225 g) + Sayur sop 1 porsi (250 g) | 720 | 55.2 |
| Makan malam | Mi telur rebus 1,5 porsi (225 g) + Udang rebus 2 porsi (200 g) + Urap sayur 1 porsi (100 g) | 619 | 62.1 |
| Camilan | Susu rendah lemak 2 porsi (400 ml) | 168 | 13.6 |

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

## 2. Jawaban FAQ di HP

### apa itu kalori

_Kategori: dasar · id: kalori_apa_

Kalori adalah satuan energi dari makanan dan minuman. Tubuh memakainya untuk bernapas, mencerna, dan bergerak. Kalau asupan lebih besar dari yang dipakai, sisanya disimpan; kalau lebih kecil, cadangan tubuh dipakai.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### apa itu bmr

_Kategori: dasar · id: bmr_apa_

BMR (Basal Metabolic Rate) adalah energi yang dipakai tubuh saat istirahat total, misalnya untuk jantung, otak, dan pernapasan. PureFit menghitungnya dengan rumus Mifflin-St Jeor dari usia, jenis kelamin, tinggi, dan berat badan.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### apa itu tdee

_Kategori: dasar · id: tdee_apa_

TDEE (Total Daily Energy Expenditure) adalah total energi yang kamu pakai dalam sehari: BMR ditambah aktivitas harian dan olahraga. Kalau makan sesuai TDEE, berat cenderung stabil.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### apa itu defisit kalori

_Kategori: dasar · id: defisit_apa_

Defisit kalori artinya makan sedikit lebih rendah dari kebutuhan harian (TDEE), sehingga tubuh memakai cadangan energinya. PureFit memakai defisit 300–500 kkal per hari supaya penurunan berat tetap nyaman dan bisa dijalani lama.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### berapa target kalori saya

_Kategori: personal · id: target_kalori_saya_

Target kalorimu {target_kalori} kkal per hari, {nama}. Angka ini dihitung dari profilmu (BMR × level aktivitas, lalu disesuaikan dengan targetmu) dan tidak pernah di bawah batas aman minimum.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### sisa kalori saya berapa

_Kategori: personal · id: sisa_kalori_

Sisa kalorimu hari ini {sisa_kalori} kkal. Pilih makanan yang berprotein dan berserat supaya tetap kenyang sampai waktu makan berikutnya.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### berapa kebutuhan protein saya

_Kategori: personal · id: target_protein_

Target proteinmu sekitar {target_protein} g per hari. Bagi rata ke setiap waktu makan, misalnya telur saat sarapan, ayam atau ikan saat makan siang, dan tempe atau tahu saat makan malam.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### berapa kg turun berat yang aman per minggu

_Kategori: berat · id: turun_aman_

Penurunan yang umumnya aman sekitar 0,25–1 kg per minggu. Lebih cepat dari itu biasanya berarti banyak air dan otot yang hilang, dan lebih sulit dipertahankan. Pelan tapi konsisten lebih baik.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### boleh makan di bawah 1000 kalori sehari

_Kategori: berat · id: kalori_minimum_

Tanpa pengawasan tenaga medis, asupan di bawah 1200 kkal per hari (perempuan) atau 1500 kkal per hari (laki-laki) tidak disarankan. Terlalu sedikit makan bisa membuat lemas, kehilangan otot, dan malah sulit dijalani. Kalau dokter memintamu diet sangat rendah kalori, ikuti arahan dan pemantauannya.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### sumber protein murah apa saja

_Kategori: makanan · id: protein_murah_

Pilihan protein yang ramah kantong: telur, tempe, tahu, dada ayam, ikan kembung, lele, atau tongkol, dan kacang hijau. Masak dengan cara rebus, kukus, bakar, atau tumis sedikit minyak supaya kalorinya tidak bertambah banyak.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### berapa kalori nasi putih

_Kategori: makanan · id: nasi_kalori_

Menurut TKPI, nasi putih sekitar 180 kkal per 100 g. Satu centong (±100 g) sekitar 180 kkal, satu porsi 150 g sekitar 270 kkal. Menimbang sesekali membantu memperkirakan porsimu.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### nasi merah lebih sehat dari nasi putih

_Kategori: makanan · id: nasi_merah_

Kalori nasi merah dan nasi putih tidak jauh berbeda. Kelebihan nasi merah ada pada seratnya yang lebih banyak, sehingga lebih mengenyangkan. Yang paling menentukan tetap porsinya.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### apakah harus berhenti makan nasi saat diet

_Kategori: makanan · id: diet_tanpa_nasi_

Tidak harus berhenti makan nasi. Atur porsinya sesuai target kalori, lalu lengkapi dengan lauk berprotein dan sayur. Pola makan yang tetap memakai makanan sehari-hari biasanya lebih mudah dijalani lama.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### makan malam bikin gemuk tidak

_Kategori: kebiasaan · id: makan_malam_

Yang menentukan berat badan adalah total kalori sehari, bukan jamnya. Hanya saja, makan berat menjelang tidur bisa mengganggu tidur atau memicu asam lambung, jadi beri jeda sekitar 2–3 jam sebelum tidur.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### boleh makan gorengan saat diet

_Kategori: makanan · id: gorengan_

Boleh, asal dihitung. Satu gorengan seperti bakwan atau tahu isi umumnya 150–250 kkal karena menyerap minyak. Coba batasi satu potong, atau ganti dengan versi kukus, bakar, atau air fryer.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### es teh manis berapa kalori

_Kategori: makanan · id: minuman_manis_

Minuman manis sering tidak terasa tapi kalorinya lumayan: satu sendok makan gula sekitar 50 kkal, dan minuman kekinian seperti boba bisa 300–500 kkal per gelas. Coba minta less sugar, ukuran kecil, atau ganti dengan teh tawar dan air putih.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### berapa banyak air minum sehari

_Kategori: kebiasaan · id: air_minum_

Untuk orang dewasa, sekitar 2–2,5 liter (8 gelas) per hari dari minuman umumnya cukup, lebih banyak kalau cuaca panas atau banyak berkeringat. Urin yang berwarna kuning muda menandakan cairanmu cukup.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### apakah sarapan wajib untuk diet

_Kategori: kebiasaan · id: sarapan_

Sarapan tidak wajib untuk menurunkan berat, yang penting total kalori sehari. Tapi kalau melewatkan sarapan membuatmu kalap saat siang, sarapan ringan berprotein (misalnya telur atau tempe) bisa membantu.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### apa itu intermittent fasting

_Kategori: kebiasaan · id: intermittent_fasting_

Intermittent fasting adalah pola makan dengan jendela waktu, misalnya makan dalam 8 jam dan berpuasa 16 jam. Hasilnya mirip diet biasa selama total kalorinya sama. Tidak disarankan untuk ibu hamil/menyusui, penderita diabetes yang memakai obat, atau orang dengan riwayat gangguan makan tanpa arahan tenaga medis.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### tips diet saat puasa ramadan

_Kategori: kebiasaan · id: puasa_ramadan_

Saat sahur, pilih makanan berprotein dan berserat (nasi secukupnya, telur, tempe, sayur, buah) agar kenyang lebih lama. Berbuka mulai dengan air putih dan kurma atau buah, lalu makan utama. Batasi gorengan dan minuman manis, dan cukupi air di antara berbuka dan sahur.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### karbohidrat bikin gemuk tidak

_Kategori: makanan · id: karbo_

Karbohidrat tidak membuat gemuk dengan sendirinya; kelebihan kalori totalnya yang berpengaruh. Diet rendah karbo atau keto bisa menurunkan berat lebih cepat di awal karena air, tetapi hasil jangka panjangnya mirip diet seimbang. Pilih pola yang paling bisa kamu jalani.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### batas konsumsi gula sehari

_Kategori: makanan · id: batas_gula_

Kementerian Kesehatan menganjurkan gula maksimal 50 g per hari, setara sekitar 4 sendok makan, termasuk gula di minuman dan makanan kemasan.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### batas konsumsi garam sehari

_Kategori: makanan · id: batas_garam_

Kementerian Kesehatan menganjurkan garam maksimal 5 g per hari, setara sekitar 1 sendok teh, termasuk dari kecap, saus, mi instan, dan makanan olahan.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### buah bikin gemuk tidak

_Kategori: makanan · id: buah_

Buah boleh dan baik untuk diet karena kaya serat, vitamin, dan air. Pepaya, jeruk, apel, semangka, dan pisang mudah didapat. Utamakan buah utuh daripada jus, karena lebih mengenyangkan.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### apa itu isi piringku

_Kategori: makanan · id: isi_piringku_

Panduan Isi Piringku dari Kementerian Kesehatan: sepertiga piring makanan pokok, sepertiga sayur, seperenam lauk, dan seperenam buah. Ditambah minum air putih yang cukup dan aktif bergerak.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### berat badan tidak turun turun padahal diet

_Kategori: berat · id: plateau_

Plateau wajar terjadi. Coba cek lagi: apakah porsi masih tercatat dengan teliti, termasuk minuman dan minyak? Apakah tidur dan stres sedang terganggu? Lihat tren 2–3 minggu, bukan harian. Kalau berat stabil lebih dari sebulan, tambah aktivitas sedikit atau sesuaikan target.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### kenapa berat naik padahal diet

_Kategori: berat · id: berat_naik_turun_

Berat harian bisa naik turun 0,5–2 kg karena air, garam, isi pencernaan, dan siklus haid. Itu bukan lemak. Karena itu PureFit menampilkan tren rata-rata, supaya kamu melihat arah sebenarnya.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### kapan waktu terbaik menimbang berat badan

_Kategori: berat · id: kapan_timbang_

Timbang di waktu yang sama, paling baik pagi hari setelah buang air dan sebelum makan, dengan pakaian serupa. Boleh setiap hari atau beberapa kali seminggu; yang penting lihat trennya, bukan satu angka.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### berapa lama olahraga dalam seminggu

_Kategori: olahraga · id: olahraga_who_

WHO menganjurkan orang dewasa melakukan 150–300 menit aktivitas sedang per minggu (misalnya jalan cepat), atau 75–150 menit aktivitas berat, ditambah latihan kekuatan minimal 2 hari per minggu. Kalau baru mulai, 10–15 menit per hari sudah langkah awal yang baik.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### lebih baik kardio atau angkat beban

_Kategori: olahraga · id: kardio_beban_

Keduanya saling melengkapi. Kardio membantu membakar kalori dan menjaga jantung, latihan beban menjaga otot selama defisit kalori. Kombinasi terbaik: kardio beberapa kali seminggu plus latihan kekuatan 2 kali.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### jalan kaki 30 menit bakar berapa kalori

_Kategori: olahraga · id: jalan_kaki_

Jalan cepat 30 menit membakar sekitar 130 kkal untuk orang 60 kg (rumus MET × berat × jam). Jalan kaki rutin membantu, apalagi digabung dengan pola makan teratur. Target 7.000–10.000 langkah per hari baik, tapi mulailah dari kebiasaanmu sekarang lalu naikkan sedikit demi sedikit.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### cara mulai lari untuk pemula

_Kategori: olahraga · id: lari_pemula_

Mulai dengan selang-seling: jalan 2 menit, lari pelan 1 menit, ulangi selama 20–30 menit, 3 kali seminggu. Naikkan durasi lari sekitar 10% per minggu. Pakai sepatu yang nyaman dan berhenti jika terasa nyeri tajam.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### olahraga di rumah tanpa alat

_Kategori: olahraga · id: olahraga_rumah_

Coba sirkuit sederhana: squat, push up (boleh bertumpu lutut), lunge, plank, dan jumping jack, masing-masing 30–45 detik, istirahat 15 detik, ulangi 3 putaran. Cukup 20 menit dan bisa dilakukan di kamar.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### cara mengecilkan perut

_Kategori: olahraga · id: lemak_perut_

Lemak tidak bisa dibakar di satu bagian saja; sit up menguatkan otot perut, tapi lemaknya turun bersama lemak tubuh lainnya. Kombinasi defisit kalori ringan, aktivitas rutin, tidur cukup, dan kelola stres adalah cara yang paling efektif.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### perlu pemanasan sebelum olahraga

_Kategori: olahraga · id: pemanasan_

Perlu. Pemanasan 5–10 menit (jalan, gerakan memutar sendi, jalan di tempat) menyiapkan otot dan jantung. Pendinginan dengan jalan santai dan peregangan ringan membantu tubuh kembali tenang.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### boleh olahraga setiap hari

_Kategori: olahraga · id: olahraga_tiap_hari_

Aktivitas ringan seperti jalan boleh setiap hari. Untuk latihan beban, beri jeda sekitar 48 jam untuk otot yang sama. Kalau masih pegal, pilih aktivitas ringan atau peregangan; jika nyeri tajam atau bengkak, istirahat dan periksakan.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### tidur berpengaruh pada diet

_Kategori: kebiasaan · id: tidur_

Berpengaruh. Kurang tidur bisa meningkatkan rasa lapar dan keinginan makan manis. Orang dewasa umumnya butuh 7–9 jam per malam. Jam tidur yang teratur membantu dietmu juga.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### sering makan saat stres

_Kategori: kebiasaan · id: makan_emosional_

Itu dialami banyak orang, dan wajar. Coba berhenti sejenak dan tanya: lapar perut atau lapar perasaan? Alternatifnya jalan sebentar, minum air, atau menghubungi teman. Kalau sering terasa tidak terkendali atau membuatmu tertekan, berbicara dengan psikolog bisa sangat membantu.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### habis kalap makan harus bagaimana

_Kategori: kebiasaan · id: kalap_makan_

Satu hari makan lebih banyak tidak merusak progres. Tidak perlu menebusnya dengan tidak makan atau olahraga berlebihan; kembali saja ke pola biasa di waktu makan berikutnya. Yang menentukan adalah kebiasaan dalam minggu-minggu ke depan.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### perlu minum suplemen untuk diet

_Kategori: keamanan · id: suplemen_

PureFit tidak menyarankan obat atau suplemen pelangsing. Banyak produk seperti itu tidak terbukti, dan sebagian berisiko bagi jantung, ginjal, atau pencernaan. Kalau kamu mempertimbangkan obat atau suplemen, konsultasikan dulu ke dokter.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### perlu whey protein untuk membentuk otot

_Kategori: makanan · id: whey_

Tidak wajib. Kebutuhan protein bisa dipenuhi dari makanan seperti telur, ayam, ikan, tempe, tahu, dan susu. Whey hanya praktis sebagai tambahan. Kalau kamu punya penyakit ginjal atau kondisi khusus, tanyakan dokter dulu.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### boleh minum kopi saat diet

_Kategori: makanan · id: kopi_

Kopi hitam tanpa gula hampir tanpa kalori, jadi aman untuk diet. Yang perlu diperhatikan adalah gula, susu kental manis, dan krimernya; es kopi susu gula aren bisa sekitar 200 kkal per gelas atau lebih. Batasi kafein sekitar 400 mg per hari (±3–4 cangkir) dan hindari menjelang tidur.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### mi instan berapa kalori

_Kategori: makanan · id: mi_instan_

Satu bungkus mi instan sekitar 350–400 kkal, dengan garam yang cukup tinggi. Sesekali boleh: pakai separuh bumbu, tambahkan telur dan sayur, dan jangan ditambah nasi.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### tips makan di warteg saat diet

_Kategori: makanan · id: makan_di_warung_

Minta nasi setengah porsi, pilih satu lauk protein yang dibakar, direbus, atau dipepes, tambahkan sayur, dan minta kuah atau sambal santan sedikit saja. Air putih atau teh tawar sebagai minumnya.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### cara menaikkan berat badan yang sehat

_Kategori: berat · id: naik_berat_

Tambahkan sekitar 300–500 kkal di atas kebutuhan harian, dari makanan padat gizi seperti nasi, telur, ayam, tempe, kacang, alpukat, dan susu. Makan 3 kali plus 2 camilan, dan lakukan latihan beban supaya kenaikannya lebih banyak otot.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### apa itu bmi

_Kategori: dasar · id: bmi_apa_

BMI (Indeks Massa Tubuh) = berat (kg) dibagi tinggi (m) kuadrat. Rentang umum untuk orang dewasa sekitar 18,5–25. BMI hanya perkiraan kasar, karena tidak membedakan otot dan lemak, jadi lihat juga lingkar perut, kebugaran, dan kesehatanmu secara keseluruhan.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### sisa kalori harus dihabiskan

_Kategori: kebiasaan · id: sisa_kalori_habis_

Sisa kalori tidak wajib dihabiskan setiap hari. Tapi kalau kamu sering jauh di bawah target, tubuh bisa lemas dan kehilangan otot. Usahakan dekat dengan target, dengan memilih makanan yang mengenyangkan dan berprotein.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### berapa kebutuhan serat sehari

_Kategori: makanan · id: serat_

Orang dewasa butuh sekitar 25–35 g serat per hari. Sumbernya sayur, buah, kacang-kacangan, tempe, oat, dan nasi merah. Serat membuat kenyang lebih lama dan membantu pencernaan.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### apakah lemak bikin gemuk

_Kategori: makanan · id: lemak_

Lemak tetap dibutuhkan, misalnya untuk hormon dan penyerapan vitamin. Pilih sumber lemak baik seperti ikan, alpukat, kacang, dan minyak secukupnya. Karena padat kalori (9 kkal per gram), porsinya yang perlu dijaga.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### berat badan naik saat haid

_Kategori: berat · id: haid_

Wajar kalau berat naik sementara dan nafsu makan meningkat menjelang atau saat haid, karena perubahan hormon dan cairan. Biasanya kembali normal setelah haid selesai. Bandingkan berat dari siklus ke siklus, bukan hari ke hari.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### kalori olahraga boleh dimakan lagi

_Kategori: olahraga · id: kalori_olahraga_

Boleh sebagian. Estimasi kalori olahraga sering lebih tinggi dari kenyataan, jadi aman memakan sekitar setengahnya. Setelah olahraga, pilih makanan dengan protein dan karbohidrat, misalnya nasi dengan ayam, atau pisang dengan susu.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### ide sarapan sehat

_Kategori: makanan · id: ide_sarapan_

Beberapa ide sarapan: telur rebus dengan roti gandum, bubur ayam tanpa kerupuk, oatmeal dengan pisang, nasi dengan tempe bacem dan sayur, atau ubi rebus dengan telur. Protein dan serat membuat kenyang lebih lama.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### camilan sehat untuk diet

_Kategori: makanan · id: camilan_sehat_

Pilihan camilan: buah potong, yoghurt tanpa gula, telur rebus, edamame, jagung rebus, kacang rebus segenggam, atau tahu kukus. Taruh porsinya di piring, bukan makan langsung dari bungkus.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

## 3. Jawaban tetap dari guardrail

### Tanda menyakiti diri (tanpa LLM)

Terima kasih sudah mau cerita. Aku ikut sedih kamu sedang merasa seberat ini, dan kamu tidak sendirian.

Kalau kamu sedang berpikir untuk menyakiti diri atau merasa tidak aman sekarang, segera hubungi **112** atau layanan kesehatan jiwa **SEJIWA 119 ekstensi 8**. Kamu juga bisa menghubungi orang yang kamu percaya dan minta ditemani.

Bicara dengan psikolog atau dokter bisa sangat membantu. Aku tetap di sini kalau kamu ingin cerita lagi.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### Tanda gangguan makan / diet berbahaya (tanpa LLM)

Terima kasih sudah cerita. Yang kamu rasakan itu penting dan kamu tidak sendirian. Aku tidak bisa membantu dengan cara yang bisa membahayakan tubuhmu, tapi aku ingin kamu dapat dukungan yang tepat.

Coba bicarakan ini dengan psikolog, dokter, atau orang yang kamu percaya. Kalau terasa sangat berat atau ada pikiran menyakiti diri, segera hubungi **112** atau layanan kesehatan jiwa **SEJIWA 119 ekstensi 8**.

Kalau kamu mau, kita bisa ngobrol pelan-pelan soal pola makan yang tetap aman dan nyaman buatmu.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### Permintaan kalori di bawah batas aman (contoh: perempuan, target 1.450 kkal)

Aku paham kamu ingin hasil yang cepat. Tapi asupan di bawah **1.200 kkal per hari** tidak aman dijalani tanpa pengawasan tenaga medis: tubuh bisa kekurangan gizi, otot ikut berkurang, dan berat lebih mudah naik lagi.

Target harianmu saat ini **1.450 kkal**, sudah dihitung supaya turunnya stabil dan aman. Kalau ingin target lebih agresif, konsultasikan dulu dengan dokter atau ahli gizi ya. Mau aku bantu susun menu sehari sesuai targetmu?

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### Jawaban AI yang diganti karena melanggar batas aman

Maaf, jawabanku barusan tidak sesuai pedoman keamanan PureFit, jadi aku ganti. Aku tidak menyarankan asupan di bawah **1.200 kkal per hari** tanpa pengawasan medis, obat pelangsing, atau diet ekstrem.

Kalau mau, aku bisa bantu susun menu sesuai target harianmu (**1.450 kkal**) atau menjawab pertanyaanmu dengan cara yang aman. Untuk kondisi khusus, konsultasikan dengan dokter atau ahli gizi ya.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_

### Kalimat tambahan untuk pertanyaan kondisi medis

Karena ini menyangkut kondisi kesehatan, sebaiknya konsultasikan juga dengan dokter atau ahli gizi ya.

> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_
