import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';

typedef WorkoutTotals = ({int sessions, double km, double minutes, double kcal});

DateTime weekStart(DateTime now) =>
    DateTime(now.year, now.month, now.day - (now.weekday - 1));

DateTime monthStart(DateTime now) => DateTime(now.year, now.month);

/// Dari [from] (termasuk) sampai [to] (tidak termasuk).
// shortcut: dihitung dari riwayat yang dimuat (100 sesi terakhir); pakai query server bila riwayat lebih panjang.
WorkoutTotals totals(List<WorkoutSession> history, DateTime from, DateTime to) {
  var sessions = 0;
  var km = 0.0, minutes = 0.0, kcal = 0.0;
  for (final s in history) {
    if (s.date.isBefore(from) || !s.date.isBefore(to)) continue;
    sessions++;
    km += s.distanceKm;
    minutes += s.durationMinutes;
    kcal += s.calories;
  }
  return (sessions: sessions, km: km, minutes: minutes, kcal: kcal);
}

class WorkoutRecords {
  /// Jarak terjauh (km) per jenis: running, walking, cycling.
  final Map<String, double> longestKm;

  /// Pace rata-rata tercepat (menit/km) untuk running dan walking.
  final Map<String, double> bestPace;

  /// Km tercepat (detik) untuk lari.
  final int? fastestKmSeconds;

  const WorkoutRecords({
    this.longestKm = const {},
    this.bestPace = const {},
    this.fastestKmSeconds,
  });

  bool get isEmpty =>
      longestKm.isEmpty && bestPace.isEmpty && fastestKmSeconds == null;
}

/// Hanya sesi GPS: jarak manual/demo tidak terukur.
WorkoutRecords records(List<WorkoutSession> history) {
  final longest = <String, double>{};
  final pace = <String, double>{};
  int? fastest;
  for (final s in history) {
    if (s.source != 'gps') continue;
    final type = s.type;
    if (type != 'running' && type != 'walking' && type != 'cycling') continue;
    if (s.distanceKm > 0 && s.distanceKm > (longest[type] ?? 0)) {
      longest[type] = s.distanceKm;
    }
    if (type != 'cycling' && s.distanceKm >= 1) {
      final p = s.durationMinutes / s.distanceKm;
      if (p < (pace[type] ?? double.infinity)) pace[type] = p;
    }
    if (type == 'running') {
      for (final sec in s.splitSeconds ?? const <int>[]) {
        if (fastest == null || sec < fastest) fastest = sec;
      }
    }
  }
  return WorkoutRecords(
    longestKm: longest,
    bestPace: pace,
    fastestKmSeconds: fastest,
  );
}
