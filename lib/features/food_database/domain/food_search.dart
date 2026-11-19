import 'package:purefit/features/food_database/domain/food_item.dart';

/// Mesin pencarian lokal untuk database makanan.
///
/// Dibuat sederhana tapi toleran terhadap variasi penulisan yang umum di
/// Indonesia (mie/mi, coklat/cokelat, tanda hubung, dsb).
class FoodSearch {
  const FoodSearch._();

  static const _replacements = {
    'mie': 'mi',
    'coklat': 'cokelat',
    'sayuran': 'sayur',
    'telor': 'telur',
    'sambel': 'sambal',
    'krupuk': 'kerupuk',
    'baso': 'bakso',
  };

  /// Normalisasi teks: huruf kecil, tanpa tanda baca, ejaan diseragamkan.
  static String normalize(String input) {
    final cleaned = input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return cleaned;
    return cleaned
        .split(' ')
        .map((word) => _replacements[word] ?? word)
        .join(' ');
  }

  /// Skor relevansi 0–100. 0 berarti tidak cocok.
  static int score(FoodItem food, String query) {
    final q = normalize(query);
    if (q.isEmpty) return 0;

    final name = normalize(food.name);
    final aliases = food.aliases.map(normalize).toList();

    if (name == q) return 100;
    if (name.startsWith(q)) return 85;
    if (aliases.contains(q)) return 80;
    if (name.split(' ').any((word) => word.startsWith(q))) return 70;
    if (aliases.any((alias) => alias.startsWith(q))) return 62;
    if (name.contains(q)) return 58;
    if (aliases.any((alias) => alias.contains(q))) return 50;

    // Semua kata kunci muncul di nama/alias (urutan bebas).
    final haystack = [name, ...aliases].join(' ');
    final tokens = q.split(' ').where((t) => t.length > 1).toList();
    if (tokens.isNotEmpty && tokens.every(haystack.contains)) return 40;

    return 0;
  }

  /// Cari makanan dan urutkan berdasarkan relevansi.
  static List<FoodItem> search(
    Iterable<FoodItem> foods,
    String query, {
    int limit = 30,
    String? category,
  }) {
    final filtered = category == null
        ? foods
        : foods.where((food) => food.category == category);

    if (normalize(query).isEmpty) {
      return filtered.take(limit).toList();
    }

    final scored = <({FoodItem food, int score})>[];
    for (final food in filtered) {
      final value = score(food, query);
      if (value > 0) scored.add((food: food, score: value));
    }
    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.food.name.length.compareTo(b.food.name.length);
    });
    return scored.take(limit).map((entry) => entry.food).toList();
  }

  /// Gabungkan beberapa sumber hasil tanpa duplikat nama.
  static List<FoodItem> mergeUnique(List<List<FoodItem>> sources) {
    final seen = <String>{};
    final merged = <FoodItem>[];
    for (final list in sources) {
      for (final food in list) {
        final key = '${normalize(food.name)}|${food.brand ?? ''}';
        if (seen.add(key)) merged.add(food);
      }
    }
    return merged;
  }

  /// Cari makanan paling cocok untuk nama hasil deteksi AI.
  /// Mengembalikan null jika tidak ada yang cukup mirip.
  static FoodItem? bestMatch(Iterable<FoodItem> foods, String name) {
    final results = search(foods, name, limit: 1);
    if (results.isEmpty) return null;
    return score(results.first, name) >= 58 ? results.first : null;
  }
}
