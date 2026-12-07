import 'package:supabase_flutter/supabase_flutter.dart';

String _isoDay(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

/// Air minum per hari (tanggal lokal HP), satu baris per hari.
abstract class WaterRepository {
  Future<int> fetchDay(DateTime day);

  /// ml per hari dari [from] sampai [to] (inklusif).
  Future<Map<DateTime, int>> fetchRange(DateTime from, DateTime to);
  Future<void> save(DateTime day, int ml);
}

class SupabaseWaterRepository implements WaterRepository {
  final SupabaseClient _client;
  final String _userId;

  SupabaseWaterRepository(this._client, this._userId);

  @override
  Future<int> fetchDay(DateTime day) async {
    final rows = await _client
        .from('water_logs')
        .select('ml')
        .eq('user_id', _userId)
        .eq('day', _isoDay(day))
        .limit(1);
    if (rows.isEmpty) return 0;
    return (rows.first['ml'] as num).round();
  }

  @override
  Future<Map<DateTime, int>> fetchRange(DateTime from, DateTime to) async {
    final rows = await _client
        .from('water_logs')
        .select('day, ml')
        .eq('user_id', _userId)
        .gte('day', _isoDay(from))
        .lte('day', _isoDay(to));
    return {
      for (final row in rows) DateTime.parse(row['day'] as String): (row['ml'] as num).round(),
    };
  }

  @override
  Future<void> save(DateTime day, int ml) async {
    await _client.from('water_logs').upsert({
      'user_id': _userId,
      'day': _isoDay(day),
      'ml': ml.clamp(0, 10000),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'user_id,day');
  }
}

/// Penyimpanan di memori: untuk test.
class InMemoryWaterRepository implements WaterRepository {
  final Map<DateTime, int> days = {};

  DateTime _key(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  Future<int> fetchDay(DateTime day) async => days[_key(day)] ?? 0;

  @override
  Future<Map<DateTime, int>> fetchRange(DateTime from, DateTime to) async => {
        for (final e in days.entries)
          if (!e.key.isBefore(_key(from)) && !e.key.isAfter(_key(to))) e.key: e.value,
      };

  @override
  Future<void> save(DateTime day, int ml) async => days[_key(day)] = ml;
}
