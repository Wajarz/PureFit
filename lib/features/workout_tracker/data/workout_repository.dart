import 'package:purefit/features/workout_tracker/domain/workout_log.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class WorkoutRepository {
  /// Catatan sejak [since] (waktu lokal), terlama dulu.
  Future<List<WorkoutLog>> fetchSince(DateTime since);
  Future<WorkoutLog> insert(WorkoutLog log);
  Future<WorkoutLog> update(WorkoutLog log);
  Future<void> delete(String id);
}

class SupabaseWorkoutRepository implements WorkoutRepository {
  final SupabaseClient _client;
  final String _userId;

  SupabaseWorkoutRepository(this._client, this._userId);

  static const _columns = 'id, activity_id, activity_name, minutes, distance_km, calories, logged_at, note';

  WorkoutLog _map(Map<String, dynamic> row) => WorkoutLog(
        id: row['id'].toString(),
        activityId: row['activity_id'] as String,
        activityName: row['activity_name'] as String,
        minutes: (row['minutes'] as num).round(),
        distanceKm: (row['distance_km'] as num?)?.toDouble(),
        calories: (row['calories'] as num).round(),
        loggedAt: DateTime.parse(row['logged_at'] as String).toLocal(),
        note: row['note'] as String?,
      );

  Map<String, dynamic> _row(WorkoutLog log) {
    final note = log.note?.trim();
    return {
      'activity_id': log.activityId,
      'activity_name':
          log.activityName.length > 80 ? log.activityName.substring(0, 80) : log.activityName,
      'minutes': log.minutes.clamp(WorkoutLimits.minMinutes, WorkoutLimits.maxMinutes),
      'distance_km': log.distanceKm,
      'calories': log.calories.clamp(0, WorkoutLimits.maxCalories),
      'logged_at': log.loggedAt.toUtc().toIso8601String(),
      'note': note == null || note.isEmpty
          ? null
          : (note.length > WorkoutLimits.maxNoteLength
              ? note.substring(0, WorkoutLimits.maxNoteLength)
              : note),
    };
  }

  @override
  Future<List<WorkoutLog>> fetchSince(DateTime since) async {
    final rows = await _client
        .from('workout_logs')
        .select(_columns)
        .eq('user_id', _userId)
        .gte('logged_at', since.toUtc().toIso8601String())
        .order('logged_at', ascending: true)
        .limit(500);
    return rows.map(_map).toList();
  }

  @override
  Future<WorkoutLog> insert(WorkoutLog log) async {
    final row = await _client
        .from('workout_logs')
        .insert({'user_id': _userId, ..._row(log)})
        .select(_columns)
        .single();
    return _map(row);
  }

  @override
  Future<WorkoutLog> update(WorkoutLog log) async {
    final row = await _client
        .from('workout_logs')
        .update({..._row(log), 'updated_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', log.id)
        .eq('user_id', _userId)
        .select(_columns)
        .single();
    return _map(row);
  }

  @override
  Future<void> delete(String id) async {
    await _client.from('workout_logs').delete().eq('id', id).eq('user_id', _userId);
  }
}

/// Penyimpanan di memori: untuk test.
class InMemoryWorkoutRepository implements WorkoutRepository {
  final List<WorkoutLog> logs = [];
  var _counter = 0;

  @override
  Future<List<WorkoutLog>> fetchSince(DateTime since) async =>
      (logs.where((l) => !l.loggedAt.isBefore(since)).toList()
        ..sort((a, b) => a.loggedAt.compareTo(b.loggedAt)));

  @override
  Future<WorkoutLog> insert(WorkoutLog log) async {
    final saved = log.copyWith(id: 'mem-${_counter++}');
    logs.add(saved);
    return saved;
  }

  @override
  Future<WorkoutLog> update(WorkoutLog log) async {
    final index = logs.indexWhere((l) => l.id == log.id);
    if (index < 0) throw StateError('Catatan tidak ditemukan');
    logs[index] = log;
    return log;
  }

  @override
  Future<void> delete(String id) async => logs.removeWhere((l) => l.id == id);
}
