import 'package:purefit/features/ai_coach/engine/exercise_advisor.dart';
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

  /// Filter dari pesan, dipakai lagi oleh tombol "Kasih pilihan lain".
  final bool highProtein;
  final bool cheap;

  const MenuCard({
    required this.mealTime,
    required this.calorieLimit,
    required this.options,
    this.highProtein = false,
    this.cheap = false,
  });
}

/// Saran olahraga dari ExerciseAdvisor: rencana hari ini atau seminggu.
class ExerciseCard extends CoachCard {
  final String title;
  final List<ExerciseSession> sessions;
  final WeeklyExercisePlan? weekly;
  final String? note;

  const ExerciseCard({required this.title, this.sessions = const [], this.weekly, this.note});

  int get minutes => sessions.fold(0, (s, x) => s + x.minutes);
  int get calories => sessions.fold(0, (s, x) => s + x.calories);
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
