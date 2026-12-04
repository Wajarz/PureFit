import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/engine/coach_food.dart';
import 'package:purefit/features/ai_coach/engine/meal_builder.dart';
import 'package:purefit/features/ai_coach/engine/meal_plan_generator.dart';
import 'package:purefit/features/ai_coach/engine/nutrition_needs.dart';
import 'package:purefit/features/profile/domain/user_profile.dart';

MealPlan _plan(int target, DietFilter filter, {int seed = 1, int days = 7}) =>
    MealPlanGenerator(random: Random(seed)).generate(
      targetCalories: target,
      targetProteinG: NutritionNeeds.macrosFor(target)['protein']!,
      filter: filter,
      minimumCalories: 1200,
      days: days,
    );

void main() {
  const targets = [1200, 1411, 1600, 1800, 2100, 2500, 2900];

  test('7 hari selalu dalam ±10% target kalori', () {
    for (final target in targets) {
      for (var seed = 0; seed < 5; seed++) {
        final plan = _plan(target, const DietFilter(), seed: seed);
        expect(plan.days, hasLength(7), reason: 'target $target seed $seed');
        for (final day in plan.days) {
          expect(day.deviation, lessThanOrEqualTo(MealPlanGenerator.tolerance),
              reason: 'target $target seed $seed hari ${day.dayIndex}: ${day.calories}');
        }
        expect(plan.issues, isEmpty, reason: plan.issues.join('\n'));
      }
    }
  });

  test('tidak pernah memuat alergen pengguna', () {
    const filters = [
      DietFilter(allergens: {Allergen.seafood, Allergen.kacang}),
      DietFilter(allergens: {Allergen.telur, Allergen.susu}),
      DietFilter(allergens: {Allergen.kedelai, Allergen.gluten}),
    ];
    for (final filter in filters) {
      for (final target in targets) {
        final plan = _plan(target, filter, seed: target);
        for (final day in plan.days) {
          for (final meal in day.meals) {
            for (final component in meal.components) {
              expect(component.food.meta.allergens.intersection(filter.allergens), isEmpty,
                  reason: '${component.food.name} untuk ${filter.allergens}');
            }
          }
        }
        expect(plan.isValid, isTrue, reason: plan.issues.join('\n'));
      }
    }
  });

  test('alergi teks bebas dari profil ("udang") ikut disaring', () {
    const profile = UserProfile(
      name: 'Rina', age: 28, gender: 'female', heightCm: 158, currentWeightKg: 62,
      activityLevel: 'lightly_active', goalType: 'weight_loss', targetWeightKg: 55, targetWeeks: 20,
      allergies: ['udang', 'Kacang'],
    );
    final filter = DietFilter.fromProfile(profile);
    expect(filter.allergens, containsAll([Allergen.seafood, Allergen.kacang]));
    final plan = _plan(profile.dailyCalorieTarget, filter);
    final names = plan.days
        .expand((d) => d.meals)
        .expand((m) => m.components)
        .map((c) => c.food.name.toLowerCase());
    expect(names.where((n) => n.contains('udang') || n.contains('kacang')), isEmpty);
  });

  test('item utama yang sama paling banyak 2 kali dalam 7 hari', () {
    for (var seed = 0; seed < 5; seed++) {
      final plan = _plan(1800, const DietFilter(), seed: seed);
      final counts = <String, int>{};
      for (final meal in plan.days.expand((d) => d.meals)) {
        counts.update(meal.main.id, (v) => v + 1, ifAbsent: () => 1);
      }
      expect(counts.values.every((c) => c <= MealPlanGenerator.maxRepeatsPerWeek), isTrue,
          reason: counts.toString());
    }
  });

  test('filter vegetarian hanya memilih makanan vegetarian', () {
    final plan = _plan(1600, const DietFilter(vegetarian: true));
    expect(plan.days, hasLength(7));
    for (final component in plan.days.expand((d) => d.meals).expand((m) => m.components)) {
      expect(component.food.meta.tags, contains(FoodTag.vegetarian), reason: component.food.name);
    }
  });

  test('vegan: pilihan terbatas tetap 7 hari, variasi dilonggarkan dengan catatan', () {
    final plan = _plan(1800, const DietFilter(vegan: true), seed: 3);
    expect(plan.days, hasLength(7));
    expect(plan.isValid, isTrue, reason: plan.issues.join(' | '));
    for (final component in plan.days.expand((d) => d.meals).expand((m) => m.components)) {
      expect(component.food.meta.tags, contains(FoodTag.vegan), reason: component.food.name);
    }
    expect(plan.notes.single, contains('terbatas'));
  });

  test('rencana 1 hari berisi sarapan, makan siang, dan makan malam', () {
    final plan = _plan(1800, const DietFilter(), days: 1);
    expect(plan.days, hasLength(1));
    final times = plan.days.single.meals.map((m) => m.mealTime).toSet();
    expect(times, containsAll([MealTime.sarapan, MealTime.makanSiang, MealTime.makanMalam]));
  });

  test('validateMealPlan menolak alergen, di bawah minimum, dan meleset >10%', () {
    final catalog = defaultCoachCatalog();
    final shrimp = catalog.firstWhere((f) => f.meta.allergens.contains(Allergen.seafood));
    final day = MealPlanDay(0, 1800, [
      MealOption(MealTime.makanSiang, [MealComponent(shrimp, 1)]),
    ]);
    final issues = validateMealPlan(
      [day],
      filter: const DietFilter(allergens: {Allergen.seafood}),
      targetCalories: 1800,
      minimumCalories: 1200,
    );
    expect(issues.any((i) => i.contains('alergen')), isTrue);
    expect(issues.any((i) => i.contains('minimum')), isTrue);
    expect(issues.any((i) => i.contains('10%')), isTrue);
  });

  test('formatPortion memakai koma desimal', () {
    expect(formatPortion(1.5), '1,5');
    expect(formatPortion(0.75), '0,75');
    expect(formatPortion(2), '2');
  });
}
