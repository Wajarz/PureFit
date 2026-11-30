import 'dart:math';

class MealIdea {
  final String name;
  final String description;
  final int calories;
  final int protein;
  final int carbs;
  final int fat;
  final String mealType;
  final List<String> ingredients;

  const MealIdea({
    required this.name,
    required this.description,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.mealType,
    required this.ingredients,
  });
}

/// Pilihan menu sederhana yang mudah ditemukan di Indonesia.
const List<MealIdea> indonesianMeals = [
  // Sarapan
  MealIdea(
    name: 'Bubur ayam',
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
    description: 'Tempe goreng dengan sedikit minyak, camilan protein nabati.',
    calories: 160,
    protein: 10,
    carbs: 8,
    fat: 10,
    mealType: 'camilan',
    ingredients: ['Tempe', 'Minyak', 'Garam'],
  ),
];

const mealPlanOrder = ['sarapan', 'makan_siang', 'makan_malam', 'camilan'];

/// Menu sehari: satu ide per waktu makan. [seed] sama = menu sama, jadi kartu di
/// Beranda selalu cocok dengan layar Rekomendasi Menu.
Map<String, MealIdea> mealPlanFor(int seed) {
  final random = Random(seed);
  final plan = <String, MealIdea>{};
  for (final type in mealPlanOrder) {
    final options = indonesianMeals.where((meal) => meal.mealType == type).toList();
    if (options.isNotEmpty) plan[type] = options[random.nextInt(options.length)];
  }
  return plan;
}

/// Seed menu hari itu (berganti tiap hari).
int mealSeedFor(DateTime date) => DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/ 86400000;
