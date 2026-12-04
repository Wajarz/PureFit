import 'package:purefit/features/ai_coach/engine/coach_food.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';

/// Satu komponen menu: makanan + kelipatan porsi standarnya.
class MealComponent {
  final CoachFood food;

  /// 1.0 = satu porsi standar (lihat `FoodItem.servingDescription`).
  final double portion;

  const MealComponent(this.food, this.portion);

  double get grams => food.item.servingSize * portion;
  NutritionValues get nutrition => food.item.nutritionFor(grams);
  int get priceRp => (food.meta.priceRp * portion).round();

  /// Contoh: "Nasi putih 1,5 porsi (225 g)".
  String get label =>
      '${food.name} ${formatPortion(portion)} porsi (${grams.round()} ${food.item.unit})';
}

/// 1.5 -> "1,5"; 0.75 -> "0,75"; 2.0 -> "2".
String formatPortion(double value) =>
    value.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '').replaceAll('.', ',');

/// Satu kali makan (misalnya nasi + lauk + sayur) dengan total gizinya.
class MealOption {
  final MealTime mealTime;
  final List<MealComponent> components;

  const MealOption(this.mealTime, this.components);

  /// Item utama untuk aturan variasi: lauk, hidangan lengkap, atau camilan.
  CoachFood get main => components
      .firstWhere(
        (c) => c.food.meta.role != FoodRole.pokok && c.food.meta.role != FoodRole.sayur,
        orElse: () => components.first,
      )
      .food;

  NutritionValues get nutrition =>
      components.fold(NutritionValues.zero, (sum, c) => sum + c.nutrition);
  int get calories => nutrition.calories.round();
  double get protein => nutrition.protein;
  int get priceRp => components.fold(0, (sum, c) => sum + c.priceRp);
  Set<String> get foodIds => {for (final c in components) c.food.id};

  String get title => components.map((c) => c.food.name).join(' + ');

  /// Kunci unik (id + porsi), dipakai sebagai pemutus urutan yang stabil.
  String get key => components.map((c) => '${c.food.id}*${c.portion}').join('+');
}

/// Membangun kandidat menu dari katalog untuk satu waktu makan.
class MealBuilder {
  static const pokokPortions = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
  static const laukPortions = [1.0, 1.5, 2.0];
  static const lengkapPortions = [0.75, 1.0, 1.25, 1.5];
  static const camilanPortions = [1.0, 1.5, 2.0];

  final List<CoachFood> foods;

  MealBuilder(List<CoachFood> catalog, DietFilter filter)
      : foods = catalog.where(filter.allows).toList(growable: false);

  Iterable<CoachFood> _role(MealTime time, FoodRole role) =>
      foods.where((f) => f.meta.role == role && f.fits(time));

  /// Semua kandidat menu untuk [time] dengan porsi yang paling mendekati
  /// [targetCalories]. Jumlahnya dibatasi agar tetap cepat di HP.
  List<MealOption> candidates(MealTime time, double targetCalories) {
    final result = <MealOption>[];

    if (time == MealTime.camilan) {
      for (final food in foods.where((f) => f.fits(time))) {
        final portions = _isWholeFood(food) ? camilanPortions : const [1.0];
        result.add(MealOption(time, [MealComponent(food, _closest(food, portions, targetCalories))]));
      }
      return result;
    }

    // Hidangan lengkap (nasi goreng, gado-gado, ...).
    for (final food in _role(time, FoodRole.lengkap)) {
      result.add(MealOption(time, [MealComponent(food, _closest(food, lengkapPortions, targetCalories))]));
    }

    // Pokok + lauk (+ sayur untuk makan siang/malam).
    final pokok = _role(time, FoodRole.pokok).toList();
    final lauk = _role(time, FoodRole.lauk).toList();
    final sayur = time == MealTime.sarapan
        ? const <CoachFood?>[null]
        : _role(time, FoodRole.sayur).toList();
    if (sayur.isEmpty) return result;

    for (final l in lauk) {
      for (final lp in laukPortions) {
        final laukKcal = l.perServing.calories * lp;
        for (final s in sayur) {
          final sayurKcal = s?.perServing.calories ?? 0;
          final remaining = targetCalories - laukKcal - sayurKcal;
          for (final p in pokok) {
            final pp = _closestPortion(p.perServing.calories, pokokPortions, remaining);
            result.add(MealOption(time, [
              MealComponent(p, pp),
              MealComponent(l, lp),
              if (s != null) MealComponent(s, 1.0),
            ]));
          }
        }
      }
    }
    return result;
  }

  /// Pilihan porsi yang wajar untuk sebuah makanan menurut perannya.
  static List<double> portionsFor(CoachFood food) => switch (food.meta.role) {
        FoodRole.pokok => pokokPortions,
        FoodRole.lauk => laukPortions,
        FoodRole.lengkap => lengkapPortions,
        FoodRole.camilan => _isWholeFood(food) ? camilanPortions : const [1.0],
        FoodRole.sayur => const [1.0, 1.5],
      };

  /// Buah, susu, ubi, edamame boleh 1-2 porsi; jajanan manis/gorengan cukup 1.
  static bool _isWholeFood(CoachFood food) =>
      !food.meta.tags.contains(FoodTag.manis) && !food.meta.tags.contains(FoodTag.gorengan);

  static double _closest(CoachFood food, List<double> portions, double target) =>
      _closestPortion(food.perServing.calories, portions, target);

  static double _closestPortion(double kcalPerPortion, List<double> portions, double target) {
    var best = portions.first;
    var bestDiff = double.infinity;
    for (final portion in portions) {
      final diff = (kcalPerPortion * portion - target).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        best = portion;
      }
    }
    return best;
  }
}
