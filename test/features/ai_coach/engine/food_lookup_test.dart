import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/domain/chat_message.dart';
import 'package:purefit/features/ai_coach/engine/food_lookup.dart';
import 'package:purefit/features/ai_coach/engine/seeded_random.dart';

void main() {
  group('findFood', () {
    test('nama persis, alias, dan kecocokan terpanjang', () {
      expect(findFood('Nasi Putih')?.id, 'nasi_putih');
      expect(findFood('nasi')?.id, 'nasi_putih');
      expect(findFood('tempe goreng 2 potong')?.id, 'tempe_goreng');
      expect(findFood('nasi goreng spesial')?.id, 'nasi_goreng');
      expect(findFood('zzz makanan fiktif'), isNull);
      expect(findFood('   '), isNull);
    });

    test('gizi dihitung dari gram, tanpa gram pakai porsi standar', () {
      final rice = lookupNutrition('nasi putih', amount: 200)!;
      expect(rice.nutrition.calories.round(), 360);
      final standard = lookupNutrition('nasi putih')!;
      expect(standard.amount, 150);
      expect(standard.toJson()['kalori_kkal'], 270);
      expect(standard.toJson()['sumber'], contains('TKPI'));
    });
  });

  group('SeededRandom', () {
    test('seed sama memberi urutan sama, nilai dalam rentang', () {
      final a = SeededRandom(7);
      final b = SeededRandom(7);
      for (var i = 0; i < 100; i++) {
        final x = a.nextInt(3);
        expect(x, b.nextInt(3));
        expect(x, inInclusiveRange(0, 2));
      }
      expect(SeededRandom(0).nextDouble(), inInclusiveRange(0, 1));
      expect(() => SeededRandom(1).nextInt(0), throwsRangeError);
    });
  });

  group('CoachSnapshot.recentWorkouts', () {
    test('hanya 7 hari terakhir, terbaru dulu, angka dibulatkan', () {
      final now = DateTime(2026, 12, 4, 18);
      final workouts = CoachSnapshot.recentWorkouts([
        (type: 'running', minutes: 30.4, calories: 250.6, date: now.subtract(const Duration(days: 1))),
        (type: 'walking', minutes: 20, calories: 80, date: now.subtract(const Duration(days: 10))),
        (type: 'gym', minutes: 45, calories: 200, date: now.subtract(const Duration(hours: 2))),
        (type: 'walking', minutes: 0, calories: 0, date: now),
      ], now);
      expect(workouts.map((w) => w.type), ['gym', 'running']);
      expect(workouts.last.minutes, 30);
      expect(workouts.last.calories, 251);
      final json = CoachSnapshot(
        waterMl: 1000,
        burnedCalories: 200,
        timezoneOffsetMinutes: 420,
        workouts: workouts,
      ).toJson();
      expect((json['workouts_7d'] as List).length, 2);
      expect((json['workouts_7d'] as List).first['date'], endsWith('Z'));
    });
  });
}
