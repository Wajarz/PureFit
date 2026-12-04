// Fixture bersama mesin hitung Dart <-> TypeScript.
//
// Tes ini menghitung keluaran mesin Dart untuk kasus-kasus tetap dan
// membandingkannya dengan test/fixtures/coach_engine/cases.json. File yang
// sama dibaca tes Deno (supabase/functions/_shared/engine/engine_test.ts),
// sehingga versi server dijamin identik dengan versi aplikasi.
//
// Setelah mengubah mesin Dart dengan sengaja, perbarui fixture:
//   $env:UPDATE_COACH_FIXTURES=1; flutter test test/features/ai_coach/engine/engine_fixture_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/engine/catalog_export.dart';
import 'package:purefit/features/ai_coach/engine/coach_food.dart';
import 'package:purefit/features/ai_coach/engine/exercise_advisor.dart';
import 'package:purefit/features/ai_coach/engine/food_lookup.dart';
import 'package:purefit/features/ai_coach/engine/meal_builder.dart';
import 'package:purefit/features/ai_coach/engine/meal_plan_generator.dart';
import 'package:purefit/features/ai_coach/engine/menu_recommender.dart';
import 'package:purefit/features/ai_coach/engine/nutrition_needs.dart';
import 'package:purefit/features/ai_coach/engine/seeded_random.dart';

const _fixturePath = 'test/fixtures/coach_engine/cases.json';

DietFilter _filter(Map<String, dynamic>? json) {
  final f = json ?? const {};
  List<String> list(String key) => ((f[key] as List?) ?? const []).cast<String>();
  return DietFilter(
    allergens: list('allergens').toSet(),
    blockedWords: list('blocked').toSet(),
    vegetarian: f['vegetarian'] == true,
    vegan: f['vegan'] == true,
    lowSugar: f['low_sugar'] == true,
    lowSalt: f['low_salt'] == true,
    avoidSpicy: f['avoid_spicy'] == true,
    highProtein: f['high_protein'] == true,
    budgetConscious: f['budget_conscious'] == true || f['daily_budget_rp'] != null,
    friedPenalty: (f['fried_penalty'] as num?)?.toDouble() ?? 0.05,
    dailyBudgetRp: f['daily_budget_rp'] as int?,
  );
}

Map<String, Object?> _option(MealOption o) => {'key': o.key, 'calories': o.calories};

Object? _run(String module, Map<String, dynamic> input) {
  switch (module) {
    case 'random':
      final random = SeededRandom(input['seed'] as int);
      return [for (var i = 0; i < 10; i++) random.nextInt(1000)];
    case 'needs':
      final n = NutritionNeeds.calculate(
        weightKg: (input['weight_kg'] as num).toDouble(),
        heightCm: (input['height_cm'] as num).toDouble(),
        age: input['age'] as int,
        gender: input['gender'] as String,
        activityLevel: input['activity_level'] as String,
        goalType: input['goal_type'] as String,
        targetWeightKg: (input['target_weight_kg'] as num?)?.toDouble(),
        targetWeeks: (input['target_weeks'] as int?) ?? 0,
      );
      return {
        'bmr': n.bmr,
        'tdee': n.tdee,
        'adjustment': n.adjustment,
        'raw_target': n.rawTarget,
        'target': n.targetCalories,
        'minimum': n.minimumCalories,
        'protein': n.proteinG,
        'carbs': n.carbsG,
        'fat': n.fatG,
        'clamped': n.clampedToMinimum,
      };
    case 'meal_plan':
      final plan = MealPlanGenerator(random: SeededRandom(input['seed'] as int)).generate(
        targetCalories: input['target'] as int,
        targetProteinG: input['protein'] as int,
        filter: _filter(input['filter'] as Map<String, dynamic>?),
        minimumCalories: input['minimum'] as int,
        days: input['days'] as int,
      );
      return {
        'days': [
          for (final day in plan.days)
            {
              'calories': day.calories,
              'price': day.priceRp,
              'meals': [for (final m in day.meals) m.key],
            },
        ],
        'issues': plan.issues,
        'notes': plan.notes,
      };
    case 'menu':
      final result = MenuRecommender().recommend(
        remainingCalories: input['remaining_calories'] as int,
        remainingProtein: (input['remaining_protein'] as num).toDouble(),
        now: DateTime(2026, 12, 4, input['hour'] as int),
        filter: _filter(input['filter'] as Map<String, dynamic>?),
        eatenToday: ((input['eaten'] as List?) ?? const []).cast<String>(),
      );
      return {
        'meal_time': result.mealTime.key,
        'options': [for (final o in result.options) _option(o)],
        'note': result.note,
      };
    case 'exercise_plan':
      final plan = ExerciseAdvisor.weeklyPlan(
        weightKg: (input['weight_kg'] as num).toDouble(),
        activityLevel: input['activity_level'] as String,
        goalType: input['goal_type'] as String,
        minutesPerDay: input['minutes_per_day'] as int?,
        equipment: ((input['equipment'] as List?) ?? const []).cast<String>().toSet(),
        consistentWeeks: (input['consistent_weeks'] as int?) ?? 0,
        healthConditions: ((input['health_conditions'] as List?) ?? const []).cast<String>(),
      );
      return {
        'target': plan.targetModerateMinutes,
        'moderate': plan.moderateMinutes,
        'strength_days': plan.strengthDays,
        'total_calories': plan.totalCalories,
        'meets_who': plan.meetsWho,
        'days': [
          for (final day in plan.days)
            [for (final s in day.sessions) '${s.activity.id}:${s.minutes}:${s.calories}'],
        ],
        'notes': plan.notes,
      };
    case 'burned':
      final activity = findActivity(input['activity'] as String);
      return activity == null
          ? null
          : {
              'id': activity.id,
              'kcal': burnedCalories(activity,
                  weightKg: (input['weight_kg'] as num).toDouble(),
                  minutes: input['minutes'] as int),
            };
    case 'lookup':
      return lookupNutrition(input['query'] as String,
              amount: (input['amount'] as num?)?.toDouble())
          ?.toJson();
  }
  throw ArgumentError('Modul tidak dikenal: $module');
}

