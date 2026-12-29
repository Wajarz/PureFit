import 'package:purefit/core/utils/calorie_calculator.dart';
import 'package:purefit/features/ai_coach/engine/nutrition_needs.dart';

/// Profil pengguna yang dipakai untuk menghitung BMR, TDEE, target kalori,
/// dan konteks AI Coach.
class UserProfile {
  final String name;
  final int age;
  final String gender; // male / female
  final double heightCm;
  final double currentWeightKg;
  final String activityLevel;
  final String goalType; // weight_loss / maintain / weight_gain
  final double targetWeightKg;
  final int targetWeeks;
  final List<String> dietPreferences;
  final List<String> allergies;
  final List<String> healthConditions;

  const UserProfile({
    required this.name,
    required this.age,
    required this.gender,
    required this.heightCm,
    required this.currentWeightKg,
    required this.activityLevel,
    required this.goalType,
    required this.targetWeightKg,
    required this.targetWeeks,
    this.dietPreferences = const [],
    this.allergies = const [],
    this.healthConditions = const [],
  });

  /// Profil awal sebelum onboarding.
  static const initial = UserProfile(
    name: 'Sahabat PureFit',
    age: 25,
    gender: 'female',
    heightCm: 160,
    currentWeightKg: 60,
    activityLevel: 'lightly_active',
    goalType: 'maintain',
    targetWeightKg: 60,
    targetWeeks: 12,
  );

  UserProfile copyWith({
    String? name,
    int? age,
    String? gender,
    double? heightCm,
    double? currentWeightKg,
    String? activityLevel,
    String? goalType,
    double? targetWeightKg,
    int? targetWeeks,
    List<String>? dietPreferences,
    List<String>? allergies,
    List<String>? healthConditions,
  }) {
    return UserProfile(
      name: name ?? this.name,
      age: age ?? this.age,
      gender: gender ?? this.gender,
      heightCm: heightCm ?? this.heightCm,
      currentWeightKg: currentWeightKg ?? this.currentWeightKg,
      activityLevel: activityLevel ?? this.activityLevel,
      goalType: goalType ?? this.goalType,
      targetWeightKg: targetWeightKg ?? this.targetWeightKg,
      targetWeeks: targetWeeks ?? this.targetWeeks,
      dietPreferences: dietPreferences ?? this.dietPreferences,
      allergies: allergies ?? this.allergies,
      healthConditions: healthConditions ?? this.healthConditions,
    );
  }

  double get bmi {
    if (heightCm <= 0) return 0;
    final meter = heightCm / 100;
    return currentWeightKg / (meter * meter);
  }

  double get bmr => CalorieCalculator.calculateBMR(
        weight: currentWeightKg,
        height: heightCm,
        age: age,
        gender: gender,
      );

  double get tdee => CalorieCalculator.calculateTDEE(bmr, activityLevel);

  /// Kebutuhan kalori & makro dari mesin hitung (satu sumber kebenaran).
  NutritionNeeds get needs => NutritionNeeds.calculate(
        weightKg: currentWeightKg,
        heightCm: heightCm,
        age: age,
        gender: gender,
        activityLevel: activityLevel,
        goalType: goalType,
        targetWeightKg: targetWeightKg,
        targetWeeks: targetWeeks,
        pregnantOrBreastfeeding: pregnantOrBreastfeeding,
      );

  bool get pregnantOrBreastfeeding => healthConditions.contains('Hamil/menyusui');

  int get minimumCalories => NutritionNeeds.minimumFor(gender);

  int get dailyCalorieTarget => needs.targetCalories;

  Map<String, int> get macroTargets => needs.macros;

  /// Perubahan berat yang diminta per minggu (kg, nilai absolut).
  double get requestedWeeklyChange {
    if (goalType == 'maintain' || targetWeeks <= 0) return 0;
    return (currentWeightKg - targetWeightKg).abs() / targetWeeks;
  }

