import 'package:flutter_test/flutter_test.dart';

import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';

void main() {
  group('Tracking Calorie State Tests', () {
    test('Initial state should have zero consumed and target set', () {
      final initial = TrackingState(
        consumedCalories: 0,
        targetCalories: 2000,
        burnedCalories: 0,
        remainingCalories: 2000,
        macrosConsumed: {'protein': 0, 'carbs': 0, 'fat': 0},
        waterMl: 0,
        date: DateTime.now(),
      );
      expect(initial.remainingCalories, 2000);
    });

    test('Adding food should update consumed and remaining', () {
      var state = TrackingState(
        consumedCalories: 0,
        targetCalories: 2000,
        burnedCalories: 0,
        remainingCalories: 2000,
        macrosConsumed: {'protein': 0, 'carbs': 0, 'fat': 0},
        waterMl: 0,
        date: DateTime.now(),
      );
      
      state = state.copyWith(
        consumedCalories: state.consumedCalories + 500,
        macrosConsumed: {
          'protein': state.macrosConsumed['protein']! + 20,
          'carbs': state.macrosConsumed['carbs']! + 50,
          'fat': state.macrosConsumed['fat']! + 20,
        },
        remainingCalories: 1500,
      );

      expect(state.consumedCalories, 500);
      expect(state.remainingCalories, 1500);
      expect(state.macrosConsumed['protein'], 20);
    });

    test('Adding water should update water ml', () {
      var state = TrackingState(
        consumedCalories: 0,
        targetCalories: 2000,
        burnedCalories: 0,
        remainingCalories: 2000,
        macrosConsumed: {'protein': 0, 'carbs': 0, 'fat': 0},
        waterMl: 0,
        date: DateTime.now(),
      );
      
      state = state.copyWith(waterMl: 250);
      expect(state.waterMl, 250);
    });
  });
}