import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/calorie_tracker/domain/food_history.dart';
import 'package:purefit/features/calorie_tracker/domain/food_merge.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';

FoodEntry e(
  String id,
  String name, {
  int calories = 200,
  int protein = 4,
  String meal = 'makan_siang',
  DateTime? time,
  double? amount = 150,
  String? unit = 'g',
  String? foodItemId,
  int servings = 1,
}) =>
    FoodEntry(
      id: id,
      name: name,
      calories: calories,
      protein: protein,
      carbs: 40,
      fat: 1,
      mealType: meal,
      time: time ?? DateTime(2026, 12, 10, 12),
      amount: amount,
      unit: unit,
      foodItemId: foodItemId,
      servings: servings,
    );

void main() {
  group('findMergeTarget', () {
    final existing = e('a', 'Nasi putih');

    test('nama sama (abaikan huruf besar & spasi) dengan gizi sama: digabung', () {
      expect(findMergeTarget(e('b', '  nasi  PUTIH '), [existing])?.id, 'a');
    });

    test('foodItemId sama: digabung', () {
      final a = e('a', 'Nasi putih', foodItemId: 'f1');
      expect(findMergeTarget(e('b', 'Nasi putih', foodItemId: 'f1'), [a])?.id, 'a');
      expect(findMergeTarget(e('b', 'Nasi putih', foodItemId: 'f2'), [a]), isNull);
    });

    test('berat berbeda: terpisah', () {
      expect(findMergeTarget(e('b', 'Nasi putih', amount: 100), [existing]), isNull);
      expect(findMergeTarget(e('b', 'Nasi putih', unit: 'ml'), [existing]), isNull);
    });

    test('waktu makan berbeda: terpisah', () {
      expect(findMergeTarget(e('b', 'Nasi putih', meal: 'makan_malam'), [existing]), isNull);
    });

    test('hari berbeda: terpisah', () {
      expect(findMergeTarget(e('b', 'Nasi putih', time: DateTime(2026, 12, 11, 12)), [existing]), isNull);
    });

    test('kalori/makro per porsi berbeda: terpisah', () {
      expect(findMergeTarget(e('b', 'Nasi putih', calories: 260), [existing]), isNull);
      expect(findMergeTarget(e('b', 'Nasi putih', protein: 9), [existing]), isNull);
    });

    test('porsi per porsi dibandingkan pada baris ×N', () {
      final doubled = mergeInto(e('a', 'Nasi putih'), e('x', 'Nasi putih'));
      expect(findMergeTarget(e('b', 'Nasi putih'), [doubled])?.id, 'a');
    });

    test('batas 20 porsi', () {
      final full = e('a', 'Nasi putih').withServings(20);
      expect(findMergeTarget(e('b', 'Nasi putih'), [full]), isNull);
    });
  });

  test('mergeInto menjumlahkan total dan porsi; splitEntry membagi rata', () {
    final merged = mergeInto(e('a', 'Nasi putih', calories: 201), e('b', 'Nasi putih', calories: 201));
    expect(merged.servings, 2);
    expect(merged.calories, 402);
    expect(servingText(merged), '150 g ×2');
    final parts = splitEntry(merged.copyWith(calories: 401), idFor: (i) => 'x$i');
    expect(parts.map((p) => p.servings), [1, 1]);
    expect(parts.fold(0, (s, p) => s + p.calories), 401);
    expect(parts.map((p) => p.id), ['a', 'x1']);
  });

  group('TrackingNotifier: gabung, batalkan, porsi, pisahkan', () {
    late TrackingNotifier notifier;

    setUp(() => notifier = TrackingNotifier(TrackingState(date: DateTime.now())));
    tearDown(() => notifier.dispose());

    FoodAddResult add() => notifier.addFoodLog(
          name: 'Nasi putih',
          calories: 200,
          protein: 4,
          carbs: 40,
          fat: 1,
          mealType: 'makan_siang',
          amount: 150,
          unit: 'g',
        );

    test('yang sama digabung jadi ×2, Batalkan mengembalikan', () {
      add();
      final second = add();
      expect(second.merged, isTrue);
      expect(notifier.state.foodLogs, hasLength(1));
      expect(notifier.state.foodLogs.single.servings, 2);
      expect(notifier.state.consumedCalories, 400);
      notifier.undoMerge(second);
      expect(notifier.state.foodLogs.single.servings, 1);
      expect(notifier.state.consumedCalories, 200);
    });

    test('tombol − / + dan Pisahkan', () {
      final id = add().entry.id;
      notifier.setServings(id, 3);
      expect(notifier.state.foodLogs.single.calories, 600);
      notifier.splitFoodLog(id);
      expect(notifier.state.foodLogs, hasLength(3));
      expect(notifier.state.consumedCalories, 600);
    });

    test('merge: false selalu baris baru', () {
      add();
      notifier.addFoodLog(name: 'Nasi putih', calories: 200, mealType: 'makan_siang', merge: false);
      expect(notifier.state.foodLogs, hasLength(2));
    });
  });

  group('ringkasan hari & batas 3 per waktu makan', () {
    final today = DateTime(2026, 12, 10);

    test('daySummaryRows: status ±10% target, hari kosong tetap tampil', () {
      final entries = [
        e('a', 'Nasi', calories: 1650, time: DateTime(2026, 12, 10, 12)),
        e('b', 'Mi', calories: 2000, time: DateTime(2026, 12, 9, 12)),
        e('c', 'Roti', calories: 900, time: DateTime(2026, 12, 8, 7)),
      ];
      final rows = daySummaryRows(entries, from: today, days: 4, targetCalories: 1700);
      expect(rows.map((r) => r.day), [today, DateTime(2026, 12, 9), DateTime(2026, 12, 8), DateTime(2026, 12, 7)]);
      expect(rows.map((r) => r.status), [DayStatus.onTarget, DayStatus.over, DayStatus.under, DayStatus.empty]);
      expect(rows[1].statusLabel, 'Lewat 300 kkal');
      expect(rows[2].statusLabel, 'Kurang 800 kkal');
      expect(rows[3].statusLabel, 'Tidak dicatat');
    });

    test('batas toleransi tepat 10%', () {
      expect(dayStatus(1870, 1, 1700), DayStatus.onTarget);
      expect(dayStatus(1871, 1, 1700), DayStatus.over);
      expect(dayStatus(1530, 1, 1700), DayStatus.onTarget);
      expect(dayStatus(0, 0, 1700), DayStatus.empty);
    });

    test('visibleEntries: maks 3 lalu "+N lainnya"', () {
      final list = [for (var i = 0; i < 5; i++) e('$i', 'Makanan $i')];
      final v = visibleEntries(list);
      expect(v.shown, hasLength(3));
      expect(v.hidden, 2);
      expect(visibleEntries(list.take(3).toList()).hidden, 0);
    });

    test('label tanggal ringkas', () {
      expect(shortDayLabel(DateTime(2026, 12, 5), today: today), 'Sab, 5 Des');
      expect(shortDayLabel(DateTime(2025, 12, 5), today: today), 'Jum, 5 Des 2025');
    });
  });
}
