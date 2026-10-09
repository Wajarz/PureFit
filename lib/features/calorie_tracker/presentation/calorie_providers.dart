import 'package:flutter_riverpod/flutter_riverpod.dart';

class TrackingState {
  final int consumedCalories;
  final int targetCalories;
  final int burnedCalories;
  final int remainingCalories;
  final Map<String, int> macrosConsumed;
  final int waterMl;
  final DateTime date;

  TrackingState({
    required this.consumedCalories,
    required this.targetCalories,
    required this.burnedCalories,
    required this.remainingCalories,
    required this.macrosConsumed,
    required this.waterMl,
    required this.date,
  });

  TrackingState copyWith({
    int? consumedCalories,
    int? targetCalories,
    int? burnedCalories,
    int? remainingCalories,
    Map<String, int>? macrosConsumed,
    int? waterMl,
    DateTime? date,
  }) {
    return TrackingState(
      consumedCalories: consumedCalories ?? this.consumedCalories,
      targetCalories: targetCalories ?? this.targetCalories,
      burnedCalories: burnedCalories ?? this.burnedCalories,
      remainingCalories: remainingCalories ?? this.remainingCalories,
      macrosConsumed: macrosConsumed ?? this.macrosConsumed,
      waterMl: waterMl ?? this.waterMl,
      date: date ?? this.date,
    );
  }
}

// Simple provider definition
final trackingProvider = StateNotifierProvider<TrackingNotifier, TrackingState>((ref) {
  return TrackingNotifier(TrackingState(
    consumedCalories: 0,
    targetCalories: 2000,
    burnedCalories: 0,
    remainingCalories: 2000,
    macrosConsumed: {'protein': 0, 'carbs': 0, 'fat': 0},
    waterMl: 0,
    date: DateTime.now(),
  ));
});

class TrackingNotifier extends StateNotifier<TrackingState> {
  TrackingNotifier(super.initialState);

  void addFoodLog(int calories, String mealType, {int protein = 0, int carbs = 0, int fat = 0, int amountGrams = 0}) {
    final newConsumed = state.consumedCalories + calories;
    final newMacros = {
      'protein': state.macrosConsumed['protein']! + protein,
      'carbs': state.macrosConsumed['carbs']! + carbs,
      'fat': state.macrosConsumed['fat']! + fat,
    };
    final newRemaining = state.targetCalories - newConsumed;
    state = state.copyWith(
      consumedCalories: newConsumed,
      remainingCalories: newRemaining.clamp(0, state.targetCalories * 2),
      macrosConsumed: newMacros,
    );
  }

  void addWater(int ml) {
    state = state.copyWith(waterMl: state.waterMl + ml);
  }

  void addBurnedCalories(int calories) {
    final newBurned = state.burnedCalories + calories;
    final newRemaining = state.remainingCalories + calories;
    state = state.copyWith(
      burnedCalories: newBurned,
      remainingCalories: newRemaining.clamp(0, state.targetCalories * 2),
    );
  }
}