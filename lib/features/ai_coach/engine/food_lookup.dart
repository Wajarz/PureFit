import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';

/// Hasil pencarian gizi untuk sejumlah gram/ml makanan.
class FoodLookup {
  final FoodItem food;
  final double amount;
  final NutritionValues nutrition;

  const FoodLookup(this.food, this.amount, this.nutrition);

  Map<String, Object> toJson() => {
        'id': food.id,
        'nama': food.name,
        'jumlah': '${amount.round()} ${food.unit}',
        'porsi_standar': food.servingDescription,
        'kalori_kkal': nutrition.calories.round(),
        'protein_g': _oneDecimal(nutrition.protein),
        'karbohidrat_g': _oneDecimal(nutrition.carbs),
        'lemak_g': _oneDecimal(nutrition.fat),
        'sumber': 'Database PureFit (TKPI)',
      };

  static double _oneDecimal(double value) => (value * 10).round() / 10;
}

/// Huruf kecil, hanya huruf/angka, spasi tunggal.
String normalizeFoodName(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

/// Cari makanan dari nama bebas ("nasi putih", "tempe goreng 2 potong").
/// Urutan prioritas: nama persis, alias persis, nama/alias terpanjang yang
/// terkandung di kueri, lalu nama yang mengandung kueri. Null jika tidak ada.
FoodItem? findFood(String query, {List<FoodItem>? foods}) {
  final q = normalizeFoodName(query);
  if (q.isEmpty) return null;
  final list = foods ?? indonesianFoods;
  FoodItem? best;
  var bestScore = 0;
  for (final food in list) {
    final name = normalizeFoodName(food.name);
    final aliases = food.aliases.map(normalizeFoodName).where((a) => a.isNotEmpty);
    var score = 0;
    if (name == q) {
      score = 1000;
    } else if (aliases.contains(q)) {
      score = 900;
    } else {
      for (final key in [name, ...aliases]) {
        if (_containsWord(q, key)) score = _max(score, 100 + key.length);
      }
      if (score == 0 && name.startsWith(q)) score = 60;
      if (score == 0 && _containsWord(name, q)) score = 50;
    }
    if (score > bestScore) {
      best = food;
      bestScore = score;
    }
  }
  return best;
}

/// Gizi untuk [amount] gram/ml; tanpa jumlah dipakai porsi standar.
FoodLookup? lookupNutrition(String query, {double? amount, List<FoodItem>? foods}) {
  final food = findFood(query, foods: foods);
  if (food == null) return null;
  final grams = (amount == null || amount <= 0) ? food.servingSize : amount;
  return FoodLookup(food, grams, food.nutritionFor(grams));
}

bool _containsWord(String text, String word) =>
    ' $text '.contains(' $word ');

int _max(int a, int b) => a > b ? a : b;