const _rina = {
  'weight_kg': 62,
  'height_cm': 158,
  'age': 28,
  'gender': 'female',
  'activity_level': 'lightly_active',
  'goal_type': 'weight_loss',
  'target_weight_kg': 55,
  'target_weeks': 20,
};

final List<(String, String, Map<String, dynamic>)> _cases = [
  ('random seed 0', 'random', {'seed': 0}),
  ('random seed 42', 'random', {'seed': 42}),
  ('random seed besar', 'random', {'seed': 3000000000}),
  ('kebutuhan Rina', 'needs', _rina),
  ('kebutuhan pria dibatasi minimum', 'needs', {
    'weight_kg': 55, 'height_cm': 160, 'age': 65, 'gender': 'male',
    'activity_level': 'sedentary', 'goal_type': 'weight_loss',
    'target_weight_kg': 50, 'target_weeks': 4,
  }),
  ('kebutuhan naik berat', 'needs', {
    'weight_kg': 50, 'height_cm': 170, 'age': 22, 'gender': 'male',
    'activity_level': 'moderately_active', 'goal_type': 'weight_gain',
    'target_weight_kg': 55, 'target_weeks': 20,
  }),
  ('kebutuhan jaga berat', 'needs', {
    'weight_kg': 60.5, 'height_cm': 165.5, 'age': 30, 'gender': 'female',
    'activity_level': 'extra_active', 'goal_type': 'maintain',
  }),
  ('meal plan Rina 7 hari tanpa seafood & kacang', 'meal_plan', {
    'target': 1411, 'protein': 106, 'minimum': 1200, 'days': 7, 'seed': 1,
    'filter': {'allergens': ['seafood', 'kacang'], 'blocked': ['udang']},
  }),
  ('meal plan 1600 tanpa seafood', 'meal_plan', {
    'target': 1600, 'protein': 120, 'minimum': 1200, 'days': 1, 'seed': 7,
    'filter': {'allergens': ['seafood']},
  }),
  ('meal plan vegan 1200', 'meal_plan', {
    'target': 1200, 'protein': 90, 'minimum': 1200, 'days': 7, 'seed': 3,
    'filter': {'vegan': true, 'vegetarian': true},
  }),
  ('meal plan tinggi protein + budget', 'meal_plan', {
    'target': 2200, 'protein': 165, 'minimum': 1500, 'days': 7, 'seed': 11,
    'filter': {'high_protein': true, 'daily_budget_rp': 50000},
  }),
  ('meal plan diabetes hipertensi kolesterol', 'meal_plan', {
    'target': 1800, 'protein': 135, 'minimum': 1200, 'days': 3, 'seed': 5,
    'filter': {'low_sugar': true, 'low_salt': true, 'avoid_spicy': true, 'fried_penalty': 0.25},
  }),
  ('menu sarapan', 'menu', {'remaining_calories': 450, 'remaining_protein': 30, 'hour': 7}),
  ('menu siang sudah makan nasi & tempe', 'menu', {
    'remaining_calories': 650, 'remaining_protein': 40, 'hour': 12,
    'eaten': ['nasi_putih', 'Tempe goreng'],
  }),
  ('menu camilan sore', 'menu', {'remaining_calories': 200, 'remaining_protein': 10, 'hour': 16}),
  ('menu malam sisa kecil', 'menu', {'remaining_calories': 150, 'remaining_protein': 10, 'hour': 19}),
  ('menu target tercapai', 'menu', {'remaining_calories': -50, 'remaining_protein': 0, 'hour': 20}),
  ('menu malam alergi', 'menu', {
    'remaining_calories': 600, 'remaining_protein': 50, 'hour': 19,
    'filter': {'allergens': ['seafood', 'kedelai']},
  }),
  ('olahraga dasar', 'exercise_plan', {
    'weight_kg': 65, 'activity_level': 'sedentary', 'goal_type': 'weight_loss',
  }),
  ('olahraga waktu terbatas', 'exercise_plan', {
    'weight_kg': 65, 'activity_level': 'sedentary', 'goal_type': 'maintain', 'minutes_per_day': 25,
  }),
  ('olahraga dengan alat + progresi + kondisi', 'exercise_plan', {
    'weight_kg': 80.5, 'activity_level': 'moderately_active', 'goal_type': 'weight_gain',
    'minutes_per_day': 45, 'equipment': ['sepeda', 'dumbbell', 'tali'],
    'consistent_weeks': 3, 'health_conditions': ['Hipertensi'],
  }),
  ('olahraga 10 menit', 'exercise_plan', {
    'weight_kg': 55, 'activity_level': 'very_active', 'goal_type': 'maintain', 'minutes_per_day': 10,
  }),
  ('terbakar jalan cepat', 'burned', {'activity': 'jalan cepat', 'weight_kg': 60, 'minutes': 30}),
  ('terbakar lari', 'burned', {'activity': 'lari pagi', 'weight_kg': 72.5, 'minutes': 45}),
  ('terbakar tidak dikenal', 'burned', {'activity': 'main catur', 'weight_kg': 60, 'minutes': 30}),
  ('gizi nasi putih', 'lookup', {'query': 'nasi putih'}),
  ('gizi tempe goreng 80 g', 'lookup', {'query': 'tempe goreng 2 potong', 'amount': 80}),
  ('gizi alias nasi', 'lookup', {'query': 'Nasi'}),
  ('gizi es teh manis', 'lookup', {'query': 'es teh manis', 'amount': 500}),
  ('gizi pizza keju', 'lookup', {'query': 'pizza keju'}),
  ('gizi tidak ada', 'lookup', {'query': 'zzz makanan fiktif'}),
];

