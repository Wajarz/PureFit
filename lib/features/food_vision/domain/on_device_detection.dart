import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_vision/domain/food_detection.dart';
import 'package:purefit/features/food_vision/domain/food_detector_postprocess.dart';
import 'package:purefit/features/food_vision/domain/food_detector_spec.dart';

/// Hasil deteksi di perangkat yang sudah diterjemahkan ke makanan PureFit.
class OnDeviceDetection {
  /// Makanan yang dikenali dengan yakin (satu per jenis, skor menurun).
  final List<OnDeviceItem> items;

  /// Hidangan campuran yang terdeteksi (misalnya "Nasi padang").
  final List<String> mixedDishes;

  const OnDeviceDetection({required this.items, required this.mixedDishes});

  /// Perlu dianalisis AI lengkap: tidak ada yang dikenali, atau ada hidangan
  /// campuran yang harus dirinci per komponen.
  bool get needsFullAnalysis => items.isEmpty || mixedDishes.isNotEmpty;

  /// Bentuk yang sama dengan hasil AI supaya layar & alur simpan dipakai ulang.
  /// Porsi memakai porsi standar database PureFit.
  FoodDetection toFoodDetection() {
    return FoodDetection(
      isFood: items.isNotEmpty,
      items: [
        for (final item in items)
          DetectedFood(
            name: item.food.name,
            portionDescription: item.food.servingLabel,
            estimatedGrams: item.food.servingSize,
            nutrition: item.food.perServing,
            confidence: confidenceLabel(item.score),
            foodId: item.food.id,
          ),
      ],
      notes: mixedDishes.isEmpty
          ? 'Dikenali langsung di perangkat. Porsi memakai ukuran standar, sesuaikan sebelum menyimpan.'
          : 'Terlihat ${mixedDishes.join(', ')}. Gunakan analisis AI lengkap untuk merinci lauknya.',
    );
  }

  /// Skor model → label keyakinan yang sama dengan hasil AI.
  static String confidenceLabel(double score) {
    if (score >= 0.8) return 'tinggi';
    if (score >= 0.6) return 'sedang';
    return 'rendah';
  }
}

class OnDeviceItem {
  final FoodDetectorClass detectorClass;
  final FoodItem food;
  final double score;

  const OnDeviceItem({
    required this.detectorClass,
    required this.food,
    required this.score,
  });
}

/// Terjemahkan deteksi mentah: ambil yang yakin (≥ threshold model), satu per
/// kelas, lalu cocokkan ke database makanan PureFit lewat `food_id`.
OnDeviceDetection interpretDetections(
  List<RawDetection> detections,
  FoodDetectorSpec spec,
  Map<String, FoodItem> foodsById,
) {
  final items = <OnDeviceItem>[];
  final mixed = <String>[];
  for (final detection in bestPerLabel(detections)) {
    if (detection.score < spec.threshold) continue;
    if (detection.label < 0 || detection.label >= spec.numClasses) continue;
    final cls = spec.classes[detection.label];
    if (cls.mixedDish) {
      mixed.add(cls.label);
      continue;
    }
    final food = cls.foodId == null ? null : foodsById[cls.foodId];
    if (food == null) continue;
    items.add(OnDeviceItem(detectorClass: cls, food: food, score: detection.score));
  }
  return OnDeviceDetection(items: items, mixedDishes: mixed);
}
