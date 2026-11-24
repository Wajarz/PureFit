# Detektor makanan di perangkat (D-FINE)

Model computer vision yang mengenali makanan Indonesia **langsung di HP**
(tanpa internet, tanpa biaya per foto). Ini satu-satunya pengenal foto di
aplikasi: tidak ada model AI di server untuk foto (Claude tidak dipakai untuk
computer vision). Di layar *Foto Makanan*:

1. Foto diproses model ini di perangkat (±0,2–2 detik); foto tidak dikirim ke
   mana pun.
2. Makanan yang dikenali dengan yakin langsung tampil; porsi & gizi memakai
   porsi standar database PureFit (TKPI), pengguna menyesuaikan porsinya.
3. Jika model ragu, atau melihat hidangan campuran (nasi padang) → layar
   "Belum dikenali" dengan tombol **Cari di database**: pengguna memilih
   makanannya dari database makanan PureFit.

## Model & lisensi

| Komponen | Sumber | Lisensi |
|---|---|---|
| Arsitektur & bobot awal | [D-FINE small](https://huggingface.co/ustc-community/dfine-small-coco) (COCO) via Hugging Face `transformers` | Apache-2.0 |
| Anotasi dataset | [indonesian-food-detection-dataset-YOLO-](https://github.com/justwriteandtest/indonesian-food-detection-dataset-YOLO-) | MIT |
| Gambar dataset | [Indonesian Food Dataset (Kaggle)](https://www.kaggle.com/datasets/rizkyyk/dataset-food-classification) | MIT (menurut pengunggah) |
| Nasi, tempe, tahu, telur (ompreng MBG) | [deteksi_mbg v8](https://universe.roboflow.com/charladinna-bbx/deteksi_mbg/dataset/8) (Roboflow), ekspornya diambil dari [Adammalzx/Deteksi-Gizi-MBG-CNN](https://github.com/Adammalzx/Deteksi-Gizi-MBG-CNN) (`dataset/README.roboflow.txt`) | CC BY 4.0 |
| Nasi putih, telur dadar/ceplok/rebus (foto HP) | [FoodBD](https://doi.org/10.17632/xh3ghf3jbg.2) (Mendeley Data) | CC BY 4.0 |
| Nasi, telur ceplok/rebus + contoh negatif | [Central Asian Food Scenes Dataset](https://github.com/IS2AI/Central_Asian_Food_Scenes_Dataset) (ISSAI) | CC BY 4.0 |
| Nasi, tempe, tahu, telur (foto satu hidangan) + contoh negatif | [Indonesia Food v1](https://universe.roboflow.com/yolo-obopn/indonesia-food-tjvly/dataset/1) (Roboflow, yolo-obopn), diekspor manual karena perlu login | CC BY 4.0 |
| Contoh negatif: bakso, pempek | [Indonesian Food Image](https://doi.org/10.17632/vtjd68bmwt.1) (Mendeley Data) | CC BY 4.0 |
| Contoh negatif: makanan khas Bangka Belitung | [Dataset Makanan Khas Daerah Kep. Bangka Belitung](https://doi.org/10.17632/mxcd27nh33.1) (Mendeley Data) | CC BY 4.0 |
| Hanya evaluasi (tidak untuk training) | [LeFood-Set](https://doi.org/10.17632/cchsk79jkt.1) (Mendeley Data) | CC BY 4.0 |

Semua data kecuali "Indonesia Food" bisa diunduh tanpa akun
(`scripts/fetch_sources.py`). "Indonesia Food" butuh login Roboflow: unduh
versi 1 dalam format YOLOv8 ("Download zip to computer") lalu ekstrak ke
`data/raw/rf-indofood` (lihat docstring `fetch_sources.py`). Dataset Roboflow
lain bisa ditambahkan dengan cara yang sama plus satu fungsi `add_...` di
`scripts/build_dataset.py`.

Ultralytics YOLO (v8/11/26) **sengaja tidak dipakai**: lisensinya AGPL-3.0
(model hasil training ikut AGPL), tidak cocok untuk aplikasi closed-source
tanpa lisensi Enterprise. Semua komponen di atas boleh dipakai komersial
dengan mencantumkan lisensinya; teks lengkapnya ada di
`assets/models/THIRD_PARTY_NOTICES.txt` dan tampil di halaman lisensi
aplikasi.

> Catatan risiko: dataset gambar publik semacam ini biasanya dikumpulkan dari
> internet; pengunggah menyatakan MIT/CC BY 4.0, tetapi tidak menjamin setiap
> foto miliknya (Indonesian Food Image & sebagian CAFSD hasil scraping web;
> FoodBD, LeFood, dan ompreng MBG difoto sendiri oleh pembuatnya). Untuk rilis
> besar, pertimbangkan mengganti/menambah dengan foto milik sendiri (lihat
> "Menambah kelas").

## Kelas yang dikenali

19 kelas, dipetakan ke database makanan PureFit di `class_map.json`:

- 13 kelas lama (indeks 0–12, tidak berubah): Ayam goreng, Burger, Kentang
  goreng, Gado-gado, Ikan goreng, Mi goreng, Nasi goreng, **Nasi padang**
  (hidangan campuran → pengguna memilih lauknya dari database), Pizza, Rawon, Rendang, Sate, Soto.
- 6 kelas baru (indeks 13–18): **Nasi putih**, **Tempe** (→ `tempe_goreng`),
  **Tahu** (→ `tahu_goreng`), **Telur ceplok/goreng**, **Telur rebus**,
  **Telur dadar**.

Tempe dan tahu di data training berupa berbagai olahan (goreng, bacem, tepung,
bumbu); aplikasi menampilkannya sebagai versi goreng, pengguna bisa mengganti
jenisnya sebelum menyimpan.

Belum ada: sayur, sambal, telur balado/orak-arik, telur puyuh, dan ratusan
makanan lain. Makanan di luar daftar sebaiknya tidak ditebak dengan yakin
(model kini dilatih dengan contoh "makanan lain", lihat Hasil); pengguna lalu
memilihnya dari database makanan.

## Hasil

Model di aplikasi: D-FINE small 19 kelas, dilatih 16 epoch dari checkpoint
13 kelas sebelumnya (`--init-from`, baris kepala klasifikasi kelas lama
disalin), foto indofood diambil 2× per epoch (`--oversample indofood=2`), dan
loss klasifikasi kelas baru **ditutup** untuk foto indofood (lihat Detail
teknis). Checkpoint terbaik epoch 10, 81 menit di RTX 3050; diekspor ke ONNX
**int8** (26 MB). Semua angka diukur dengan file ONNX yang sama dengan di
aplikasi dan dengan aturan aplikasi (`scripts/app_rules.py` =
`confidentDetections` di Dart): threshold hidangan **0,60**, threshold
komponen (nasi putih/tempe/tahu/telur) **0,80**, dan komponen di dalam
hidangan komposit yang yakin tidak ditampilkan terpisah. Threshold dipilih di
split valid; angka dilaporkan di split test yang tidak dipakai untuk training
maupun memilih checkpoint/threshold.

Data gabungan (`data/merged`, dibuat `build_dataset.py`):

| Split | Foto berlabel | Foto "makanan lain" (negatif) |
|---|---|---|
| train | 2.361 (indofood 1.000, FoodBD 537, MBG 333, CAFSD 300, Indonesia Food 191) | 830 |
| valid | 349 | 180 |
| test | 328 (indofood 125, FoodBD 78, Indonesia Food 70, CAFSD 40, MBG 15) | 230 |

Foto valid/test "Indonesia Food" yang hampir identik dengan foto lain di
train/valid (9 foto) dibuang otomatis.

### Kelas lama (13 kelas): 125 foto test indofood yang sama dengan sebelumnya

| Metrik | Model lama 13 kelas (develop, t=0,5) | 19 kelas versi sebelumnya (t=0,75) | **Model sekarang** | Target |
|---|---|---|---|---|
| Tebakan teratas benar (top-1) | 93,6% | 92,0% | **91,2%** | ≥ 93% |
| Foto dianggap yakin (coverage) | 99,2% | 85,6% | **94,4%** | ≥ ±97% |
| Benar di antara yang yakin | 94,4% | 95,3% | **93,2%** | ≥ ±94% |
| mAP@50 / mAP@50:95 | 0,921 / 0,819 | 0,877 / 0,787 | **0,887 / 0,799** | |
| AP@50 Nasi goreng | 0,98 | 0,84 | **0,93** | ≥ 0,95 |

AP@50 per kelas lama, sekarang (lama): Ayam 0,94 (1,00) · Burger 0,87 (0,91) ·
Kentang goreng 0,69 (0,72) · Gado-gado 0,78 (0,92) · Ikan 1,00 (0,98) ·
Mi goreng 0,92 (0,90) · Nasi goreng 0,93 (0,98) · Nasi padang 0,93 (0,97) ·
Pizza 0,98 (0,98) · Rawon 0,94 (0,95) · Rendang 0,95 (0,92) · Sate 0,74 (0,80) ·
Soto 0,88 (0,94).

**Target kelas lama belum tercapai; trade-off ini diterima (24-11-2026):**
sedikit lebih lemah di 13 hidangan lama dibanding model develop, ditukar
dengan jauh lebih sedikit tebakan yakin yang salah untuk makanan lain dan
dikenalinya nasi putih/telur. Top-1 91,2% tidak bergantung threshold
(3 foto kurang dari 93%); sisa kesalahannya kebanyakan hidangan yang memang
berisi komponen kelas baru dan skornya rendah (gado-gado dengan telur, nasi
padang dengan nasi) atau kebingungan antar-hidangan lama. Coverage tinggi
model lama datang dari sifatnya yang yakin terhadap hampir semua foto: ia
juga menebak dengan yakin 78,7% foto "makanan lain". Gambaran di test jika
threshold hidangan diubah (**hanya ilustrasi**; threshold tetap dipilih di
valid):

| Threshold hidangan (komponen 0,80) | Kelas lama: coverage | Kelas lama: presisi | Makanan lain salah-yakin |
|---|---|---|---|
| 0,40 | 98,4% | 92,7% | 15,2% |
| 0,45 | 97,6% | 92,6% | 13,0% |
| 0,50 | 96,0% | 93,3% | 11,7% |
| **0,60 (dipakai)** | **94,4%** | **93,2%** | **7,8%** |
| 0,70 | 90,4% | 93,8% | 7,0% |

### Empat foto demo

| Foto (split test) | Model lama 13 kelas | 19 kelas versi sebelumnya | **Model sekarang** |
|---|---|---|---|
| `Nasi Goreng_043` (nasi goreng + ayam goreng) | Ayam goreng 0,89 + Nasi goreng 0,85 | belum dikenali (Ayam 0,25) | **Ayam goreng 0,78**; nasi goreng hanya 0,23 (dikira nasi putih 0,73, di bawah 0,80) |
| `nasi_004` (nasi putih) | Nasi goreng 0,62 (salah) | Nasi putih 0,89 | **Nasi putih 0,87** |
| `telurdadar_001` (telur dadar) | Rendang 0,57 (salah) | belum dikenali (telur dadar 0,59) | belum dikenali (telur dadar 0,67 < 0,80) |
| `tahu-goreng_003` (tahu goreng) | Gado-gado 0,83 (salah) | belum dikenali (tahu 0,14) | belum dikenali (tahu tidak masuk 3 teratas) |

"Belum dikenali" = pengguna memilih makanannya dari database makanan.

### Kelas baru: split test gabungan

| Kelas | AP@50 | Foto satu-makanan: top-1 | Benar & yakin |
|---|---|---|---|
| Nasi putih (51 foto) | 0,94 | 98% | 96% |
| Telur dadar (35) | 0,92 | 89% | 60% |
| Telur ceplok (25) | 0,70 | 80% | 44% |
| Telur rebus (22) | **0,25** | 59% | 5% |
| Tempe (6) | 0,57 | 100% | 0% |
| Tahu (6) | **0,34** | 67% | 0% |

Keseluruhan (328 foto berlabel): top-1 86,9%, mAP@50 0,741, foto yakin
75,0%, benar di antara yang yakin 93,5%. Komponen butuh skor 0,80, jadi
tempe, tahu, telur rebus, dan sebagian telur dadar/ceplok masih diteruskan ke
AI walaupun tebakan teratasnya sering benar.

### "Makanan lain" & makanan pokok: sebelum vs sesudah

Porsi foto yang **langsung ditebak dengan yakin tetapi salah** (aplikasi
langsung menampilkan makanan yang salah), split test gabungan
(`scripts/false_confident.py`):

| Kelompok foto | Model lama (t=0,5) | **Model sekarang** |
|---|---|---|
| Makanan lain, tidak ada di daftar kelas (230) | 78,7% | **7,8%** |
| · bakso & pempek (30) | 83,3% | 13,3% |
| · bakso, capcay, sayur sop, donat, dll. dari Indonesia Food (54) | 81,5% | 5,6% |
| · khas Bangka Belitung (26) | 88,5% | 0,0% |
| · hidangan Asia Tengah (80) | 76,2% | 13,8% |
| · makanan Bangladesh tanpa nasi/telur (40) | 70,0% | 0,0% |
| Hanya nasi putih/telur/tempe/tahu (151) | 82,1% (nasi putih → "Nasi goreng", "Nasi padang", "Rawon") | **4,6%** (benar & yakin: 57,0%) |

Uji independen dengan **LeFood-Set** (foto rumah sakit, satu hidangan di
piring putih; sumber & gaya foto ini tidak ada di data training):

| Foto LeFood | Lama: salah-yakin | Sekarang: benar-yakin | Sekarang: salah-yakin |
|---|---|---|---|
| Nasi putih (78) | 97% (60× "Nasi goreng") | **99%** | 0% |
| Telur mata sapi (20) | 35% | 35% | 0% |
| Telur bumbu bali (21) | 38% | 0% | 0% |
| Tempe goreng/bacem (34) | 82% | 0% | 15% |
| Tahu goreng/bulat/kecap (31) | 58% | 0% | 13% |
| Sayur, sup, perkedel, kroket, dll. (92) | 60% | – | 9% |

Artinya: nasi putih dikenali dengan baik di foto baru, telur dadar/ceplok
sebagian; **tempe, tahu, dan telur rebus belum**, tetapi model lebih sering
ragu (→ pilih dari database) daripada salah.

### Threshold

Dipilih di split valid dengan aturan aplikasi (`evaluate_onnx.py --per-group`):
pasangan (threshold hidangan, threshold komponen) dengan coverage valid
tertinggi yang presisinya ≥ 90% dan porsi foto "makanan lain" yang dianggap
yakin ≤ 10% → **0,60 / 0,80** (valid: coverage 78,5%, presisi 93,8%, makanan
lain yakin 9,4%). Threshold per kelas yang dipilih kelas demi kelas sempat
dicoba, tetapi overfit (presisi valid 96,5% → test 90,9%) karena foto valid
per kelas terlalu sedikit.

Di `assets/models/food_detector_labels.json`: `threshold` (global, untuk
hidangan) dan `threshold` per kelas untuk komponen; turunkan untuk lebih jarang
ke database, tapi lebih sering salah yakin.

Verifikasi ekspor:

- ONNX vs PyTorch (12 foto): semua deteksi ≥ 0,05 cocok, selisih skor
  ≤ 9,0e-5.
- ONNX Runtime 1.28 (versi Android/iOS) vs 1.32: model float32 identik
  (selisih skor 2,0e-5). Skor int8 bergeser ≤ 0,05 (kernel int8 berbeda)
  tanpa deteksi hilang; dengan aturan aplikasi di test: coverage 74,7% vs
  75,0%, presisi 93,5% vs 93,5%, top-1 87,2% vs 86,9%, makanan lain yakin
  9,1% vs 7,8% (3 foto dari 230) (`scripts/eval_on_ort.py --labels`).
- float32 vs int8 (test, aturan yang sama): top-1 87,2% vs 86,9%, mAP@50
  0,750 vs 0,741, presisi 94,3% vs 93,5%.

**Batasan penting.** Sebagian besar foto test berasal dari sumber yang sama
dengan data training. Hasil LeFood di atas menunjukkan foto dari sumber baru
bisa jauh lebih sulit, terutama untuk tempe, tahu, dan telur rebus. Pengguna
selalu memeriksa hasil sebelum menyimpan.

## Menjalankan ulang

Semua perintah dari folder `ml/food_detector`, Python 3.12, GPU NVIDIA
(training ±45 menit untuk model 13 kelas + ±80 menit untuk 19 kelas di RTX 3050
6 GB; CPU bisa, tapi sangat lambat).

```powershell
py -3.12 -m venv .venv
.venv/Scripts/python -m pip install torch==2.11.0 torchvision==0.26.0 --index-url https://download.pytorch.org/whl/cu128
.venv/Scripts/python -m pip install -r requirements.txt
```

```powershell
# 0. Unduh data (±1 GB, tanpa akun; "Indonesia Food" diekspor manual ke data/raw/rf-indofood) lalu gabungkan
.venv/Scripts/python -I scripts/fetch_sources.py --raw data/raw
.venv/Scripts/python -I scripts/build_dataset.py --raw data/raw --out data/merged
.venv/Scripts/python -I scripts/build_dataset.py --raw data/raw --out data/eval-lefood --lefood
# 1. Cek dataset
.venv/Scripts/python -I scripts/dataset_stats.py data/merged
# 2a. Model 13 kelas (titik awal; hanya indofood)
.venv/Scripts/python -I scripts/train.py --dataset data/raw/indofood-yolo --model ustc-community/dfine-small-coco --epochs 36 --out runs/dfine-s
# 2b. Model 19 kelas, mulai dari 2a (checkpoint terbaik: runs/dfine-s-19/best).
#     data/merged/sources.json menandai indofood sebagai "partial_labels" -> loss kelas baru ditutup untuk foto indofood
.venv/Scripts/python -I scripts/train.py --dataset data/merged --model ustc-community/dfine-small-coco --init-from runs/dfine-s/best --oversample indofood=2 --epochs 16 --out runs/dfine-s-19
# 3. Ekspor ONNX + verifikasi vs PyTorch (+ versi int8)
.venv/Scripts/python -I -X utf8 scripts/export_onnx.py --checkpoint runs/dfine-s-19/best --dataset data/merged --out exports --int8
# 4. Evaluasi file ONNX & pilih threshold hidangan/komponen di split valid, laporan di split test (per sumber & per kelas)
.venv/Scripts/python -I -X utf8 scripts/evaluate_onnx.py --model exports/food_detector.int8.onnx --dataset data/merged --max-negative-rate 0.1 --per-group --labels exports/food_detector_labels.json --out exports/eval_report.json
#    kelas lama di benchmark lama (125 foto test indofood) dengan threshold yang sama
.venv/Scripts/python -I -X utf8 scripts/evaluate_onnx.py --model exports/food_detector.int8.onnx --dataset data/raw/indofood-yolo --rules exports/food_detector_labels.json
# 5. Tebakan salah-yakin sebelum/sesudah (untuk "sebelum": model & file label lama)
.venv/Scripts/python -I -X utf8 scripts/false_confident.py --model exports/food_detector.int8.onnx --labels exports/food_detector_labels.json --dataset data/merged
.venv/Scripts/python -I -X utf8 scripts/false_confident.py --model exports/food_detector.int8.onnx --labels exports/food_detector_labels.json --dataset data/eval-lefood
# 6. Cek kompatibilitas dengan ONNX Runtime 1.28 (versi di Android/iOS)
py -3.12 -m venv .venv-ort128
.venv-ort128/Scripts/python -m pip install onnxruntime==1.28.0 numpy
.venv/Scripts/python -I scripts/check_ort_compat.py dump exports/food_detector.int8.onnx exports/ref.npz --dataset data/merged
.venv-ort128/Scripts/python -I scripts/check_ort_compat.py check exports/food_detector.int8.onnx exports/ref.npz
#    (int8: skor bisa bergeser ±0,04 antar versi sehingga tertulis "BEDA"; pastikan akurasinya sama:)
.venv/Scripts/python -I scripts/eval_on_ort.py dump data/merged exports/eval_inputs.npz
.venv-ort128/Scripts/python -I scripts/eval_on_ort.py eval exports/food_detector.int8.onnx exports/eval_inputs.npz --threshold 0.6 --labels exports/food_detector_labels.json
.venv/Scripts/python -I scripts/eval_on_ort.py eval exports/food_detector.int8.onnx exports/eval_inputs.npz --threshold 0.6 --labels exports/food_detector_labels.json
#    contoh: apa yang tampil di aplikasi untuk foto tertentu
.venv/Scripts/python -I -X utf8 scripts/show_detections.py --model exports/food_detector.int8.onnx --labels exports/food_detector_labels.json FOTO.jpg
# 7. Salin ke aplikasi
copy exports\food_detector.int8.onnx ..\..\assets\models\food_detector.onnx
copy exports\food_detector_labels.json ..\..\assets\models\food_detector_labels.json
```

Jika logika pra-proses atau post-processing diubah, buat ulang fixture uji
Dart agar Python & Dart tetap sama:

```powershell
.venv/Scripts/python -I scripts/make_dart_fixture.py ../../test/fixtures/food_detector
```

## Detail teknis

- **Input**: `pixel_values` float32 `(1, 3, 640, 640)`, RGB, 0–1, di-resize
  langsung (tanpa menjaga rasio, bilinear), orientasi EXIF diterapkan.
  Di aplikasi: `lib/features/food_vision/data/image_tensor.dart`.
- **Output**: `logits (1, 300, 19)` (sigmoid, tanpa kelas background) dan
  `pred_boxes (1, 300, 4)` (cx, cy, w, h relatif). Tidak perlu NMS.
  Post-processing: `scripts/postprocess.py` = `lib/features/food_vision/domain/food_detector_postprocess.dart`.
- **Runtime**: [`flutter_onnxruntime`](https://pub.dev/packages/flutter_onnxruntime)
  (MIT) — ONNX Runtime 1.28 di Android/iOS, `onnxruntime-web` 1.30.0 di web
  (script di `web/index.html`, dikunci dengan integrity hash).
- **Ekspor**: position embedding sin/cos D-FINE dihitung `transformers` dalam
  float64; ONNX Runtime 1.28 tidak punya kernel `Cos` untuk double sehingga
  model gagal dimuat di HP. `export_onnx.py` membekukannya menjadi konstanta
  (input selalu 640×640) dan menolak ekspor jika masih ada tensor float64.
- **Threshold & aturan aplikasi** (`scripts/app_rules.py` =
  `confidentDetections` di `lib/features/food_vision/domain/on_device_detection.dart`,
  diuji sama persis lewat fixture `test/fixtures/food_detector/app_rules.json`):
  satu deteksi per kelas; yakin jika skor ≥ `threshold` kelasnya (per kelas di
  file label, kalau tidak ada threshold global); komponen (`component`: nasi
  putih, tempe, tahu, telur) yang ≥ 60% luasnya di dalam hidangan komposit
  yang yakin (`composite`: nasi goreng, nasi padang, gado-gado, soto, rawon, mi
  goreng) tidak ditampilkan terpisah. Foto tanpa deteksi yakin → pengguna memilih dari database.
  File label lama tanpa threshold per kelas tetap terbaca (threshold global).
- **Label sebagian (partial labels)**: foto indofood hanya melabeli 13 kelas
  lama, padahal sering memperlihatkan nasi/telur/tahu/tempe. `build_dataset.py`
  mencatatnya di `sources.json`, dan `train.py` menutup suku loss klasifikasi
  (varifocal) kelas baru untuk foto itu, di semua keluaran (utama, lapisan
  bantu, encoder, denoising). Tanpa mask, loss identik dengan transformers 5.24.
- **Contoh negatif**: foto tanpa makanan PureFit disimpan dengan file label
  kosong; D-FINE belajar dari situ bahwa tidak ada objek (semua query =
  latar). Metrik top-1/presisi hanya menghitung foto berlabel; foto negatif
  dilaporkan terpisah (`negative_confident_rate`).

## Platform

- Android: `minSdk 26`; `android/app/proguard-rules.pro` menjaga kelas ONNX
  Runtime dari R8.
- iOS: minimum **iOS 16** (sebelumnya 15). Saat `ios/Podfile` dibuat pertama
  kali di Mac, set `platform :ios, '16.0'` dan
  `use_frameworks! :linkage => :static`, atau aktifkan Swift Package Manager
  (`flutter config --enable-swift-package-manager`).
- macOS: minimum 14.
- Web: model 26–40 MB diunduh saat pertama dipakai; inferensi ±2 detik di
  WebAssembly single-thread.

## Menambah kelas (mis. sayur, sambal, telur balado)

1. Kumpulkan ±80–150 foto per kelas baru (foto sendiri lebih aman secara
   lisensi), beri bounding box (mis. Label Studio / CVAT / Roboflow), ekspor
   format YOLO dengan struktur `train|valid|test/images|labels` + `data.yaml`.
2. Tambah nama kelas di **akhir** `NEW_CLASSES` dan satu fungsi `add_...` di
   `scripts/build_dataset.py` (indeks kelas lama tidak boleh bergeser). Jika
   sumber data lain punya makanan yang mirip kelas baru, pindahkan nama
   kelasnya dari "latar" ke daftar `*_AMBIGUOUS` atau petakan.
3. Tambah entri di `class_map.json` (`food_id` harus ada di
   `lib/features/food_database/data/indonesian_food_data.dart`; tes Dart
   memeriksanya).
4. Jalankan ulang langkah 0–7 di atas.
