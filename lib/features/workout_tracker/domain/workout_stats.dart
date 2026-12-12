import 'package:purefit/features/workout_tracker/domain/workout_log.dart';

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

/// Jumlah catatan dalam satu periode (minggu atau bulan).
class WorkoutTotals {
  final int sessions;
  final int minutes;
  final int calories;
  final double distanceKm;
  final int activeDays;

  const WorkoutTotals({
    this.sessions = 0,
    this.minutes = 0,
    this.calories = 0,
    this.distanceKm = 0,
    this.activeDays = 0,
  });

  /// Catatan di rentang [start, end).
  factory WorkoutTotals.between(List<WorkoutLog> logs, DateTime start, DateTime end) {
    var sessions = 0, minutes = 0, calories = 0;
    var distance = 0.0;
    final days = <DateTime>{};
    for (final log in logs) {
      if (log.loggedAt.isBefore(start) || !log.loggedAt.isBefore(end)) continue;
      sessions++;
      minutes += log.minutes;
      calories += log.calories;
      distance += log.distanceKm ?? 0;
      days.add(_day(log.loggedAt));
    }
    return WorkoutTotals(
      sessions: sessions,
      minutes: minutes,
      calories: calories,
      distanceKm: distance,
      activeDays: days.length,
    );
  }
}

/// Satu batang grafik: total satu minggu (Senin–Minggu).
class WorkoutWeekBar {
  final DateTime start;
  final int minutes;
  final int moderateMinutes;

  const WorkoutWeekBar({required this.start, required this.minutes, required this.moderateMinutes});

  /// Menit aktivitas sedang mencapai saran WHO (150 menit).
  bool get metTarget => moderateMinutes >= WorkoutWeekSummary.target;
}

/// Aktivitas yang paling sering dicatat.
class FavoriteActivity {
  final String name;
  final String activityId;
  final int count;

  const FavoriteActivity({required this.name, required this.activityId, required this.count});
}

/// Rekor pribadi dari catatan yang dimuat.
class WorkoutRecords {
  final WorkoutLog? longest;
  final WorkoutLog? farthest;
  final FavoriteActivity? favorite;
  final WorkoutWeekBar? bestWeek;

  const WorkoutRecords({this.longest, this.farthest, this.favorite, this.bestWeek});

  bool get isEmpty => longest == null;
}

/// Statistik layar Olahraga: minggu ini, bulan ini, grafik per minggu, rekor.
class WorkoutStats {
  final WorkoutTotals week;
  final WorkoutTotals month;

  /// Minggu terlama dulu; yang terakhir adalah minggu ini.
  final List<WorkoutWeekBar> weeks;
  final WorkoutRecords records;

  const WorkoutStats({
    required this.week,
    required this.month,
    required this.weeks,
    required this.records,
  });

  static const chartWeeks = 8;

  bool get isEmpty => records.isEmpty;

  /// Jumlah minggu di grafik yang mencapai saran WHO.
  int get weeksMetTarget => weeks.where((w) => w.metTarget).length;

  factory WorkoutStats.of(List<WorkoutLog> logs, DateTime now, {int weekCount = chartWeeks}) {
    final thisWeek = startOfWeek(now);
    final monthStart = DateTime(now.year, now.month);
    final nextMonth = DateTime(now.year, now.month + 1);

    final weeks = [
      for (var i = weekCount - 1; i >= 0; i--) _weekBar(logs, _addDays(thisWeek, -7 * i)),
    ];

    return WorkoutStats(
      week: WorkoutTotals.between(logs, thisWeek, _addDays(thisWeek, 7)),
      month: WorkoutTotals.between(logs, monthStart, nextMonth),
      weeks: weeks,
      records: _records(logs),
    );
  }
}

/// Tambah hari lewat tanggal kalender, aman terhadap pergantian jam musim panas.
DateTime _addDays(DateTime day, int days) => DateTime(day.year, day.month, day.day + days);

WorkoutWeekBar _weekBar(List<WorkoutLog> logs, DateTime start) {
  final end = _addDays(start, 7);
  var minutes = 0, moderate = 0;
  for (final log in logs) {
    if (log.loggedAt.isBefore(start) || !log.loggedAt.isBefore(end)) continue;
    minutes += log.minutes;
    moderate += log.moderateMinutes;
  }
  return WorkoutWeekBar(start: start, minutes: minutes, moderateMinutes: moderate);
}

WorkoutRecords _records(List<WorkoutLog> logs) {
  if (logs.isEmpty) return const WorkoutRecords();

  // Seri: yang lebih baru menang, supaya rekor baru terasa.
  WorkoutLog? longest;
  WorkoutLog? farthest;
  for (final log in logs) {
    if (longest == null ||
        log.minutes > longest.minutes ||
        (log.minutes == longest.minutes && log.loggedAt.isAfter(longest.loggedAt))) {
      longest = log;
    }
    final km = log.distanceKm;
    if (km != null && km > 0) {
      final best = farthest?.distanceKm ?? 0;
      if (farthest == null || km > best || (km == best && log.loggedAt.isAfter(farthest.loggedAt))) {
        farthest = log;
      }
    }
  }

  // Nama dibandingkan tanpa beda huruf besar/kecil ("Badminton" = "badminton").
  final counts = <String, int>{};
  final latest = <String, WorkoutLog>{};
  for (final log in logs) {
    final key = log.activityName.trim().toLowerCase();
    counts[key] = (counts[key] ?? 0) + 1;
    final previous = latest[key];
    if (previous == null || log.loggedAt.isAfter(previous.loggedAt)) latest[key] = log;
  }
  final favoriteKey = counts.keys.reduce((a, b) {
    final byCount = counts[a]!.compareTo(counts[b]!);
    if (byCount != 0) return byCount > 0 ? a : b;
    return latest[a]!.loggedAt.isAfter(latest[b]!.loggedAt) ? a : b;
  });
  final favoriteLog = latest[favoriteKey]!;

  // Minggu teraktif di antara semua catatan yang dimuat.
  final byWeek = <DateTime, List<WorkoutLog>>{};
  for (final log in logs) {
    byWeek.putIfAbsent(startOfWeek(log.loggedAt), () => []).add(log);
  }
  WorkoutWeekBar? bestWeek;
  for (final entry in byWeek.entries) {
    final bar = _weekBar(entry.value, entry.key);
    if (bestWeek == null ||
        bar.minutes > bestWeek.minutes ||
        (bar.minutes == bestWeek.minutes && bar.start.isAfter(bestWeek.start))) {
      bestWeek = bar;
    }
  }

  return WorkoutRecords(
    longest: longest,
    farthest: farthest,
    favorite: FavoriteActivity(
      name: favoriteLog.activityName,
      activityId: favoriteLog.activityId,
      count: counts[favoriteKey]!,
    ),
    bestWeek: bestWeek,
  );
}
