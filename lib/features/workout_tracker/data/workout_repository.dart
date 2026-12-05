import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class WorkoutRepository {
  Future<List<WorkoutSession>> fetchRecent({int limit = 100});
  Future<WorkoutSession> insert(WorkoutSession session);
  Future<void> delete(String id);
}

/// Kolom baru (route dll.) belum ada di database.
bool isMissingColumnError(Object error) {
  if (error is PostgrestException && error.code == 'PGRST204') return true;
  final msg = error is PostgrestException ? error.message : error.toString();
  return msg.contains('route') || msg.contains('column');
}

class SupabaseWorkoutRepository implements WorkoutRepository {
  static const _columns =
      'id, activity_type, duration_min, distance_km, calories, source, logged_at';
  static const _gpsColumns = '$_columns, route, elevation_gain_m, splits_sec';

  final SupabaseClient _client;
  final String _userId;

  SupabaseWorkoutRepository(this._client, this._userId);

  WorkoutSession _map(Map<String, dynamic> row) => WorkoutSession(
    id: row['id'].toString(),
    type: row['activity_type'] as String,
    durationMinutes: (row['duration_min'] as num).toDouble(),
    distanceKm: (row['distance_km'] as num).toDouble(),
    calories: (row['calories'] as num).toDouble(),
    source: row['source'] as String,
    // Waktu lokal: sesi malam tetap dihitung sebagai hari ini.
    date: DateTime.parse(row['logged_at'] as String).toLocal(),
    route: (row['route'] as List?)
        ?.map((p) => (p as List).map((v) => (v as num).toDouble()).toList())
        .toList(),
    elevationGainM: (row['elevation_gain_m'] as num?)?.toDouble(),
    splitSeconds: (row['splits_sec'] as List?)
        ?.map((v) => (v as num).toInt())
        .toList(),
  );

  @override
  Future<List<WorkoutSession>> fetchRecent({int limit = 100}) async {
    Future<List<Map<String, dynamic>>> query(String columns) => _client
        .from('workouts')
        .select(columns)
        .eq('user_id', _userId)
        .order('logged_at', ascending: false)
        .limit(limit);
    List<Map<String, dynamic>> rows;
    try {
      rows = await query(_gpsColumns);
    } catch (error) {
      // Migrasi rute belum dijalankan: pakai kolom lama.
      if (!isMissingColumnError(error)) rethrow;
      rows = await query(_columns);
    }
    return rows.map(_map).toList().reversed.toList();
  }

  @override
  Future<WorkoutSession> insert(WorkoutSession session) async {
    final base = {
          'user_id': _userId,
          'activity_type': session.type,
          'duration_min': double.parse(
            session.durationMinutes.toStringAsFixed(1),
          ),
          'distance_km': double.parse(session.distanceKm.toStringAsFixed(2)),
          'calories': double.parse(session.calories.toStringAsFixed(1)),
          'source': session.source,
          'logged_at': session.date.toUtc().toIso8601String(),
        };
    final gps = {
      if (session.route != null) 'route': session.route,
      if (session.elevationGainM != null)
        'elevation_gain_m': double.parse(
          session.elevationGainM!.toStringAsFixed(1),
        ),
      if (session.splitSeconds != null) 'splits_sec': session.splitSeconds,
    };
    Future<Map<String, dynamic>> run(Map<String, dynamic> data, String cols) =>
        _client.from('workouts').insert(data).select(cols).single();
    // Tanpa data GPS, jangan menyentuh kolom baru sama sekali.
    if (gps.isEmpty) return _map(await run(base, _columns));
    try {
      return _map(await run({...base, ...gps}, _gpsColumns));
    } catch (error) {
      // Hanya migrasi pertama yang jalan: simpan tanpa rute agar sesi tidak hilang.
      if (!isMissingColumnError(error)) rethrow;
      return _map(await run(base, _columns));
    }
  }

  @override
  Future<void> delete(String id) async {
    await _client.from('workouts').delete().eq('id', id).eq('user_id', _userId);
  }
}

class InMemoryWorkoutRepository implements WorkoutRepository {
  final List<WorkoutSession> sessions = [];
  var _counter = 0;

  @override
  Future<List<WorkoutSession>> fetchRecent({int limit = 100}) async =>
      sessions.reversed.take(limit).toList().reversed.toList();

  @override
  Future<WorkoutSession> insert(WorkoutSession session) async {
    final saved = WorkoutSession(
      id: 'mem-${++_counter}',
      type: session.type,
      durationMinutes: session.durationMinutes,
      distanceKm: session.distanceKm,
      calories: session.calories,
      date: session.date,
      source: session.source,
      route: session.route,
      elevationGainM: session.elevationGainM,
      splitSeconds: session.splitSeconds,
    );
    sessions.add(saved);
    return saved;
  }

  @override
  Future<void> delete(String id) async =>
      sessions.removeWhere((s) => s.id == id);
}
