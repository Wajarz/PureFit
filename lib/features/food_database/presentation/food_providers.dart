import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/supabase/supabase_provider.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/food_database/data/food_repository.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';

final foodRepositoryProvider = Provider<FoodRepository>((ref) {
  return FoodRepository(
    client: ref.watch(supabaseClientProvider),
    userId: ref.watch(currentUserIdProvider),
  );
});

/// Ikon untuk setiap kategori makanan.
IconData foodCategoryIcon(String category) {
  switch (category) {
    case FoodCategories.pokok:
      return Icons.rice_bowl_rounded;
    case FoodCategories.hewani:
      return Icons.set_meal_rounded;
    case FoodCategories.nabati:
      return Icons.spa_rounded;
    case FoodCategories.sayur:
      return Icons.eco_rounded;
    case FoodCategories.hidangan:
      return Icons.ramen_dining_rounded;
    case FoodCategories.jajanan:
      return Icons.bakery_dining_rounded;
    case FoodCategories.buah:
      return Icons.local_florist_rounded;
    case FoodCategories.minuman:
      return Icons.local_cafe_rounded;
    case FoodRepository.packagedCategory:
      return Icons.inventory_2_rounded;
    default:
      return Icons.restaurant_rounded;
  }
}

Color foodCategoryColor(String category) {
  switch (category) {
    case FoodCategories.pokok:
      return const Color(0xFFE0A12E);
    case FoodCategories.hewani:
      return const Color(0xFFE5566B);
    case FoodCategories.nabati:
      return const Color(0xFF8D9B3A);
    case FoodCategories.sayur:
      return const Color(0xFF2FAE66);
    case FoodCategories.hidangan:
      return const Color(0xFFF07B3F);
    case FoodCategories.jajanan:
      return const Color(0xFFB07A4F);
    case FoodCategories.buah:
      return const Color(0xFFE2457A);
    case FoodCategories.minuman:
      return const Color(0xFF3A9BDC);
    case FoodRepository.packagedCategory:
      return const Color(0xFF7C6CF2);
    default:
      return const Color(0xFF6B7C75);
  }
}

String foodSourceLabel(FoodItem food) {
  switch (food.source) {
    case 'custom':
      return 'Buatanmu';
    case 'openfoodfacts':
      return 'Open Food Facts';
    default:
      return 'Data PureFit (TKPI)';
  }
}

/// Konversi catatan makan lama menjadi FoodItem agar bisa dicatat ulang.
FoodItem foodItemFromEntry({
  required String name,
  required int calories,
  required int protein,
  required int carbs,
  required int fat,
  double? amount,
  String? unit,
}) {
  final grams = (amount != null && amount > 0) ? amount : 100.0;
  double per100(int value) => value * 100 / grams;
  return FoodItem(
    id: 'recent_$name',
    name: name,
    category: FoodCategories.lainnya,
    servingLabel: amount != null ? 'Porsi terakhir' : '1 porsi',
    servingSize: grams,
    unit: unit ?? 'g',
    caloriesPer100: per100(calories),
    proteinPer100: per100(protein),
    carbsPer100: per100(carbs),
    fatPer100: per100(fat),
    source: 'recent',
  );
}
