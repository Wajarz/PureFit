/// Model makanan di database PureFit.
///
/// Semua nilai gizi disimpan per 100 g (atau 100 ml untuk minuman) supaya
/// porsi bisa dihitung ulang dengan mudah. File ini sengaja tidak mengimpor
/// Flutter agar bisa dipakai juga oleh skrip `tool/generate_food_seed.dart`.
class FoodItem {
  final String id;
  final String name;
  final String category;

  /// Label porsi standar, misalnya "1 porsi" atau "1 butir".
  final String servingLabel;

  /// Berat/volume porsi standar dalam gram atau ml.
  final double servingSize;

  /// 'g' atau 'ml'.
  final String unit;

  final double caloriesPer100;
  final double proteinPer100;
  final double carbsPer100;
  final double fatPer100;

  /// Nama lain untuk pencarian (bahasa daerah, bahasa Inggris, dsb).
  final List<String> aliases;

  /// 'purefit' (data bawaan), 'custom' (buatan user), 'openfoodfacts'.
  final String source;
  final String? barcode;
  final String? brand;

  const FoodItem({
    required this.id,
    required this.name,
    required this.category,
    required this.servingLabel,
    required this.servingSize,
    required this.caloriesPer100,
    required this.proteinPer100,
    required this.carbsPer100,
    required this.fatPer100,
    this.unit = 'g',
    this.aliases = const [],
    this.source = 'purefit',
    this.barcode,
    this.brand,
  });

  /// Label porsi lengkap, misalnya "1 porsi (150 g)".
  String get servingDescription =>
      '$servingLabel (${_formatNumber(servingSize)} $unit)';

  NutritionValues get perServing => nutritionFor(servingSize);

  /// Nilai gizi untuk jumlah gram/ml tertentu.
  NutritionValues nutritionFor(double amount) {
    final factor = amount <= 0 ? 0.0 : amount / 100;
    return NutritionValues(
      calories: caloriesPer100 * factor,
      protein: proteinPer100 * factor,
      carbs: carbsPer100 * factor,
      fat: fatPer100 * factor,
    );
  }

  bool get isCustom => source == 'custom';

  factory FoodItem.fromJson(Map<String, dynamic> json) {
    double toDouble(Object? value, [double fallback = 0]) {
      if (value is num) return value.toDouble();
      if (value is String) return double.tryParse(value) ?? fallback;
      return fallback;
    }

    final aliases = json['aliases'];
    return FoodItem(
      id: (json['id'] ?? json['slug'] ?? '').toString(),
      name: (json['name'] ?? 'Makanan').toString(),
      category: (json['category'] ?? 'Lainnya').toString(),
      servingLabel: (json['serving_label'] ?? '1 porsi').toString(),
      servingSize: toDouble(json['serving_size'], 100),
      unit: (json['serving_unit'] ?? 'g').toString(),
      caloriesPer100: toDouble(json['calories_per_100']),
      proteinPer100: toDouble(json['protein_per_100']),
      carbsPer100: toDouble(json['carbs_per_100']),
      fatPer100: toDouble(json['fat_per_100']),
      aliases: aliases is List
          ? aliases.map((e) => e.toString()).toList()
          : const [],
      source: (json['source'] ?? 'purefit').toString(),
      barcode: json['barcode']?.toString(),
      brand: json['brand']?.toString(),
    );
  }

  /// Representasi untuk insert ke tabel `food_items` (tanpa id).
  Map<String, dynamic> toInsertJson() => {
        'name': name,
        'category': category,
        'aliases': aliases,
        'serving_label': servingLabel,
        'serving_size': servingSize,
        'serving_unit': unit,
        'calories_per_100': caloriesPer100,
        'protein_per_100': proteinPer100,
        'carbs_per_100': carbsPer100,
        'fat_per_100': fatPer100,
        'source': source,
        if (barcode != null) 'barcode': barcode,
        if (brand != null) 'brand': brand,
      };

  /// Representasi lengkap (dengan id) untuk disimpan lokal.
  Map<String, dynamic> toJson() => {...toInsertJson(), 'id': id};

  static String _formatNumber(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsFixed(1);
  }
}

/// Hasil hitung gizi untuk porsi tertentu.
class NutritionValues {
  final double calories;
  final double protein;
  final double carbs;
  final double fat;

  const NutritionValues({
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
  });

  static const zero =
      NutritionValues(calories: 0, protein: 0, carbs: 0, fat: 0);

  NutritionValues operator +(NutritionValues other) => NutritionValues(
        calories: calories + other.calories,
        protein: protein + other.protein,
        carbs: carbs + other.carbs,
        fat: fat + other.fat,
      );

  NutritionValues scale(double factor) => NutritionValues(
        calories: calories * factor,
        protein: protein * factor,
        carbs: carbs * factor,
        fat: fat * factor,
      );
}
