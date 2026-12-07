import 'dart:math';

import 'package:purefit/features/ai_coach/engine/meal_builder.dart';

/// Data untuk menjaga saran menu tetap bervariasi.
class MenuVariety {
  /// Id menu utama yang disarankan 3 hari terakhir (diberi penalti).
  final Set<String> recentMainIds;

  /// Nama makanan (huruf kecil) → berapa kali dimakan 7 hari terakhir.
  /// Yang dimakan lebih dari [frequentLimit] kali diberi penalti.
  final Map<String, int> weekCounts;

  const MenuVariety({this.recentMainIds = const {}, this.weekCounts = const {}});

  static const frequentLimit = 3;
}

/// Sumber protein utama satu pilihan menu, untuk aturan ragam kategori.
/// Null jika tidak jelas (tidak dibatasi).
String? proteinSource(MealOption option) {
  final text = option.components.map((c) => '${c.food.id} ${c.food.name}'.toLowerCase()).join(' ');
  const sources = {
    'ayam': r'ayam|bebek',
    'ikan': r'ikan|lele|tongkol|bandeng|nila|patin|kakap|tuna|salmon|gurame|pindang|kembung|teri',
    'seafood': r'udang|cumi|kerang|kepiting',
    'sapi': r'sapi|daging|rendang|empal|bakso|kambing|sate',
    'telur': r'telur',
    'tahu': r'tahu',
    'tempe': r'tempe',
    'kacang': r'kacang|edamame',
  };
  for (final entry in sources.entries) {
    if (RegExp(entry.value).hasMatch(text)) return entry.key;
  }
  return null;
}

/// Pilihan berbasis nabati (tahu/tempe/kacang).
bool isPlantBased(MealOption option) {
  final source = proteinSource(option);
  return source == 'tahu' || source == 'tempe' || source == 'kacang';
}

/// Penalti bobot.
const recentPenalty = 0.2;
const frequentPenalty = 0.3;

/// Bobot satu kandidat: makin tinggi peringkatnya makin besar, dikurangi
/// jika baru disarankan atau sering dimakan minggu ini.
double varietyWeight(MealOption option, int rank, int poolSize, MenuVariety variety) {
  var weight = (poolSize - rank).toDouble();
  if (variety.recentMainIds.contains(option.main.id)) weight *= recentPenalty;
  final frequent = option.components.any((c) {
    final name = c.food.name.toLowerCase();
    return (variety.weekCounts[name] ?? 0) > MenuVariety.frequentLimit;
  });
  if (frequent) weight *= frequentPenalty;
  return weight;
}

/// Pilih 3–5 menu acak berbobot dari [pool] (sudah terurut, menu utama unik):
///  - maksimal 2 dengan sumber protein yang sama,
///  - usahakan ada 1 pilihan nabati,
///  - hasil diurutkan kembali sesuai peringkat awal.
List<MealOption> pickVaried(
  List<MealOption> pool, {
  required Random random,
  MenuVariety variety = const MenuVariety(),
  int maxOptions = 5,
  int minOptions = 3,
  int maxSameSource = 2,
}) {
  if (pool.length <= minOptions) return [...pool];
  final upper = min(maxOptions, pool.length);
  final count = minOptions + random.nextInt(upper - minOptions + 1);

  final weights = {
    for (var i = 0; i < pool.length; i++) pool[i]: varietyWeight(pool[i], i, pool.length, variety),
  };
  final remaining = [...pool];
  final picked = <MealOption>[];
  final perSource = <String, int>{};

  while (picked.length < count && remaining.isNotEmpty) {
    final total = remaining.fold(0.0, (s, o) => s + weights[o]!);
    var roll = random.nextDouble() * total;
    var chosen = remaining.last;
    for (final option in remaining) {
      roll -= weights[option]!;
      if (roll <= 0) {
        chosen = option;
        break;
      }
    }
    remaining.remove(chosen);
    final source = proteinSource(chosen);
    if (source != null && (perSource[source] ?? 0) >= maxSameSource) continue;
    if (source != null) perSource[source] = (perSource[source] ?? 0) + 1;
    picked.add(chosen);
  }

  // Usahakan ada pilihan nabati: ganti pilihan terakhir dengan nabati terbaik.
  if (!picked.any(isPlantBased)) {
    final plant = pool.where((o) => isPlantBased(o) && !picked.contains(o)).toList();
    if (plant.isNotEmpty && picked.isNotEmpty) {
      plant.sort((a, b) => weights[b]!.compareTo(weights[a]!));
      if (picked.length >= count) picked.removeLast();
      picked.add(plant.first);
    }
  }

  final rankOf = {for (var i = 0; i < pool.length; i++) pool[i]: i};
  picked.sort((a, b) => rankOf[a]!.compareTo(rankOf[b]!));
  return picked;
}

/// Seed per permintaan: tanggal + waktu makan + jumlah permintaan, supaya
/// bertanya lagi memberi hasil berbeda tapi tetap bisa diuji.
int menuSeed(DateTime now, int mealTimeIndex, int requestCount) =>
    (now.year * 10000 + now.month * 100 + now.day) * 10 + mealTimeIndex + requestCount * 7919;
