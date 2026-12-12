import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/engine/exercise_advisor.dart';

void main() {
  test('kalori terbakar = MET × kg × jam', () {
    final brisk = exerciseActivities.firstWhere((a) => a.id == 'jalan_cepat');
    // 4,3 × 60 kg × 0,5 jam = 129.
    expect(burnedCalories(brisk, weightKg: 60, minutes: 30), 129);
    expect(burnedCalories(brisk, weightKg: 60, minutes: 0), 0);
  });

  test('findActivity memilih kecocokan terpanjang', () {
    expect(findActivity('jalan cepat 30 menit')?.id, 'jalan_cepat');
    expect(findActivity('jalan kaki sore')?.id, 'jalan_santai');
    expect(findActivity('lari pagi')?.id, 'jogging');
    expect(findActivity('gowes santai')?.id, 'bersepeda_santai');
    expect(findActivity('main catur'), isNull);
  });

  test('jadwal mingguan memenuhi WHO: ≥150 menit sedang + kekuatan 2×', () {
    for (final level in ['sedentary', 'lightly_active', 'moderately_active', 'very_active']) {
      final plan = ExerciseAdvisor.weeklyPlan(
        weightKg: 65, activityLevel: level, goalType: 'weight_loss',
      );
      expect(plan.meetsWho, isTrue, reason: level);
      expect(plan.moderateMinutes, greaterThanOrEqualTo(ExerciseAdvisor.whoMinimumMinutes));
      expect(plan.strengthDays, greaterThanOrEqualTo(2));
      expect(plan.days, hasLength(7));
    }
  });

  test('waktu terbatas memakai intensitas berat agar tetap memenuhi WHO', () {
    final plan = ExerciseAdvisor.weeklyPlan(
      weightKg: 65, activityLevel: 'sedentary', goalType: 'maintain', minutesPerDay: 25,
    );
    expect(plan.days.expand((d) => d.sessions).any((s) => s.activity.intensity == Intensity.berat),
        isTrue);
    expect(plan.meetsWho, isTrue);
  });

  test('waktu sangat sedikit memberi catatan, bukan memaksa', () {
    final plan = ExerciseAdvisor.weeklyPlan(
      weightKg: 65, activityLevel: 'sedentary', goalType: 'maintain', minutesPerDay: 10,
    );
    expect(plan.meetsWho, isFalse);
    expect(plan.notes.any((n) => n.contains('150 menit')), isTrue);
  });

  test('progresi sekitar 10% per minggu, maksimal 300 menit', () {
    final base = ExerciseAdvisor.targetMinutes(activityLevel: 'sedentary', goalType: 'maintain');
    final week1 = ExerciseAdvisor.targetMinutes(
        activityLevel: 'sedentary', goalType: 'maintain', consistentWeeks: 1);
    expect(base, 150);
    expect(week1, 165);
    expect(
      ExerciseAdvisor.targetMinutes(
          activityLevel: 'sedentary', goalType: 'maintain', consistentWeeks: 20),
      ExerciseAdvisor.whoExtraMinutes,
    );
  });

  test('alat yang tidak dimiliki tidak disarankan', () {
    final plan = ExerciseAdvisor.weeklyPlan(
      weightKg: 70, activityLevel: 'lightly_active', goalType: 'weight_loss', minutesPerDay: 30,
    );
    final used = plan.days.expand((d) => d.sessions).map((s) => s.activity.equipment);
    expect(used.whereType<String>(), isEmpty);
  });

  test('kondisi kesehatan menambah saran konsultasi dokter', () {
    final plan = ExerciseAdvisor.weeklyPlan(
      weightKg: 70, activityLevel: 'sedentary', goalType: 'weight_loss',
      healthConditions: ['Hipertensi'],
    );
    expect(plan.notes.any((n) => n.contains('dokter')), isTrue);
  });
}
