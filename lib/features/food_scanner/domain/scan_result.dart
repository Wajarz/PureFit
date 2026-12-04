import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_scanner/domain/scan_postprocess.dart';
import 'package:purefit/features/food_scanner/domain/scanner_spec.dart';

/// Piring/mangkuk yang paling banyak memuat makanan itu (≥ 50% mask
/// makanan di dalamnya, dan wadahnya lebih besar), atau null.
ScanDetection? containerFor(ScanDetection food, List<ScanDetection> containers) {
  ScanDetection? container;
  var bestInside = 0.5;
  for (final c in containers) {
    final inside = food.insideFraction(c);
    if (inside >= bestInside && c.maskPixels > food.maskPixels) {
      bestInside = inside;
      container = c;
    }
  }
  return container;
}

/// Satu makanan di hasil pindaian.
class ScanItem {
  final ScanDetection detection;
  final FoodItem food;

  /// Makanan alternatif untuk area yang sama (tebakan model berikutnya).
  final List<FoodItem> alternatives;

  /// Jumlah potongan yang dilihat model (1 jika tidak digabung). Hanya
  /// dipakai untuk makanan per potong ([mergePieces] false).
  final int pieces;

  /// true jika porsi standar makanan ini adalah satu hidangan, bukan satu potong.
  final bool mergePieces;

  /// Berat yang dipakai (awalnya porsi standar atau jumlah potong × porsi; bisa diubah pengguna).
  final double grams;
  final bool confident;

  /// Ikut dihitung & disimpan. Awalnya hanya item "yakin"; item perkiraan
  /// harus dicentang (atau diubah) pengguna dulu.
  final bool included;

  const ScanItem({
    required this.detection,
    required this.food,
    required this.alternatives,
    required this.pieces,
    required this.mergePieces,
    required this.grams,
    required this.confident,
    bool? included,
  }) : included = included ?? confident;

  NutritionValues get nutrition => food.nutritionFor(grams);

  ScanItem copyWith({FoodItem? food, bool? mergePieces, double? grams, bool? included}) => ScanItem(
    detection: detection,
    food: food ?? this.food,
    alternatives: alternatives,
    pieces: pieces,
    mergePieces: mergePieces ?? this.mergePieces,
    grams: grams ?? this.grams,
    confident: confident,
    included: included ?? this.included,
  );
}

/// Hasil pindaian satu foto.
class ScanResult {
  final List<ScanItem> items;
  final List<ScanDetection> containers;

  /// Ukuran foto (setelah orientasi EXIF), untuk menggambar outline.
  final int imageWidth;
  final int imageHeight;

  const ScanResult({required this.items, required this.containers, this.imageWidth = 1, this.imageHeight = 1});

  /// Total item yang ikut dihitung ([ScanItem.included]).
  NutritionValues get total => totalOf(items);
}

NutritionValues totalOf(List<ScanItem> items) =>
    items.where((i) => i.included).fold(NutritionValues.zero, (sum, item) => sum + item.nutrition);

/// Gabungkan deteksi model dengan database makanan & porsi.
/// Makanan yang tidak ada di database dilewati (seharusnya tidak terjadi:
/// semua kelas model terhubung ke database).
///
/// Potongan makanan yang sama di wadah yang sama (atau semua yang tanpa
/// wadah) menjadi satu item. Makanan per potong (telur, tempe, ayam):
/// berat = jumlah potong × porsi standar. Makanan hidangan ([ScannerClass.mergePieces]):
/// selalu 1 porsi standar; luas di foto tidak dipakai (lebih buruk dari porsi standar).
ScanResult buildScanResult(
  List<ScanDetection> detections,
  ScannerSpec spec,
  Map<String, FoodItem> foodsById, {
  int imageWidth = 1,
  int imageHeight = 1,
}) {
  final containers = [
    for (final d in detections)
      if (spec.classes[d.classIndex].isContainer) d,
  ];
  final groups = <List<ScanDetection>>[];
  final byKey = <(int, int), List<ScanDetection>>{};
  for (final d in detections) {
    final cls = spec.classes[d.classIndex];
    if (cls.isContainer) continue;
    final c = containerFor(d, containers);
    final key = (d.classIndex, c == null ? -1 : containers.indexOf(c));
    final group = byKey[key];
    if (group != null) {
      group.add(d);
    } else {
      groups.add(byKey[key] = [d]);
    }
  }
  final items = <ScanItem>[];
  for (final group in groups) {
    final d = group.length == 1 ? group.first : mergeDetections(group);
    final cls = spec.classes[d.classIndex];
    final food = foodsById[cls.foodId];
    if (food == null) continue;
    final alternatives = <FoodItem>[
      for (final (c, _) in d.alternatives)
        if (c != d.classIndex && foodsById[spec.classes[c].foodId] != null) foodsById[spec.classes[c].foodId]!,
    ];
    items.add(
      ScanItem(
        detection: d,
        food: food,
        alternatives: alternatives,
        pieces: group.length,
        mergePieces: cls.mergePieces,
        grams: food.servingSize * (cls.mergePieces ? 1 : group.length),
        confident: d.score >= spec.threshold,
      ),
    );
  }
  return ScanResult(items: items, containers: containers, imageWidth: imageWidth, imageHeight: imageHeight);
}

/// Hitung ulang jika pengguna mengganti makanan untuk area yang sama:
/// jumlah potong tetap, porsi standar & jenis (potong/hidangan) ikut makanan baru.
ScanItem swapFood(ScanItem item, FoodItem food, ScannerSpec spec) {
  final cls = spec.classes.firstWhere(
    (c) => c.foodId == food.id,
    orElse: () => spec.classes[item.detection.classIndex],
  );
  return item.copyWith(
    food: food,
    mergePieces: cls.mergePieces,
    grams: food.servingSize * (cls.mergePieces ? 1 : item.pieces),
  );
}
