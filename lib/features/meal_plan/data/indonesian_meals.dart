import 'dart:math';

import 'package:purefit/features/profile/domain/food_restrictions.dart';
import 'package:purefit/features/profile/domain/user_profile.dart';

class MealIdea {
  final String name;
  final String description;
  final int calories;
  final int protein;
  final int carbs;
  final int fat;
  final String mealType;
  final List<String> ingredients;

  /// Tag alergen dan bahan (lihat `allowedFor`). Konservatif: versi warung biasanya.
  final Set<String> contains;

  const MealIdea({
    required this.name,
    required this.description,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.mealType,
    required this.ingredients,
    required this.contains,
  });
}

/// Pilihan menu sederhana yang mudah ditemukan di Indonesia.
const List<MealIdea> indonesianMeals = [
  // Sarapan
  MealIdea(
    name: 'Bubur ayam',
    contains: {'daging', 'Telur', 'Kedelai', 'Gluten', 'Kacang'},
    description: 'Bubur beras dengan suwiran ayam, telur, dan seledri.',
    calories: 350,
    protein: 20,
    carbs: 45,
    fat: 10,
    mealType: 'sarapan',
    ingredients: ['Beras', 'Ayam', 'Telur', 'Seledri', 'Bawang goreng'],
  ),
  MealIdea(
    name: 'Oatmeal pisang',
    contains: {'Susu/laktosa', 'Gluten', 'madu'},
    description: 'Oatmeal hangat dengan pisang dan sedikit madu.',
    calories: 300,
    protein: 10,
    carbs: 50,
    fat: 7,
    mealType: 'sarapan',
    ingredients: ['Oat', 'Pisang', 'Susu rendah lemak', 'Madu'],
  ),
  MealIdea(
    name: 'Roti gandum + telur rebus',
    contains: {'Gluten', 'Telur', 'Susu/laktosa'},
    description: 'Roti gandum dengan telur rebus dan tomat.',
    calories: 320,
    protein: 18,
    carbs: 35,
    fat: 10,
    mealType: 'sarapan',
    ingredients: ['Roti gandum', 'Telur', 'Tomat', 'Selada'],
  ),
  MealIdea(
    name: 'Nasi uduk + telur',
    contains: {'Telur', 'Kacang', 'Seafood', 'ikan', 'daging'},
    description: 'Nasi uduk porsi kecil dengan telur dan timun.',
    calories: 400,
    protein: 15,
    carbs: 50,
    fat: 14,
    mealType: 'sarapan',
    ingredients: ['Beras', 'Santan', 'Telur', 'Timun', 'Bawang goreng'],
  ),

  // Makan siang
  MealIdea(
    name: 'Nasi merah + ayam panggang + sayur bening',
    contains: {'daging', 'Kedelai'},
    description: 'Karbohidrat kompleks, protein ayam, dan sayur segar.',
    calories: 500,
    protein: 35,
    carbs: 55,
    fat: 14,
    mealType: 'makan_siang',
    ingredients: ['Beras merah', 'Ayam', 'Bayam', 'Jagung', 'Bawang putih'],
  ),
  MealIdea(
    name: 'Nasi + ikan kembung + tumis kangkung',
    contains: {'ikan', 'Seafood'},
    description: 'Ikan lokal kaya omega-3 dengan tumis sayur.',
    calories: 480,
    protein: 32,
    carbs: 55,
    fat: 12,
    mealType: 'makan_siang',
    ingredients: ['Beras', 'Ikan kembung', 'Kangkung', 'Bawang merah', 'Cabai'],
  ),
  MealIdea(
    name: 'Gado-gado',
    contains: {'Kacang', 'Kedelai', 'Telur'},
    description: 'Sayur rebus, tahu, tempe, telur, dan saus kacang.',
    calories: 400,
    protein: 18,
    carbs: 40,
    fat: 18,
    mealType: 'makan_siang',
    ingredients: ['Sayur campur', 'Tahu', 'Tempe', 'Telur', 'Kacang tanah'],
  ),
  MealIdea(
    name: 'Nasi + tempe orek + sayur asem',
    contains: {'Kedelai', 'Gluten', 'Kacang'},
    description: 'Menu rumahan dengan protein nabati dan sayur.',
    calories: 450,
    protein: 20,
    carbs: 60,
    fat: 12,
    mealType: 'makan_siang',
    ingredients: ['Beras', 'Tempe', 'Kacang panjang', 'Jagung', 'Asam jawa'],
  ),

  // Makan malam
  MealIdea(
    name: 'Nasi + pepes ikan + sayur',
    contains: {'ikan', 'Seafood'},
    description: 'Pepes ikan kukus yang ringan dengan sayur.',
    calories: 430,
    protein: 30,
    carbs: 50,
    fat: 10,
    mealType: 'makan_malam',
    ingredients: ['Beras', 'Ikan nila', 'Daun kemangi', 'Kacang panjang', 'Tomat'],
  ),
  MealIdea(
    name: 'Sup ayam + nasi',
    contains: {'daging'},
    description: 'Sup ayam bening dengan wortel dan kentang.',
    calories: 400,
    protein: 28,
    carbs: 45,
    fat: 10,
    mealType: 'makan_malam',
    ingredients: ['Ayam', 'Wortel', 'Kentang', 'Beras', 'Daun bawang'],
  ),
  MealIdea(
    name: 'Nasi + tahu bacem + tumis bayam',
    contains: {'Kedelai', 'Gluten'},
    description: 'Protein nabati dengan sayur hijau.',
    calories: 420,
    protein: 22,
    carbs: 55,
    fat: 12,
    mealType: 'makan_malam',
    ingredients: ['Beras', 'Tahu', 'Bayam', 'Bawang putih', 'Kecap manis'],
  ),
  MealIdea(
    name: 'Salad ayam + kentang',
    contains: {'daging'},
    description: 'Ayam panggang, kentang, dan sayur dengan dressing ringan.',
    calories: 380,
    protein: 30,
    carbs: 30,
    fat: 14,
    mealType: 'makan_malam',
    ingredients: ['Ayam', 'Kentang', 'Selada', 'Tomat', 'Minyak zaitun'],
  ),

  // Camilan
  MealIdea(
    name: 'Pisang + yogurt',
    contains: {'Susu/laktosa'},
    description: 'Camilan manis alami dengan protein dari yogurt.',
    calories: 200,
    protein: 8,
    carbs: 30,
    fat: 5,
    mealType: 'camilan',
    ingredients: ['Pisang', 'Yogurt plain'],
  ),
  MealIdea(
    name: 'Apel',
    contains: <String>{},
    description: 'Buah segar kaya serat untuk camilan.',
    calories: 95,
    protein: 0,
    carbs: 25,
    fat: 0,
    mealType: 'camilan',
    ingredients: ['Apel'],
  ),
  MealIdea(
    name: 'Kacang almond',
    contains: {'Kacang'},
    description: 'Segenggam kecil almond, cukup mengenyangkan.',
    calories: 150,
    protein: 5,
    carbs: 6,
    fat: 13,
    mealType: 'camilan',
    ingredients: ['Kacang almond'],
  ),
  MealIdea(
    name: 'Tempe goreng',
    contains: {'Kedelai'},
    description: 'Satu potong tempe goreng (±40 g), camilan protein nabati.',
    calories: 134,
    protein: 8,
    carbs: 5,
    fat: 9,
    mealType: 'camilan',
    ingredients: ['Tempe', 'Minyak', 'Garam'],
  ),
];

