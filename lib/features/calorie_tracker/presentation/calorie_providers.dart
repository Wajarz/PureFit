import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';

class FoodEntry {
  final String id;
  final String name;
  final int calories;
  final int protein;
  final int carbs;
  final int fat;
  final String mealType;
  final DateTime time;

  const FoodEntry({
    required this.id,
    required this.name,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.mealType,
    required this.time,
  });
}

class TrackingState {
  final List<FoodEntry> foodLogs;
  final int targetCalories;
  final int burnedCalories;
  final int waterMl;
  final DateTime date;

  const TrackingState({
    this.foodLogs = const [],
    this.targetCalories = 2000,
    this.burnedCalories = 0,
    this.waterMl = 0,
    required this.date,
  });

  int get consumedCalories =>
      foodLogs.fold(0, (total, entry) => total + entry.calories);

  int get remainingCalories {
    final value = targetCalories + burnedCalories - consumedCalories;
    return value < 0 ? 0 : value;
  }

  Map<String, int> get macrosConsumed {
    var protein = 0;
    var carbs = 0;
    var fat = 0;
    for (final entry in foodLogs) {
      protein += entry.protein;
      carbs += entry.carbs;
      fat += entry.fat;
    }
    return {'protein': protein, 'carbs': carbs, 'fat': fat};
  }

  Map<String, int> get macroTargets {
    return {
      'protein': (targetCalories * 0.30 / 4).round(),
      'carbs': (targetCalories * 0.40 / 4).round(),
      'fat': (targetCalories * 0.30 / 9).round(),
    };
  }

  double get rawCalorieProgress {
    if (targetCalories <= 0) return 0;
    return consumedCalories / targetCalories;
  }

  double get calorieProgress {
    if (targetCalories <= 0) return 0;
    final value = consumedCalories / targetCalories;
    if (value < 0) return 0;
    if (value > 1) return 1;
    return value;
  }

  List<FoodEntry> entriesForMeal(String mealType) {
    return foodLogs.where((entry) => entry.mealType == mealType).toList();
  }

  int caloriesForMeal(String mealType) {
    return entriesForMeal(mealType)
        .fold(0, (total, entry) => total + entry.calories);
  }

  TrackingState copyWith({
    List<FoodEntry>? foodLogs,
    int? targetCalories,
    int? burnedCalories,
    int? waterMl,
    DateTime? date,
  }) {
    return TrackingState(
      foodLogs: foodLogs ?? this.foodLogs,
      targetCalories: targetCalories ?? this.targetCalories,
      burnedCalories: burnedCalories ?? this.burnedCalories,
      waterMl: waterMl ?? this.waterMl,
      date: date ?? this.date,
    );
  }
}

final trackingProvider =
    StateNotifierProvider<TrackingNotifier, TrackingState>((ref) {
  final profile = ref.read(userProfileProvider);
  return TrackingNotifier(
    TrackingState(
      targetCalories: profile.dailyCalorieTarget,
      date: DateTime.now(),
    ),
  );
});

class TrackingNotifier extends StateNotifier<TrackingState> {
  TrackingNotifier(super.initialState);

  void addFoodLog({
    required String name,
    required int calories,
    required String mealType,
    int protein = 0,
    int carbs = 0,
    int fat = 0,
  }) {
    final entry = FoodEntry(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim().isEmpty ? 'Makanan' : name.trim(),
      calories: calories,
      protein: protein,
      carbs: carbs,
      fat: fat,
      mealType: mealType,
      time: DateTime.now(),
    );
    state = state.copyWith(foodLogs: [...state.foodLogs, entry]);
  }

  void removeFoodLog(String id) {
    state = state.copyWith(
      foodLogs: state.foodLogs.where((entry) => entry.id != id).toList(),
    );
  }

  void addWater(int ml) {
    state = state.copyWith(waterMl: state.waterMl + ml);
  }

  void addBurnedCalories(int calories) {
    state = state.copyWith(burnedCalories: state.burnedCalories + calories);
  }

  void setTargetCalories(int target) {
    state = state.copyWith(targetCalories: target);
  }

  void resetDay() {
    state = TrackingState(targetCalories: state.targetCalories, date: DateTime.now());
  }
}
