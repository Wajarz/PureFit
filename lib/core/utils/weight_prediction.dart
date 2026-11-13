/// Model prediksi berat badan berdasarkan Adaptive TDEE
/// Struktur kode dirancang memudahkan penggantian model prediksi (rule-based -> regresi/ML) di kemudian hari.
class WeightPredictionModel {
  /// Konstan rumus: +/- 7700 kcal ≈ 1 kg tubuh
  static const double kcalPerKg = 7700.0;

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

  /// Menghitung Adaptive TDEE (mengoreksi TDEE berdasarkan selisih asupan kalori vs perubahan berat nyata)
  ///
  /// [currentTDEE] : TDEE awal dari profil user
  /// [caloriesIn] : Total kalori yang dikonsumsi dalam periode (harian/mingguan)
  /// [previousWeight] : Berat badan sebelumnya (kg)
  /// [currentWeight] : Berat badan sekarang (kg)
  /// [daysPassed] : Jumlah hari antara previous dan current
  static double calculateAdaptiveTDEE({
    required double currentTDEE,
    required double caloriesIn,
    required double previousWeight,
    required double currentWeight,
    required int daysPassed,
  }) {
    // 1. Hitung defisit/surplus kalori aktual untuk periode tersebut
    final calorieBalance = caloriesIn - (currentTDEE * daysPassed);

    // 2. Hitung perubahan berat badan yang DIKASI kalori tersebut (kg)
    final expectedWeightChange = calorieBalance / kcalPerKg;

    // 3. Hitung perubahan berat badan NYATA yang terjadi
    final actualWeightChange = currentWeight - previousWeight;

    // 4. Hitung koreksi TDEE
    // Jika penurunan berat aktual lebih kecil dari ekspektasi, artinya TDEE
    // sebenarnya lebih rendah dari perkiraan awal (dan sebaliknya).
    final tdeeAdjustment =
        (expectedWeightChange - actualWeightChange) * kcalPerKg / daysPassed;

    // 5. TDEE Adaptif = TDEE Awal + Koreksi
    final adaptiveTDEE = currentTDEE + tdeeAdjustment;

    // Return TDEE yang sudah diseadap (minimum 1200, maksimum 5000)
    return adaptiveTDEE.clamp(1200.0, 5000.0);
  }

  /// Prediksi berat badan ke depan (misal 4-12 minggu)
  ///
  /// [currentWeight] : Berat badan saat ini
  /// [adaptiveTDEE]  : TDEE yang sudah diadaptif
  /// [dailyCaloriesIn] : Asupan kalori harian rata-rata
  /// [weeks]       : Periode prediksi dalam minggu
  static List<double> predictWeight({
    required double currentWeight,
    required double adaptiveTDEE,
    required double dailyCaloriesIn,
    required int weeks,
  }) {
    final predictions = <double>[];
    double currentPrediction = currentWeight;

    // Hitung balance harian
    final dailyBalance = dailyCaloriesIn - adaptiveTDEE;

    for (int i = 0; i < weeks * 7; i++) {
      // Simulasi per hari
      currentPrediction += dailyBalance / kcalPerKg;
      predictions.add(currentPrediction);
    }

    return predictions;
  }
}