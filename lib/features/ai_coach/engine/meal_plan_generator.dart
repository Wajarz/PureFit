import 'dart:math';

import 'package:purefit/features/ai_coach/engine/coach_food.dart';
import 'package:purefit/features/ai_coach/engine/meal_builder.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';

/// Rencana makan satu hari.
class MealPlanDay {
  final int dayIndex;
  final int targetCalories;
  final List<MealOption> meals;

  const MealPlanDay(this.dayIndex, this.targetCalories, this.meals);

  NutritionValues get totals =>
      meals.fold(NutritionValues.zero, (sum, m) => sum + m.nutrition);
  int get calories => totals.calories.round();
  int get priceRp => meals.fold(0, (sum, m) => sum + m.priceRp);

  /// Selisih relatif terhadap target (0.05 = 5%).
  double get deviation => (calories - targetCalories).abs() / targetCalories;
}

class MealPlan {
  final List<MealPlanDay> days;

  /// Masalah yang ditemukan pemeriksaan akhir (kosong = aman).
  final List<String> issues;

  /// Catatan untuk pengguna yang tidak membuat rencana tidak aman,
  /// misalnya variasi menu yang terbatas karena filter.
  final List<String> notes;

  const MealPlan(this.days, this.issues, {this.notes = const []});

  bool get isValid => issues.isEmpty;
}

/// Penyusun meal plan tanpa LLM: greedy dengan skor.
///
/// Untuk tiap waktu makan, kandidat yang lolos filter alergi & preferensi
/// diberi skor kedekatan dengan sisa target kalori dan protein, lalu dipilih
/// acak dari 3 teratas supaya menu bervariasi. Item utama yang sama tidak
/// muncul lebih dari 2 kali dalam 7 hari (nasi dan sayur tidak dihitung).
class MealPlanGenerator {
  /// Pembagian kalori per waktu makan.
  static const shares = {
    MealTime.sarapan: 0.25,
    MealTime.makanSiang: 0.35,
    MealTime.makanMalam: 0.30,
    MealTime.camilan: 0.10,
  };

  static const tolerance = 0.10;
  static const maxRepeatsPerWeek = 2;
  static const _attemptsPerDay = 25;
  static const _topN = 3;
  static const _minimumMargin = 40;
  static const _maxRelaxedRepeats = 4;

  final List<CoachFood> catalog;
  final Random _random;

  MealPlanGenerator({List<CoachFood>? catalog, Random? random})
      : catalog = catalog ?? defaultCoachCatalog(),
        _random = random ?? Random();

  MealPlan generate({
    required int targetCalories,
    required int targetProteinG,
    required DietFilter filter,
    required int minimumCalories,
    int days = 1,
  }) {
    assert(days >= 1 && days <= 7);
    final builder = MealBuilder(catalog, filter);
    final usage = <String, int>{};
    final plan = <MealPlanDay>[];

    // Jika target dekat batas minimum, bidik sedikit di atasnya supaya
    // pembulatan porsi tidak membuat hari jatuh di bawah minimum.
    final aim = max(targetCalories, minimumCalories + _minimumMargin);
    double error(MealPlanDay day) {
      final belowMinimum = day.calories < minimumCalories ? 1.0 : 0.0;
      return day.deviation + belowMinimum;
    }

    MealPlanDay? bestDay(int d, int repeatLimit) {
      MealPlanDay? best;
      for (var attempt = 0; attempt < _attemptsPerDay; attempt++) {
        final built = _buildDay(builder, filter, usage, aim, targetProteinG, repeatLimit);
        if (built == null) continue;
        final day = MealPlanDay(d, targetCalories, _fitPortions(built, aim));
        if (best == null || error(day) < error(best)) best = day;
        if (error(day) <= tolerance / 2) break;
      }
      return best;
    }

    // Aturan variasi (maks 2× per minggu) dilonggarkan bertahap hanya jika
    // filter membuat pilihan terlalu sedikit untuk memenuhinya.
    var repeatLimit = maxRepeatsPerWeek;
    for (var d = 0; d < days; d++) {
      var best = bestDay(d, repeatLimit);
      while (best == null && repeatLimit < _maxRelaxedRepeats) {
        repeatLimit++;
        best = bestDay(d, repeatLimit);
      }
      if (best == null) break;
      for (final meal in best.meals) {
        usage.update(meal.main.id, (v) => v + 1, ifAbsent: () => 1);
      }
      plan.add(best);
    }

    return MealPlan(
      plan,
      validateMealPlan(
        plan,
        filter: filter,
        targetCalories: targetCalories,
        minimumCalories: minimumCalories,
        expectedDays: days,
      ),
      notes: [
        if (repeatLimit > maxRepeatsPerWeek)
          'Pilihan makanan untuk preferensimu masih terbatas, jadi beberapa lauk muncul '
              'sampai $repeatLimit kali seminggu.',
      ],
    );
  }

