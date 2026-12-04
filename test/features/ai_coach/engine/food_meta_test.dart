import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/engine/coach_food.dart';
import 'package:purefit/features/food_database/data/food_meta.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';

void main() {
  test('setiap makanan bawaan punya metadata', () {
    final missing = [
      for (final item in indonesianFoods)
        if (!foodMeta.containsKey(item.id)) item.id,
    ];
    expect(missing, isEmpty);
  });

  test('metadata tidak menunjuk makanan yang tidak ada', () {
    final ids = {for (final item in indonesianFoods) item.id};
    expect(foodMeta.keys.where((id) => !ids.contains(id)), isEmpty);
  });

  test('katalog coach punya pilihan untuk setiap waktu makan', () {
    final catalog = defaultCoachCatalog();
    for (final time in MealTime.values) {
      expect(catalog.where((f) => f.fits(time)), isNotEmpty, reason: time.key);
    }
  });

  test('makanan bertanda vegan juga vegetarian', () {
    for (final entry in foodMeta.entries) {
      if (entry.value.tags.contains(FoodTag.vegan)) {
        expect(entry.value.tags, contains(FoodTag.vegetarian), reason: entry.key);
      }
    }
  });
}
