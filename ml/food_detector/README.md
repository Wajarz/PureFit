# Detektor makanan di perangkat (D-FINE)

Model computer vision yang mengenali makanan Indonesia **langsung di HP**
(tanpa internet, tanpa biaya AI per foto). Dipakai di layar *Foto Makanan*
bersama AI Claude di server:

1. Foto diproses model ini dulu (±0,2–2 detik).
2. Jika makanan dikenali dengan yakin → hasil langsung tampil, porsi & gizi
   memakai porsi standar database PureFit (TKPI). Pengguna bisa menekan
   **Analisis lengkap dengan AI** untuk porsi dan rincian lauk.
3. Jika model ragu, atau melihat hidangan campuran (nasi padang) → foto
   otomatis dianalisis Claude di server (seperti sebelumnya).
4. Di Mode Demo / tanpa server, hanya langkah 1–2 yang tersedia.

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
  (hidangan campuran → selalu ke AI), Pizza, Rawon, Rendang, Sate, Soto.
- 6 kelas baru (indeks 13–18): **Nasi putih**, **Tempe** (→ `tempe_goreng`),
  **Tahu** (→ `tahu_goreng`), **Telur ceplok/goreng**, **Telur rebus**,
  **Telur dadar**.

Tempe dan tahu di data training berupa berbagai olahan (goreng, bacem, tepung,
bumbu); aplikasi menampilkannya sebagai versi goreng, pengguna bisa mengganti
jenisnya sebelum menyimpan.

Belum ada: sayur, sambal, telur balado/orak-arik, telur puyuh, dan ratusan
makanan lain. Makanan di luar daftar sebaiknya tidak ditebak dengan yakin
(model kini dilatih dengan contoh "makanan lain", lihat Hasil) dan akan
dianalisis AI di server.

## Hasil

Model di aplikasi: D-FINE small 19 kelas, dilatih 18 epoch dari checkpoint
13 kelas sebelumnya (`--init-from`, baris kepala klasifikasi kelas lama
disalin; checkpoint terbaik epoch 18, 65 menit di RTX 3050), diekspor ke ONNX
**int8** (26 MB). Semua angka diukur dengan file ONNX yang sama dengan di
aplikasi. Threshold **0,75** dipilih di split valid (lihat di bawah), angka
dilaporkan di split test yang tidak dipakai untuk training maupun memilih
checkpoint/threshold.

Data gabungan (`data/merged`, dibuat `build_dataset.py`):

| Split | Foto berlabel | Foto "makanan lain" (negatif) |
|---|---|---|
| train | 2.361 (indofood 1.000, FoodBD 537, MBG 333, CAFSD 300, Indonesia Food 191) | 830 |
| valid | 349 | 180 |
| test | 328 (indofood 125, FoodBD 78, Indonesia Food 70, CAFSD 40, MBG 15) | 230 |

Foto valid/test "Indonesia Food" yang hampir identik dengan foto lain di
train/valid (9 foto) dibuang otomatis.

### Kelas lama (13 kelas): 125 foto test indofood yang sama dengan sebelumnya

| Metrik | Model lama (13 kelas, t=0,5) | **Model baru (19 kelas, t=0,75)** |
|---|---|---|
| Tebakan teratas benar (top-1) | 93,6% | **92,0%** |
| mAP@50 / mAP@50:95 | 0,921 / 0,819 | **0,877 / 0,787** |
| Foto dianggap yakin | 99,2% | **85,6%** |
| Benar di antara yang yakin | 94,4% | **95,3%** |

AP@50 per kelas lama, baru (lama): Ayam 0,90 (1,00) · Burger 0,86 (0,91) ·
Kentang goreng 0,62 (0,72) · Gado-gado 0,86 (0,92) · Ikan 0,98 (0,98) ·
Mi goreng 0,89 (0,90) · Nasi goreng 0,84 (0,98) · Nasi padang 0,92 (0,97) ·
Pizza 0,97 (0,98) · Rawon 0,92 (0,95) · Rendang 0,96 (0,92) · Sate 0,76 (0,80) ·
Soto 0,91 (0,94). Penurunan terbesar ada di hidangan yang memang berisi
nasi/telur (nasi goreng bertelur, nasi padang): data indofood tidak pernah
melabeli komponen itu, sedangkan kelas baru mengajari model untuk melihatnya.
Threshold yang lebih tinggi membuat lebih banyak foto kelas lama diteruskan ke
AI (86% vs 99% langsung dijawab), tetapi jawaban yang langsung tampil sedikit
lebih sering benar.

