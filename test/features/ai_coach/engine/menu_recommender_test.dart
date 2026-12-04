import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/engine/coach_food.dart';
import 'package:purefit/features/ai_coach/engine/menu_recommender.dart';

void main() {
  final recommender = MenuRecommender();

  test('waktu makan dari jam', () {
    expect(mealTimeFor(DateTime(2026, 12, 4, 7)), MealTime.sarapan);
    expect(mealTimeFor(DateTime(2026, 12, 4, 12)), MealTime.makanSiang);
    expect(mealTimeFor(DateTime(2026, 12, 4, 16)), MealTime.camilan);
    expect(mealTimeFor(DateTime(2026, 12, 4, 19)), MealTime.makanMalam);
    expect(mealTimeFor(DateTime(2026, 12, 4, 23)), MealTime.camilan);
  });

  test('3-5 pilihan yang muat di sisa kalori, urut bantuan protein', () {
    for (final (hour, remaining) in [(7, 450), (12, 650), (16, 200), (19, 600)]) {
      final result = recommender.recommend(
        remainingCalories: remaining,
        remainingProtein: 40,
        now: DateTime(2026, 12, 4, hour),
        filter: const DietFilter(),
      );
      expect(result.options.length, inInclusiveRange(3, 5), reason: 'jam $hour');
      for (final option in result.options) {
        expect(option.calories, lessThanOrEqualTo(remaining), reason: option.title);
      }
      final help = result.options.map((o) => (o.protein.clamp(0, 40) / 2).floor()).toList();
      for (var i = 1; i < help.length; i++) {
        expect(help[i], lessThanOrEqualTo(help[i - 1]), reason: 'jam $hour: $help');
      }
      expect(result.options.map((o) => o.main.id).toSet(), hasLength(result.options.length));
    }
  });

  test('tidak mengulang makanan yang sudah dimakan hari ini', () {
    final first = recommender.recommend(
      remainingCalories: 650,
      remainingProtein: 40,
      now: DateTime(2026, 12, 4, 12),
      filter: const DietFilter(),
    );
    final eaten = first.options.map((o) => o.main.id).toList();
    final second = recommender.recommend(
      remainingCalories: 650,
      remainingProtein: 40,
      now: DateTime(2026, 12, 4, 12),
      filter: const DietFilter(),
      eatenToday: [...eaten, 'Nasi putih'],
    );
    for (final option in second.options) {
      expect(option.foodIds.intersection(eaten.toSet()), isEmpty, reason: option.title);
      expect(option.foodIds, isNot(contains('nasi_putih')), reason: option.title);
    }
    expect(second.options, isNotEmpty);
  });

  test('menghormati alergi', () {
    final result = recommender.recommend(
      remainingCalories: 700,
      remainingProtein: 50,
      now: DateTime(2026, 12, 4, 19),
      filter: const DietFilter(allergens: {Allergen.seafood, Allergen.kedelai}),
    );
    for (final component in result.options.expand((o) => o.components)) {
      expect(component.food.meta.allergens.intersection({Allergen.seafood, Allergen.kedelai}),
          isEmpty);
    }
  });

  test('sisa kalori habis: tanpa pilihan, dengan pesan yang tidak menghakimi', () {
    final result = recommender.recommend(
      remainingCalories: -120,
      remainingProtein: 0,
      now: DateTime(2026, 12, 4, 20),
      filter: const DietFilter(),
    );
    expect(result.options, isEmpty);
    expect(result.note, contains('tercapai'));
  });

  test('sisa kecil di jam makan utama menawarkan camilan ringan', () {
    final result = recommender.recommend(
      remainingCalories: 150,
      remainingProtein: 10,
      now: DateTime(2026, 12, 4, 19),
      filter: const DietFilter(),
    );
    expect(result.options, isNotEmpty);
    for (final option in result.options) {
      expect(option.calories, lessThanOrEqualTo(150));
    }
  });
}
