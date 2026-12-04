import 'dart:math';

import 'package:purefit/features/ai_coach/engine/coach_food.dart';
import 'package:purefit/features/ai_coach/engine/meal_builder.dart';

/// Waktu makan yang paling masuk akal untuk jam tertentu.
MealTime mealTimeFor(DateTime time) {
  final hour = time.hour;
  if (hour >= 4 && hour < 10) return MealTime.sarapan;
  if (hour >= 10 && hour < 15) return MealTime.makanSiang;
  if (hour >= 15 && hour < 18) return MealTime.camilan;
  if (hour >= 18 && hour < 22) return MealTime.makanMalam;
  return MealTime.camilan;
}

class MenuRecommendation {
  final MealTime mealTime;
  final int remainingCalories;
  final double remainingProtein;
  final List<MealOption> options;

  /// Pesan singkat jika tidak ada pilihan (misalnya kalori hari ini sudah cukup).
  final String? note;

  const MenuRecommendation({
    required this.mealTime,
    required this.remainingCalories,
    required this.remainingProtein,
    required this.options,
    this.note,
  });
}

/// Rekomendasi menu saat ini: 3-5 pilihan yang muat di sisa kalori,
/// diurutkan dari yang paling membantu mencapai target protein, dan tidak
/// mengulang makanan yang sudah dimakan hari ini.
class MenuRecommender {
  static const maxOptions = 5;
  static const _minUsefulKcal = 60;

  final List<CoachFood> catalog;

  MenuRecommender({List<CoachFood>? catalog}) : catalog = catalog ?? defaultCoachCatalog();

  MenuRecommendation recommend({
    required int remainingCalories,
    required double remainingProtein,
    required DateTime now,
    required DietFilter filter,
    Iterable<String> eatenToday = const [],
    MealTime? mealTime,
  }) {
    final time = mealTime ?? mealTimeFor(now);
    if (remainingCalories < _minUsefulKcal) {
      return MenuRecommendation(
        mealTime: time,
        remainingCalories: remainingCalories,
        remainingProtein: remainingProtein,
        options: const [],
        note: remainingCalories <= 0
            ? 'Target kalori hari ini sudah tercapai. Kalau masih lapar, pilih air putih, teh tawar, atau sayur rebus.'
            : 'Sisa kalori tinggal sedikit. Air putih, teh tawar, atau sayur rebus bisa jadi pilihan.',
      );
    }

    final eaten = eatenToday.map(_normalize).where((e) => e.isNotEmpty).toSet();
    bool wasEaten(CoachFood food) =>
        eaten.contains(_normalize(food.id)) ||
        eaten.contains(_normalize(food.name)) ||
        food.item.aliases.any((a) => eaten.contains(_normalize(a)));

    // Porsi diarahkan ke sekitar 85% sisa kalori, dan tidak boleh melebihi sisa.
    final builder = MealBuilder(catalog, filter);
    final aim = remainingCalories * 0.85;
    var options = builder
        .candidates(time, aim)
        .where((o) => o.calories > 0 && o.calories <= remainingCalories)
        .where((o) => !o.components.any((c) => wasEaten(c.food)))
        .toList();

    // Waktu makan utama tapi sisa kalori kecil: tawarkan camilan ringan.
    if (options.isEmpty && time != MealTime.camilan) {
      options = builder
          .candidates(MealTime.camilan, aim)
          .where((o) => o.calories <= remainingCalories)
          .where((o) => !o.components.any((c) => wasEaten(c.food)))
          .toList();
    }

    // Urutan: bantuan protein (dibulatkan per 2 g supaya selisih kecil tidak
    // menentukan), lalu penalti lunak, lalu kedekatan dengan sisa kalori.
    int proteinBucket(MealOption o) => (min(o.protein, max(remainingProtein, 0)) / 2).floor();
    double penalty(MealOption o) =>
        o.components.fold(0.0, (s, c) => s + filter.softPenalty(c.food));
    options.sort((a, b) {
      final byProtein = proteinBucket(b).compareTo(proteinBucket(a));
      if (byProtein != 0) return byProtein;
      final byPenalty = penalty(a).compareTo(penalty(b));
      if (byPenalty != 0) return byPenalty;
      final byFit = (aim - a.calories).abs().compareTo((aim - b.calories).abs());
      return byFit != 0 ? byFit : a.key.compareTo(b.key);
    });

    final picked = <MealOption>[];
    final mains = <String>{};
    for (final option in options) {
      if (mains.add(option.main.id)) picked.add(option);
      if (picked.length == maxOptions) break;
    }

    return MenuRecommendation(
      mealTime: picked.isEmpty ? time : picked.first.mealTime,
      remainingCalories: remainingCalories,
      remainingProtein: remainingProtein,
      options: picked,
      note: picked.isEmpty ? 'Belum ada menu yang cocok dengan filter dan sisa kalorimu.' : null,
    );
  }

  static String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}
