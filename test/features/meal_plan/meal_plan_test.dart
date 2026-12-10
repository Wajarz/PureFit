import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/meal_plan/data/indonesian_meals.dart';

MealPlan plan(
  int seed,
  int target, {
  List<String> allergies = const [],
  List<String> prefs = const [],
}) => buildMealPlan(
  seed: seed,
  targetKcal: target,
  minimumKcal: 1200,
  allergies: allergies,
  dietPreferences: prefs,
);

void main() {
  test('Total menu dalam ±10% target dan tidak di bawah 1200', () {
    for (final target in [1200, 1337, 1500, 1800, 2200, 2600, 3000, 3312, 3500]) {
      for (var seed = 0; seed <= 20; seed++) {
        final p = plan(seed, target);
        expect(p.belowMinimum, isFalse, reason: '$target/$seed');
        expect(p.totalCalories, greaterThanOrEqualTo(1200), reason: '$target/$seed');
        expect(
          (p.totalCalories - target).abs(),
          lessThanOrEqualTo(target * 0.1),
          reason: '$target/$seed ${p.totalCalories}',
        );
      }
    }
  });

  test('Alergi Kacang: tidak ada menu berkacang, tetap sesuai target', () {
    for (var seed = 0; seed <= 20; seed++) {
      final p = plan(seed, 1337, allergies: ['Kacang']);
      expect((p.totalCalories - 1337).abs(), lessThanOrEqualTo(134), reason: '$seed');
      expect(p.items.any((i) => i.meal.contains.contains('Kacang')), isFalse);
    }
  });

  test('Vegetarian tanpa daging atau ikan', () {
    for (var seed = 0; seed <= 20; seed++) {
      final p = plan(seed, 2200, prefs: ['Vegetarian']);
      expect((p.totalCalories - 2200).abs(), lessThanOrEqualTo(220), reason: '$seed');
      expect(p.items.any((i) => i.meal.contains.any(['daging', 'ikan'].contains)), isFalse);
    }
  });

  test('Vegan: sarapan kosong, tetap ada menu', () {
    final p = plan(3, 1800, prefs: ['Vegan']);
    expect(p.missingTypes, contains('sarapan'));
    expect(p.items, isNotEmpty);
    const bad = ['daging', 'ikan', 'Seafood', 'Telur', 'Susu/laktosa', 'madu'];
    expect(p.items.any((i) => i.meal.contains.any(bad.contains)), isFalse);
  });

  test('Deterministik', () {
    List<(String, double)> run() =>
        plan(7, 2600).items.map((i) => (i.meal.name, i.portion)).toList();
    expect(run(), run());
  });

  test('Di bawah minimum bila pembatasan menyisakan terlalu sedikit menu', () {
    expect(plan(1, 1337, prefs: ['Vegan'], allergies: ['Kedelai']).belowMinimum, isTrue);
    expect(
      plan(1, 1337, prefs: ['Vegetarian'], allergies: ['Kacang', 'Kedelai']).belowMinimum,
      isTrue,
    );
  });

  test('Kombinasi ekstrem tidak crash', () {
    final p = plan(
      0,
      1337,
      prefs: ['Vegan', 'Halal'],
      allergies: ['Kacang', 'Seafood', 'Susu/laktosa', 'Telur', 'Gluten', 'Kedelai'],
    );
    expect(p.belowMinimum, isTrue);
  });
}
