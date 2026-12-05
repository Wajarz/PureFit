import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class FoodLogRepository {
  Future<List<FoodEntry>> fetchDay(DateTime day);

  /// Catatan dengan waktu `from <= t < to`.
  Future<List<FoodEntry>> fetchRange(DateTime from, DateTime to);

  /// Catatan terbaru (untuk daftar "Terakhir dicatat").
  Future<List<FoodEntry>> fetchRecent({int limit = 60});

  Future<FoodEntry> insert(FoodEntry entry);
  Future<FoodEntry> update(FoodEntry entry);
  Future<void> delete(String id);
}

class SupabaseFoodLogRepository implements FoodLogRepository {
  final SupabaseClient _client;
  final String _userId;

  SupabaseFoodLogRepository(this._client, this._userId);

  static const _columns =
      'id, food_item_id, name, meal_type, amount, unit, calories, protein_g, carbs_g, fat_g, source, logged_at';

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
  Future<List<FoodEntry>> fetchRange(DateTime from, DateTime to) async {
    final rows = await _client
        .from('food_logs')
        .select(_columns)
        .eq('user_id', _userId)
        .gte('logged_at', from.toUtc().toIso8601String())
        .lt('logged_at', to.toUtc().toIso8601String())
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
  Future<List<FoodEntry>> fetchRange(DateTime from, DateTime to) async =>
      entries.where((e) => !e.time.isBefore(from) && e.time.isBefore(to)).toList();

  @override
  Future<List<FoodEntry>> fetchRecent({int limit = 60}) async =>
      entries.reversed.take(limit).toList();

  @override
  Future<FoodEntry> insert(FoodEntry entry) async {
    final saved = entry.copyWith(id: 'mem-${_counter++}');
    entries.add(saved);
    return saved;
  }

  @override
  Future<FoodEntry> update(FoodEntry entry) async {
    final index = entries.indexWhere((e) => e.id == entry.id);
    if (index >= 0) entries[index] = entry;
    return entry;
  }
}
