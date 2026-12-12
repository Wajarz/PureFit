import 'package:purefit/core/utils/calorie_calculator.dart';

/// Kebutuhan kalori dan makro harian. Satu sumber kebenaran untuk seluruh
/// aplikasi (dashboard, onboarding, AI Coach) dan, lewat port TypeScript,
/// untuk server. Angka dihitung kode, bukan LLM.
class NutritionNeeds {
  /// Perubahan energi per kg berat badan (perkiraan umum).
  static const kcalPerKg = 7700;

  /// Rentang defisit/surplus harian yang dipakai.
  static const minAdjustment = 300;
  static const maxAdjustment = 500;

  /// Distribusi makro: protein 30%, karbohidrat 40%, lemak 30% dari kalori.
  static const proteinShare = 0.30;
  static const carbsShare = 0.40;
  static const fatShare = 0.30;

  final double bmr;
  final double tdee;

  /// Defisit (+) atau surplus (-) relatif terhadap TDEE sebelum batas minimum.
  final int adjustment;

  /// Target sebelum batas minimum diterapkan.
  final int rawTarget;

  /// Target kalori akhir (sudah dibatasi minimum aman).
  final int targetCalories;

  /// 1200 kkal (perempuan) / 1500 kkal (laki-laki).
  final int minimumCalories;
  final int proteinG;
  final int carbsG;
  final int fatG;

  const NutritionNeeds._({
    required this.bmr,
    required this.tdee,
    required this.adjustment,
    required this.rawTarget,
    required this.targetCalories,
    required this.minimumCalories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
  });

  /// True jika target dinaikkan ke batas minimum aman.
  bool get clampedToMinimum => rawTarget < minimumCalories;

  Map<String, int> get macros => {'protein': proteinG, 'carbs': carbsG, 'fat': fatG};

  static int minimumFor(String gender) => gender.toLowerCase() == 'male' ? 1500 : 1200;

  /// Target makro (gram) untuk jumlah kalori tertentu.
  static Map<String, int> macrosFor(int calories) => {
        'protein': (calories * proteinShare / 4).round(),
        'carbs': (calories * carbsShare / 4).round(),
        'fat': (calories * fatShare / 9).round(),
      };

  /// Besar defisit/surplus harian: sesuai laju yang diminta pengguna
  /// (kg/minggu × 7700 / 7), dibatasi 300–500 kkal. Tanpa target waktu
  /// yang jelas dipakai 500 kkal.
  static int adjustmentFor({
    required String goalType,
    required double currentWeightKg,
    required double targetWeightKg,
    required int targetWeeks,
  }) {
    if (goalType != 'weight_loss' && goalType != 'weight_gain') return 0;
    final diff = (currentWeightKg - targetWeightKg).abs();
    if (targetWeeks <= 0 || diff <= 0) return maxAdjustment;
    final perDay = diff / targetWeeks * kcalPerKg / 7;
    return perDay.round().clamp(minAdjustment, maxAdjustment);
  }

  static NutritionNeeds calculate({
    required double weightKg,
    required double heightCm,
    required int age,
    required String gender,
    required String activityLevel,
    required String goalType,
    double? targetWeightKg,
    int targetWeeks = 0,
    bool pregnantOrBreastfeeding = false,
  }) {
    final bmr = CalorieCalculator.calculateBMR(
      weight: weightKg,
      height: heightCm,
      age: age,
      gender: gender,
    );
    final tdee = CalorieCalculator.calculateTDEE(bmr, activityLevel);
    // Hamil/menyusui: tidak ada defisit, targetnya sama dengan TDEE.
    final goal = goalType == 'weight_loss' && pregnantOrBreastfeeding ? 'maintain' : goalType;
    final adjustment = adjustmentFor(
      goalType: goal,
      currentWeightKg: weightKg,
      targetWeightKg: targetWeightKg ?? weightKg,
      targetWeeks: targetWeeks,
    );
    final raw = switch (goal) {
      'weight_loss' => tdee - adjustment,
      'weight_gain' => tdee + adjustment,
      _ => tdee,
    }
        .round();
    final minimum = minimumFor(gender);
    final target = raw < minimum ? minimum : raw;
    final macros = macrosFor(target);
    return NutritionNeeds._(
      bmr: bmr,
      tdee: tdee,
      adjustment: adjustment,
      rawTarget: raw,
      targetCalories: target,
      minimumCalories: minimum,
      proteinG: macros['protein']!,
      carbsG: macros['carbs']!,
      fatG: macros['fat']!,
    );
  }
}
