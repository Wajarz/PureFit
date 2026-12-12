import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/workout_tracker/domain/workout_log.dart';
import 'package:purefit/features/workout_tracker/domain/workout_stats.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_screen.dart';

WorkoutLog log(
  String activityId,
  int minutes,
  DateTime at, {
  int calories = 100,
  double? km,
  String? name,
}) =>
    WorkoutLog(
      id: '${at.microsecondsSinceEpoch}-$activityId',
      activityId: activityId,
      activityName: name ?? activityById(activityId).name,
      minutes: minutes,
      calories: calories,
      distanceKm: km,
      loggedAt: at,
    );

void main() {
  final now = DateTime(2026, 12, 10, 18); // Kamis; minggu ini mulai Senin 7 Des

  test('tanpa catatan: statistik kosong, grafik tetap 8 minggu bernilai 0', () {
    final stats = WorkoutStats.of(const [], now);
    expect(stats.isEmpty, isTrue);
    expect(stats.weeks, hasLength(WorkoutStats.chartWeeks));
    expect(stats.weeks.every((w) => w.minutes == 0), isTrue);
    expect(stats.week.sessions, 0);
    expect(stats.month.sessions, 0);
    expect(stats.weeksMetTarget, 0);
  });

  test('minggu ini dan bulan ini dihitung terpisah, termasuk hari aktif dan jarak', () {
    final logs = [
      log('jalan_cepat', 30, DateTime(2026, 12, 7, 6), km: 2.5), // Senin minggu ini
      log('jogging', 20, DateTime(2026, 12, 7, 18), km: 3), // hari yang sama
      log('yoga', 45, DateTime(2026, 12, 9, 7)), // Rabu
      log('bersepeda', 60, DateTime(2026, 12, 3, 7), km: 15), // minggu lalu, masih Desember
      log('renang', 40, DateTime(2026, 11, 30, 7)), // minggu lalu, November
    ];
    final stats = WorkoutStats.of(logs, now);

    expect(stats.week.sessions, 3);
    expect(stats.week.minutes, 95);
    expect(stats.week.activeDays, 2);
    expect(stats.week.distanceKm, closeTo(5.5, 1e-9));
    expect(stats.week.calories, 300);

    expect(stats.month.sessions, 4);
    expect(stats.month.minutes, 155);
    expect(stats.month.activeDays, 3);
    expect(stats.month.distanceKm, closeTo(20.5, 1e-9));
  });

  test('grafik: urut dari minggu terlama, batang terakhir minggu ini, Senin sebagai awal', () {
    final logs = [
      log('jogging', 90, DateTime(2026, 12, 8, 6)), // minggu ini: berat → 180 menit sedang
      log('jalan_cepat', 50, DateTime(2026, 12, 1, 6)), // minggu lalu: 50 menit sedang
      log('jalan_cepat', 30, DateTime(2026, 10, 1, 6)), // di luar 8 minggu
    ];
    final stats = WorkoutStats.of(logs, now);

    expect(stats.weeks.last.start, DateTime(2026, 12, 7));
    expect(stats.weeks.first.start, DateTime(2026, 10, 19));
    expect(stats.weeks.last.minutes, 90);
    expect(stats.weeks.last.metTarget, isTrue);
    expect(stats.weeks[stats.weeks.length - 2].minutes, 50);
    expect(stats.weeks[stats.weeks.length - 2].metTarget, isFalse);
    expect(stats.weeks.fold(0, (s, w) => s + w.minutes), 140);
    expect(stats.weeksMetTarget, 1);
  });

  test('rekor: sesi terlama, jarak terjauh, minggu teraktif, dan aktivitas favorit', () {
    final logs = [
      log('jalan_cepat', 30, DateTime(2026, 11, 2, 6), km: 3),
      log('jalan_cepat', 35, DateTime(2026, 11, 3, 6), km: 3.2),
      log('jalan_cepat', 25, DateTime(2026, 12, 8, 6)),
      log('bersepeda', 75, DateTime(2026, 11, 20, 7), km: 18.5),
      log('lainnya', 60, DateTime(2026, 12, 9, 19), name: 'Badminton'),
    ];
    final records = WorkoutStats.of(logs, now).records;

    expect(records.longest!.activityId, 'bersepeda');
    expect(records.longest!.minutes, 75);
    expect(records.farthest!.distanceKm, 18.5);
    expect(records.favorite!.name, 'Jalan cepat');
    expect(records.favorite!.count, 3);
    // Minggu 16–22 Nov hanya 75 menit; minggu ini 25 + 60 = 85 menit.
    expect(records.bestWeek!.start, DateTime(2026, 12, 7));
    expect(records.bestWeek!.minutes, 85);
  });

  test('rekor seri: catatan yang lebih baru menang; nama "lainnya" digabung tanpa beda huruf', () {
    final logs = [
      log('jogging', 40, DateTime(2026, 11, 10, 6)),
      log('yoga', 40, DateTime(2026, 12, 1, 6)),
      log('lainnya', 20, DateTime(2026, 11, 11, 18), name: 'Badminton'),
      log('lainnya', 20, DateTime(2026, 11, 12, 18), name: 'badminton '),
    ];
    final records = WorkoutStats.of(logs, now).records;

    expect(records.longest!.activityId, 'yoga');
    expect(records.favorite!.count, 2);
    expect(records.favorite!.name.trim().toLowerCase(), 'badminton');
  });

  test('tanpa jarak sama sekali: rekor jarak kosong', () {
    final records = WorkoutStats.of([log('yoga', 30, DateTime(2026, 12, 9, 7))], now).records;
    expect(records.farthest, isNull);
    expect(records.longest, isNotNull);
  });

  testWidgets('kartu statistik menampilkan total, grafik, dan rekor', (tester) async {
    final logs = [
      log('jogging', 90, DateTime(2026, 12, 8, 6), km: 10, calories: 700),
      log('jalan_cepat', 30, DateTime(2026, 12, 2, 6), calories: 120),
    ];
    final stats = WorkoutStats.of(logs, now);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: WorkoutStatsCard(stats: stats, now: now))),
    ));

    expect(find.text('Minggu ini'), findsOneWidget);
    expect(find.text('Bulan ini'), findsOneWidget);
    expect(find.text('1 sesi · 90 menit · 700 kkal · 10 km'), findsOneWidget);
    expect(find.text('2 sesi · 120 menit · 820 kkal · 10 km'), findsOneWidget);
    expect(find.text('Target WHO tercapai di 1 dari 8 minggu terakhir.'), findsOneWidget);
    expect(find.text('Sesi terlama'), findsOneWidget);
    expect(find.text('Jarak terjauh'), findsOneWidget);
    expect(find.text('Minggu teraktif'), findsOneWidget);
    expect(find.text('Paling sering'), findsOneWidget);
    expect(find.text('Kini'), findsOneWidget);
  });
}
