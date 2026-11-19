import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class WeightRepository {
  Future<List<WeightEntry>> fetchAll();
  Future<WeightEntry> insert(double weightKg, DateTime date);
  Future<void> delete(String id);
}

class SupabaseWeightRepository implements WeightRepository {
  final SupabaseClient _client;
  final String _userId;

  SupabaseWeightRepository(this._client, this._userId);

  WeightEntry _map(Map<String, dynamic> row) => WeightEntry(
        id: row['id'].toString(),
        weightKg: (row['weight_kg'] as num).toDouble(),
        date: DateTime.parse(row['logged_at'] as String).toLocal(),
      );

  @override
  Future<List<WeightEntry>> fetchAll() async {
    final rows = await _client
        .from('weight_logs')
        .select('id, weight_kg, logged_at')
        .eq('user_id', _userId)
        .order('logged_at', ascending: true)
        .limit(500);
    return rows.map(_map).toList();
  }

  @override
  Future<WeightEntry> insert(double weightKg, DateTime date) async {
    final row = await _client
        .from('weight_logs')
        .insert({
          'user_id': _userId,
          'weight_kg': double.parse(weightKg.toStringAsFixed(1)),
          'logged_at': date.toUtc().toIso8601String(),
        })
        .select('id, weight_kg, logged_at')
        .single();
    return _map(row);
  }

  @override
  Future<void> delete(String id) async {
    await _client.from('weight_logs').delete().eq('id', id).eq('user_id', _userId);
  }
}
