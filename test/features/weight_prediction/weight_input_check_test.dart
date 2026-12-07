import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/weight_prediction/domain/weight_input_check.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';

WeightEntry w(String id, double kg, DateTime date) => WeightEntry(id: id, weightKg: kg, date: date);

void main() {
  final now = DateTime(2026, 12, 10, 8);

  group('checkWeightInput', () {
    test('di luar rentang 30–300 kg ditolak', () {
      expect(checkWeightInput(29.9, now, const [], now: now).kind, WeightCheckKind.outOfRange);
      expect(checkWeightInput(300.1, now, const [], now: now).kind, WeightCheckKind.outOfRange);
      expect(checkWeightInput(double.nan, now, const [], now: now).kind, WeightCheckKind.outOfRange);
      expect(checkWeightInput(30, now, const [], now: now).kind, WeightCheckKind.ok);
    });

    test('tanggal masa depan ditolak', () {
      final result = checkWeightInput(70, DateTime(2026, 12, 11, 7), const [], now: now);
      expect(result.kind, WeightCheckKind.futureDate);
      expect(result.canSave, isFalse);
    });

    test('lebih dari 5 kali simpan dalam semenit: dibatasi', () {
      final saves = [for (var i = 0; i < 5; i++) now.subtract(Duration(seconds: 5 * i))];
      expect(checkWeightInput(70, now, const [], now: now, recentSaves: saves).kind, WeightCheckKind.rateLimited);
      final old = [for (var i = 0; i < 5; i++) now.subtract(Duration(minutes: 2, seconds: i))];
      expect(checkWeightInput(70, now, const [], now: now, recentSaves: old).kind, WeightCheckKind.ok);
      expect(WeightRules.cooldown, const Duration(seconds: 30));
    });

    test('nilai sama di hari yang sama: info, tidak disimpan', () {
      final entries = [w('a', 70.0, DateTime(2026, 12, 10, 7))];
      final result = checkWeightInput(70.04, now, entries, now: now);
      expect(result.kind, WeightCheckKind.duplicate);
      expect(result.message, contains('hari ini'));
      // Hari berbeda: boleh.
      expect(checkWeightInput(70, now, [w('a', 70, DateTime(2026, 12, 9, 7))], now: now).kind, WeightCheckKind.ok);
    });

    test('lebih dari 3 catatan sehari: tawarkan ganti yang terakhir', () {
      final entries = [
        w('a', 70.0, DateTime(2026, 12, 10, 6)),
        w('b', 70.2, DateTime(2026, 12, 10, 7)),
        w('c', 70.4, DateTime(2026, 12, 10, 7, 30)),
      ];
      final result = checkWeightInput(70.6, now, entries, now: now);
      expect(result.kind, WeightCheckKind.tooManyToday);
      expect(result.replaceCandidate?.id, 'c');
      expect(result.needsConfirmation, isTrue);
    });

    test('lonjakan > 2 kg/hari: minta konfirmasi', () {
      final entries = [w('a', 70, DateTime(2026, 12, 9, 7))];
      final result = checkWeightInput(72.5, now, entries, now: now);
      expect(result.kind, WeightCheckKind.bigJump);
      expect(result.message, 'Berat berubah 2,5 kg dalam 1 hari. Yakin angkanya benar?');
      expect(result.days, 1);
      expect(result.deltaKg, closeTo(2.5, 0.001));
    });

    test('lonjakan > 5% dalam 7 hari: minta konfirmasi', () {
      // 6 hari, 4 kg dari 70 kg = 5,7% (di bawah 2 kg/hari, tapi di atas 5%).
      final entries = [w('a', 70, DateTime(2026, 12, 4, 7))];
      expect(checkWeightInput(66, now, entries, now: now).kind, WeightCheckKind.bigJump);
      // 3 kg dalam 6 hari (4,3%): wajar.
      expect(checkWeightInput(67, now, entries, now: now).kind, WeightCheckKind.ok);
    });

    test('lebih dari 7 hari: hanya batas 2 kg/hari', () {
      final entries = [w('a', 70, DateTime(2026, 11, 20, 7))];
      expect(checkWeightInput(64, now, entries, now: now).kind, WeightCheckKind.ok);
    });

    test('dibandingkan dengan catatan terdekat (juga untuk tanggal lampau)', () {
      final entries = [w('a', 80, DateTime(2026, 11, 1, 7)), w('b', 70, DateTime(2026, 12, 9, 7))];
      expect(checkWeightInput(70.5, DateTime(2026, 12, 8, 7), entries, now: now).kind, WeightCheckKind.ok);
    });
  });

  group('dailyWeights', () {
    test('satu angka per hari: catatan pagi pertama, selain itu rata-rata', () {
      final entries = [
        w('a', 71, DateTime(2026, 12, 9, 20)),
        w('b', 70, DateTime(2026, 12, 9, 6)),
        w('c', 70.5, DateTime(2026, 12, 9, 7)),
        w('d', 72, DateTime(2026, 12, 10, 13)),
        w('e', 73, DateTime(2026, 12, 10, 19)),
      ];
      final daily = dailyWeights(entries);
      expect(daily, hasLength(2));
      expect(daily[0].weightKg, 70);
      expect(daily[1].weightKg, 72.5);
    });
  });
}
