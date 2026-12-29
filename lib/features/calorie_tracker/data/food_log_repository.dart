import 'package:purefit/features/calorie_tracker/domain/food_history.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class FoodLogRepository {
  Future<List<FoodEntry>> fetchDay(DateTime day);

  /// Catatan terbaru (untuk daftar "Terakhir dicatat").
  Future<List<FoodEntry>> fetchRecent({int limit = 60});

  /// Catatan dari hari [from] sampai sebelum hari [to] (waktu lokal), terbaru dulu.
  Future<List<FoodEntry>> fetchRange(DateTime from, DateTime to);

  /// Waktu catatan terbaru sebelum [before], atau null jika tidak ada.
  Future<DateTime?> latestBefore(DateTime before);

  /// Catatan yang namanya memuat semua kata di [query] (sudah disanitasi).
  Future<List<FoodEntry>> search(String query, {int limit = 100});

  Future<FoodEntry> insert(FoodEntry entry);

  /// Ubah porsi dan total (dipakai saat catatan digabung atau dipecah).
  Future<FoodEntry> update(FoodEntry entry);
  Future<void> delete(String id);
}

class SupabaseFoodLogRepository implements FoodLogRepository {
  final SupabaseClient _client;
  final String _userId;

  SupabaseFoodLogRepository(this._client, this._userId);

  static const _columns =
      'id, food_item_id, name, meal_type, amount, unit, calories, protein_g, carbs_g, fat_g, source, logged_at, servings';

  FoodEntry _map(Map<String, dynamic> row) {
    int toInt(Object? value) => value is num ? value.round() : 0;
    return FoodEntry(
      id: row['id'].toString(),
      name: row['name'] as String,
      calories: toInt(row['calories']),
      protein: toInt(row['protein_g']),
      carbs: toInt(row['carbs_g']),
      fat: toInt(row['fat_g']),
      mealType: row['meal_type'] as String,
      time: DateTime.parse(row['logged_at'] as String).toLocal(),
      foodItemId: row['food_item_id'] as String?,
      amount: (row['amount'] as num?)?.toDouble(),
      unit: row['unit'] as String?,
      source: row['source'] as String? ?? 'manual',
      servings: (row['servings'] as num?)?.round() ?? 1,
    );
  }

  @override
  Future<List<FoodEntry>> fetchDay(DateTime day) async {
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    final rows = await _client
        .from('food_logs')
        .select(_columns)
        .eq('user_id', _userId)
        .gte('logged_at', start.toUtc().toIso8601String())
        .lt('logged_at', end.toUtc().toIso8601String())
        .order('logged_at', ascending: true);
    return rows.map(_map).toList();
  }

  @override
  Future<List<FoodEntry>> fetchRecent({int limit = 60}) async {
    final rows = await _client
        .from('food_logs')
        .select(_columns)
        .eq('user_id', _userId)
        .order('logged_at', ascending: false)
        .limit(limit);
    return rows.map(_map).toList();
  }

  @override
  Future<List<FoodEntry>> fetchRange(DateTime from, DateTime to) async {
    final rows = await _client
        .from('food_logs')
        .select(_columns)
        .eq('user_id', _userId)
        .gte('logged_at', dayOf(from).toUtc().toIso8601String())
        .lt('logged_at', dayOf(to).toUtc().toIso8601String())
        .order('logged_at', ascending: false)
        .limit(1500);
    return rows.map(_map).toList();
  }

  @override
  Future<DateTime?> latestBefore(DateTime before) async {
    final rows = await _client
        .from('food_logs')
        .select('logged_at')
        .eq('user_id', _userId)
        .lt('logged_at', before.toUtc().toIso8601String())
        .order('logged_at', ascending: false)
        .limit(1);
    if (rows.isEmpty) return null;
    return DateTime.parse(rows.first['logged_at'] as String).toLocal();
  }

  @override
  Future<List<FoodEntry>> search(String query, {int limit = 100}) async {
    final words = sanitizeSearch(query).split(' ').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return [];
    // Huruf saja (tanpa % dan _), jadi pola ILIKE ini aman.
    final rows = await _client
        .from('food_logs')
        .select(_columns)
        .eq('user_id', _userId)
        .ilike('name', '%${words.join('%')}%')
        .order('logged_at', ascending: false)
        .limit(limit);
    return rows.map(_map).where((e) => matchesQuery(e, query)).toList();
  }

