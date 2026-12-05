import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/workout_tracker/domain/workout_stats.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';

WorkoutSession _s(
  DateTime date, {
  String type = 'running',
  double min = 30,
  double km = 5,
  String source = 'gps',
  List<int>? splits,
}) => WorkoutSession(
  id: '$date$type$km$source',
  type: type,
  durationMinutes: min,
  distanceKm: km,
  calories: 100,
  date: date,
  source: source,
  splitSeconds: splits,
);

void main() {
  // 2026-12-02 = Rabu.
  final now = DateTime(2026, 12, 2, 10);

  test('batas minggu: Minggu 23:59 masuk, Senin 00:00 berikutnya tidak', () {
    final from = weekStart(now);
    expect(from, DateTime(2026, 11, 30));
    final to = DateTime(2026, 12, 7);
    final h = [
      _s(DateTime(2026, 11, 29, 23, 59)),
      _s(DateTime(2026, 11, 30)),
      _s(DateTime(2026, 12, 6, 23, 59)),
      _s(DateTime(2026, 12, 7)),
    ];
    expect(totals(h, from, to).sessions, 2);
  });

  test('total bulan', () {
    final h = [
      _s(DateTime(2026, 11, 30, 23)),
      _s(DateTime(2026, 12, 1), km: 3, min: 20),
      _s(DateTime(2026, 12, 31, 23), km: 2, min: 10),
      _s(DateTime(2027, 1, 1)),
    ];
    final t = totals(h, monthStart(now), DateTime(2027, 1));
    expect((t.sessions, t.km, t.minutes, t.kcal), (2, 5.0, 30.0, 200.0));
  });

  test('rekor mengabaikan sesi manual dan demo', () {
    final r = records([
      _s(now, source: 'manual', km: 42),
      _s(now, source: 'demo', km: 42, splits: [100]),
      _s(now, km: 5, splits: [330, 300]),
      _s(now, km: 8, min: 48),
      _s(now, type: 'cycling', km: 20),
    ]);
    expect(r.longestKm['running'], 8);
    expect(r.longestKm['cycling'], 20);
    expect(r.fastestKmSeconds, 300);
    expect(r.bestPace['running'], 6); // 30/5 = 6, 48/8 = 6
    expect(r.bestPace.containsKey('cycling'), isFalse);
    expect(records([_s(now, source: 'manual')]).isEmpty, isTrue);
  });

  test('pace rekor butuh jarak minimal 1 km', () {
    final r = records([_s(now, km: 0.9, min: 3), _s(now, km: 1, min: 7)]);
    expect(r.bestPace['running'], 7);
  });
}
