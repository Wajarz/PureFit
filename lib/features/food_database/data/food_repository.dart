import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_database/domain/food_estimate.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_database/domain/food_search.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Sumber data makanan:
/// 1. Data bawaan (offline, selalu tersedia)
/// 2. Tabel `food_items` di Supabase (data PureFit + makanan custom user)
/// 3. Open Food Facts (produk kemasan, online)
class FoodRepository {
  final SupabaseClient? _client;
  final String? _userId;
  final http.Client _http;
  final List<FoodItem> _localFoods;

  FoodRepository({
    this._client,
    this._userId,
    http.Client? httpClient,
    this._localFoods = indonesianFoods,
  }) : _http = httpClient ?? http.Client();

  static const packagedCategory = 'Produk Kemasan';

  static const popularIds = [
    'nasi_putih',
    'telur_rebus',
    'ayam_goreng',
    'tempe_goreng',
    'tahu_goreng',
    'sayur_bening',
    'nasi_goreng',
    'mie_ayam',
    'bakso',
    'gado_gado',
    'pisang',
    'es_teh_manis',
  ];

  List<FoodItem> get localFoods => _localFoods;

  List<FoodItem> popular() {
    final byId = {for (final food in _localFoods) food.id: food};
    return [
      for (final id in popularIds)
        if (byId[id] != null) byId[id]!,
    ];
  }

  List<FoodItem> searchLocal(String query, {String? category, int limit = 40}) {
    return FoodSearch.search(_localFoods, query, category: category, limit: limit);
  }

