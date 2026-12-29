import 'package:flutter/material.dart';

/// Pilihan yang ditampilkan di onboarding quiz.
class OnboardingOption {
  final String value;
  final String label;
  final String? description;
  final IconData icon;

  const OnboardingOption(this.value, this.label, this.icon, [this.description]);
}

class OnboardingOptions {
  const OnboardingOptions._();

  static const goals = [
    OnboardingOption('weight_loss', 'Turunkan berat', Icons.trending_down_rounded,
        'Defisit kalori yang aman dan bertahap'),
    OnboardingOption('maintain', 'Jaga berat', Icons.balance_rounded,
        'Pertahankan berat dengan pola makan seimbang'),
    OnboardingOption('weight_gain', 'Naikkan berat', Icons.trending_up_rounded,
        'Surplus kalori dengan protein yang cukup'),
  ];

  static const activities = [
    OnboardingOption('sedentary', 'Jarang bergerak', Icons.weekend_outlined,
        'Banyak duduk, hampir tidak berolahraga'),
    OnboardingOption('lightly_active', 'Aktif ringan', Icons.directions_walk_rounded,
        'Jalan kaki atau olahraga ringan 1–3x seminggu'),
    OnboardingOption('moderately_active', 'Aktif sedang', Icons.directions_run_rounded,
        'Olahraga 3–5x seminggu'),
    OnboardingOption('very_active', 'Sangat aktif', Icons.fitness_center_rounded,
        'Olahraga berat 6–7x seminggu'),
    OnboardingOption('extra_active', 'Ekstra aktif', Icons.local_fire_department_rounded,
        'Pekerjaan fisik berat atau latihan 2x sehari'),
  ];

  static const dietPreferences = [
    'Halal',
    'Vegetarian',
    'Vegan',
    'Tinggi protein',
    'Rendah gula',
    'Rendah garam',
    'Hemat budget',
  ];

  static const allergies = [
    'Kacang',
    'Seafood',
    'Susu/laktosa',
    'Telur',
    'Gluten',
    'Kedelai',
  ];

  static const healthConditions = [
    'Diabetes',
    'Hipertensi',
    'Kolesterol tinggi',
    'Asam urat',
    'Maag/GERD',
    'Hamil/menyusui',
  ];
}

/// Aturan keamanan target berat.
class OnboardingRules {
  const OnboardingRules._();

  /// Laju maksimum yang diizinkan (kg per minggu).
  static const maxWeeklyChange = 1.0;

  /// BMI minimum untuk target berat (di bawah ini tidak bisa dipilih).
  static const minTargetBmi = 17.5;

  static double minTargetWeight(double heightCm) {
    final meter = heightCm / 100;
    final value = minTargetBmi * meter * meter;
    return value < 30 ? 30 : (value * 2).ceil() / 2;
  }

  /// Jumlah minggu minimal agar laju tidak melebihi batas aman.
  static int minimumWeeks(double currentKg, double targetKg) {
    final diff = (currentKg - targetKg).abs();
    if (diff == 0) return minWeeks;
    final weeks = (diff / 0.75).ceil();
    return weeks < minWeeks ? minWeeks : (weeks > maxWeeks ? maxWeeks : weeks);
  }

  /// Rentang input badan dan waktu; dipakai onboarding dan Edit Profil.
  static const minHeightCm = 120.0;
  static const maxHeightCm = 220.0;
  static const minWeightKg = 30.0;
  static const maxWeightKg = 200.0;
  static const minWeeks = 4;
  static const maxWeeks = 104;

  /// Rentang target berat yang boleh dipilih; null jika tidak ada target
  /// yang valid, atau tujuannya 'maintain'.
  static ({double lower, double upper})? targetRange(
      String goalType, double heightCm, double weightKg) {
    final double lower;
    final double upper;
    if (goalType == 'weight_loss') {
      upper = weightKg - 0.5;
      final floor = minTargetWeight(heightCm);
      final span = weightKg - 40;
      lower = floor > span ? floor : span;
    } else if (goalType == 'weight_gain') {
      lower = weightKg + 0.5;
      upper = weightKg + 30 > maxWeightKg ? maxWeightKg : weightKg + 30;
    } else {
      return null;
    }
    return lower >= upper ? null : (lower: lower, upper: upper);
  }

  static String _kg(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

  /// Masalah pertama pada target berat, atau null jika valid. Pesannya
  /// menyebut kolom Edit Profil; onboarding hanya memeriksa `== null`.
  static String? targetProblem({
    required String goalType,
    required double heightCm,
    required double currentKg,
    required double targetKg,
    required int weeks,
  }) {
    if (goalType != 'weight_loss' && goalType != 'weight_gain') return null;
    final loss = goalType == 'weight_loss';
    final range = targetRange(goalType, heightCm, currentKg);
    if (range == null) {
      return loss
          ? 'Beratmu saat ini sudah di batas bawah yang kami rekomendasikan, jadi PureFit tidak menyusun target turun berat. Ubah Tujuan ke "Menjaga berat", atau diskusikan dengan tenaga kesehatan.'
          : 'Berat sekarang sudah di batas atas yang bisa diatur di PureFit. Ubah Tujuan ke "Menjaga berat".';
    }
    if (targetKg < range.lower - 0.001 || targetKg > range.upper + 0.001) {
      return 'Untuk "${loss ? 'Menurunkan' : 'Menaikkan'} berat", isi Target (kg) antara ${_kg(range.lower)} dan ${_kg(range.upper)} kg.';
    }
    if ((currentKg - targetKg).abs() / weeks > maxWeeklyChange) {
      return 'Laju lebih dari 1 kg per minggu. Ubah Target (minggu) menjadi paling sedikit ${minimumWeeks(currentKg, targetKg)} minggu.';
    }
    return null;
  }
}
