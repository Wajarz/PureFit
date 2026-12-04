import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class WorkoutRepository {
  Future<List<WorkoutSession>> fetchRecent({int limit = 100});
  Future<WorkoutSession> insert(WorkoutSession session);
  Future<void> delete(String id);
}

class SupabaseWorkoutRepository implements WorkoutRepository {
  static const _columns =
      'id, activity_type, duration_min, distance_km, calories, source, logged_at';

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
  );

  @override
  Future<List<WorkoutSession>> fetchRecent({int limit = 100}) async {
    final rows = await _client
        .from('workouts')
        .select(_columns)
        .eq('user_id', _userId)
        .order('logged_at', ascending: false)
        .limit(limit);
    return rows.map(_map).toList().reversed.toList();
  }

  @override
  Future<WorkoutSession> insert(WorkoutSession session) async {
    final row = await _client
        .from('workouts')
        .insert({
          'user_id': _userId,
          'activity_type': session.type,
          'duration_min': double.parse(
            session.durationMinutes.toStringAsFixed(1),
          ),
          'distance_km': double.parse(session.distanceKm.toStringAsFixed(2)),
          'calories': double.parse(session.calories.toStringAsFixed(1)),
          'source': session.source,
          'logged_at': session.date.toUtc().toIso8601String(),
        })
        .select(_columns)
        .single();
    return _map(row);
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
    );
    sessions.add(saved);
    return saved;
  }

  @override
  Future<void> delete(String id) async =>
      sessions.removeWhere((s) => s.id == id);
}