Percobaan training dari bobot COCO (tanpa `--init-from`) memberi mAP@50 kelas
lama hanya 0,849, jadi cara itu tidak dipakai.

### Kelas baru: split test gabungan

| Kelas | AP@50 | Foto satu-makanan: top-1 | Benar & yakin (t=0,75) |
|---|---|---|---|
| Nasi putih (51 foto) | 0,94 | 98% | 96% |
| Telur dadar (35) | 0,93 | 83% | 74% |
| Telur ceplok (25) | 0,69 | 76% | 56% |
| Telur rebus (22) | **0,27** | 68% | 5% |
| Tempe (6) | 0,62 | 83% | 17% |
| Tahu (6) | **0,34** | 100% | 0% |

Keseluruhan (328 foto berlabel, t=0,75): top-1 88,1%, mAP@50 0,743, foto
yakin 73,2%, benar di antara yang yakin 94,6%. Tempe, tahu, dan telur rebus
sering ditebak benar tetapi skornya jarang mencapai threshold, jadi di
aplikasi kebanyakan masih diteruskan ke AI. Data "Indonesia Food" menaikkan
top-1 foto satu-hidangan dari sumber itu dari 54% menjadi 81% (dibanding model
yang sama tanpa data itu).

### "Makanan lain" & makanan pokok: sebelum vs sesudah

Porsi foto yang **langsung ditebak dengan yakin tetapi salah** (aplikasi
menampilkan makanan yang salah tanpa bertanya ke AI), split test gabungan
(`scripts/false_confident.py`):

| Kelompok foto | Model lama (t=0,5) | **Model baru (t=0,75)** |
|---|---|---|
| Makanan lain, tidak ada di daftar kelas (230) | 78,7% | **8,3%** |
| · bakso & pempek (30) | 83,3% | 6,7% |
| · bakso, capcay, sayur sop, donat, dll. dari Indonesia Food (54) | 81,5% | 3,7% |
| · khas Bangka Belitung (26) | 88,5% | 3,8% |
| · hidangan Asia Tengah (80) | 76,2% | 16,3% |
| · makanan Bangladesh tanpa nasi/telur (40) | 70,0% | 2,5% |
| Hanya nasi putih/telur/tempe/tahu (151) | 82,1% (nasi putih → "Nasi goreng", "Nasi padang", "Rawon") | **4,6%** (benar & yakin: 63,6%) |

Uji independen dengan **LeFood-Set** (foto rumah sakit, satu hidangan di
piring putih; sumber & gaya foto ini tidak ada di data training):

| Foto LeFood | Lama: salah-yakin | Baru: benar-yakin | Baru: salah-yakin |
|---|---|---|---|
| Nasi putih (78) | 97% (60× "Nasi goreng") | **95%** | 0% |
| Telur mata sapi (20) | 35% | **60%** | 10% |
| Telur bumbu bali (21) | 38% | 0% | 0% |
| Tempe goreng/bacem (34) | 82% | 0% | 12% |
| Tahu goreng/bulat/kecap (31) | 58% | 0% | 23% (kebanyakan "Telur dadar") |
| Sayur, sup, perkedel, kroket, dll. (92) | 60% | – | 12% (kebanyakan "Telur dadar") |

Artinya: nasi putih dan telur ceplok/dadar dikenali dengan baik di foto baru;
**tempe, tahu, dan telur rebus belum** (data training: ±60 ompreng MBG + ±25
foto Indonesia Food per kelas), tetapi model lebih sering ragu (→ AI) daripada
salah. Langkah berikutnya yang paling berguna: lebih banyak foto tempe, tahu,
dan telur rebus berlabel, idealnya foto sendiri dengan HP.

### Threshold

Dipilih di split valid: nilai terkecil yang presisinya ≥ 90% **dan** porsi
foto negatif yang dianggap yakin ≤ 10% (`--max-negative-rate 0.1`). Sweep valid
(int8):

| t | Foto yakin | Presisi | Makanan lain yakin |
|---|---|---|---|
| 0,50 | 93,7% | 91,7% | 21,7% |
| 0,60 | 88,8% | 93,5% | 13,3% |
| 0,70 | 83,1% | 95,9% | 11,1% |
| **0,75** | **76,8%** | **97,0%** | **9,4%** |
| 0,80 | 72,5% | 96,8% | 7,2% |

Ubah `threshold` di `assets/models/food_detector_labels.json` untuk mengatur
ini (lebih rendah = lebih jarang ke AI, tapi lebih sering salah yakin).

Verifikasi ekspor:

