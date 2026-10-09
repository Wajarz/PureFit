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
        return (tdee - 500).toInt(); // Defisit standar 500 kcal
      case 'weight_gain':
        return (tdee + 500).toInt(); // Surplus standar 500 kcal
      case 'maintain':
      default:
        return tdee.toInt();
    }
  }

  /// Menghitung distribusi makronutrisi (Protein 30%, Karbo 40%, Lemak 30%)
  static Map<String, int> calculateMacros(int targetCalories) {
    return {
      'protein': (targetCalories * 0.3 / 4).toInt(), // 4 kcal per gram
      'carbs': (targetCalories * 0.4 / 4).toInt(),
      'fat': (targetCalories * 0.3 / 9).toInt(),     // 9 kcal per gram
    };
  }
}