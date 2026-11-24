import 'package:purefit/features/food_database/domain/food_item.dart';

/// Satu makanan yang terdeteksi dari foto (oleh model di perangkat).
class DetectedFood {
  final String name;
  final String portionDescription;

  /// Perkiraan berat porsi (gram/ml); porsi standar database PureFit.
  final double estimatedGrams;

  /// Nilai gizi untuk [estimatedGrams].
  final NutritionValues nutrition;

  /// 'tinggi', 'sedang', atau 'rendah'.
  final String confidence;

  /// Id makanan di database PureFit.
  final String? foodId;

  const DetectedFood({
    required this.name,
    required this.portionDescription,
    required this.estimatedGrams,
    required this.nutrition,
    required this.confidence,
    this.foodId,
  });

  /// Nilai gizi jika porsi diubah menjadi [grams].
  NutritionValues nutritionFor(double grams) {
    if (estimatedGrams <= 0) return nutrition;
    return nutrition.scale(grams / estimatedGrams);
  }
}

/// Hasil pengenalan satu foto.
class FoodDetection {
  final bool isFood;
  final List<DetectedFood> items;
  final String notes;

  const FoodDetection({required this.isFood, required this.items, required this.notes});

  NutritionValues get total =>
      items.fold(NutritionValues.zero, (sum, item) => sum + item.nutrition);
}
