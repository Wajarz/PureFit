/// Hasil estimasi TDEE: adaptif (dari data nyata) atau kembali ke rumus.
class AdaptiveTdee {
  final double tdee;
  final bool isAdaptive;

  /// Hari lagi yang dibutuhkan; 0 jika [isAdaptive].
  final int daysNeeded;

  const AdaptiveTdee({
    required this.tdee,
    required this.isAdaptive,
    required this.daysNeeded,
  });
}

/// Model prediksi berat badan berdasarkan Adaptive TDEE
/// Struktur kode dirancang memudahkan penggantian model prediksi (rule-based -> regresi/ML) di kemudian hari.
class WeightPredictionModel {
  /// Konstan rumus: +/- 7700 kcal ≈ 1 kg tubuh
  static const double kcalPerKg = 7700.0;

  static const int trendWindowDays = 28;
  static const int minTrendDays = 14;
  static const int minWeighInDays = 4;
  static const int minLoggedDays = 7;
  static const double maxCorrectionKcal = 500.0;

  // Nomor hari (UTC) supaya selisih hari tidak terganggu DST.
  /// Lonjakan berat yang tidak masuk akal sebagai perubahan lemak (salah ketik/timbangan lain).
  static bool isImplausibleJump(double fromKg, double toKg, int daysApart) =>
      (toKg - fromKg).abs() > 2.0 + 0.2 * daysApart;

  static int _dayNo(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

  /// Estimasi TDEE dari kemiringan tren berat dan rata-rata asupan tercatat.
  /// Jendela 28 hari, satu titik per hari, direset setelah lonjakan tidak wajar.
  static AdaptiveTdee estimateAdaptiveTdee({
    required double formulaTdee,
    required List<({DateTime date, double weightKg})> weighIns,
    required Map<DateTime, int> dailyIntake,
    required double targetIntake,
    required DateTime now,
  }) {
    final today = _dayNo(now);

    // Satu titik per hari: timbangan terakhir menang (dianggap koreksi).
    final latest = <int, ({DateTime date, double weightKg})>{};
    for (final w in weighIns) {
      final d = _dayNo(w.date);
      if (d < today - trendWindowDays || d > today) continue;
      final prev = latest[d];
      if (prev == null || w.date.isAfter(prev.date)) latest[d] = w;
    }
    final days = latest.keys.toList()..sort();

    // Lonjakan mustahil (bukan lemak) -> buang semua titik sebelumnya.
    var start = 0;
    for (var i = 1; i < days.length; i++) {
      final gap = days[i] - days[i - 1];
      if (isImplausibleJump(latest[days[i - 1]]!.weightKg, latest[days[i]]!.weightKg, gap)) start = i;
    }
    final used = days.sublist(start);

    final span = used.isEmpty ? 0 : used.last - used.first;
    final weighInDays = used.length;

    final intakeByDay = <int, int>{};
    dailyIntake.forEach((k, v) {
      final d = _dayNo(k);
      intakeByDay[d] = (intakeByDay[d] ?? 0) + v;
    });
    // Hari di bawah separuh target dianggap pencatatan tidak lengkap.
    var loggedDays = 0;
    var intakeSum = 0;
    if (used.isNotEmpty) {
      for (var d = used.first; d < used.last && d < today; d++) {
        final kcal = intakeByDay[d];
        if (kcal != null && kcal >= 0.5 * targetIntake) {
          loggedDays++;
          intakeSum += kcal;
        }
      }
    }

    if (span < minTrendDays ||
        weighInDays < minWeighInDays ||
        loggedDays < minLoggedDays) {
      final needed = [minTrendDays - span, minWeighInDays - weighInDays, minLoggedDays - loggedDays]
          .reduce((a, b) => a > b ? a : b);
      return AdaptiveTdee(
        tdee: formulaTdee,
        isAdaptive: false,
        daysNeeded: needed < 1 ? 1 : needed,
      );
    }

    // Regresi linear (OLS) berat terhadap nomor hari.
    final n = used.length;
    final meanX = used.fold<double>(0, (a, d) => a + d) / n;
    final meanY = used.fold<double>(0, (a, d) => a + latest[d]!.weightKg) / n;
    var sxy = 0.0, sxx = 0.0;
    for (final d in used) {
      sxy += (d - meanX) * (latest[d]!.weightKg - meanY);
      sxx += (d - meanX) * (d - meanX);
    }
    final slope = sxy / sxx;
    final tdee = (intakeSum / loggedDays - slope * kcalPerKg).clamp(
      formulaTdee - maxCorrectionKcal,
      formulaTdee + maxCorrectionKcal,
    );
    return AdaptiveTdee(tdee: tdee, isAdaptive: true, daysNeeded: 0);
  }

  /// Asupan acuan: rata-rata 14 hari lengkap terakhir (hari ini tidak dihitung).
  static ({double kcal, bool fromLogs}) referenceIntake({
    required Map<DateTime, int> dailyIntake,
    required double targetIntake,
    required DateTime now,
  }) {
    final today = _dayNo(now);
    final byDay = <int, int>{};
    dailyIntake.forEach((k, v) {
      final d = _dayNo(k);
      byDay[d] = (byDay[d] ?? 0) + v;
    });
    final kcals = [
      for (final e in byDay.entries)
        if (e.key >= today - 14 && e.key < today && e.value >= 0.5 * targetIntake) e.value,
    ];
    if (kcals.length < 3) return (kcal: targetIntake, fromLogs: false);
    return (kcal: kcals.fold<int>(0, (a, b) => a + b) / kcals.length, fromLogs: true);
  }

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