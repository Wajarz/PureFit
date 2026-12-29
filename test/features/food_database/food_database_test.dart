import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/food_database/data/food_repository.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_database/domain/food_search.dart';

void main() {
  _typoTests();
  group('Data makanan bawaan', () {
    test('id unik dan nilai gizi dalam batas database', () {
      final ids = <String>{};
      for (final food in indonesianFoods) {
        expect(ids.add(food.id), isTrue, reason: 'id duplikat: ${food.id}');
        expect(FoodCategories.all, contains(food.category), reason: food.name);
        expect(food.caloriesPer100, inInclusiveRange(0, 1000), reason: food.name);
        expect(food.proteinPer100, inInclusiveRange(0, 100), reason: food.name);
        expect(food.carbsPer100, inInclusiveRange(0, 100), reason: food.name);
        expect(food.fatPer100, inInclusiveRange(0, 100), reason: food.name);
        expect(food.servingSize, greaterThan(0), reason: food.name);
        expect(['g', 'ml'], contains(food.unit), reason: food.name);
      }
      expect(indonesianFoods.length, greaterThanOrEqualTo(150));
    });

    test('kalori konsisten dengan makronutrien (±35%)', () {
      for (final food in indonesianFoods.where((f) => f.caloriesPer100 >= 60)) {
        final fromMacros =
            food.proteinPer100 * 4 + food.carbsPer100 * 4 + food.fatPer100 * 9;
        final ratio = fromMacros / food.caloriesPer100;
        expect(ratio, inInclusiveRange(0.65, 1.35),
            reason: '${food.name}: ${food.caloriesPer100} kkal vs makro ${fromMacros.round()}');
      }
    });

    test('semua makanan populer tersedia', () {
      expect(FoodRepository().popular().length, FoodRepository.popularIds.length);
    });
  });

  group('FoodItem', () {
    const nasi = FoodItem(
      id: 'nasi',
      name: 'Nasi putih',
      category: FoodCategories.pokok,
      servingLabel: '1 porsi',
      servingSize: 150,
      caloriesPer100: 180,
      proteinPer100: 3,
      carbsPer100: 39.8,
      fatPer100: 0.3,
    );

    test('menghitung gizi per porsi dan per gram', () {
      expect(nasi.perServing.calories, closeTo(270, 0.01));
      expect(nasi.nutritionFor(50).carbs, closeTo(19.9, 0.01));
      expect(nasi.nutritionFor(0).calories, 0);
      expect(nasi.servingDescription, '1 porsi (150 g)');
    });

    test('fromJson membaca baris Supabase', () {
      final food = FoodItem.fromJson({
        'id': '3f1c...',
        'name': 'Pecel lele',
        'category': 'Lauk Hewani',
        'serving_label': '1 ekor',
        'serving_size': '100',
        'serving_unit': 'g',
        'calories_per_100': 240,
        'protein_per_100': '18.0',
        'carbs_per_100': 6,
        'fat_per_100': 16,
        'aliases': ['lele'],
        'source': 'custom',
      });
      expect(food.servingSize, 100);
      expect(food.proteinPer100, 18);
      expect(food.isCustom, isTrue);
      expect(food.aliases, ['lele']);
    });
  });

  group('FoodSearch', () {
    test('normalisasi ejaan umum', () {
      expect(FoodSearch.normalize('  Mie-Ayam!! '), 'mi ayam');
      expect(FoodSearch.normalize('Coklat'), 'cokelat');
    });

    test('alias dan singkatan ditemukan', () {
      expect(FoodSearch.search(indonesianFoods, 'nasgor').first.id, 'nasi_goreng');
      expect(FoodSearch.search(indonesianFoods, 'mie ayam').first.id, 'mie_ayam');
      expect(FoodSearch.search(indonesianFoods, 'indomie').map((f) => f.id),
          contains('mie_instan_goreng'));
    });

    test('kecocokan nama persis berada di urutan pertama', () {
      final results = FoodSearch.search(indonesianFoods, 'tempe goreng');
      expect(results.first.id, 'tempe_goreng');
    });

    test('filter kategori dan query kosong', () {
      final buah = FoodSearch.search(indonesianFoods, '', category: FoodCategories.buah);
      expect(buah, isNotEmpty);
      expect(buah.every((f) => f.category == FoodCategories.buah), isTrue);
    });

    test('tidak ada hasil untuk teks acak', () {
      expect(FoodSearch.search(indonesianFoods, 'qwzx'), isEmpty);
    });

    test('bestMatch untuk hasil deteksi AI', () {
      expect(FoodSearch.bestMatch(indonesianFoods, 'Nasi Putih')?.id, 'nasi_putih');
      expect(FoodSearch.bestMatch(indonesianFoods, 'Sambal')?.id, 'sambal');
      expect(FoodSearch.bestMatch(indonesianFoods, 'Croissant almond'), isNull);
    });

    test('mergeUnique membuang duplikat nama', () {
      final merged = FoodSearch.mergeUnique([
        indonesianFoods.take(3).toList(),
        indonesianFoods.take(5).toList(),
      ]);
      expect(merged.length, 5);
    });
  });

  group('Open Food Facts', () {
    test('parse produk dengan kalori per 100 g', () {
      final foods = FoodRepository.parseOpenFoodFacts({
        'products': [
          {
            'code': '8991002101234',
            'product_name': 'Biskuit Kelapa',
            'brands': 'Merek A, Merek B',
            'serving_quantity': 30,
            'nutriments': {
              'energy-kcal_100g': 480,
              'proteins_100g': 6.5,
              'carbohydrates_100g': '68,2',
              'fat_100g': 20,
            },
          },
          {
            'code': '1',
            'product_name': 'Tanpa energi kcal',
            'nutriments': {
              'energy_100g': 418.4,
              'proteins_100g': 0,
              'carbohydrates_100g': 25,
              'fat_100g': 0,
            },
          },
          {'code': '2', 'product_name': '', 'nutriments': {}},
          {'code': '3', 'product_name': 'Data aneh', 'nutriments': {'energy-kcal_100g': 9999}},
        ],
      });
      expect(foods.length, 2);
      expect(foods.first.brand, 'Merek A');
      expect(foods.first.servingSize, 30);
      expect(foods.first.carbsPer100, closeTo(68.2, 0.01));
      expect(foods.first.source, 'openfoodfacts');
      expect(foods[1].caloriesPer100, closeTo(100, 0.1));
      expect(foods[1].servingSize, 100);
    });

    test('nama: id, lalu en, lalu bahasa utama; tanpa sajian "1 takaran"', () {
      Map<String, Object> p(String code, Map<String, Object> names) => {
            'code': code,
            ...names,
            'nutriments': {
              'energy-kcal_100g': 100,
              'proteins_100g': 0,
              'carbohydrates_100g': 25,
              'fat_100g': 0,
            },
          };
      final foods = FoodRepository.parseOpenFoodFacts({
        'products': [
          p('1', {'product_name_id': '', 'product_name_en': 'Beef flavour noodles', 'product_name': 'Nouilles'}),
          p('2', {'product_name_id': 'Mi goreng rasa ayam', 'product_name_en': 'Chicken noodles', 'product_name': 'Nouilles'}),
        ],
      });
      expect(foods[0].name, 'Beef flavour noodles');
      expect(foods[1].name, 'Mi goreng rasa ayam');
      expect(foods[0].servingDescription, '1 takaran (100 g)');
    });

    test('produk dengan data tidak lengkap atau janggal dilewati', () {
      Map<String, Object> p(String name, num kcal, [Map<String, Object>? macros]) => {
            'code': name,
            'product_name': name,
            'nutriments': {'energy-kcal_100g': kcal, ...?macros},
          };
      Map<String, Object> m(Object pr, Object c, Object f) =>
          {'proteins_100g': pr, 'carbohydrates_100g': c, 'fat_100g': f};
      final foods = FoodRepository.parseOpenFoodFacts({
        'products': [
          p('a tanpa makro', 36),
          p('b makro nol', 36, m(0, 0, 0)),
          p('c soda diet', 1, m(0, 0, 0)),
          p('d biskuit', 480, m(6.5, '68,2', 20)),
          p('e tidak cocok', 300, m(0, 10, 0)),
          p('f masih wajar', 100, m(0, 21, 0)),
        ],
      });
      expect(foods.map((f) => f.name), ['c soda diet', 'd biskuit', 'f masih wajar']);
    });

    test('respons tidak valid menghasilkan list kosong', () {
      expect(FoodRepository.parseOpenFoodFacts(null), isEmpty);
      expect(FoodRepository.parseOpenFoodFacts({'products': 'x'}), isEmpty);
    });
  });

  test('sanitizeQuery membuang karakter filter PostgREST', () {
    expect(FoodRepository.sanitizeQuery('nasi%,(goreng)*'), 'nasi goreng');
  });
}

