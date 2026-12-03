import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_scanner/domain/scan_postprocess.dart';
import 'package:purefit/features/food_scanner/domain/scanner_spec.dart';

/// Taksiran berat satu makanan dari foto.
class PortionEstimate {
  final double grams;

  /// Kelipatan porsi standar database (1,0 = satu porsi).
  final double factor;

  /// true jika dihitung dari ukuran relatif terhadap piring/mangkuk;
  /// false = porsi standar (tidak ada skala di foto).
  final bool fromContainer;

  const PortionEstimate({required this.grams, required this.factor, required this.fromContainer});
}

/// Batas kelipatan porsi dari ukuran di foto: taksiran 2D kasar, jadi
/// dijaga tetap masuk akal.
const minPortionFactor = 0.35;
const maxPortionFactor = 3.0;

/// Berat = porsi standar × (rasio luas makanan ÷ piring/mangkuk di foto) ÷
/// (rasio yang sama untuk satu porsi standar, [ScannerClass.refRatio]).
///
/// Wadah yang dipakai: lihat [containerFor]. Tanpa wadah atau tanpa
/// refRatio → porsi standar.
PortionEstimate estimatePortion({
  required ScanDetection food,
  required ScannerClass cls,
  required FoodItem item,
  required List<ScanDetection> containers,
}) {
  final container = containerFor(food, containers);
  if (container == null || cls.refRatio <= 0) {
    return PortionEstimate(grams: item.servingSize, factor: 1, fromContainer: false);
  }
  final ratio = food.maskPixels / container.maskPixels;
  final factor = (ratio / cls.refRatio).clamp(minPortionFactor, maxPortionFactor);
  final grams = (item.servingSize * factor / 5).round() * 5.0;
  return PortionEstimate(grams: grams < 5 ? 5 : grams, factor: factor, fromContainer: true);
}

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
  final PortionEstimate estimate;

  /// Berat yang dipakai (awalnya = taksiran; bisa digeser pengguna).
  final double grams;
  final bool confident;

  /// Ikut dihitung & disimpan. Awalnya hanya item "yakin"; item perkiraan
  /// harus dicentang (atau diubah) pengguna dulu.
  final bool included;

  const ScanItem({
    required this.detection,
    required this.food,
    required this.alternatives,
    required this.estimate,
    required this.grams,
    required this.confident,
    bool? included,
  }) : included = included ?? confident;

  NutritionValues get nutrition => food.nutritionFor(grams);

  ScanItem copyWith({FoodItem? food, PortionEstimate? estimate, double? grams, bool? included}) => ScanItem(
    detection: detection,
    food: food ?? this.food,
    alternatives: alternatives,
    estimate: estimate ?? this.estimate,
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

/// Gabungkan deteksi model dengan database makanan & taksiran porsi.
/// Makanan yang tidak ada di database dilewati (seharusnya tidak terjadi:
/// semua kelas model terhubung ke database).
///
/// Kelas [ScannerClass.mergePieces] (model menandai tiap bakso/tusuk sate
/// sendiri-sendiri): potongan di wadah yang sama, atau semua yang tanpa
/// wadah, menjadi satu item.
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
    if (!cls.mergePieces) {
      groups.add([d]);
      continue;
    }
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
    final estimate = estimatePortion(food: d, cls: cls, item: food, containers: containers);
    items.add(
      ScanItem(
        detection: d,
        food: food,
        alternatives: alternatives,
        estimate: estimate,
        grams: estimate.grams,
        confident: d.score >= spec.threshold,
      ),
    );
  }
  return ScanResult(items: items, containers: containers, imageWidth: imageWidth, imageHeight: imageHeight);
}

/// Taksiran ulang jika pengguna mengganti makanan untuk area yang sama:
/// kelipatan porsi tetap dihitung dari ukuran di foto, tapi dengan porsi
/// standar & rasio acuan makanan baru.
ScanItem swapFood(ScanItem item, FoodItem food, ScannerSpec spec, List<ScanDetection> containers) {
  final cls = spec.classes.firstWhere(
    (c) => c.foodId == food.id,
    orElse: () => spec.classes[item.detection.classIndex],
  );
  final estimate = estimatePortion(food: item.detection, cls: cls, item: food, containers: containers);
  return item.copyWith(food: food, estimate: estimate, grams: estimate.grams);
}