const mealPlanOrder = ['sarapan', 'makan_siang', 'makan_malam', 'camilan'];

const _mainPortions = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.25, 2.5];

class PlannedMeal {
  final MealIdea meal;
  final double portion;

  const PlannedMeal(this.meal, this.portion);

  int get calories => (meal.calories * portion).round();
  int get protein => (meal.protein * portion).round();
  int get carbs => (meal.carbs * portion).round();
  int get fat => (meal.fat * portion).round();
}

class MealPlan {
  final List<PlannedMeal> items;
  final List<String> missingTypes;

  /// Alergi dan preferensi menyisakan terlalu sedikit menu untuk satu hari yang cukup.
  final bool belowMinimum;

  const MealPlan({required this.items, required this.missingTypes, required this.belowMinimum});

  int get totalCalories => items.fold(0, (total, item) => total + item.calories);
}

/// Menu sehari yang cocok dengan target kalori dan bebas alergen. [seed] sama = menu sama.
/// Satu ide per waktu makan dipilih acak, lalu porsi menu utama (sama untuk semuanya) dan
/// camilan dipilih supaya total paling dekat dengan [targetKcal] tanpa turun di bawah
/// [minimumKcal].
MealPlan buildMealPlan({
  required int seed,
  required int targetKcal,
  required int minimumKcal,
  List<String> allergies = const [],
  List<String> dietPreferences = const [],
}) {
  final allowed = indonesianMeals
      .where((m) => allowedFor(m.contains, allergies: allergies, dietPreferences: dietPreferences))
      .toList();
  final random = Random(seed);
  final mains = <MealIdea>[];
  final missing = <String>[];
  for (final type in const ['sarapan', 'makan_siang', 'makan_malam']) {
    final options = allowed.where((m) => m.mealType == type).toList();
    if (options.isEmpty) {
      missing.add(type);
    } else {
      mains.add(options[random.nextInt(options.length)]);
    }
  }
  final snacks = allowed.where((m) => m.mealType == 'camilan').toList();
  if (snacks.isEmpty) missing.add('camilan');

  int mainsKcal(double p) => mains.fold(0, (t, m) => t + (m.calories * p).round());

  // Kandidat: (porsi, himpunan camilan). Urutan tetap supaya hasilnya deterministik.
  final candidates = <(double, int, int)>[]; // (porsi, mask, total)
  for (final p in _mainPortions) {
    for (var mask = 0; mask < (1 << snacks.length); mask++) {
      var total = mainsKcal(p);
      for (var i = 0; i < snacks.length; i++) {
        if (mask & (1 << i) != 0) total += snacks[i].calories;
      }
      candidates.add((p, mask, total));
    }
  }
  final reachable = candidates.where((c) => c.$3 >= minimumKcal).toList();
  final belowMinimum = reachable.isEmpty;
  final pool = belowMinimum ? candidates : reachable;

  int bits(int m) {
    var n = 0;
    for (; m != 0; m &= m - 1) {
      n++;
    }
    return n;
  }

  var best = pool.first;
  for (final c in pool.skip(1)) {
    final dc = (c.$3 - targetKcal).abs();
    final db = (best.$3 - targetKcal).abs();
    final better = dc != db
        ? dc < db
        : bits(c.$2) != bits(best.$2)
        ? bits(c.$2) < bits(best.$2)
        : (c.$1 - 1).abs() < (best.$1 - 1).abs();
    if (better) best = c;
  }

  final items = <PlannedMeal>[
    for (final m in mains) PlannedMeal(m, best.$1),
    for (var i = 0; i < snacks.length; i++)
      if (best.$2 & (1 << i) != 0) PlannedMeal(snacks[i], 1),
  ];
  return MealPlan(items: items, missingTypes: missing, belowMinimum: belowMinimum || items.isEmpty);
}

/// Menu hari ini untuk [profile]. Beranda dan layar Rekomendasi Menu sama-sama memakai ini.
MealPlan mealPlanFor(int seed, UserProfile profile) => buildMealPlan(
  seed: seed,
  targetKcal: profile.dailyCalorieTarget,
  minimumKcal: profile.minimumCalories,
  allergies: profile.allergies,
  dietPreferences: profile.dietPreferences,
);

String portionLabel(double p) => switch (p) {
  0.75 => '¾ porsi',
  1.0 => '1 porsi',
  1.25 => '1¼ porsi',
  1.5 => '1½ porsi',
  1.75 => '1¾ porsi',
  2.0 => '2 porsi',
  2.25 => '2¼ porsi',
  _ => '2½ porsi',
};

/// Seed menu hari itu (berganti tiap hari).
int mealSeedFor(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/ 86400000;