  /// Hilangkan karakter yang punya arti khusus di filter PostgREST.
  static String sanitizeQuery(String query) => query
      .replaceAll(RegExp(r'[%_,()*\\:"]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Perkiraan AI butuh akun (Edge Function memeriksa token user).
  bool get canEstimateWithAi => _client != null && _userId != null;

  /// Perkiraan kalori & makro satu porsi lewat Edge Function `food-estimate`.
  Future<FoodEstimate> estimateWithAi(String name, {double? grams}) async {
    final client = _client;
    if (client == null || _userId == null) {
      throw const FoodEstimateException('Perkiraan AI perlu masuk dengan akun.');
    }
    final FunctionResponse response;
    try {
      response = await client.functions
          .invoke('food-estimate', body: {'name': name, 'grams': ?grams})
          .timeout(const Duration(seconds: 30));
    } on FunctionException catch (e) {
      final details = e.details;
      final message = details is Map && details['error'] is String ? details['error'] as String : null;
      throw FoodEstimateException(e.status == 404
          ? 'Perkiraan AI belum aktif di server.'
          : message ?? 'AI belum bisa memperkirakan. Coba lagi.');
    } on TimeoutException {
      throw const FoodEstimateException('AI terlalu lama menjawab. Coba lagi.');
    } catch (_) {
      throw const FoodEstimateException('Tidak bisa terhubung ke server AI. Cek koneksi internetmu.');
    }
    try {
      return FoodEstimate.fromJson(response.data as Map<String, dynamic>);
    } catch (_) {
      throw const FoodEstimateException('AI belum bisa memperkirakan. Coba lagi.');
    }
  }

  Future<List<FoodItem>> searchRemote(String query) async {
    final client = _client;
    final safe = sanitizeQuery(query);
    if (client == null || safe.length < 2) return const [];
    final rows = await client
        .from('food_items')
        .select()
        .ilike('name', '%$safe%')
        .order('name')
        .limit(25);
    return rows.map(FoodItem.fromJson).toList();
  }

  /// Makanan buatan user sendiri.
  Future<List<FoodItem>> myFoods() async {
    final client = _client;
    final userId = _userId;
    if (client == null || userId == null) return const [];
    final rows = await client
        .from('food_items')
        .select()
        .eq('created_by', userId)
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map(FoodItem.fromJson).toList();
  }

  Future<FoodItem> createCustomFood(FoodItem food) async {
    final client = _client;
    final userId = _userId;
    if (client == null || userId == null) {
      throw StateError('Login diperlukan untuk menyimpan makanan.');
    }
    final row = await client
        .from('food_items')
        .insert({
          ...food.toInsertJson(),
          'source': 'custom',
          'created_by': userId,
        })
        .select()
        .single();
    return FoodItem.fromJson(row);
  }

  Future<FoodItem> updateCustomFood(FoodItem food) async {
    final client = _client;
    final userId = _userId;
    if (client == null || userId == null) {
      throw StateError('Login diperlukan untuk mengubah makanan.');
    }
    final row = await client
        .from('food_items')
        .update({...food.toInsertJson()..remove('source')})
        .eq('id', food.id)
        .eq('created_by', userId)
        .select()
        .single();
    return FoodItem.fromJson(row);
  }

  Future<void> deleteCustomFood(String id) async {
    final client = _client;
    final userId = _userId;
    if (client == null || userId == null) {
      throw StateError('Login diperlukan untuk menghapus makanan.');
    }
    await client.from('food_items').delete().eq('id', id).eq('created_by', userId);
  }

  /// Cari produk kemasan di Open Food Facts.
  Future<List<FoodItem>> searchOpenFoodFacts(String query) async {
    final safe = query.trim();
    if (safe.length < 2) return const [];
    final uri = Uri.https('world.openfoodfacts.org', '/cgi/search.pl', {
      'search_terms': safe,
      'search_simple': '1',
      'action': 'process',
      'json': '1',
      'page_size': '24',
      'fields':
          'code,product_name,product_name_id,product_name_en,brands,nutriments,serving_quantity',
    });
    final response = await _http
        .get(uri, headers: {'User-Agent': 'PureFit/1.0 (Flutter app)'})
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Open Food Facts error ${response.statusCode}');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    return parseOpenFoodFacts(data);
  }

  /// Ubah respons Open Food Facts menjadi daftar [FoodItem].
  @visibleForTesting
  static List<FoodItem> parseOpenFoodFacts(Object? data) {
    if (data is! Map) return const [];
    final products = data['products'];
    if (products is! List) return const [];

    double? number(Object? value) {
      if (value is num) return value.toDouble();
      if (value is String) return double.tryParse(value.replaceAll(',', '.'));
      return null;
    }

    final results = <FoodItem>[];
    for (final raw in products) {
      if (raw is! Map) continue;
      final name = [raw['product_name_id'], raw['product_name_en'], raw['product_name']]
          .map((v) => (v ?? '').toString().trim())
          .firstWhere((v) => v.isNotEmpty, orElse: () => '');
      if (name.isEmpty) continue;
      final nutriments = raw['nutriments'];
      if (nutriments is! Map) continue;

      var kcal = number(nutriments['energy-kcal_100g']);
      final kj = number(nutriments['energy_100g']);
      if (kcal == null && kj != null) kcal = kj / 4.184;
      if (kcal == null || kcal < 0 || kcal > 1000) continue;

      // Data tidak lengkap/janggal akan tercatat sebagai angka asli, jadi dilewati.
      // Produk beralkohol/poliol jarang, sengaja ikut terlewat.
      final protein = number(nutriments['proteins_100g']);
      final carbs = number(nutriments['carbohydrates_100g']);
      final fat = number(nutriments['fat_100g']);
      if (protein == null || carbs == null || fat == null) continue;
      final atwater = 4 * protein + 4 * carbs + 9 * fat;
      final biggest = kcal > atwater ? kcal : atwater;
      final limit = 0.3 * biggest > 15 ? 0.3 * biggest : 15;
      if ((kcal - atwater).abs() > limit) continue;

      double macro(double value) => value.clamp(0, 100).toDouble();

      final serving = number(raw['serving_quantity']);
      final brand = raw['brands']?.toString().split(',').first.trim();
      results.add(FoodItem(
        id: 'off_${raw['code'] ?? name}',
        name: name.length > 100 ? name.substring(0, 100) : name,
        category: packagedCategory,
        servingLabel: serving != null && serving > 0 ? '1 sajian' : '1 takaran',
        servingSize: serving != null && serving > 0 && serving <= 2000 ? serving : 100,
        caloriesPer100: double.parse(kcal.toStringAsFixed(1)),
        proteinPer100: macro(protein),
        carbsPer100: macro(carbs),
        fatPer100: macro(fat),
        source: 'openfoodfacts',
        barcode: raw['code']?.toString(),
        brand: (brand == null || brand.isEmpty) ? null : brand,
      ));
    }
    return results;
  }
}
