import 'dart:math' as math;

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

  /// Pengguna perlu memilih sendiri dari database makanan: tidak ada yang
  /// dikenali, atau ada hidangan campuran (mis. nasi padang) yang lauknya
  /// harus dipilih satu per satu.
  bool get needsManualPick => items.isEmpty || mixedDishes.isNotEmpty;

  /// Bentuk yang dipakai layar foto & alur simpan.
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
          : 'Terlihat ${mixedDishes.join(', ')}. Tambahkan lauknya dari database makanan.',
    );
  }

  /// Skor model → label keyakinan yang ditampilkan.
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

/// Porsi luas box [part] yang berada di dalam box [whole].
double insideFraction(RawDetection part, RawDetection whole) {
  final ix = math.max(0.0, math.min(part.x1, whole.x1) - math.max(part.x0, whole.x0));
  final iy = math.max(0.0, math.min(part.y1, whole.y1) - math.max(part.y0, whole.y0));
  final area = (part.x1 - part.x0) * (part.y1 - part.y0);
  return area > 0 ? ix * iy / area : 0;
}

/// Komponen (nasi/telur/tahu/tempe) yang box-nya sebagian besar di dalam hidangan
/// komposit yang yakin tidak ditampilkan terpisah.
const componentInsideFraction = 0.6;

/// Deteksi yang dianggap yakin oleh aplikasi, sama dengan
/// `AppRules.apply` di `ml/food_detector/scripts/app_rules.py`: satu per kelas
/// (skor menurun), skor ≥ threshold kelasnya, dan komponen (nasi/telur/tahu/tempe)
/// yang sebagian besar berada di dalam hidangan komposit yang yakin dibuang
/// (mis. telur di atas nasi goreng tidak menggantikan atau ditambahkan ke hidangannya).
List<RawDetection> confidentDetections(List<RawDetection> detections, FoodDetectorSpec spec) {
  final confident = [
    for (final detection in bestPerLabel(detections))
      if (detection.label >= 0 &&
          detection.label < spec.numClasses &&
          detection.score >= spec.thresholdFor(detection.label))
        detection,
  ];
  final composites = [
    for (final detection in confident)
      if (spec.classes[detection.label].composite) detection,
  ];
  return [
    for (final detection in confident)
      if (!(spec.classes[detection.label].component &&
          composites.any((dish) => insideFraction(detection, dish) >= componentInsideFraction)))
        detection,
  ];
}

/// Terjemahkan deteksi mentah ([confidentDetections]) ke makanan PureFit lewat
/// `food_id`; hidangan campuran dikumpulkan terpisah supaya pengguna memilih
/// lauknya dari database makanan.
OnDeviceDetection interpretDetections(
  List<RawDetection> detections,
  FoodDetectorSpec spec,
  Map<String, FoodItem> foodsById,
) {
  final items = <OnDeviceItem>[];
  final mixed = <String>[];
  for (final detection in confidentDetections(detections, spec)) {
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
