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
    if (diff == 0) return 4;
    final weeks = (diff / 0.75).ceil();
    return weeks < 4 ? 4 : (weeks > 104 ? 104 : weeks);
  }
}
