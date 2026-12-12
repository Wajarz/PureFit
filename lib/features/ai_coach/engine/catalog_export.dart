import 'dart:convert';

import 'package:purefit/features/food_database/data/food_meta.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';

/// Lokasi katalog makanan untuk mesin hitung di server (Edge Function).
const coachCatalogPath = 'supabase/functions/_shared/engine/food_catalog.json';

/// Katalog makanan + metadata dalam JSON, sumber data versi TypeScript.
/// Dibuat oleh `dart run tool/export_coach_catalog.dart`; tes memastikan file
/// di repo selalu sama dengan data Dart.
String coachCatalogJson() {
  final foods = [
    for (final item in indonesianFoods)
      {
        'id': item.id,
        'name': item.name,
        'category': item.category,
        'aliases': item.aliases,
        'serving_label': item.servingLabel,
        'serving_size': item.servingSize,
        'unit': item.unit,
        'calories_per_100': item.caloriesPer100,
        'protein_per_100': item.proteinPer100,
        'carbs_per_100': item.carbsPer100,
        'fat_per_100': item.fatPer100,
        'meta': switch (foodMeta[item.id]) {
          final meta? => {
              'role': meta.role.name,
              'meal_times': [for (final t in meta.mealTimes) t.key],
              'tags': meta.tags.toList(),
              'allergens': meta.allergens.toList(),
              'price_rp': meta.priceRp,
            },
          null => null,
        },
      },
  ];
  final json = const JsonEncoder.withIndent(' ').convert({
    'catatan': 'DIBUAT OTOMATIS oleh tool/export_coach_catalog.dart dari '
        'indonesian_food_data.dart + food_meta.dart. Jangan edit manual.',
    'foods': foods,
  });
  return '$json\n';
}
