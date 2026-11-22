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

Ultralytics YOLO (v8/11/26) **sengaja tidak dipakai**: lisensinya AGPL-3.0
(model hasil training ikut AGPL), tidak cocok untuk aplikasi closed-source
tanpa lisensi Enterprise. Semua komponen di atas boleh dipakai komersial
dengan mencantumkan lisensinya; teks lengkapnya ada di
`assets/models/THIRD_PARTY_NOTICES.txt` dan tampil di halaman lisensi
aplikasi.

> Catatan risiko: dataset gambar publik semacam ini biasanya dikumpulkan dari
> internet; pengunggah menyatakan MIT, tetapi tidak menjamin setiap foto
> miliknya. Untuk rilis besar, pertimbangkan mengganti/menambah dengan foto
> milik sendiri (lihat "Menambah kelas").

## Kelas yang dikenali

13 kelas, dipetakan ke database makanan PureFit di `class_map.json`:

Ayam goreng, Burger, Kentang goreng, Gado-gado, Ikan goreng, Mi goreng,
Nasi goreng, **Nasi padang** (hidangan campuran → selalu ke AI), Pizza, Rawon,
Rendang, Sate, Soto.

Belum ada: nasi putih, tempe, tahu, telur, sayur, dan ratusan makanan lain.
Makanan di luar daftar akan dianalisis AI di server.

## Hasil

Model di aplikasi: D-FINE small, 36 epoch (checkpoint terbaik epoch 30,
44 menit di RTX 3050), diekspor ke ONNX **int8** (26 MB). Diukur dengan
file ONNX yang sama dengan di aplikasi, pada **125 foto test** yang tidak
dipakai untuk training maupun memilih checkpoint/threshold:

| Metrik (split test) | float32 (40 MB) | **int8 (26 MB, dipakai)** |
|---|---|---|
| Tebakan teratas benar (top-1) | 92,8% | **93,6%** |
| mAP@50 / mAP@50:95 | 0,917 / 0,821 | **0,921 / 0,819** |
| Foto dianggap yakin (≥ threshold 0,5) | 99,2% | **99,2%** |
| Benar di antara yang yakin | 93,5% | **94,4%** |

AP@50 per kelas (int8): Ayam 1,00 · Nasi goreng 0,98 · Pizza 0,98 ·
Ikan 0,98 · Nasi padang 0,97 · Rawon 0,95 · Soto 0,94 · Rendang 0,92 ·
Gado-gado 0,92 · Burger 0,91 · Mi goreng 0,90 · Sate 0,80 ·
Kentang goreng 0,72.

Threshold 0,5 = nilai terkecil yang presisinya ≥ 90% di split validasi
(90,3%). Menaikkan threshold mengurangi tebakan salah tetapi lebih sering
memanggil AI; contoh di validasi: 0,6 → 93,6% foto yakin, presisi 91,5%;
0,8 → 76,8% foto yakin, presisi 95,8%. Ubah `threshold` di
`assets/models/food_detector_labels.json` untuk mengatur ini.

Verifikasi ekspor:

- ONNX vs PyTorch (25 foto): semua deteksi ≥ 0,05 cocok, selisih skor
  ≤ 1,4e-5.
- ONNX Runtime 1.28 (versi Android/iOS) vs 1.32: top-1, coverage, dan
  presisi int8 identik di 250 foto valid+test (`scripts/eval_on_ort.py`).
- Web (onnxruntime-web 1.30.0): diuji end-to-end di aplikasi (Mode Demo →
  Foto Makanan): foto nasi goreng → "Nasi goreng" + "Ayam goreng", keduanya
  "Yakin tinggi"; foto nasi padang → diarahkan ke analisis AI.

