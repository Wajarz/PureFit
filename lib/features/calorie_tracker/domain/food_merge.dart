// Gabung catatan makan yang sama persis jadi satu baris dengan jumlah porsi
// (tanpa Flutter, mudah diuji).
//
// Dua catatan digabung jika semuanya sama:
//   - hari yang sama dan waktu makan (mealType) yang sama,
//   - makanan yang sama: foodItemId sama, atau nama sama (abaikan huruf
//     besar dan spasi) dengan kalori dan makro per porsi sama,
//   - berat per porsi sama (amount dan unit).
// Berat berbeda tetap dicatat terpisah.

import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart'
    show FoodEntry;

/// Batas porsi per baris (sama dengan constraint food_logs.servings).
const maxServings = 20;

/// Batas kalori per baris (constraint food_logs.calories).
const maxEntryCalories = 10000;

String normalizeFoodName(String name) => name.toLowerCase().replaceAll(RegExp(r'\s+'), '');

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

bool _close(double a, double b) => (a - b).abs() <= 1.0;

/// Makanan dan porsinya sama (tanpa melihat tanggal dan waktu makan).
bool sameFood(FoodEntry a, FoodEntry b) {
  if (a.amount != b.amount || a.unit != b.unit) return false;
  final idA = a.foodItemId, idB = b.foodItemId;
  if (idA != null && idB != null) {
    if (idA != idB) return false;
    return normalizeFoodName(a.name) == normalizeFoodName(b.name);
  }
  return normalizeFoodName(a.name) == normalizeFoodName(b.name) &&
      _close(a.caloriesPerServing, b.caloriesPerServing) &&
      _close(a.proteinPerServing, b.proteinPerServing) &&
      _close(a.carbsPerServing, b.carbsPerServing) &&
      _close(a.fatPerServing, b.fatPerServing);
}

/// Catatan di [entries] yang cocok untuk digabung dengan [newEntry], atau null.
FoodEntry? findMergeTarget(FoodEntry newEntry, Iterable<FoodEntry> entries) {
  for (final entry in entries) {
    if (entry.id == newEntry.id) continue;
    if (!_sameDay(entry.time, newEntry.time)) continue;
    if (entry.mealType != newEntry.mealType) continue;
    if (!sameFood(entry, newEntry)) continue;
    if (entry.servings + newEntry.servings > maxServings) continue;
    if (entry.calories + newEntry.calories > maxEntryCalories) continue;
    return entry;
  }
  return null;
}

/// [target] setelah [added] digabung: porsi dan total dijumlahkan.
FoodEntry mergeInto(FoodEntry target, FoodEntry added) => target.copyWith(
      servings: target.servings + added.servings,
      calories: target.calories + added.calories,
      protein: target.protein + added.protein,
      carbs: target.carbs + added.carbs,
      fat: target.fat + added.fat,
    );

/// Pecah catatan ×N jadi N catatan ×1. Total dibagi rata; sisa pembulatan
/// masuk ke catatan pertama supaya jumlahnya tetap sama.
List<FoodEntry> splitEntry(FoodEntry entry, {required String Function(int index) idFor}) {
  final n = entry.servings;
  if (n <= 1) return [entry];
  int share(int total, int index) {
    final base = total ~/ n;
    return index == 0 ? total - base * (n - 1) : base;
  }

  return [
    for (var i = 0; i < n; i++)
      entry.copyWith(
        id: i == 0 ? entry.id : idFor(i),
        servings: 1,
        calories: share(entry.calories, i),
        protein: share(entry.protein, i),
        carbs: share(entry.carbs, i),
        fat: share(entry.fat, i),
      ),
  ];
}

/// Teks porsi: "150 g ×2", "×2", "150 g", atau kosong.
String servingText(FoodEntry entry) {
  final parts = <String>[
    if (entry.amount != null) '${_amount(entry.amount!)} ${entry.unit ?? 'g'}',
    if (entry.servings > 1) '×${entry.servings}',
  ];
  return parts.join(' ');
}

String _amount(double amount) =>
    amount == amount.roundToDouble() ? amount.round().toString() : amount.toStringAsFixed(1).replaceAll('.', ',');