String _fixtureJson() {
  final cases = [
    for (final (name, module, input) in _cases)
      {'name': name, 'module': module, 'input': input, 'expected': _run(module, input)},
  ];
  return '${const JsonEncoder.withIndent(' ').convert({
    'catatan': 'DIBUAT OTOMATIS oleh test/features/ai_coach/engine/engine_fixture_test.dart. '
        'Keluaran mesin Dart yang harus sama persis di versi TypeScript.',
    'cases': cases,
  })}\n';
}

void main() {
  test('fixture mesin hitung sesuai keluaran Dart', () {
    final generated = _fixtureJson();
    final file = File(_fixturePath);
    if (Platform.environment['UPDATE_COACH_FIXTURES'] == '1') {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(generated);
    }
    expect(file.existsSync(), isTrue, reason: 'Jalankan dengan UPDATE_COACH_FIXTURES=1');
    expect(file.readAsStringSync().replaceAll('\r\n', '\n'), generated,
        reason: 'Mesin Dart berubah: perbarui fixture dengan UPDATE_COACH_FIXTURES=1, '
            'lalu pastikan tes Deno juga lulus.');
  });

  test('katalog JSON server sama dengan data Dart', () {
    expect(File(coachCatalogPath).readAsStringSync().replaceAll('\r\n', '\n'), coachCatalogJson(),
        reason: 'Jalankan: dart run tool/export_coach_catalog.dart');
  });

  test('meal plan dengan seed sama selalu identik', () {
    final a = _run('meal_plan', _cases[7].$3);
    final b = _run('meal_plan', _cases[7].$3);
    expect(jsonEncode(a), jsonEncode(b));
  });
}
