import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/utils/weight_prediction.dart';

void main() {
  group('WeightPredictionModel Tests', () {
    test('BMR calculation for male should be correct', () {
      // Weight 70kg, Height 170cm, Age 25, Male
      // (10*70) + (6.25*170) - (5*25) + 5 = 1642.5
      final bmr = WeightPredictionModel.calculateBMR(
        weight: 70, height: 170, age: 25, gender: 'male',
      );
      expect(bmr, 1642.5);
    });

    test('TDEE calculation for moderately active should be correct', () {
      final bmr = 1642.5;
      final tdee = WeightPredictionModel.calculateTDEE(bmr, 'moderately_active');
      expect(tdee, 1642.5 * 1.55);
    });

    test('Adaptive TDEE when weight loss matches expectation', () {
      // User: TDEE 2500, makan 2000/hari selama 7 hari.
      // Defisit = 500 * 7 = 3500 kcal.
      // Expected weight loss: 3500 / 7700 ≈ 0.45 kg.
      // If user loses exactly 0.45kg, koreksi TDEE seharusnya nilainya tetap 2500.
      final adaptiveTDEE = WeightPredictionModel.calculateAdaptiveTDEE(
        currentTDEE: 2500.0,
        caloriesIn: 2000.0 * 7,
        previousWeight: 80.0,
        currentWeight: 79.45, // Turun sekitar 0.55kg (sekitar 0.45kg ekspektasi)
        daysPassed: 7,
      );

      expect(adaptiveTDEE, 2500.0);
    });

    test('Prediksi weight 4 minggu defisit kalori', () {
      final predictions = WeightPredictionModel.predictWeight(
        currentWeight: 80.0,
        adaptiveTDEE: 2500.0,
        dailyCaloriesIn: 2000.0, // Defisit 500/hari
        weeks: 4,
      );

      // Harus memiliki 28 hari data
      expect(predictions.length, 28);
      // Prediksi awal harus menurun dari 80.0
      expect(predictions.first, lessThan(80.0));
    });
  });
}