# Pemindai makanan PureFit (RF-DETR-Seg, di perangkat)

Foto makanan → model menandai tiap makanan (outline + nama) dan aplikasi langsung
menghitung gram & kalori. Semuanya berjalan **di HP** (ONNX Runtime); foto tidak dikirim ke server
dan tidak ada API berbayar.

| | |
|---|---|
| Model | [RF-DETR-Seg Small](https://github.com/roboflow/rf-detr) (Apache-2.0, backbone DINOv2), bobot awal pralatih COCO, **seluruh model dilatih ulang** pada foto makanan |
| Kelas | 62 makanan + Piring & Mangkuk (skala porsi) — daftar di `scripts/taxonomy.py` |
| Data latih | 25.489 foto dari 13 dataset terbuka (CC BY 4.0 / CC0 / Public Domain), label outline otomatis |
| Aplikasi | `lib/features/food_scanner/` (layar `FoodScanScreen`, aturan di `domain/`) |
| Aset | `assets/models/food_scanner.onnx` + `food_scanner_labels.json` |

## Cara kerja di aplikasi

1. Foto di-resize ke 384×384 (bilinear), dinormalisasi ImageNet, dijalankan di ONNX Runtime.
2. Tiap query model → kelas terbaik. Makanan tampil jika skor ≥ `min_score` (0,3); piring/mangkuk
   jika ≥ `container_score` (0,4). Mask < 0,2% foto dibuang, duplikat (kelas sama: IoU mask > 0,5,
   atau outline yang lebih kecil ≥ 80% di dalam yang lebih besar) dibuang.
3. **Gram dari ukuran di piring**: `gram = porsi_standar × clamp((piksel makanan / piksel piring) / ref_ratio, 0,35, 3)`,
   dibulatkan 5 g. `ref_ratio` = median rasio itu di data latih (dianggap "1 porsi standar").
   Tanpa piring/mangkuk → porsi standar (ditandai "porsi standar").
   Makanan yang porsi standarnya bukan satu potong (`merge_pieces`: bakso "1 mangkuk", sate "10 tusuk",
   siomay "1 porsi", ...) digabung dulu: semua potongan di wadah yang sama (atau semua tanpa wadah) =
   satu item, dan `ref_ratio`-nya diukur dari gabungan itu. Tahu, tempe, telur, ayam tetap per potong.
4. Skor < `threshold` → tetap tampil sebagai tebakan terbaik bertanda "perkiraan", tetapi **tidak
   dihitung** sampai dicentang (atau diubah) pengguna; ketuk untuk memilih tebakan lain (maks. 4) atau
   menggeser porsi. Tidak ada pencarian/"tambah makanan sendiri"
   di layar ini.

Aturan Python (`scripts/scan_rules.py`) = aturan Dart (`domain/scan_postprocess.dart`,
`domain/scan_result.dart`); kesamaannya diuji fixture `test/fixtures/food_scanner/rules.json`
(`scripts/make_fixture.py`). Angka evaluasi di bawah dihitung dengan aturan yang sama.

## Data

Dataset Roboflow diekspor manual (lihat `DATASETS_TO_EXPORT.md`), ditambah data lama
`ml/food_detector/data/merged-v4` (indofood, CAFSD, FoodBD, MBG + foto negatif).

- **Label sebagian.** Tiap dataset hanya melabeli sebagian makanan (mis. CalorEase tidak melabeli
  telur). `build_coco.py` mencatat per foto kelas yang benar-benar dilabeli (kelas yang muncul ≥ 5×
  di sumbernya + piring/mangkuk); `train_rfdetr.py` menutup loss klasifikasi kelas lain, jadi telur di
  foto CalorEase tidak diajarkan sebagai "latar". Label ambigu ("telur", "mie", "ayam" tanpa jenis)
  menutup grup kelasnya.
- **Outline otomatis** (`autolabel.py`, hanya offline): box dataset → mask SAM 2.1 (Apache-2.0);
  piring/mangkuk ditemukan Grounding DINO (Apache-2.0) lalu di-mask SAM 2.1.
- **Duplikat** antar dataset dibuang dengan dHash (≤ 2 bit); foto valid/test yang mirip foto train
  (≤ 6 bit) dibuang agar evaluasi jujur.
- **Negatif**: foto masakan asing (CAFSD Asia Tengah, FoodBD Bangladesh) mengajarkan "bukan hidangan
  khas Indonesia" (rendang, soto, tempe, sambal, ...). Nasi/telur/ayam/buah tidak, karena memang bisa ada.
- **Foto bukan makanan** (`fetch_nonfood.py`): 1.263 foto COCO 2017 (kucing, anjing, orang, ruangan;
  hanya CC BY 2.0 / "No known copyright restrictions") tanpa anotasi = "tidak ada makanan maupun piring
  di sini". Tanpa ini kucing krem bisa ditebak "Bubur ayam". Atribusi per foto:
  `assets/models/coco_nonfood_attribution.csv`.

Lisensi & atribusi lengkap: `assets/models/THIRD_PARTY_NOTICES.txt` (juga tampil di Lisensi aplikasi).

## Menjalankan ulang

```powershell
py -3.12 -m venv .venv
```

```powershell
.venv\Scripts\python -m pip install -r requirements.txt
```

(PyTorch CUDA: pasang dulu dari https://pytorch.org sesuai GPU.)

```powershell
# 1. zip ekspor Roboflow (format YOLOv8) -> data/raw/roboflow
.venv\Scripts\python -I -X utf8 scripts/ingest_roboflow.py C:\Users\user\Documents\PureFit\roboflow
# 2. outline + piring otomatis (GPU, ~3 jam untuk ~46 ribu foto; bisa dilanjutkan)
.venv\Scripts\python -I -X utf8 scripts/autolabel.py
# 2b. foto bukan makanan dari COCO 2017 (anotasi ~250 MB + ~1.300 foto)
.venv\Scripts\python -I -X utf8 scripts/fetch_nonfood.py --zip data/raw/coco2017/annotations_trainval2017.zip --out data/raw/coco2017/nonfood --labels data/labels
# 3. dataset COCO segmentasi
.venv\Scripts\python -I -X utf8 scripts/build_coco.py --labels data/labels --out data/coco-nf --min-train 40
# 4. latih (RTX 3050 6 GB: ~50 menit/epoch, 8 epoch). supervise_train.py menjalankan train_rfdetr.py,
#    melanjutkan dari checkpoint_N.ckpt terbaru bila crash/macet, dan mencegah Windows tidur otomatis.
.venv\Scripts\python -u -I -X utf8 scripts/supervise_train.py --run runs/seg-small --epochs 8 -- --data data/coco --out runs/seg-small --size small --epochs 8 --batch 4 --accum 4 --workers 4 --eval-interval 2
# 5. ekspor ONNX + int8 + kalibrasi porsi + file label
.venv\Scripts\python -I -X utf8 scripts/export_model.py --checkpoint runs/seg-small/checkpoint_best_total.pth --data data/coco --out exports/final
# 6. evaluasi (memilih ambang "yakin" di valid, lapor di test, LeFood, foto bebas)
.venv\Scripts\python -I -X utf8 scripts/evaluate.py --model exports/final/food_scanner.onnx --labels exports/final/food_scanner_labels.json --data data/coco --out exports/final/eval --write-threshold --photos FOTO1.jpg FOTO2.jpg
# 7. salin exports/final/food_scanner.onnx & food_scanner_labels.json ke assets/models/
#    (model_id di label = 16 heksa awal sha256 model. Model diganti manual tanpa labelnya? flutter test gagal
#    dan menampilkan model_id yang benar ("Expected"); salin ke food_scanner_labels.json)
# Fine-tune dari model lama (04-12-2026: 3 epoch, lr 5e-5, ~3 jam):
#   ... supervise_train.py --run runs/seg-small-nf --epochs 3 -- --data data/coco-nf --out runs/seg-small-nf --epochs 3 --lr 5e-5 --weights runs/seg-small/checkpoint_best_total.pth (opsi lain sama dengan langkah 4)
# Aturan porsi berubah tanpa melatih ulang: hitung ulang ref_ratio/merge_pieces saja (ambang tetap):
#   .venv\Scripts\python -I -X utf8 scripts/export_model.py --checkpoint none --data data/coco-nf --out exports/nf-int8 --recalibrate
```

Cek kompatibilitas ONNX Runtime versi HP (1.28):
`<venv ORT 1.28>\python -I scripts/check_export.py --run-only exports/final/food_scanner.onnx`.

## Hasil

Latihan 8 epoch (29-11-2026), RTX 3050 6 GB. Laporan lengkap: `exports/final/eval/eval_report.json`
(tidak di-commit; buat ulang dengan langkah 5–6).

| Validasi (2.035 foto) | ep 2 | ep 4 | ep 6 | ep 8 |
|---|---|---|---|---|
| box mAP 50:95 | 0,292 | 0,357 | 0,372 | **0,384** |
| mask mAP 50:95 | 0,272 | 0,336 | 0,345 | **0,353** |

Ekspor: int8 38 MB (fp32 123 MB; doc_string jejak ekspor dibuang, -11 MB). Conv ikut int8 diuji: 33 MB tapi 3,6x lebih lambat & kesepakatan 93% -> tidak dipakai. 95,5% deteksi sama kelas & mask dengan fp32 (median IoU mask 0,99),
CPU 148 ms vs 281 ms. Jalan di ONNX Runtime 1.28 (versi aplikasi).

**Test (1.396 foto, aturan aplikasi):**

| | presisi | recall |
|---|---|---|
| Yakin (skor ≥ 0,75, dipilih agar presisi valid ≥ 0,9) | 0,92 | 0,21 |
| Semua yang tampil (≥ 0,3, sebagian bertanda "perkiraan") | 0,61 | 0,59 |

- Makanan yang ditemukan: nama benar di tebakan pertama 86,5%, di 4 tebakan (layar "ganti") 96,8%.
- Foto masakan asing (119): 0% diberi nama hidangan khas Indonesia dengan yakin; 5% ada makanan
  apa pun dengan yakin.
- Kuat: nasi putih, bakwan, nugget, donat, pisang, nanas, telur dadar, tahu/tempe goreng.
  Lemah (recall < 0,3): kerupuk, gado-gado, lalapan, opor ayam, udang, buncis, gudeg, nasi padang,
  mi ayam, alpukat, tempe orek, telur balado — data latih sedikit atau bentuknya mirip makanan lain.

**Gram vs berat asli (LeFood, foto ditimbang):** perkiraan dari ukuran di piring **belum lebih baik**
dari porsi standar. Nasi putih (78 foto): median 95 g vs asli 146 g, galat median 33% (porsi standar
150 g: 14%). Telur ceplok 58% vs 8%, tempe goreng 113% vs 32%; hanya perkedel (38% vs 56%) dan tahu
goreng sedikit lebih baik. LeFood memakai piring/ompreng besar, sedangkan `ref_ratio` dihitung dari
foto restoran — rasio makanan/piring tidak sebanding antar jenis wadah. Rendang, telur balado, opor
di LeFood tidak terdeteksi.

### Fine-tune dengan foto bukan makanan (04-12-2026)

Model di aplikasi sekarang: `runs/seg-small-nf` (3 epoch dari model di atas, data `data/coco-nf`),
int8 38 MB. Validasi mask mAP 50:95 0,365 (model lama 0,353; validasi kini juga berisi foto bukan
makanan). Ekspor memilih fp32 karena int8 hanya 94,3% sama dengan fp32 (batas 95%), tetapi pada test
keduanya hampir identik (presisi/recall yakin 0,898/0,274 vs 0,899/0,274), jadi int8 yang dipakai.

Test `data/coco-nf` (1.513 foto, termasuk 117 foto bukan makanan), ambang dipilih ulang di valid
untuk masing-masing model (presisi valid ≥ 0,9):

| | model lama (ambang 0,8) | model baru (ambang 0,7) |
|---|---|---|
| Yakin: presisi / recall | 0,886 / 0,156 | 0,898 / 0,274 |
| Semua yang tampil: presisi / recall | 0,566 / 0,589 | 0,651 / 0,595 |
| Nama benar di tebakan pertama / di 4 tebakan | 86,5% / 96,8% | 88,5% / 97,4% |
| Foto bukan makanan yang menampilkan makanan (apa pun) | 78,6% | 2,6% |
| Foto bukan makanan dengan makanan "yakin" | 14,5% | 0% |
| Foto masakan asing dengan makanan "yakin" | 3,4% | 5,0% |

- Angka model baru memakai aturan baru (duplikat bersarang dibuang); sebagian kenaikan presisi
  "semua yang tampil" berasal dari aturan itu.
- Foto bukan makanan di test berasal dari sumber yang sama dengan contoh negatif latihan (COCO), jadi
  2,6% kemungkinan terlalu optimistis untuk foto kucing pengguna.
- LeFood (sampel kecil): tahu goreng ditemukan 25% (lama 58%, 12 foto), perkedel 59% (lama 41%).
