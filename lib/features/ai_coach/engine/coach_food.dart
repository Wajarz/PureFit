import 'package:purefit/features/food_database/data/food_meta.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/profile/domain/user_profile.dart';

export 'package:purefit/features/food_database/data/food_meta.dart'
    show Allergen, FoodRole, FoodTag, MealTime;

/// Makanan dari database beserta metadata untuk mesin hitung.
class CoachFood {
  final FoodItem item;
  final FoodMeta meta;

  const CoachFood(this.item, this.meta);

  String get id => item.id;
  String get name => item.name;
  NutritionValues get perServing => item.perServing;
  bool fits(MealTime time) => meta.mealTimes.contains(time);
}

/// Katalog makanan yang bisa disarankan (punya metadata & waktu makan).
List<CoachFood> defaultCoachCatalog() => [
      for (final item in indonesianFoods)
        if (foodMeta[item.id] case final meta? when meta.suggestible) CoachFood(item, meta),
    ];

/// Filter diet dari profil: alergi, preferensi, kondisi kesehatan, budget.
/// Alergen bersifat MUTLAK (makanan disaring), preferensi lain juga disaring,
/// sedangkan kondisi kesehatan memberi penalti agar jarang dipilih.
class DietFilter {
  final Set<String> allergens;

  /// Kata yang tidak boleh muncul di nama/alias (alergi bebas, mis. "udang").
  final Set<String> blockedWords;
  final bool vegetarian;
  final bool vegan;
  final bool halal;
  final bool lowSugar;
  final bool lowSalt;
  final bool avoidSpicy;
  final bool highProtein;
  final bool budgetConscious;

  /// Penalti tambahan untuk gorengan (mis. kolesterol tinggi).
  final double friedPenalty;

  /// Budget harian (Rp); null = tidak dibatasi.
  final int? dailyBudgetRp;

  const DietFilter({
    this.allergens = const {},
    this.blockedWords = const {},
    this.vegetarian = false,
    this.vegan = false,
    this.halal = true,
    this.lowSugar = false,
    this.lowSalt = false,
    this.avoidSpicy = false,
    this.highProtein = false,
    this.budgetConscious = false,
    this.friedPenalty = 0.05,
    this.dailyBudgetRp,
  });

  static const _allergyLabels = {
    'kacang': Allergen.kacang,
    'seafood': Allergen.seafood,
    'makanan laut': Allergen.seafood,
    'susu/laktosa': Allergen.susu,
    'susu': Allergen.susu,
    'laktosa': Allergen.susu,
    'telur': Allergen.telur,
    'gluten': Allergen.gluten,
    'gandum': Allergen.gluten,
    'kedelai': Allergen.kedelai,
  };

  /// Kata alergi bebas yang termasuk kelompok seafood.
  static const _seafoodWords = {'udang', 'ikan', 'cumi', 'kerang', 'kepiting', 'lobster'};

  factory DietFilter.fromProfile(UserProfile profile, {int? dailyBudgetRp}) {
    final allergens = <String>{};
    final blocked = <String>{};
    for (final raw in profile.allergies) {
      final value = raw.trim().toLowerCase();
      if (value.isEmpty) continue;
      final key = _allergyLabels[value];
      if (key != null) {
        allergens.add(key);
      } else {
        blocked.add(value);
        if (_seafoodWords.any(value.contains)) allergens.add(Allergen.seafood);
        if (value.contains('kacang')) allergens.add(Allergen.kacang);
      }
    }
    bool pref(String label) =>
        profile.dietPreferences.any((p) => p.toLowerCase() == label.toLowerCase());
    bool condition(String label) =>
        profile.healthConditions.any((c) => c.toLowerCase() == label.toLowerCase());

    return DietFilter(
      allergens: allergens,
      blockedWords: blocked,
      vegan: pref('Vegan'),
      vegetarian: pref('Vegetarian') || pref('Vegan'),
      lowSugar: pref('Rendah gula') || condition('Diabetes'),
      lowSalt: pref('Rendah garam') || condition('Hipertensi'),
      avoidSpicy: condition('Maag/GERD'),
      highProtein: pref('Tinggi protein'),
      budgetConscious: pref('Hemat budget') || dailyBudgetRp != null,
      friedPenalty: condition('Kolesterol tinggi') ? 0.25 : 0.05,
      dailyBudgetRp: dailyBudgetRp,
    );
  }

  /// Salinan dengan beberapa preferensi diubah (dipakai router di HP saat
  /// pesan menyebut "tinggi protein", "murah", atau budget).
  DietFilter copyWith({bool? highProtein, bool? budgetConscious, int? dailyBudgetRp}) => DietFilter(
        allergens: allergens,
        blockedWords: blockedWords,
        vegetarian: vegetarian,
        vegan: vegan,
        halal: halal,
        lowSugar: lowSugar,
        lowSalt: lowSalt,
        avoidSpicy: avoidSpicy,
        highProtein: highProtein ?? this.highProtein,
        budgetConscious: budgetConscious ?? this.budgetConscious,
        friedPenalty: friedPenalty,
        dailyBudgetRp: dailyBudgetRp ?? this.dailyBudgetRp,
      );

  /// True jika makanan aman untuk alergi pengguna. Dipakai juga sebagai
  /// pemeriksaan akhir (guardrail) hasil meal plan.
  bool allergenSafe(CoachFood food) {
    if (food.meta.allergens.any(allergens.contains)) return false;
    if (blockedWords.isEmpty) return true;
    final haystack = [food.name, ...food.item.aliases].join(' ').toLowerCase();
    return !blockedWords.any(haystack.contains);
  }

  bool allows(CoachFood food) {
    if (!allergenSafe(food)) return false;
    final tags = food.meta.tags;
    if (vegan && !tags.contains(FoodTag.vegan)) return false;
    if (vegetarian && !tags.contains(FoodTag.vegetarian)) return false;
    if (halal && !tags.contains(FoodTag.halal)) return false;
    if (lowSugar && tags.contains(FoodTag.manis)) return false;
    if (lowSalt && tags.contains(FoodTag.asin)) return false;
    if (avoidSpicy && tags.contains(FoodTag.pedas)) return false;
    return true;
  }

  /// Penalti lunak (makin kecil makin baik) untuk kualitas pilihan.
  double softPenalty(CoachFood food) {
    var penalty = 0.0;
    if (food.meta.tags.contains(FoodTag.gorengan)) penalty += friedPenalty;
    if (food.meta.tags.contains(FoodTag.manis)) penalty += 0.05;
    return penalty;
  }
}
