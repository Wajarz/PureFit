import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/utils/calorie_calculator.dart';

/// Profil dasar pengguna. Nilai awal bisa diubah dari halaman Profil.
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
  });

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

  int get dailyCalorieTarget {
    final target = CalorieCalculator.calculateDailyTarget(tdee, goalType);
    final minimum = gender == 'male' ? 1500 : 1200;
    return target < minimum ? minimum : target;
  }

  Map<String, int> get macroTargets =>
      CalorieCalculator.calculateMacros(dailyCalorieTarget);

  String get bmiCategory {
    if (bmi <= 0) return 'Belum dihitung';
    if (bmi < 18.5) return 'Di bawah rentang umum';
    if (bmi < 25) return 'Dalam rentang umum';
    return 'Di atas rentang umum';
  }

  String get genderLabel => gender == 'male' ? 'Laki-laki' : 'Perempuan';

  String get activityLabel {
    switch (activityLevel) {
      case 'sedentary':
        return 'Jarang bergerak';
      case 'lightly_active':
        return 'Aktif ringan';
      case 'moderately_active':
        return 'Aktif sedang';
      case 'very_active':
        return 'Sangat aktif';
      case 'extra_active':
        return 'Ekstra aktif';
      default:
        return 'Aktif ringan';
    }
  }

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
}

class UserProfileNotifier extends StateNotifier<UserProfile> {
  UserProfileNotifier()
      : super(const UserProfile(
          name: 'Sahabat PureFit',
          age: 25,
          gender: 'female',
          heightCm: 160,
          currentWeightKg: 65,
          activityLevel: 'lightly_active',
          goalType: 'weight_loss',
          targetWeightKg: 58,
          targetWeeks: 8,
        ));

  void updateProfile(UserProfile profile) {
    state = profile;
  }

  void updateCurrentWeight(double weightKg) {
    state = state.copyWith(currentWeightKg: weightKg);
  }
}

final userProfileProvider =
    StateNotifierProvider<UserProfileNotifier, UserProfile>((ref) {
  return UserProfileNotifier();
});
