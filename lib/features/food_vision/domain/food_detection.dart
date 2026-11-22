import 'package:purefit/features/food_database/domain/food_item.dart';

/// Satu makanan yang terdeteksi dari foto.
class DetectedFood {
  final String name;
  final String portionDescription;

  /// Perkiraan berat porsi di foto (gram/ml).
  final double estimatedGrams;

  /// Nilai gizi untuk [estimatedGrams].
  final NutritionValues nutrition;

  /// 'tinggi', 'sedang', atau 'rendah'.
  final String confidence;

  /// Id makanan di database PureFit jika sudah pasti (deteksi di perangkat).
  /// Hasil AI di server tidak mengisinya; aplikasi mencocokkan lewat nama.
  final String? foodId;

  const DetectedFood({
    required this.name,
    required this.portionDescription,
    required this.estimatedGrams,
    required this.nutrition,
    required this.confidence,
    this.foodId,
  });

  factory DetectedFood.fromJson(Map<String, dynamic> json) {
    double number(String key, {double fallback = 0, double max = 5000}) {
      final value = json[key];
      final parsed = value is num ? value.toDouble() : double.tryParse('${value ?? ''}');
      if (parsed == null || parsed.isNaN || parsed < 0) return fallback;
      return parsed > max ? max : parsed;
    }

    final grams = number('estimated_grams', fallback: 100, max: 3000);
    final confidence = json['confidence']?.toString() ?? 'sedang';
    return DetectedFood(
      name: (json['name']?.toString().trim().isNotEmpty ?? false)
          ? json['name'].toString().trim()
          : 'Makanan',
      portionDescription: json['portion_description']?.toString() ?? '',
      estimatedGrams: grams <= 0 ? 100 : grams,
      nutrition: NutritionValues(
        calories: number('calories'),
        protein: number('protein_g', max: 500),
        carbs: number('carbs_g', max: 500),
        fat: number('fat_g', max: 500),
      ),
      confidence: const ['tinggi', 'sedang', 'rendah'].contains(confidence)
          ? confidence
          : 'sedang',
    );
  }

  /// Nilai gizi jika porsi diubah menjadi [grams].
  NutritionValues nutritionFor(double grams) {
    if (estimatedGrams <= 0) return nutrition;
    return nutrition.scale(grams / estimatedGrams);
  }
}

/// Hasil analisis satu foto.
class FoodDetection {
  final bool isFood;
  final List<DetectedFood> items;
  final String notes;

  const FoodDetection({required this.isFood, required this.items, required this.notes});

  factory FoodDetection.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = rawItems is List
        ? rawItems
            .whereType<Map>()
            .map((item) => DetectedFood.fromJson(Map<String, dynamic>.from(item)))
            .toList()
        : <DetectedFood>[];
    return FoodDetection(
      isFood: json['is_food'] == true && items.isNotEmpty,
      items: items,
      notes: json['notes']?.toString() ?? '',
    );
  }

  NutritionValues get total =>
      items.fold(NutritionValues.zero, (sum, item) => sum + item.nutrition);
}

class FoodVisionException implements Exception {
  final String message;
  const FoodVisionException(this.message);

  @override
  String toString() => message;
}
