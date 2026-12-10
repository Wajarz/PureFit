import 'package:flutter_test/flutter_test.dart';

import 'package:purefit/features/calorie_tracker/data/food_log_repository.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';

void main() {
  group('Tracking Calorie State Tests', () {
    test('Initial state should have zero consumed and target set', () {
      final initial = TrackingState(date: DateTime.now());

      expect(initial.consumedCalories, 0);
      expect(initial.targetCalories, 2000);
      expect(initial.remainingCalories, 2000);
      expect(initial.waterMl, 0);
    });

    test('Adding food should update consumed, remaining, and macros', () {
      final notifier = TrackingNotifier(TrackingState(date: DateTime.now()));

      notifier.addFoodLog(
        name: 'Nasi ayam',
        calories: 500,
        mealType: 'sarapan',
        protein: 20,
        carbs: 50,
        fat: 20,
      );

      final state = notifier.state;
      expect(state.consumedCalories, 500);
      expect(state.remainingCalories, 1500);
      expect(state.macrosConsumed['protein'], 20);
      expect(state.macrosConsumed['carbs'], 50);
      expect(state.macrosConsumed['fat'], 20);
      expect(state.entriesForMeal('sarapan').length, 1);
    });

    test('Removing food should update consumed calories', () {
      final notifier = TrackingNotifier(TrackingState(date: DateTime.now()));

      notifier.addFoodLog(
        name: 'Nasi ayam',
        calories: 500,
        mealType: 'sarapan',
      );
      final id = notifier.state.foodLogs.first.id;
      notifier.removeFoodLog(id);

      expect(notifier.state.consumedCalories, 0);
      expect(notifier.state.foodLogs, isEmpty);
    });

    test('Adding water should update water ml', () {
      final notifier = TrackingNotifier(TrackingState(date: DateTime.now()));

      notifier.addWater(250);

      expect(notifier.state.waterMl, 250);
    });

    test('Makanan yang ditambah bersamaan (hasil pindai) punya id berbeda', () {
      final notifier = TrackingNotifier(TrackingState(date: DateTime.now()));

      for (var i = 0; i < 50; i++) {
        notifier.addFoodLog(name: 'Makanan $i', calories: 10, mealType: 'sarapan');
      }

      expect(notifier.state.foodLogs.map((e) => e.id).toSet().length, 50);
    });

    test('Burned calories should increase remaining calories', () {
      final notifier = TrackingNotifier(TrackingState(date: DateTime.now()));

      notifier.setBurnedCalories(300);

      expect(notifier.state.burnedCalories, 300);
      expect(notifier.state.remainingCalories, 2300);

      notifier.setBurnedCalories(-5);
      expect(notifier.state.burnedCalories, 0);
    });

    test('Raw progress keeps over-target value while visual progress clamps',
        () {
      final notifier = TrackingNotifier(
        TrackingState(date: DateTime.now(), targetCalories: 1000),
      );

      notifier.addFoodLog(
        name: 'Tes',
        calories: 1400,
        mealType: 'sarapan',
      );

      expect(notifier.state.rawCalorieProgress, 1.4);
      expect(notifier.state.calorieProgress, 1.0);
    });

    test('Catatan yang gagal tersimpan dikirim ulang saat dimuat ulang', () async {
      final repo = _FlakyRepository()..failInserts = 1;
      final notifier = TrackingNotifier(TrackingState(date: DateTime.now()), repository: repo);

      notifier.addFoodLog(name: 'Nasi', calories: 200, mealType: 'sarapan');
      await pumpEventQueue();
      expect(notifier.state.foodLogs.single.isPending, isTrue);
      expect(notifier.state.syncError, contains('tarik layar ke bawah'));
      expect(repo.entries, isEmpty);

      await notifier.loadToday();
      await pumpEventQueue();
      expect(repo.entries, hasLength(1));
      expect(notifier.state.foodLogs, hasLength(1));
      expect(notifier.state.foodLogs.single.isPending, isFalse);

      // Sudah tersimpan: memuat ulang lagi tidak membuat duplikat.
      await notifier.loadToday();
      await pumpEventQueue();
      expect(repo.entries, hasLength(1));
      expect(notifier.state.foodLogs, hasLength(1));
    });

    test('Urungkan hapus mengembalikan catatan dan menyimpannya lagi', () async {
      final repo = InMemoryFoodLogRepository();
      final notifier = TrackingNotifier(TrackingState(date: DateTime.now()), repository: repo);
      notifier.addFoodLog(name: 'Nasi', calories: 200, mealType: 'sarapan');
      await pumpEventQueue();
      final entry = notifier.state.foodLogs.single;

      notifier.removeFoodLog(entry.id);
      await pumpEventQueue();
      expect(notifier.state.foodLogs, isEmpty);
      expect(repo.entries, isEmpty);

      notifier.restoreFoodLog(entry);
      await pumpEventQueue();
      final back = notifier.state.foodLogs.single;
      expect(back.name, 'Nasi');
      expect(back.calories, 200);
      expect(back.time, entry.time);
      expect(repo.entries, hasLength(1));
    });

    test('updateFoodLog mengubah state dan repository', () async {
      final repo = InMemoryFoodLogRepository();
      final notifier = TrackingNotifier(TrackingState(date: DateTime.now()), repository: repo);
      notifier.addFoodLog(name: 'Nasi', calories: 200, mealType: 'sarapan');
      await pumpEventQueue();

      await notifier.updateFoodLog(notifier.state.foodLogs.single.copyWith(calories: 350));
      expect(notifier.state.foodLogs.single.calories, 350);
      expect(repo.entries.single.calories, 350);
    });

    test('updateFoodLog gagal: perubahan lokal tetap, syncError terisi', () async {
      final repo = _FlakyRepository();
      final notifier = TrackingNotifier(TrackingState(date: DateTime.now()), repository: repo);
      notifier.addFoodLog(name: 'Nasi', calories: 200, mealType: 'sarapan');
      await pumpEventQueue();
      repo.failUpdates = true;

      await notifier.updateFoodLog(notifier.state.foodLogs.single.copyWith(calories: 350));
      expect(notifier.state.foodLogs.single.calories, 350);
      expect(repo.entries.single.calories, 200);
      expect(notifier.state.syncError, contains('"Nasi" belum tersimpan'));
    });
  });
  test('macroTargets memakai batas protein 2 g/kg', () {
    final s = TrackingState(date: DateTime.now(), targetCalories: 3312, weightKg: 60);
    expect(s.macroTargets['protein'], 120);
  });
}

class _FlakyRepository extends InMemoryFoodLogRepository {
  int failInserts = 0;
  bool failUpdates = false;

  @override
  Future<FoodEntry> update(FoodEntry entry) async {
    if (failUpdates) throw Exception('offline');
    return super.update(entry);
  }

  @override
  Future<FoodEntry> insert(FoodEntry entry) async {
    if (failInserts > 0) {
      failInserts--;
      throw Exception('offline');
    }
    return super.insert(entry);
  }
}
