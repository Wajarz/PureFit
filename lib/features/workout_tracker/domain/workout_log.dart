import 'package:purefit/features/ai_coach/engine/exercise_advisor.dart';

/// Aktivitas "Lainnya" untuk olahraga yang tidak ada di daftar MET.
const otherActivity = ExerciseActivity(
  'lainnya',
  'Lainnya',
  3.5,
  Intensity.sedang,
  ActivityKind.kardio,
);

/// Pilihan di form catat olahraga: 11 aktivitas MET + "Lainnya".
const workoutActivityChoices = [...exerciseActivities, otherActivity];

ExerciseActivity activityById(String id) => workoutActivityChoices.firstWhere(
      (a) => a.id == id,
      orElse: () => otherActivity,
    );

/// Satu catatan olahraga.
class WorkoutLog {
  final String id;
  final String activityId;
  final String activityName;
  final int minutes;
  final double? distanceKm;
  final int calories;
  final DateTime loggedAt;
  final String? note;

  const WorkoutLog({
    required this.id,
    required this.activityId,
    required this.activityName,
    required this.minutes,
    required this.calories,
    required this.loggedAt,
    this.distanceKm,
    this.note,
  });

  bool get isPending => id.startsWith('local-');

  ExerciseActivity get activity => activityById(activityId);

  /// Menit setara intensitas sedang (WHO): berat dihitung 2×, ringan tidak.
  int get moderateMinutes => switch (activity.intensity) {
        Intensity.berat => minutes * 2,
        Intensity.sedang => minutes,
        Intensity.ringan => 0,
      };

  WorkoutLog copyWith({
    String? id,
    String? activityId,
    String? activityName,
    int? minutes,
    double? distanceKm,
    bool clearDistance = false,
    int? calories,
    DateTime? loggedAt,
    String? note,
    bool clearNote = false,
  }) =>
      WorkoutLog(
        id: id ?? this.id,
        activityId: activityId ?? this.activityId,
        activityName: activityName ?? this.activityName,
        minutes: minutes ?? this.minutes,
        distanceKm: clearDistance ? null : (distanceKm ?? this.distanceKm),
        calories: calories ?? this.calories,
        loggedAt: loggedAt ?? this.loggedAt,
        note: clearNote ? null : (note ?? this.note),
      );
}

/// Batas durasi di form.
class WorkoutLimits {
  static const minMinutes = 1;
  static const maxMinutes = 300;

  /// Di atas ini tampil peringatan (tetap boleh disimpan).
  static const warnMinutes = 180;
  static const maxDistanceKm = 300.0;
  static const maxCalories = 5000;
  static const maxNoteLength = 200;
}

/// Hasil cek form: pesan error (tidak bisa disimpan) atau peringatan.
class WorkoutInputCheck {
  final String? error;
  final String? warning;

  const WorkoutInputCheck({this.error, this.warning});

  bool get ok => error == null;
}

WorkoutInputCheck checkWorkoutInput({
  required int? minutes,
  double? distanceKm,
  int? calories,
  required DateTime loggedAt,
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  if (minutes == null) return const WorkoutInputCheck(error: 'Isi durasi dalam menit.');
  if (minutes < WorkoutLimits.minMinutes || minutes > WorkoutLimits.maxMinutes) {
    return const WorkoutInputCheck(error: 'Durasi harus 1–300 menit.');
  }
  if (distanceKm != null && (distanceKm <= 0 || distanceKm > WorkoutLimits.maxDistanceKm)) {
    return const WorkoutInputCheck(error: 'Jarak harus lebih dari 0 dan paling banyak 300 km.');
  }
  if (calories != null && (calories < 0 || calories > WorkoutLimits.maxCalories)) {
    return const WorkoutInputCheck(error: 'Kalori harus 0–5.000 kkal.');
  }
  if (loggedAt.isAfter(current.add(const Duration(minutes: 5)))) {
    return const WorkoutInputCheck(error: 'Waktu olahraga tidak boleh di masa depan.');
  }
  if (minutes > WorkoutLimits.warnMinutes) {
    return WorkoutInputCheck(
      warning: '$minutes menit itu lama sekali. Pastikan angkanya benar, dan jangan lupa istirahat.',
    );
  }
  return const WorkoutInputCheck();
}

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

/// Senin minggu ini (waktu lokal).
DateTime startOfWeek(DateTime now) => _day(now).subtract(Duration(days: now.weekday - 1));

/// Ringkasan kartu "Minggu ini".
class WorkoutWeekSummary {
  final int minutes;
  final int moderateMinutes;
  final int calories;
  final int sessions;

  const WorkoutWeekSummary({
    required this.minutes,
    required this.moderateMinutes,
    required this.calories,
    required this.sessions,
  });

  static const target = ExerciseAdvisor.whoMinimumMinutes;

  double get progress => (moderateMinutes / target).clamp(0.0, 1.0);
  int get remaining => moderateMinutes >= target ? 0 : target - moderateMinutes;

  factory WorkoutWeekSummary.of(List<WorkoutLog> logs, DateTime now) {
    final start = startOfWeek(now);
    final end = start.add(const Duration(days: 7));
    var minutes = 0, moderate = 0, calories = 0, sessions = 0;
    for (final log in logs) {
      if (log.loggedAt.isBefore(start) || !log.loggedAt.isBefore(end)) continue;
      minutes += log.minutes;
      moderate += log.moderateMinutes;
      calories += log.calories;
      sessions++;
    }
    return WorkoutWeekSummary(
      minutes: minutes,
      moderateMinutes: moderate,
      calories: calories,
      sessions: sessions,
    );
  }
}

/// Total kalori olahraga pada hari [day].
int caloriesOnDay(List<WorkoutLog> logs, DateTime day) {
  final target = _day(day);
  return logs
      .where((log) => _day(log.loggedAt) == target)
      .fold(0, (sum, log) => sum + log.calories);
}

/// Catatan dikelompokkan per tanggal, terbaru dulu.
List<(DateTime day, List<WorkoutLog> logs)> groupWorkoutsByDay(List<WorkoutLog> logs) {
  final sorted = [...logs]..sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
  final groups = <(DateTime, List<WorkoutLog>)>[];
  for (final log in sorted) {
    final day = _day(log.loggedAt);
    if (groups.isNotEmpty && groups.last.$1 == day) {
      groups.last.$2.add(log);
    } else {
      groups.add((day, [log]));
    }
  }
  return groups;
}
