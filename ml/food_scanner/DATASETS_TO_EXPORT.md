# Dataset Roboflow yang perlu diekspor (manual, akun Roboflow gratis)

Semua dataset di bawah berlisensi **CC BY 4.0** (wajib atribusi, sudah diurus di
aplikasi) atau **Public Domain / CC0**. Tidak ada yang AGPL/GPL/non-komersial.

Cara ekspor (sama seperti "Indonesia Food" sebelumnya), untuk tiap tautan:

1. Buka tautannya (versi dataset sudah benar di tautan).
2. Klik **Download Dataset**.
3. Format: **YOLOv8** (kalau ada pilihan "YOLOv8 Oriented Bounding Boxes", jangan yang itu).
4. Pilih **Download zip to computer**, lalu **Continue**.
5. Simpan semua zip ke satu folder, misalnya `C:\Users\user\Documents\PureFit\roboflow\`
   (nama file biarkan apa adanya).

Kalau satu dataset gagal/terlalu lama, lewati saja. Urutan = paling penting dulu.

| # | Dataset | Foto | Isi (contoh kelas) | Lisensi |
|---|---|---|---|---|
| 1 | [Indonesian Food Detection v2](https://universe.roboflow.com/food-detection-detr/indonesian-food-detection/dataset/2) | 8.956 | nasi goreng, nasi putih, tahu goreng, telur goreng, telur rebus, tempe goreng, burger | CC BY 4.0 |
| 2 | [CalorEase v1](https://universe.roboflow.com/bangkit-feldj/calorease/dataset/1) | 4.240 | ayam goreng, mie ayam, nasi putih, pempek, rendang, sambal, sate, soto, tahu, tempe | CC0 |
| 3 | [Indonesian Food (a) v8](https://universe.roboflow.com/a-gsuxa/indonesian-food-cd2d4/dataset/8) | 3.720 | ayam goreng, bakso, capcay, ikan goreng, mie/nasi goreng, nasi putih, pempek, rendang, sate, ... | CC BY 4.0 |
| 4 | [Food Detection (FONA) v10](https://universe.roboflow.com/fona/food-detection-yvcmw/dataset/10) | 3.581 | ayam bakar/goreng, bakso, bakwan, batagor, bihun, capcay, gado-gado, kerupuk, opor ayam, perkedel, ... | Public Domain |
| 5 | [Food (USU) v1](https://universe.roboflow.com/universitas-sumatera-utara-h9u4i/food-0yybl/dataset/1) | 3.132 | ayam, bakso, bakwan, batagor, bayam, bihun, capcay, daun singkong, ikan, kerupuk, ... | CC BY 4.0 |
| 6 | [SnapCal v6](https://universe.roboflow.com/snapcal-4vbih/snapcal-3lsxh/dataset/6) | ±4.800 | puluhan olahan ayam (bacem, bakar, goreng, balado, katsu, ...), acar, ... | CC BY 4.0 |
| 7 | [Food (hujan rintik) v1](https://universe.roboflow.com/hujan-rintik-makeup-vcz1h/food-5ayb7/dataset/1) | 2.421 | bakso, donat, kentang goreng, nasi putih, nugget, perkedel, rendang, telur balado, ... | CC BY 4.0 |
| 8 | [indonesian food-2000 v2](https://universe.roboflow.com/binuspat-thesis/indonesian-food-2000/dataset/2) | 2.228 | ayam goreng, nasi putih, sambal, tahu goreng, tempe goreng | CC BY 4.0 |
| 9 | [Food Detection (NutreecyAi) v2](https://universe.roboflow.com/nutreecyai/food-detection-fwxla/dataset/2) | 1.925 | ayam goreng, bakso, bakwan, bubur ayam, nasi, sambal, sate, ... + **piring, mangkuk** | CC BY 4.0 |
| 10 | [Indonesian Food (Jenny) v1](https://universe.roboflow.com/jenny-cfchd/indonesian-food-gahjm/dataset/1) | 1.228 | batagor, bubur ayam, cakwe, dadar gulung, klepon, lontong sayur, martabak manis, pecel lele, risol, ... | CC BY 4.0 |
| 11 | [FOOD (makanan daerah) v2](https://universe.roboflow.com/makanandaerah/food-v66yo/dataset/2) | 1.017 | ayam betutu, ayam taliwang, coto, empal gentong, gudeg, kerak telor, papeda, pempek, rawon, ... | CC BY 4.0 |
| 12 | [indonesian combination food v13](https://universe.roboflow.com/machinelearning-4tyun/indonesian-combination-food/dataset/13) | ±780 | ayam bakar, bakso, bihun, capcay, kerupuk, lalapan, lontong, ... (piring campuran) | CC BY 4.0 |
| 13 | [Food Calories v3](https://universe.roboflow.com/object-detection-uhizj/food-calories/dataset/3) | 1.000 | ayam/ikan/mie/nasi goreng, nasi putih, rendang, terong balado, tumis kangkung, ... | Public Domain |
| 14 | [INDONESIAN FOODS (Bahar) v1](https://universe.roboflow.com/bahar-fqhjo/indonesian-foods-vov87/dataset/1) | 1.167 | dada/paha ayam, nasi, sate, tahu, tempe | CC BY 4.0 |

Lisensi dicek di halaman masing-masing dataset pada 25-11-2026. Foto yang sama
di beberapa dataset akan dibuang otomatis (dHash), dan foto evaluasi tidak
akan bocor ke training.

## Tambahan siomay & batagor (Desember 2026)

Siomay dan batagor masih lemah di model (test: siomay recall 35%, batagor 46%). Ekspor dengan cara
yang sama (YOLOv8, zip) ke `C:\Users\user\Documents\PureFit\roboflow\`. Halaman Roboflow menolak
akses otomatis saat dicari, jadi lisensi dan isi dataset baru (A3, A4) **belum dicek**: buka
halamannya, pastikan lisensinya CC BY 4.0 atau Public Domain dan tipenya Object Detection atau
Instance Segmentation. Dataset tipe Classification tidak bisa dipakai (tidak ada kotak per makanan).

| # | Dataset | Isi | Lisensi |
|---|---|---|---|
| A1 | #5 [Food (USU) v1](https://universe.roboflow.com/universitas-sumatera-utara-h9u4i/food-0yybl/dataset/1) | **sudah diimpor sejak awal** (`food-v1`); 27 kelas, **tanpa batagor** (baris #5 di atas keliru) | CC BY 4.0 |
| A2 | #10 [Indonesian Food (Jenny) v1](https://universe.roboflow.com/jenny-cfchd/indonesian-food-gahjm/dataset/1) | tidak tersedia lagi di Roboflow (04-12-2026) | - |
| A3 | [Deteksi-Gizi-MBG v4](https://universe.roboflow.com/muhammad-choirun-niam/deteksi-gizi-mbg-nd5og/dataset/4) | diimpor (`deteksi-gizi-mbg-v4`) tapi **tidak dipakai**: hanya 1 siomay (satu butir di nampan MBG); aturan satu-item-per-piring akan melabeli seluruh nampan sebagai siomay. Folder hasil ekstraknya dipindah ke `data/raw/excluded/` supaya tidak ikut autolabel. | CC BY 4.0 (data.yaml zip) |
| A4 | [Batagor classification v1](https://universe.roboflow.com/clasifikasi-batagor/batagor-classification/dataset/1) | **dipakai** (`batagor-classification-v1`): 25 foto, batagor per butir, digabung per piring | CC BY 4.0 (data.yaml zip) |

Sengaja tidak dipakai: "Batagor kering" (kemungkinan keripik batagor kemasan, kalorinya beda) dan
"batagor" PKM (tipe Classification). Belum ditemukan dataset deteksi lain yang berisi siomay.

Label siomay/batagor dari sumber mana pun digabung menjadi satu outline per piring, termasuk isinya
(kentang, telur, tahu, kol, bumbu kacang): lihat `WHOLE_PLATE_DISHES` di `scripts/build_coco.py`.

## Tambahan makanan lemah (Desember 2026)

Makanan yang paling sering terlewat model (test set, model sekarang): udang, buncis, gudeg, jeruk, kerupuk,
gado-gado, opor ayam. Ekspor dengan cara yang sama (YOLOv8, zip, versi terbaru bila tautan tidak menyebut
versi). Tautan B3-B7 dan halaman pencarian diambil dari hasil mesin pencari: halaman Roboflow menolak akses
otomatis, jadi **lisensi, tipe, dan isinya belum dicek**. Sebelum mengunduh, pastikan lisensinya CC BY 4.0,
CC0, atau Public Domain, dan tipenya Object Detection atau Instance Segmentation (bukan Classification).

| # | Dataset | Isi yang dicari | Catatan |
|---|---|---|---|
| B1 | #7 [Food (hujan rintik) v1](https://universe.roboflow.com/hujan-rintik-makeup-vcz1h/food-5ayb7/dataset/1) | perkedel, telur balado, rendang | dari daftar November, lisensi sudah dicek, belum pernah diunduh |
| B2 | #11 [FOOD (makanan daerah) v2](https://universe.roboflow.com/makanandaerah/food-v66yo/dataset/2) | gudeg, rawon, pempek | dari daftar November, lisensi sudah dicek, belum pernah diunduh |
| B3 | [kalori ADI](https://universe.roboflow.com/kalori-makanan/kalori-adi) | gudeg, opor ayam (95 kelas) | |
| B4 | [Indonesian-Traditional-Cuisine](https://universe.roboflow.com/president-university-y2m5p/indonesian-traditional-cuisine) | gado-gado, rawon, mungkin gudeg (718 foto) | |
| B5 | [Ayam](https://universe.roboflow.com/ayam/ayam-qxplc) | "Opor ayam dan telur" (±1.018 foto) | |
| B6 | [Warteg Enak](https://universe.roboflow.com/iris-eye-so978/warteg-enak) | kerupuk putih (265 foto, 36 kelas) | hasil pencarian menyebut CC0 |
| B7 | [Pengenalan kualitas buah jeruk](https://universe.roboflow.com/kualitas-jeruk/pengenalan-kualitas-buah-jeruk) | jeruk (±2.628 foto) | hasil pencarian menyebut CC0; kemungkinan foto buah close-up, bukan di piring |

Belum ada tautan langsung yang meyakinkan untuk gado-gado, buncis, dan udang; halaman pencarian per kelas:
[gado-gado](https://universe.roboflow.com/search?q=class:%22gado-gado%22) (cari "Dietary App Segment", instance
segmentation, ±3.490 foto), [tumis buncis](https://universe.roboflow.com/search?q=class%3Atumis+buncis) (cari
"NUTRIPEDIA", juga berisi jeruk), [shrimp](https://universe.roboflow.com/search?q=class%3Ashrimp) (hanya foto udang
matang di piring; bukan udang hidup atau benur).

Sengaja tidak dipakai: "kerupuk augmentasi" (50 foto hasil augmentasi) dan "Deteksi Kerupuk" (kelasnya babi,
kambing, sapi; label tidak cocok).

### Hasil unduhan (05-12-2026)

Lisensi dibaca dari `data.yaml` di tiap zip. Zip disalin ke `C:\Users\user\Documents\PureFit\roboflow-b\`
(zip "hujan rintik" diberi nama `Food-Hujan-Rintik.v1i.yolov8.zip`, karena nama aslinya menjadi folder
`food-v1` yang sudah dipakai Food (USU) dan akan dilewati diam-diam oleh `ingest_roboflow.py`).

| # | Zip | Folder | Foto diekstrak (train/valid/test) | Lisensi | Catatan |
|---|---|---|---|---|---|
| B1 | food.v1i (hujan rintik) | `food-hujan-rintik-v1` | 1995/426/0 | CC BY 4.0 | augmentasi: flip, rotasi ±22°, noise 7% |
| B2 | FOOD.v1i (makanan daerah) | - | - | CC BY 4.0 | **tidak dipakai**: terunduh v1 (40 foto, hanya Ayam Betutu), bukan v2; gudeg/rawon/pempek sudah ada di B4 |
| B3 | kalori ADI v16 | `kalori-adi-v16-augmentasi-diubah` | 345/42/84 | CC BY 4.0 | 92 kelas, banyak kue/jajanan yang bukan kelas PureFit; augmentasi: flip, rotasi 90° |
| B4 | Indonesian-Traditional-Cuisine v2 | `indonesian-traditional-cuisine-v2` | 485/113/1 | CC BY 4.0 | tanpa augmentasi |
| B5 | Ayam v1 | - | - | CC BY 4.0 | **tidak dipakai**: semua salinan train diberi noise 12%, banyak outline salah; dipindah ke `data/raw/excluded/` |
| B6 | Warteg Enak v1 | `warteg-enak-v1` | 225/14/26 | Public Domain | augmentasi: rotasi 90° dan ±30° |
| B7 | pengenalan kualitas buah jeruk v6 | `pengenalan-kualitas-buah-jeruk-v6-jeruk` | 1837/525/266 | Public Domain | jeruk utuh close-up; foto jeruk busuk dibuang, dibatasi 500/40/40 foto di `build_coco.py` |
| - | Dietary App Segment v1 | `dietary-app-segment-v1` | 2412/678/400 | **MIT** | segmentasi (poligon dipakai langsung); berisi gado-gado, opor ayam, kerupuk, udang; augmentasi: flip, rotasi, shear. MIT boleh komersial, wajib atribusi seperti CC BY |

Zip versi "augmentasi" tidak berisi foto asli train: tiap foto hanya ada sebagai 3-4 salinan yang diubah,
dengan nama "<asli>.rf.<hash>". Nama asli tidak unik, jadi `ingest_roboflow.py` menyimpan ceil(n / versi)
salinan per (split, nama) di train dan semua file valid/test. Versi tanpa augmentasi (fork dataset di
Roboflow, buat versi baru tanpa augmentasi) akan lebih bersih. Buncis tetap belum ada sumbernya.
