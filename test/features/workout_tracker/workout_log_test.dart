import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/engine/exercise_advisor.dart';
import 'package:purefit/features/workout_tracker/data/workout_repository.dart';
import 'package:purefit/features/workout_tracker/domain/workout_log.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';

WorkoutLog log(String activityId, int minutes, DateTime at, {int calories = 100}) => WorkoutLog(
      id: '',
      activityId: activityId,
      activityName: activityById(activityId).name,
      minutes: minutes,
      calories: calories,
      loggedAt: at,
    );

void main() {
  final now = DateTime(2026, 12, 10, 18); // Kamis

  group('checkWorkoutInput', () {
    test('durasi wajib 1–300 menit, peringatan di atas 180', () {
      expect(checkWorkoutInput(minutes: null, loggedAt: now, now: now).ok, isFalse);
      expect(checkWorkoutInput(minutes: 0, loggedAt: now, now: now).ok, isFalse);
      expect(checkWorkoutInput(minutes: 301, loggedAt: now, now: now).ok, isFalse);
      final long = checkWorkoutInput(minutes: 200, loggedAt: now, now: now);
      expect(long.ok, isTrue);
      expect(long.warning, isNotNull);
    });

    test('jarak, kalori, dan waktu masa depan', () {
      expect(checkWorkoutInput(minutes: 30, distanceKm: 0, loggedAt: now, now: now).ok, isFalse);
      expect(checkWorkoutInput(minutes: 30, calories: 6000, loggedAt: now, now: now).ok, isFalse);
      expect(
        checkWorkoutInput(minutes: 30, loggedAt: now.add(const Duration(hours: 1)), now: now).ok,
        isFalse,
      );
    });
  });

  test('kalori memakai berat badan pengguna (MET × kg × jam)', () {
    final jogging = activityById('jogging');
    expect(burnedCalories(jogging, weightKg: 60, minutes: 30), (jogging.met * 60 * 0.5).round());
    expect(burnedCalories(jogging, weightKg: 80, minutes: 30), greaterThan(burnedCalories(jogging, weightKg: 60, minutes: 30)));
    expect(activityById('tidak_ada').id, otherActivity.id);
  });

  test('ringkasan minggu: menuju 150 menit WHO, berat dihitung 2×', () {
    final logs = [
      log('jalan_cepat', 30, DateTime(2026, 12, 7, 6)), // Senin minggu ini
      log('jogging', 20, DateTime(2026, 12, 9, 6)),
      log('jalan_santai', 40, DateTime(2026, 12, 10, 6)),
      log('jalan_cepat', 60, DateTime(2026, 12, 6, 6)), // Minggu lalu
    ];
    final summary = WorkoutWeekSummary.of(logs, now);
    expect(startOfWeek(now), DateTime(2026, 12, 7));
    expect(summary.sessions, 3);
    expect(summary.minutes, 90);
    final jogging = activityById('jogging');
    final expected = 30 + (jogging.intensity == Intensity.berat ? 40 : 20);
    expect(summary.moderateMinutes, expected);
    expect(summary.remaining, 150 - expected);
  });

  group('WorkoutNotifier', () {
    late InMemoryWorkoutRepository repository;
    late WorkoutNotifier notifier;

    setUp(() {
      repository = InMemoryWorkoutRepository();
      notifier = WorkoutNotifier(repository: repository, now: () => now);
    });
    tearDown(() => notifier.dispose());

    test('tambah tersimpan dan masuk kalori terbakar hari itu', () async {
      await notifier.add(log('jalan_cepat', 30, now, calories: 150));
      expect(repository.logs, hasLength(1));
      expect(notifier.state.caloriesOn(now), 150);
      expect(notifier.state.caloriesOn(now.subtract(const Duration(days: 1))), 0);
    });

    test('edit dan hapus dengan Batalkan', () async {
      final saved = await notifier.add(log('jalan_cepat', 30, now, calories: 150));
      await notifier.update(saved.copyWith(minutes: 45, calories: 220));
      expect(notifier.state.caloriesOn(now), 220);

      final hidden = notifier.hide(saved.id)!;
      expect(notifier.state.logs, isEmpty);
      notifier.restore(hidden);
      expect(notifier.state.logs, hasLength(1));

      notifier.hide(saved.id);
      await notifier.commitDelete(hidden);
      expect(repository.logs, isEmpty);
    });

    test('dimuat ulang dari server', () async {
      repository.logs.add(log('yoga', 20, DateTime(2026, 12, 9, 7)).copyWith(id: 'w1'));
      await notifier.load();
      expect(notifier.state.logs.single.id, 'w1');
    });
  });
}
