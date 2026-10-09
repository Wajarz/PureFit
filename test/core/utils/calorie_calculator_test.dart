import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/utils/calorie_calculator.dart';

void main() {
  group('CalorieCalculator Tests', () {
    test('BMR calculation for male should be correct', () {
      // Weight 70kg, Height 170cm, Age 25, Male
      // (10*70) + (6.25*170) - (5*25) + 5 = 700 + 1062.5 - 125 + 5 = 1642.5
      final bmr = CalorieCalculator.calculateBMR(
        weight: 70, height: 170, age: 25, gender: 'male',
      );
      expect(bmr, 1642.5);
    });

    test('TDEE calculation for moderately active should be correct', () {
      final bmr = 1642.5;
      final tdee = CalorieCalculator.calculateTDEE(bmr, 'moderately_active');
      expect(tdee, 1642.5 * 1.55);
    });

    test('Daily target for weight loss should subtract 500', () {
      final tdee = 2500.0;
      final target = CalorieCalculator.calculateDailyTarget(tdee, 'weight_loss');
      expect(target, 2000);
    });
  });
}