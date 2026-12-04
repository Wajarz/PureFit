import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/engine/nutrition_needs.dart';
import 'package:purefit/features/profile/domain/user_profile.dart';

void main() {
  group('NutritionNeeds.adjustmentFor', () {
    test('laju yang diminta diubah ke kkal/hari dan dibatasi 300-500', () {
      // 7 kg / 20 minggu = 0,35 kg/minggu × 7700 / 7 = 385 kkal.
      expect(
        NutritionNeeds.adjustmentFor(
            goalType: 'weight_loss', currentWeightKg: 62, targetWeightKg: 55, targetWeeks: 20),
        385,
      );
      // Laju lambat (1 kg / 20 minggu) tetap minimal 300.
      expect(
        NutritionNeeds.adjustmentFor(
            goalType: 'weight_loss', currentWeightKg: 61, targetWeightKg: 60, targetWeeks: 20),
        300,
      );
      // Laju terlalu cepat (10 kg / 4 minggu) dibatasi 500.
      expect(
        NutritionNeeds.adjustmentFor(
            goalType: 'weight_loss', currentWeightKg: 80, targetWeightKg: 70, targetWeeks: 4),
        500,
      );
    });

    test('jaga berat tanpa defisit; tanpa target waktu pakai 500', () {
      expect(
        NutritionNeeds.adjustmentFor(
            goalType: 'maintain', currentWeightKg: 60, targetWeightKg: 60, targetWeeks: 12),
        0,
      );
      expect(
        NutritionNeeds.adjustmentFor(
            goalType: 'weight_gain', currentWeightKg: 50, targetWeightKg: 55, targetWeeks: 0),
        500,
      );
    });
  });

  group('NutritionNeeds.calculate', () {
    test('profil uji Rina: 1411 kkal dan makro 30/40/30', () {
      final needs = NutritionNeeds.calculate(
        weightKg: 62,
        heightCm: 158,
        age: 28,
        gender: 'female',
        activityLevel: 'lightly_active',
        goalType: 'weight_loss',
        targetWeightKg: 55,
        targetWeeks: 20,
      );
      // BMR = 620 + 987,5 - 140 - 161 = 1306,5; TDEE = ×1,375 = 1796,4.
      expect(needs.bmr, 1306.5);
      expect(needs.targetCalories, 1411);
      expect(needs.macros, {'protein': 106, 'carbs': 141, 'fat': 47});
      expect(needs.clampedToMinimum, isFalse);
    });

    test('batas minimum 1200 (perempuan) dan 1500 (laki-laki) ditegakkan di kode', () {
      final female = NutritionNeeds.calculate(
        weightKg: 45, heightCm: 148, age: 60, gender: 'female',
        activityLevel: 'sedentary', goalType: 'weight_loss', targetWeightKg: 40, targetWeeks: 4,
      );
      expect(female.rawTarget, lessThan(1200));
      expect(female.targetCalories, 1200);
      expect(female.clampedToMinimum, isTrue);

      final male = NutritionNeeds.calculate(
        weightKg: 55, heightCm: 160, age: 65, gender: 'male',
        activityLevel: 'sedentary', goalType: 'weight_loss', targetWeightKg: 50, targetWeeks: 4,
      );
      expect(male.targetCalories, 1500);
    });

    test('naik berat menambah surplus, jaga berat = TDEE', () {
      final gain = NutritionNeeds.calculate(
        weightKg: 50, heightCm: 170, age: 22, gender: 'male',
        activityLevel: 'moderately_active', goalType: 'weight_gain', targetWeightKg: 55, targetWeeks: 20,
      );
      expect(gain.targetCalories, (gain.tdee + gain.adjustment).round());
      final keep = NutritionNeeds.calculate(
        weightKg: 60, heightCm: 165, age: 30, gender: 'female',
        activityLevel: 'lightly_active', goalType: 'maintain',
      );
      expect(keep.targetCalories, keep.tdee.round());
    });

    test('UserProfile memakai NutritionNeeds sebagai satu sumber kebenaran', () {
      const profile = UserProfile(
        name: 'Rina', age: 28, gender: 'female', heightCm: 158, currentWeightKg: 62,
        activityLevel: 'lightly_active', goalType: 'weight_loss', targetWeightKg: 55, targetWeeks: 20,
      );
      expect(profile.dailyCalorieTarget, 1411);
      expect(profile.macroTargets, NutritionNeeds.macrosFor(1411));
      expect(profile.minimumCalories, 1200);
    });
  });
}
