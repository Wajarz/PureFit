import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/profile/domain/user_profile.dart';

UserProfile _p({
  String gender = 'male',
  double height = 175,
  int age = 30,
  double weight = 96,
  String activity = 'lightly_active',
  String goal = 'weight_loss',
  double target = 70,
  int weeks = 32,
  List<String> conditions = const [],
}) =>
    UserProfile(
      name: 'Uji',
      age: age,
      gender: gender,
      heightCm: height,
      currentWeightKg: weight,
      activityLevel: activity,
      goalType: goal,
      targetWeightKg: target,
      targetWeeks: weeks,
      healthConditions: conditions,
    );

int _weeks(UserProfile p) =>
    ((p.currentWeightKg - p.targetWeightKg).abs() /
            ((p.tdee - p.dailyCalorieTarget).abs() * 7 / 7700))
        .ceil();

void main() {
  test('turun 96 -> 70 kg: perkiraan 58 minggu, 32 minggu terlalu singkat', () {
    final p = _p();
    expect(p.tdee - p.dailyCalorieTarget, closeTo(500, 1)); // target dibulatkan (round), selisih < 1 kkal
    expect(p.estimatedWeeksToTarget, 58);
    expect(p.estimatedWeeksToTarget, _weeks(p));
    expect(p.targetWeeksTooShort, isTrue);
  });

  test('target 60 minggu cukup', () {
    expect(_p(weeks: 60).targetWeeksTooShort, isFalse);
  });

  test('maintain dan arah tidak cocok -> null', () {
    expect(_p(goal: 'maintain').estimatedWeeksToTarget, isNull);
    expect(_p(target: 100).estimatedWeeksToTarget, isNull);
    expect(_p(goal: 'weight_gain', target: 90).estimatedWeeksToTarget, isNull);
    expect(_p(target: 96).estimatedWeeksToTarget, isNull);
    expect(_p(target: 100).targetWeeksTooShort, isFalse);
  });

  test('naik 60 -> 65 kg memakai surplus 500', () {
    final p = _p(goal: 'weight_gain', weight: 60, target: 65, weeks: 4);
    expect(p.tdee - p.dailyCalorieTarget, closeTo(-500, 1));
    expect(p.estimatedWeeksToTarget, _weeks(p));
    expect(p.estimatedWeeksToTarget, isNotNull);
    expect(p.targetWeeksTooShort, isTrue);
  });

  test('batas minimum 1200 membuat defisit nyata < 500', () {
    final p = _p(
        gender: 'female', height: 150, age: 50, weight: 50,
        activity: 'sedentary', target: 45, weeks: 4);
    expect(p.dailyCalorieTarget, 1200);
    final deficit = p.tdee - 1200;
    expect(deficit, lessThan(500));
    expect(deficit, greaterThan(0));
    expect(p.estimatedWeeksToTarget, (5 / (deficit * 7 / 7700)).ceil());
  });

  test('hamil/menyusui: tanpa defisit, target = TDEE', () {
    final p = _p(gender: 'female', conditions: ['Hamil/menyusui']);
    expect(p.dailyCalorieTarget, p.tdee.round());
    expect(p.estimatedWeeksToTarget, isNull);
    expect(_p(gender: 'female').dailyCalorieTarget, p.tdee.round() - 500);
    final gain = _p(gender: 'female', goal: 'weight_gain', target: 100, conditions: ['Hamil/menyusui']);
    expect(gain.dailyCalorieTarget, gain.tdee.round() + 500);
  });

  test('hamil/menyusui, tubuh kecil: tetap minimal 1200', () {
    final p = _p(
        gender: 'female', height: 140, age: 60, weight: 40,
        activity: 'sedentary', target: 38, conditions: ['Hamil/menyusui']);
    expect(p.dailyCalorieTarget, 1200);
  });

  test('pria 60 kg ekstra aktif naik berat: protein maks 120 g', () {
    final p = _p(weight: 60, activity: 'extra_active', goal: 'weight_gain', target: 65);
    expect(p.macroTargets['protein'], lessThanOrEqualTo(120));
  });
}
