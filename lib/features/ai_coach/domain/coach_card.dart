import 'package:purefit/features/ai_coach/engine/food_lookup.dart';
import 'package:purefit/features/ai_coach/engine/meal_builder.dart';
import 'package:purefit/features/ai_coach/engine/meal_plan_generator.dart';
import 'package:purefit/features/food_database/data/food_meta.dart';

/// Kartu yang menyertai jawaban router di HP (Tahap 4). Isinya hasil mesin
/// hitung, jadi angka di kartu sama persis dengan angka di teks jawaban.
sealed class CoachCard {
  const CoachCard();
}

/// Pilihan menu untuk waktu makan tertentu; tiap pilihan bisa disimpan.
class MenuCard extends CoachCard {
  final MealTime mealTime;
  final int calorieLimit;
  final List<MealOption> options;

  const MenuCard({required this.mealTime, required this.calorieLimit, required this.options});
}

/// Gizi satu atau beberapa makanan (dua jika pengguna membandingkan).
class NutritionCard extends CoachCard {
  final List<FoodLookup> items;

  const NutritionCard(this.items);
}

/// Meal plan 1–7 hari dari MealPlanGenerator.
class MealPlanCard extends CoachCard {
  final MealPlan plan;
  final int targetCalories;

  const MealPlanCard({required this.plan, required this.targetCalories});
}
