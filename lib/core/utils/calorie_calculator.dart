class CalorieCalculator {
  /// Menghitung BMR menggunakan rumus Mifflin-St Jeor
  static double calculateBMR({
    required double weight,
    required double height,
    required int age,
    required String gender,
  }) {
    if (gender.toLowerCase() == 'male') {
      return (10 * weight) + (6.25 * height) - (5 * age) + 5;
    } else {
      return (10 * weight) + (6.25 * height) - (5 * age) - 161;
    }
  }

  /// Menghitung TDEE berdasarkan level aktivitas
  static double calculateTDEE(double bmr, String activityLevel) {
    final multipliers = {
      'sedentary': 1.2,
      'lightly_active': 1.375,
      'moderately_active': 1.55,
      'very_active': 1.725,
      'extra_active': 1.9,
    };
    return bmr * (multipliers[activityLevel] ?? 1.2);
  }

  /// Menghitung target kalori harian berdasarkan tujuan
  static int calculateDailyTarget(double tdee, String goalType) {
    switch (goalType) {
      case 'weight_loss':
        return (tdee - 500).round(); // Defisit standar 500 kcal
      case 'weight_gain':
        return (tdee + 500).round(); // Surplus standar 500 kcal
      case 'maintain':
      default:
        return tdee.round();
    }
  }

  /// Menghitung makro: protein 30% kalori (maks 2,0 g/kg jika [weightKg] diketahui),
  /// lemak 30%, sisa kalori ke karbohidrat. Semua dibulatkan dengan `round()`.
  static Map<String, int> calculateMacros(int targetCalories, {double? weightKg}) {
    var protein = targetCalories * 0.30 / 4; // 4 kcal per gram
    if (weightKg != null && weightKg > 0 && protein > 2.0 * weightKg) {
      protein = 2.0 * weightKg;
    }
    final proteinG = protein.round();
    final fatG = (targetCalories * 0.30 / 9).round(); // 9 kcal per gram
    final carbsKcal = targetCalories - proteinG * 4 - fatG * 9;
    final carbsG = carbsKcal <= 0 ? 0 : (carbsKcal / 4).round();
    return {'protein': proteinG, 'carbs': carbsG, 'fat': fatG};
  }
}