void _typoTests() {
  FoodItem f(String id, String name) => FoodItem(
        id: id, name: name, category: 'x', servingLabel: '1 porsi', servingSize: 100,
        caloriesPer100: 100, proteinPer100: 1, carbsPer100: 1, fatPer100: 1);
  final foods = [f('1', 'Nasi goreng'), f('2', 'Bakso'), f('3', 'Teh manis'), f('4', 'Tehel')];

  group('Pencarian toleran salah ketik', () {
    test('nasi gorang menemukan Nasi goreng', () {
      expect(FoodSearch.search(foods, 'nasi gorang').map((e) => e.name), contains('Nasi goreng'));
    });
    test('gorang saja menemukan Nasi goreng', () {
      expect(FoodSearch.search(foods, 'gorang').map((e) => e.name), contains('Nasi goreng'));
    });
    test('nama persis tetap peringkat pertama', () {
      expect(FoodSearch.search(foods, 'bakso').first.name, 'Bakso');
    });
    test('ayam bakar tidak cocok dengan Bakso', () {
      expect(FoodSearch.search([foods[1]], 'ayam bakar'), isEmpty);
    });
    test('typo 3 huruf tidak di-fuzzy', () {
      expect(FoodSearch.score(f('9', 'Teh'), 'teg'), 0);
    });
  });
}
