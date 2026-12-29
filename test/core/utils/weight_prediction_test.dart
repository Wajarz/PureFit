import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/utils/weight_prediction.dart';

void main() {
  group('WeightPredictionModel Tests', () {
    test('BMR calculation for male should be correct', () {
      // Weight 70kg, Height 170cm, Age 25, Male
      // (10*70) + (6.25*170) - (5*25) + 5 = 1642.5
      final bmr = WeightPredictionModel.calculateBMR(
        weight: 70, height: 170, age: 25, gender: 'male',
      );
      expect(bmr, 1642.5);
    });

    test('TDEE calculation for moderately active should be correct', () {
      final bmr = 1642.5;
      final tdee = WeightPredictionModel.calculateTDEE(bmr, 'moderately_active');
      expect(tdee, 1642.5 * 1.55);
    });

    test('Adaptive TDEE when weight loss matches expectation', () {
      // User: TDEE 2500, makan 2000/hari selama 7 hari.
      // Defisit = 500 * 7 = 3500 kcal.
      // Expected weight loss = 3500 / 7700 ≈ 0.4545 kg.
      // Jika penurunan berat badan persis sesuai ekspektasi,
      // koreksi TDEE seharusnya mendekati nol.
      const expectedLoss = 3500 / 7700;
      final adaptiveTDEE = WeightPredictionModel.calculateAdaptiveTDEE(
        currentTDEE: 2500.0,
        caloriesIn: 2000.0 * 7,
        previousWeight: 80.0,
        currentWeight: 80.0 - expectedLoss,
        daysPassed: 7,
      );

      expect(adaptiveTDEE, closeTo(2500.0, 0.01));
    });

    test('Adaptive TDEE turun ketika penurunan berat lebih lambat dari ekspektasi',
        () {
      // Turun hanya 0.2 kg padahal ekspektasi 0.4545 kg.
      // Artinya TDEE aktual lebih rendah dari perkiraan awal.
      final adaptiveTDEE = WeightPredictionModel.calculateAdaptiveTDEE(
        currentTDEE: 2500.0,
        caloriesIn: 2000.0 * 7,
        previousWeight: 80.0,
        currentWeight: 79.8,
        daysPassed: 7,
      );

      expect(adaptiveTDEE, lessThan(2500.0));
    });

    test('Prediksi weight 4 minggu defisit kalori', () {
      final predictions = WeightPredictionModel.predictWeight(
        currentWeight: 80.0,
        adaptiveTDEE: 2500.0,
        dailyCaloriesIn: 2000.0, // Defisit 500/hari
        weeks: 4,
      );

      // Harus memiliki 28 hari data
      expect(predictions.length, 28);
      // Prediksi awal harus menurun dari 80.0
      expect(predictions.first, lessThan(80.0));
    });
  });

  group('TDEE adaptif berbasis tren', () {
    final now = DateTime(2026, 12, 4, 20);
    const formula = 2400.0;
    const target = 1900.0;

    DateTime day(int k) => DateTime(2026, 12, 4).subtract(Duration(days: k));
    ({DateTime date, double weightKg}) w(int k, double kg, [int hour = 7]) =>
        (date: day(k).add(Duration(hours: hour)), weightKg: kg);
    List<({DateTime date, double weightKg})> trend(double slope, {double Function(int k)? extra}) => [
          for (var k = 21; k >= 0; k--) w(k, 90 + slope * (21 - k) + (extra?.call(k) ?? 0)),
        ];
    Map<DateTime, int> intake(int from, int to, [int kcal = 1900]) => {
          for (var k = from; k >= to; k--) day(k): kcal,
        };
    AdaptiveTdee run(List<({DateTime date, double weightKg})> ws, Map<DateTime, int> in_) =>
        WeightPredictionModel.estimateAdaptiveTdee(
          formulaTdee: formula,
          weighIns: ws,
          dailyIntake: in_,
          targetIntake: target,
          now: now,
        );

    test('konsisten: slope -0.05 kg/hari -> TDEE 2285', () {
      final r = run(trend(-0.05), intake(21, 1));
      expect(r.isAdaptive, isTrue);
      expect(r.tdee, closeTo(2285, 1));
      final ref = WeightPredictionModel.referenceIntake(
        dailyIntake: intake(21, 1),
        targetIntake: target,
        now: now,
      );
      expect(ref.kcal, 1900);
      expect(ref.fromLogs, isTrue);
      expect((ref.kcal - r.tdee) * 7 / 7700, closeTo(-0.35, 0.001));
    });

    test('dua timbangan sehari yang sama: yang terakhir menang', () {
      double base(int k) => 90 - 0.05 * (21 - k);
      final twice = [
        ...trend(-0.05).where((e) => e.date != day(10).add(const Duration(hours: 7))),
        w(10, base(10), 8),
        w(10, base(10) + 0.4, 9),
      ];
      final once = [
        ...trend(-0.05).where((e) => e.date != day(10).add(const Duration(hours: 7))),
        w(10, base(10) + 0.4, 9),
      ];
      final a = run(twice, intake(21, 1));
      final b = run(once, intake(21, 1));
      expect(a.tdee, closeTo(b.tdee, 0.001));
      final few = run([w(20, 80), w(0, 80, 6), w(0, 80, 7), w(0, 80, 8)], intake(21, 1));
      expect(few.isAdaptive, isFalse);
    });

    test('F16: 88 -> 96 kg dalam sehari tidak mengadaptasi', () {
      final r = run([w(1, 88.0), w(0, 96.0)], intake(21, 1));
      expect(r.isAdaptive, isFalse);
      expect(r.tdee, formula);
      expect(r.daysNeeded, greaterThan(0));
    });

    test('+8 kg sehari setelah riwayat cukup: jendela mulai ulang', () {
      final ws = [for (var k = 21; k >= 1; k--) w(k, 88.0), w(0, 96.0)];
      final r = run(ws, intake(21, 1));
      expect(r.isAdaptive, isFalse);
      expect(r.tdee, formula);
    });

    test('lonjakan 0.5 kg satu hari tidak menggeser TDEE jauh', () {
      final clean = run(trend(-0.05), intake(21, 1));
      final spike = run(trend(-0.05, extra: (k) => k == 5 ? 0.5 : 0), intake(21, 1));
      expect(spike.isAdaptive, isTrue);
      expect((spike.tdee - clean.tdee).abs(), lessThan(150));
    });

    test('hari tercatat terlalu sedikit', () {
      final r = run(trend(-0.05), intake(5, 1));
      expect(r.isAdaptive, isFalse);
      expect(r.tdee, formula);
      expect(r.daysNeeded, 2);
    });

    test('hari tidak lengkap (<50% target) diabaikan', () {
      final in_ = {...intake(21, 15, 500), ...intake(14, 1)};
      final r = run(trend(-0.05), in_);
      expect(r.isAdaptive, isTrue);
      expect(r.tdee, closeTo(2285, 1));
    });

    test('koreksi dibatasi +/- 500 kkal', () {
      final r = run(trend(-0.3), intake(21, 1));
      expect(r.tdee, formula + 500);
    });

    test('rentang tren terlalu pendek', () {
      final r = run([w(10, 80), w(7, 80), w(3, 80), w(0, 80)], intake(21, 1));
      expect(r.isAdaptive, isFalse);
      expect(r.daysNeeded, 4);
    });

    test('timbangan lama (>28 hari) diabaikan', () {
      final r = run([w(40, 80), w(35, 80), w(30, 80), w(2, 80), w(0, 80)], intake(21, 1));
      expect(r.isAdaptive, isFalse);
    });

    test('referenceIntake: butuh 3 hari lengkap dan hari ini tidak dihitung', () {
      final few = WeightPredictionModel.referenceIntake(
        dailyIntake: {day(1): 1800, day(2): 1800, day(3): 300},
        targetIntake: target,
        now: now,
      );
      expect(few.kcal, target);
      expect(few.fromLogs, isFalse);

      final ok = WeightPredictionModel.referenceIntake(
        dailyIntake: {day(1): 1800, day(2): 1800, day(3): 1800, day(0): 5000},
        targetIntake: target,
        now: now,
      );
      expect(ok.kcal, 1800);
      expect(ok.fromLogs, isTrue);
    });
  });

  test('isImplausibleJump: batas 2 kg + 0,2 kg per hari', () {
    expect(WeightPredictionModel.isImplausibleJump(88, 96, 1), isTrue);
    expect(WeightPredictionModel.isImplausibleJump(88, 88.5, 0), isFalse);
    expect(WeightPredictionModel.isImplausibleJump(88, 90.1, 0), isTrue);
    expect(WeightPredictionModel.isImplausibleJump(88, 90, 0), isFalse);
    expect(WeightPredictionModel.isImplausibleJump(80, 84, 14), isFalse);
    expect(WeightPredictionModel.isImplausibleJump(80, 85, 14), isTrue);
  });
}