- ONNX vs PyTorch (12 foto): semua deteksi ≥ 0,05 cocok, selisih skor
  ≤ 2,6e-5.
- ONNX Runtime 1.28 (versi Android/iOS) vs 1.32: model float32 identik
  (selisih skor 5,4e-6). Skor int8 bergeser ≤ 0,04 (kernel int8 berbeda)
  tanpa deteksi hilang, dan akurasinya sama di 1.087 foto valid+test (test,
  t=0,75: top-1 87,5% vs 88,1%, presisi 94,1% vs 94,6%, makanan lain yakin
  8,7% vs 8,3%; `scripts/eval_on_ort.py`).
- float32 vs int8 (test): top-1 87,5% vs 88,1%, mAP@50 0,751 vs 0,743.

**Batasan penting.** Sebagian besar foto test berasal dari sumber yang sama
dengan data training (foto internet, foto HP Bangladesh, ompreng MBG). Hasil
LeFood di atas menunjukkan foto dari sumber baru bisa jauh lebih sulit,
terutama untuk tempe, tahu, dan telur rebus. Makanan di luar 19 kelas masih
bisa ditebak dengan yakin (±8% di test, ±12% di LeFood; paling sering sebagai
"Telur dadar"). Pengguna selalu memeriksa hasil sebelum menyimpan.

## Menjalankan ulang

Semua perintah dari folder `ml/food_detector`, Python 3.12, GPU NVIDIA
(training ±45 menit untuk model 13 kelas + ±65 menit untuk 19 kelas di RTX 3050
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
# 2b. Model 19 kelas, mulai dari 2a (checkpoint terbaik: runs/dfine-s-19/best)
.venv/Scripts/python -I scripts/train.py --dataset data/merged --model ustc-community/dfine-small-coco --init-from runs/dfine-s/best --epochs 18 --out runs/dfine-s-19
# 3. Ekspor ONNX + verifikasi vs PyTorch (+ versi int8)
.venv/Scripts/python -I -X utf8 scripts/export_onnx.py --checkpoint runs/dfine-s-19/best --dataset data/merged --out exports --int8
# 4. Evaluasi file ONNX & pilih threshold di split valid, laporan di split test (per sumber & per kelas)
.venv/Scripts/python -I -X utf8 scripts/evaluate_onnx.py --model exports/food_detector.int8.onnx --dataset data/merged --max-negative-rate 0.1 --labels exports/food_detector_labels.json --out exports/eval_report.json
#    kelas lama di benchmark lama (125 foto test indofood) dengan threshold yang sama
.venv/Scripts/python -I -X utf8 scripts/evaluate_onnx.py --model exports/food_detector.int8.onnx --dataset data/raw/indofood-yolo --threshold 0.75
# 5. Tebakan salah-yakin sebelum/sesudah (ulangi dengan model lama untuk "sebelum")
.venv/Scripts/python -I -X utf8 scripts/false_confident.py --model exports/food_detector.int8.onnx --dataset data/merged --threshold 0.75
.venv/Scripts/python -I -X utf8 scripts/false_confident.py --model exports/food_detector.int8.onnx --dataset data/eval-lefood --threshold 0.75
# 6. Cek kompatibilitas dengan ONNX Runtime 1.28 (versi di Android/iOS)
py -3.12 -m venv .venv-ort128
.venv-ort128/Scripts/python -m pip install onnxruntime==1.28.0 numpy
.venv/Scripts/python -I scripts/check_ort_compat.py dump exports/food_detector.int8.onnx exports/ref.npz --dataset data/merged
.venv-ort128/Scripts/python -I scripts/check_ort_compat.py check exports/food_detector.int8.onnx exports/ref.npz
#    (int8: skor bisa bergeser ±0,04 antar versi sehingga tertulis "BEDA"; pastikan akurasinya sama:)
.venv/Scripts/python -I scripts/eval_on_ort.py dump data/merged exports/eval_inputs.npz
.venv-ort128/Scripts/python -I scripts/eval_on_ort.py eval exports/food_detector.int8.onnx exports/eval_inputs.npz --threshold 0.75
.venv/Scripts/python -I scripts/eval_on_ort.py eval exports/food_detector.int8.onnx exports/eval_inputs.npz --threshold 0.75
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
- **Threshold** dipilih di split validasi: nilai terkecil yang presisinya
  ≥ 90% (tebakan teratas benar di antara foto yang dianggap yakin) dan porsi
  foto "makanan lain" yang dianggap yakin ≤ 10%. Foto di bawah threshold → AI
  di server.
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
