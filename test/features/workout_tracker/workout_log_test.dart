import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/engine/exercise_advisor.dart';
import 'package:purefit/features/workout_tracker/domain/workout_log.dart';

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
}
