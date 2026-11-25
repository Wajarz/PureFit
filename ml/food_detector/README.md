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
| Nasi goreng, rendang, soto, rawon, sate, gado-gado (box otomatis) + contoh negatif: bakso, pempek | [Indonesian Food Image](https://doi.org/10.17632/vtjd68bmwt.1) (Mendeley Data) | CC BY 4.0 |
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

Model di aplikasi (versi 2026.11.25): D-FINE small 19 kelas, resep sama dengan
versi sebelumnya (2026.11.24): 16 epoch dari checkpoint 13 kelas
(`--init-from`, baris kepala klasifikasi kelas lama disalin), foto indofood
diambil 2× per epoch (`--oversample indofood=2`), loss klasifikasi kelas yang
tidak dilabeli sebuah sumber **ditutup** (lihat Detail teknis). Bedanya hanya
data: **+1.030 foto train hidangan** dari "Indonesian Food Image" (nasi
goreng 245, rendang 185, soto/rawon/sate/gado-gado masing-masing 150), dengan
box otomatis (`scripts/pseudo_label_folders.py`: kelas dari nama folder,
posisi dari model versi sebelumnya, hanya foto dengan skor box ≥ 0,25; dicek
visual dengan lembar kontak). Di foto itu hanya hidangan utama yang diberi
box, jadi lauk/pendamping yang mungkin terlihat (ayam, ikan, sate, nasi,
telur, tempe, tahu, kentang; untuk rendang juga nasi padang) tidak diberi
sinyal, sedangkan hidangan mirip lain tetap belajar "bukan ini". Alasannya:
di versi sebelumnya nasi goreng hanya punya ±80 foto train dan sering hampir
seri dengan rendang/nasi padang (foto nasi goreng pengguna: 0,38 vs 0,35 vs
0,30).

Checkpoint terbaik epoch 10, 100 menit di RTX 3050; diekspor ke ONNX **int8**
(26 MB). Semua angka diukur dengan file ONNX yang sama dengan di aplikasi dan
dengan aturan aplikasi (`scripts/app_rules.py` = `confidentDetections` di
Dart): threshold hidangan **0,70**, threshold komponen (nasi putih/tempe/
tahu/telur) **0,85**, komponen di dalam hidangan komposit yang yakin tidak
ditampilkan terpisah. Cara memilih threshold: lihat bagian Threshold.

Data gabungan (`data/merged`, dibuat `build_dataset.py`):

| Split | Foto berlabel | Foto "makanan lain" (negatif) |
|---|---|---|
| train | 3.391 (indofood 1.000, Indonesian Food Image 1.030, FoodBD 537, MBG 333, CAFSD 300, Indonesia Food 191) | 830 |
| valid | 583 (+234 Indonesian Food Image) | 180 |
| test | 539 (328 sama dengan versi sebelumnya + 211 Indonesian Food Image) | 230 (sama) |

Split train/valid/test sumber lama **tidak berubah** (diperiksa per nama
file). Anti-bocor: foto Indonesian Food Image yang hampir identik (dHash ≤ 4
bit) dengan foto valid/test mana pun dibuang dari semua split, dan foto
valid/test-nya yang hampir identik dengan foto train/valid mana pun juga
dibuang (56 foto).

### Sebelum vs sesudah: split test gabungan (539 foto berlabel, 230 negatif)

| Metrik | Versi sebelumnya (0,60 / 0,80) | **Sekarang (0,70 / 0,85)** |
|---|---|---|
| Tebakan teratas benar (top-1) | 86,8% | **91,1%** |
| Foto dianggap yakin (coverage) | 76,1% | **80,1%** |
| Benar di antara yang yakin | 94,1% | **96,1%** |
| Langsung salah (berlabel) | 4,5% | **3,2%** |
| **Makanan lain salah-yakin** (230) | **7,8%** | 11,7% |
| mAP@50 / mAP@50:95 | 0,764 / 0,681 | **0,787 / 0,697** |

Per hidangan yang ditambah fotonya (top-1 / benar & yakin):

| Hidangan (foto test) | Versi sebelumnya | **Sekarang** |
|---|---|---|
| Nasi goreng (45) | 84% / 82% (3× dikira mi goreng) | **100% / 100%** |
| Rendang (41) | 76% / 63% | **93% / 88%** |
| Rawon (47) | 89% / 79% | **98% / 96%** |
| Soto (50) | 92% / 84% | **96% / 96%** |
| Sate (48) | 96% / 83% | **98% / 94%** |
| Gado-gado (36) | 83% / 58% | **89% / 81%** |

Sebagian foto test Indonesian Food Image dipilih karena model versi
sebelumnya sudah menemukan hidangannya (skor ≥ 0,25), jadi tabel di atas
sedikit menguntungkan model sebelumnya untuk sumber itu. Uji yang
sebaliknya: **foto "sulit"** = 958 foto folder yang TIDAK dipakai sama sekali
(skor model sebelumnya < 0,25; `build_dataset.py --idfood-hard`, box = seluruh
gambar, isinya apa adanya dari web termasuk foto kemasan/kolase):

| Foto sulit | Versi sebelumnya | **Sekarang** |
|---|---|---|
| Top-1 (958) | 3,7% | **41,1%** |
| Foto dianggap yakin | 15,0% | **48,6%** |
| Benar di antara yang yakin | 0% | **63,9%** |
| Top-1 nasi goreng (220) / rendang (82) | 1% / 5% | **57% / 30%** |

Harga yang dibayar: **lebih banyak "makanan lain" ditebak dengan yakin**
(7,8% → 11,7% = 18 → 27 dari 230 foto; kebanyakan dikira gado-gado/soto),
dipilih sadar demi mengenali nasi goreng dkk. (lihat Threshold):

| Makanan lain (tidak ada di daftar kelas) | Versi sebelumnya | **Sekarang** |
|---|---|---|
| bakso & pempek (30) | 13,3% | 16,7% |
| bakso, capcay, sayur sop, donat, dll. dari Indonesia Food (54) | 5,6% | 9,3% |
| khas Bangka Belitung (26) | 0,0% | 11,5% |
| hidangan Asia Tengah (80) | 13,8% | 17,5% |
| makanan Bangladesh tanpa nasi/telur (40) | 0,0% | 0,0% |

(Model 13 kelas lama di develop: 78,7% dari 230 foto ini salah-yakin.)

### Kelas lama: benchmark lama (125 foto test indofood)

| Metrik | Model lama 13 kelas (develop, t=0,5) | Versi sebelumnya | **Sekarang** | Target |
|---|---|---|---|---|
| Tebakan teratas benar (top-1) | 93,6% | 91,2% | **89,6%** | ≥ 93% |
| Foto dianggap yakin (coverage) | 99,2% | 94,4% | **90,4%** | ≥ ±97% |
| Benar di antara yang yakin | 94,4% | 93,2% | **93,8%** | ≥ ±94% |
| mAP@50 / mAP@50:95 | 0,921 / 0,819 | 0,887 / 0,799 | **0,885 / 0,797** | |
| AP@50 Nasi goreng | 0,98 | 0,93 | **0,87** (5 foto) | ≥ 0,95 |

Di benchmark kecil ini model sekarang 2 foto lebih sedikit benar (ayam & ikan
goreng masing-masing 1 foto) dan sedikit lebih jarang yakin. Target kelas
lama belum tercapai, sama seperti versi sebelumnya (trade-off diterima
24-11-2026). AP@50 per kelas lama, sekarang: Ayam 0,93 · Burger 0,88 ·
Kentang goreng 0,70 · Gado-gado 0,79 · Ikan 0,98 · Mi goreng 0,90 ·
Nasi goreng 0,87 · Nasi padang 0,93 · Pizza 0,97 · Rawon 0,94 · Rendang 0,91 ·
Sate 0,80 · Soto 0,90.

### Foto demo

| Foto | Model lama 13 kelas | Versi sebelumnya | **Sekarang** |
|---|---|---|---|
| Foto nasi goreng pengguna (nasi goreng, ikan, kerupuk) | – | belum dikenali (Nasi goreng 0,38, Rendang 0,35, Nasi padang 0,30) | **Nasi goreng 0,75** (Rendang 0,48) |
| Foto pengguna: nasi putih, ikan, telur dadar | – | belum dikenali (nasi putih 0,75 < 0,80) | **Nasi putih 0,90** |
| `Nasi Goreng_043` (nasi goreng + ayam goreng) | Ayam goreng 0,89 + Nasi goreng 0,85 | Ayam goreng 0,78 | belum dikenali (Ayam goreng 0,54) |
| `nasi_004` (nasi putih) | Nasi goreng 0,62 (salah) | Nasi putih 0,87 | **Nasi putih 0,91** |
| `telurdadar_001` (telur dadar) | Rendang 0,57 (salah) | belum dikenali (0,67) | belum dikenali (telur dadar 0,46) |
| `tahu-goreng_003` (tahu goreng) | Gado-gado 0,83 (salah) | belum dikenali | belum dikenali (tahu 0,39 = tempe 0,39) |

"Belum dikenali" = pengguna memilih makanannya dari database makanan.

### Kelas baru (komponen): split test gabungan

| Kelas | AP@50 | Foto satu-makanan: top-1 | Benar & yakin |
|---|---|---|---|
| Nasi putih (51 foto) | 0,94 | 98% | 96% |
| Telur dadar (35) | 0,90 | 86% | 51% |
| Telur ceplok (25) | 0,69 | 80% | 40% |
| Telur rebus (22) | **0,32** | 68% | 5% |
| Tempe (6) | 0,78 | 100% | 0% |
| Tahu (6) | **0,29** | 83% | 0% |

Komponen butuh skor 0,85, jadi tempe, tahu, telur rebus, dan sebagian telur
dadar/ceplok masih "belum dikenali" walaupun tebakan teratasnya sering benar.

Uji independen dengan **LeFood-Set** (foto rumah sakit, satu hidangan di
piring putih; sumber & gaya foto ini tidak ada di data training):

| Foto LeFood | Versi sebelumnya: benar-yakin / salah-yakin | **Sekarang** |
|---|---|---|
| Nasi putih (78) | 99% / 0% | 92% / 0% |
| Telur mata sapi (20) | 35% / 0% | 15% / 0% |
| Telur bumbu bali (21) | 0% / 0% | 0% / 0% |
| Tempe goreng/bacem (34) | 0% / 15% | 0% / 15% |
| Tahu goreng/bulat/kecap (31) | 0% / 13% | 0% / 3% |
| Sayur, sup, perkedel, kroket, dll. (92) | – / 9% | – / 10% |

Artinya: nasi putih dikenali dengan baik di foto baru, telur sebagian;
**tempe, tahu, dan telur rebus belum**, tetapi model lebih sering ragu
(→ pilih dari database) daripada salah.

### Threshold

Prosedur biasa (`evaluate_onnx.py --per-group --max-negative-rate 0.1`,
dipilih di valid) memberi **0,75 / 0,70** (hidangan / komponen); di test
hasilnya makanan lain salah-yakin 13,9% dan LeFood negatif 16,3%, lebih buruk
dari versi sebelumnya. Karena itu threshold dibandingkan di valid, test, dan
LeFood sekaligus (`exports/` tidak di-commit; tabel di bawah dari test) dan
**dipilih pemilik produk: 0,70 / 0,85** (25-11-2026), supaya foto nasi goreng
pengguna (0,748) dikenali. Karena test & LeFood ikut dilihat saat memilih,
angka test di atas sedikit optimistis.

| Hidangan / komponen | Coverage | Presisi | Makanan lain salah-yakin | LeFood negatif | Foto nasi goreng pengguna |
|---|---|---|---|---|---|
| Versi sebelumnya 0,60 / 0,80 | 76,1% | 94,1% | 7,8% | 8,7% | tidak |
| 0,75 / 0,70 (prosedur biasa) | 82,7% | 96,0% | 13,9% | 16,3% | tidak (0,748) |
| **0,70 / 0,85 (dipakai)** | **80,1%** | **96,1%** | **11,7%** | **9,8%** | **ya** |
| 0,80 / 0,85 (lebih ketat) | 76,4% | 97,3% | 9,1% | 7,6% | tidak |
| 0,85 / 0,85 | 73,7% | 97,7% | 5,7% | 6,5% | tidak |

Di `assets/models/food_detector_labels.json`: `threshold` (global, untuk
hidangan) dan `threshold` per kelas untuk komponen; naikkan untuk lebih jarang
salah yakin, tapi lebih sering pengguna mencari sendiri di database.

Verifikasi ekspor:

- ONNX vs PyTorch (12 foto): semua deteksi ≥ 0,05 cocok, selisih skor
  ≤ 8,0e-6.
- ONNX Runtime 1.28 (versi Android/iOS) vs 1.32: model float32 identik
  (20 foto, selisih skor 2,7e-6). Skor int8 sedikit bergeser (kernel int8
  berbeda); dengan aturan aplikasi di test: coverage 80,5% vs 80,1%, presisi
  96,1% vs 96,1%, top-1 91,8% vs 91,1%, makanan lain yakin 12,2% vs 11,7%
  (1 foto dari 230) (`scripts/eval_on_ort.py --labels`).
- float32 vs int8 (test, aturan yang sama): top-1 90,5% vs 91,1%, mAP@50
  0,783 vs 0,787, presisi 96,3% vs 96,1%.

**Batasan penting.** Sebagian besar foto test berasal dari sumber yang sama
dengan data training, dan box Indonesian Food Image dibuat otomatis (sebagian
kecil hanya menutupi sebagian hidangan). Foto sulit & LeFood di atas
menunjukkan foto dari sumber baru bisa jauh lebih sulit. Pengguna selalu
memeriksa hasil sebelum menyimpan.

## Menjalankan ulang

Semua perintah dari folder `ml/food_detector`, Python 3.12, GPU NVIDIA
(training ±45 menit untuk model 13 kelas + ±100 menit untuk 19 kelas di RTX 3050
6 GB; CPU bisa, tapi sangat lambat).

```powershell
py -3.12 -m venv .venv
.venv/Scripts/python -m pip install torch==2.11.0 torchvision==0.26.0 --index-url https://download.pytorch.org/whl/cu128
.venv/Scripts/python -m pip install -r requirements.txt
```

```powershell
# 0. Unduh data (±1 GB, tanpa akun; "Indonesia Food" diekspor manual ke data/raw/rf-indofood) lalu gabungkan.
#    data_sources/idfood_boxes.json (box otomatis foto Indonesian Food Image) sudah di-commit; untuk membuatnya ulang
#    dengan model lain: .venv/Scripts/python -I -X utf8 scripts/pseudo_label_folders.py --model MODEL.int8.onnx --raw data/raw --out data_sources/idfood_boxes.json
.venv/Scripts/python -I scripts/fetch_sources.py --raw data/raw
.venv/Scripts/python -I scripts/build_dataset.py --raw data/raw --out data/merged
.venv/Scripts/python -I scripts/build_dataset.py --raw data/raw --out data/eval-lefood --lefood
.venv/Scripts/python -I scripts/build_dataset.py --raw data/raw --out data/eval-idfood-hard --idfood-hard data/merged
# 1. Cek dataset
.venv/Scripts/python -I scripts/dataset_stats.py data/merged
# 2a. Model 13 kelas (titik awal; hanya indofood)
.venv/Scripts/python -I scripts/train.py --dataset data/raw/indofood-yolo --model ustc-community/dfine-small-coco --epochs 36 --out runs/dfine-s
# 2b. Model 19 kelas, mulai dari 2a (checkpoint terbaik: runs/dfine-s-19/best).
#     data/merged/sources.json menandai indofood & idfood-* sebagai "partial_labels" -> loss kelas yang tidak dilabeli ditutup
.venv/Scripts/python -I scripts/train.py --dataset data/merged --model ustc-community/dfine-small-coco --init-from runs/dfine-s/best --oversample indofood=2 --epochs 16 --out runs/dfine-s-19
# 3. Ekspor ONNX + verifikasi vs PyTorch (+ versi int8)
.venv/Scripts/python -I -X utf8 scripts/export_onnx.py --checkpoint runs/dfine-s-19/best --dataset data/merged --out exports --int8
# 4. Evaluasi file ONNX & pilih threshold hidangan/komponen di split valid, laporan di split test (per sumber & per kelas)
.venv/Scripts/python -I -X utf8 scripts/evaluate_onnx.py --model exports/food_detector.int8.onnx --dataset data/merged --max-negative-rate 0.1 --per-group --labels exports/food_detector_labels.json --out exports/eval_report.json
#    (versi ini: threshold lalu diubah manual di food_detector_labels.json ke hidangan 0.7 / komponen 0.85, lihat "Threshold";
#    laporan dengan threshold dari file label: tambahkan --rules exports/food_detector_labels.json tanpa --per-group/--labels)
#    foto sulit Indonesian Food Image (tidak dipakai training)
.venv/Scripts/python -I -X utf8 scripts/evaluate_onnx.py --model exports/food_detector.int8.onnx --dataset data/eval-idfood-hard --pick-threshold-on test --report-on test --rules exports/food_detector_labels.json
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
.venv-ort128/Scripts/python -I scripts/eval_on_ort.py eval exports/food_detector.int8.onnx exports/eval_inputs.npz --threshold 0.7 --labels exports/food_detector_labels.json
.venv/Scripts/python -I scripts/eval_on_ort.py eval exports/food_detector.int8.onnx exports/eval_inputs.npz --threshold 0.7 --labels exports/food_detector_labels.json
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
  Foto Indonesian Food Image (`idfood-*`) juga memakai mask: semua kelas
  dilabeli kecuali lauk/pendamping (ayam, ikan, sate, kentang, nasi putih,
  tempe, tahu, telur; rendang juga nasi padang).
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