**Batasan penting.** Foto test berasal dari sumber yang sama dengan data
training (foto internet yang rapi). Foto HP pengguna sungguhan, terutama
makanan di luar 13 kelas, bisa lebih sulit: model belum pernah melihat
"makanan lain", jadi tempe/tahu/nasi putih bisa saja ditebak sebagai salah
satu dari 13 kelas dengan yakin. Pengguna selalu memeriksa hasil sebelum
menyimpan, dan langkah berikutnya yang paling berguna adalah menambah
kelas + contoh foto makanan lain (lihat "Menambah kelas").

## Menjalankan ulang

Semua perintah dari folder `ml/food_detector`, Python 3.12, GPU NVIDIA
(training ±45 menit di RTX 3050 6 GB; CPU bisa, tapi sangat lambat).

```powershell
py -3.12 -m venv .venv
.venv/Scripts/python -m pip install torch==2.11.0 torchvision==0.26.0 --index-url https://download.pytorch.org/whl/cu128
.venv/Scripts/python -m pip install -r requirements.txt
git clone --depth 1 https://github.com/justwriteandtest/indonesian-food-detection-dataset-YOLO-.git data/raw/indofood-yolo
```

```powershell
# 1. Cek dataset
.venv/Scripts/python -I scripts/dataset_stats.py data/raw/indofood-yolo
# 2. Training (checkpoint terbaik: runs/dfine-s/best, metrik: runs/dfine-s/metrics.json)
.venv/Scripts/python -I scripts/train.py --dataset data/raw/indofood-yolo --model ustc-community/dfine-small-coco --epochs 36 --out runs/dfine-s
# 3. Ekspor ONNX + verifikasi vs PyTorch (+ versi int8)
.venv/Scripts/python -I -X utf8 scripts/export_onnx.py --checkpoint runs/dfine-s/best --dataset data/raw/indofood-yolo --out exports --int8
# 4. Evaluasi file ONNX & pilih threshold di split valid, laporan di split test
.venv/Scripts/python -I scripts/evaluate_onnx.py --model exports/food_detector.int8.onnx --dataset data/raw/indofood-yolo --labels exports/food_detector_labels.json --out exports/eval_report.json
# 5. Cek kompatibilitas dengan ONNX Runtime 1.28 (versi di Android/iOS)
py -3.12 -m venv .venv-ort128
.venv-ort128/Scripts/python -m pip install onnxruntime==1.28.0 numpy
.venv/Scripts/python -I scripts/check_ort_compat.py dump exports/food_detector.int8.onnx exports/ref.npz --dataset data/raw/indofood-yolo
.venv-ort128/Scripts/python -I scripts/check_ort_compat.py check exports/food_detector.int8.onnx exports/ref.npz
#    (int8: skor bisa bergeser ±0,04 antar versi; pastikan akurasinya sama)
.venv/Scripts/python -I scripts/eval_on_ort.py dump data/raw/indofood-yolo exports/eval_inputs.npz
.venv-ort128/Scripts/python -I scripts/eval_on_ort.py eval exports/food_detector.int8.onnx exports/eval_inputs.npz --threshold 0.5
# 6. Salin ke aplikasi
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
- **Output**: `logits (1, 300, 13)` (sigmoid, tanpa kelas background) dan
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
  ≥ 90% (tebakan teratas benar di antara foto yang dianggap yakin). Foto di
  bawah threshold → AI di server.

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

## Menambah kelas (mis. nasi putih, tempe, tahu, telur)

1. Kumpulkan ±80–150 foto per kelas baru (foto sendiri lebih aman secara
   lisensi), beri bounding box (mis. Label Studio / CVAT / Roboflow), ekspor
   format YOLO dengan struktur `train|valid|test/images|labels` + `data.yaml`.
2. Gabungkan dengan dataset ini (urutan `names` di `data.yaml` = indeks kelas).
3. Tambah entri di `class_map.json` (`food_id` harus ada di
   `lib/features/food_database/data/indonesian_food_data.dart`; tes Dart
   memeriksanya).
4. Jalankan ulang langkah 2–6 di atas.