  @override
  Future<FoodEntry> insert(FoodEntry entry) async {
    // food_item_id hanya untuk item dari tabel food_items (uuid).
    final itemId = entry.foodItemId;
    final isUuid = itemId != null &&
        RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(itemId);
    final row = await _client
        .from('food_logs')
        .insert({
          'user_id': _userId,
          if (isUuid) 'food_item_id': itemId,
          'name': entry.name.length > 120 ? entry.name.substring(0, 120) : entry.name,
          'meal_type': entry.mealType,
          if (entry.amount != null && entry.amount! > 0) 'amount': entry.amount,
          if (entry.unit != null) 'unit': entry.unit,
          'calories': entry.calories.clamp(0, 10000),
          'protein_g': entry.protein.clamp(0, 1000),
          'carbs_g': entry.carbs.clamp(0, 1000),
          'fat_g': entry.fat.clamp(0, 1000),
          'source': entry.source,
          'logged_at': entry.time.toUtc().toIso8601String(),
          'servings': entry.servings.clamp(1, 20),
        })
        .select(_columns)
        .single();
    return _map(row);
  }

  @override
  Future<FoodEntry> update(FoodEntry entry) async {
    final row = await _client
        .from('food_logs')
        .update({
          'name': entry.name.length > 120 ? entry.name.substring(0, 120) : entry.name,
          'meal_type': entry.mealType,
          if (entry.amount != null && entry.amount! > 0) 'amount': entry.amount,
          'servings': entry.servings.clamp(1, 20),
          'calories': entry.calories.clamp(0, 10000),
          'protein_g': entry.protein.clamp(0, 1000),
          'carbs_g': entry.carbs.clamp(0, 1000),
          'fat_g': entry.fat.clamp(0, 1000),
        })
        .eq('id', entry.id)
        .eq('user_id', _userId)
        .select(_columns)
        .single();
    return _map(row);
  }

  @override
  Future<void> delete(String id) async {
    await _client.from('food_logs').delete().eq('id', id).eq('user_id', _userId);
  }
}

/// Penyimpanan di memori: untuk test.
class InMemoryFoodLogRepository implements FoodLogRepository {
  final List<FoodEntry> entries = [];
  var _counter = 0;

  @override
  Future<void> delete(String id) async => entries.removeWhere((e) => e.id == id);

  @override
  Future<List<FoodEntry>> fetchDay(DateTime day) async => entries
      .where((e) =>
          e.time.year == day.year && e.time.month == day.month && e.time.day == day.day)
      .toList();

  @override
  Future<List<FoodEntry>> fetchRecent({int limit = 60}) async =>
      entries.reversed.take(limit).toList();

  List<FoodEntry> get _newestFirst =>
      [...entries]..sort((a, b) => b.time.compareTo(a.time));

  @override
  Future<List<FoodEntry>> fetchRange(DateTime from, DateTime to) async => _newestFirst
      .where((e) => !e.time.isBefore(dayOf(from)) && e.time.isBefore(dayOf(to)))
      .toList();

  @override
  Future<DateTime?> latestBefore(DateTime before) async {
    for (final entry in _newestFirst) {
      if (entry.time.isBefore(before)) return entry.time;
    }
    return null;
  }

  @override
  Future<List<FoodEntry>> search(String query, {int limit = 100}) async =>
      _newestFirst.where((e) => matchesQuery(e, query)).take(limit).toList();

  @override
  Future<FoodEntry> insert(FoodEntry entry) async {
    final saved = entry.copyWith(id: 'mem-${_counter++}');
    entries.add(saved);
    return saved;
  }

  @override
  Future<FoodEntry> update(FoodEntry entry) async {
    final index = entries.indexWhere((e) => e.id == entry.id);
    if (index < 0) throw StateError('Catatan tidak ditemukan');
    entries[index] = entry;
    return entry;
  }
}