  /// Perkiraan minggu untuk mencapai target dengan target kalori harian
  /// (defisit/surplus nyata, setelah batas minimum kalori). Null jika tidak relevan.
  int? get estimatedWeeksToTarget {
    if (goalType == 'maintain') return null;
    final delta = targetWeightKg - currentWeightKg;
    if (delta.abs() < 0.1) return null;
    if (goalType == 'weight_loss' && delta > 0) return null;
    if (goalType == 'weight_gain' && delta < 0) return null;
    final weekly = (tdee - dailyCalorieTarget).abs() * 7 / 7700;
    if (weekly < 0.01) return null;
    return (delta.abs() / weekly).ceil();
  }

  bool get targetWeeksTooShort =>
      // Selisih 1 minggu hanyalah pembulatan target kalori, bukan target yang terlalu singkat.
      estimatedWeeksToTarget != null && estimatedWeeksToTarget! > targetWeeks + 1;

  String get bmiCategory {
    if (bmi <= 0) return 'Belum dihitung';
    if (bmi < 18.5) return 'Di bawah rentang umum';
    if (bmi < 25) return 'Dalam rentang umum';
    return 'Di atas rentang umum';
  }

  String get genderLabel => gender == 'male' ? 'Laki-laki' : 'Perempuan';

  String get activityLabel => activityLabels[activityLevel] ?? 'Aktif ringan';

  String get goalLabel {
    switch (goalType) {
      case 'weight_loss':
        return 'Menurunkan berat badan';
      case 'weight_gain':
        return 'Menaikkan berat badan';
      case 'maintain':
      default:
        return 'Menjaga berat badan';
    }
  }

  static const activityLabels = {
    'sedentary': 'Jarang bergerak',
    'lightly_active': 'Aktif ringan',
    'moderately_active': 'Aktif sedang',
    'very_active': 'Sangat aktif',
    'extra_active': 'Ekstra aktif',
  };

  /// Baris untuk tabel `profiles` di Supabase.
  Map<String, dynamic> toRow() => {
        'full_name': name,
        'age': age,
        'gender': gender,
        'height_cm': double.parse(heightCm.toStringAsFixed(1)),
        'weight_kg': double.parse(currentWeightKg.toStringAsFixed(1)),
        'target_weight_kg': double.parse(targetWeightKg.toStringAsFixed(1)),
        'target_weeks': targetWeeks,
        'activity_level': activityLevel,
        'goal_type': goalType,
        'diet_preferences': dietPreferences,
        'allergies': allergies,
        'health_conditions': healthConditions,
      };

  /// Bangun profil dari baris Supabase; kolom kosong memakai nilai awal.
  factory UserProfile.fromRow(Map<String, dynamic> row, {String? fallbackName}) {
    double? toDouble(Object? value) =>
        value is num ? value.toDouble() : double.tryParse('${value ?? ''}');
    List<String> toList(Object? value) =>
        value is List ? value.map((e) => e.toString()).toList() : const [];

    const base = UserProfile.initial;
    final name = (row['full_name'] as String?)?.trim();
    final weight = toDouble(row['weight_kg']) ?? base.currentWeightKg;
    return UserProfile(
      name: (name == null || name.isEmpty) ? (fallbackName ?? base.name) : name,
      age: (row['age'] as num?)?.toInt() ?? base.age,
      gender: row['gender'] as String? ?? base.gender,
      heightCm: toDouble(row['height_cm']) ?? base.heightCm,
      currentWeightKg: weight,
      activityLevel: row['activity_level'] as String? ?? base.activityLevel,
      goalType: row['goal_type'] as String? ?? base.goalType,
      targetWeightKg: toDouble(row['target_weight_kg']) ?? weight,
      targetWeeks: (row['target_weeks'] as num?)?.toInt() ?? base.targetWeeks,
      dietPreferences: toList(row['diet_preferences']),
      allergies: toList(row['allergies']),
      healthConditions: toList(row['health_conditions']),
    );
  }
}

/// Profil + status onboarding dari server.
class ProfileRecord {
  final UserProfile profile;
  final bool onboardingCompleted;

  const ProfileRecord({required this.profile, required this.onboardingCompleted});
}