  /// Perbaikan akhir: ubah porsi (bukan jenis makanan) satu per satu sampai
  /// total kalori sedekat mungkin dengan target.
  static List<MealOption> _fitPortions(List<MealOption> meals, int aim) {
    final result = [...meals];
    int total() => result.fold(0, (s, m) => s + m.calories);
    for (var step = 0; step < 6; step++) {
      final current = total();
      if ((current - aim).abs() <= aim * tolerance / 4) break;
      var bestGap = (current - aim).abs();
      MealOption? bestMeal;
      var bestIndex = -1;
      for (var i = 0; i < result.length; i++) {
        final meal = result[i];
        for (var j = 0; j < meal.components.length; j++) {
          final component = meal.components[j];
          for (final portion in MealBuilder.portionsFor(component.food)) {
            if (portion == component.portion) continue;
            final changed = MealComponent(component.food, portion);
            final newTotal = current - meal.calories +
                (meal.nutrition.calories - component.nutrition.calories + changed.nutrition.calories)
                    .round();
            final gap = (newTotal - aim).abs();
            if (gap < bestGap) {
              bestGap = gap;
              bestIndex = i;
              bestMeal = MealOption(meal.mealTime, [
                for (var k = 0; k < meal.components.length; k++)
                  k == j ? changed : meal.components[k],
              ]);
            }
          }
        }
      }
      if (bestMeal == null) break;
      result[bestIndex] = bestMeal;
    }
    return result;
  }

  List<MealOption>? _buildDay(
    MealBuilder builder,
    DietFilter filter,
    Map<String, int> weekUsage,
    int targetCalories,
    int targetProtein,
    int repeatLimit,
  ) {
    final meals = <MealOption>[];
    final usedToday = <String>{};
    var remainingKcal = targetCalories.toDouble();
    var remainingProtein = targetProtein.toDouble();
    var remainingShare = 1.0;
    final budget = filter.dailyBudgetRp;

    for (final entry in shares.entries) {
      final time = entry.key;
      final share = entry.value;
      final slotKcal = remainingKcal * share / remainingShare;
      final slotProtein = max(0.0, remainingProtein * share / remainingShare);
      remainingShare -= share;

      final scored = <(MealOption, double)>[];
      for (final option in builder.candidates(time, slotKcal)) {
        final main = option.main.id;
        if (usedToday.contains(main)) continue;
        if ((weekUsage[main] ?? 0) >= repeatLimit) continue;
        if (option.calories <= 0) continue;
        scored.add((option, _score(option, slotKcal, slotProtein, filter, budget, share)));
      }
      if (scored.isEmpty) {
        // Camilan boleh dilewati; waktu makan utama wajib ada.
        if (time == MealTime.camilan) continue;
        return null;
      }
      // Urutan total (skor, lalu kunci menu) agar hasil identik dengan versi TypeScript.
      scored.sort((a, b) {
        final byScore = a.$2.compareTo(b.$2);
        return byScore != 0 ? byScore : a.$1.key.compareTo(b.$1.key);
      });

      // Ambil 3 teratas dengan item utama berbeda, lalu pilih acak.
      final top = <MealOption>[];
      final seenMains = <String>{};
      for (final (option, _) in scored) {
        if (seenMains.add(option.main.id)) top.add(option);
        if (top.length == _topN) break;
      }
      final chosen = top[_random.nextInt(top.length)];
      meals.add(chosen);
      usedToday.add(chosen.main.id);
      remainingKcal -= chosen.calories;
      remainingProtein -= chosen.protein;
    }
    return meals;
  }

  double _score(
    MealOption option,
    double slotKcal,
    double slotProtein,
    DietFilter filter,
    int? dailyBudget,
    double share,
  ) {
    final calorieError = (option.calories - slotKcal).abs() / max(slotKcal, 50);
    final proteinShort =
        slotProtein <= 0 ? 0.0 : max(0.0, slotProtein - option.protein) / slotProtein;
    final proteinWeight = filter.highProtein ? 0.8 : 0.4;
    var score = calorieError + proteinWeight * proteinShort;
    for (final component in option.components) {
      score += filter.softPenalty(component.food) * component.portion.clamp(0.5, 1.0);
    }
    if (dailyBudget != null) {
      final slotBudget = dailyBudget * share;
      score += max(0.0, option.priceRp - slotBudget) / max(slotBudget, 1000) * 0.5;
    } else if (filter.budgetConscious) {
      score += option.priceRp / 100000;
    }
    return score;
  }
}

/// Pemeriksaan akhir (guardrail di kode): tolak meal plan yang memuat
/// alergen pengguna, di bawah batas minimum kalori, atau di luar ±10% target.
List<String> validateMealPlan(
  List<MealPlanDay> days, {
  required DietFilter filter,
  required int targetCalories,
  required int minimumCalories,
  int? expectedDays,
}) {
  final issues = <String>[];
  if (expectedDays != null && days.length < expectedDays) {
    issues.add('Hanya ${days.length} dari $expectedDays hari yang bisa disusun dengan filter ini.');
  }
  for (final day in days) {
    final label = 'Hari ${day.dayIndex + 1}';
    for (final meal in day.meals) {
      for (final component in meal.components) {
        if (!filter.allergenSafe(component.food)) {
          issues.add('$label memuat alergen: ${component.food.name}.');
        }
      }
    }
    if (day.calories < minimumCalories) {
      issues.add('$label di bawah batas minimum $minimumCalories kkal (${day.calories} kkal).');
    }
    if (day.deviation > MealPlanGenerator.tolerance) {
      issues.add('$label meleset lebih dari 10% dari target (${day.calories}/$targetCalories kkal).');
    }
  }
  return issues;
}
