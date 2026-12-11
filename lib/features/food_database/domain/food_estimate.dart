/// Perkiraan gizi satu porsi dari AI (Edge Function `food-estimate`).
class FoodEstimate {
  final String name;
  final String portionLabel;
  final double grams;
  final int calories;
  final double protein;
  final double carbs;
  final double fat;

  const FoodEstimate({
    required this.name,
    required this.portionLabel,
    required this.grams,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
  });

  factory FoodEstimate.fromJson(Map<String, dynamic> json) {
    double n(String key) => (json[key] as num).toDouble();
    return FoodEstimate(
      name: json['name'] as String,
      portionLabel: json['portion_label'] as String,
      grams: n('grams'),
      calories: n('calories').round(),
      protein: n('protein'),
      carbs: n('carbs'),
      fat: n('fat'),
    );
  }
}

/// Pesan yang aman ditampilkan ke user.
class FoodEstimateException implements Exception {
  final String message;
  const FoodEstimateException(this.message);

  @override
  String toString() => message;
}
