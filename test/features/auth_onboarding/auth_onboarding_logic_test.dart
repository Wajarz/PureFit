import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/auth/domain/auth_validators.dart';
import 'package:purefit/features/calorie_tracker/data/food_log_repository.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/onboarding/domain/onboarding_options.dart';
import 'package:purefit/features/profile/domain/user_profile.dart';

import '../../helpers/fakes.dart';

void main() {
  group('AuthValidators', () {
    test('email', () {
      expect(AuthValidators.email(''), isNotNull);
      expect(AuthValidators.email('rina@'), isNotNull);
      expect(AuthValidators.email(' rina@contoh.id '), isNull);
    });

    test('password baru wajib 8 karakter berisi huruf dan angka', () {
      expect(AuthValidators.newPassword('abc123'), isNotNull);
      expect(AuthValidators.newPassword('abcdefgh'), isNotNull);
      expect(AuthValidators.newPassword('sehat2026'), isNull);
    });

    test('kekuatan password', () {
      expect(AuthValidators.passwordStrength('abc'), 0);
      expect(AuthValidators.passwordStrength('sehat2026'), 2);
      expect(AuthValidators.passwordStrength('Sehat2026!'), 3);
    });
  });

  group('OnboardingRules', () {
    test('target berat minimum mengikuti BMI 17,5', () {
      // 160 cm → 17,5 × 1,6² = 44,8 → dibulatkan ke 45,0
      expect(OnboardingRules.minTargetWeight(160), 45.0);
    });

    test('durasi minimum menjaga laju ≤ 0,75 kg/minggu', () {
      expect(OnboardingRules.minimumWeeks(70, 64), 8);
      expect(OnboardingRules.minimumWeeks(70, 69.5), 4);
    });
  });

  group('UserProfile', () {
    test('toRow dan fromRow bolak-balik', () {
      final profile = testProfile.copyWith(
        dietPreferences: ['Halal'],
        allergies: ['Kacang'],
      );
      final restored = UserProfile.fromRow({...profile.toRow(), 'onboarding_completed': true});
      expect(restored.name, 'Rina');
      expect(restored.heightCm, 158);
      expect(restored.goalType, 'weight_loss');
      expect(restored.dietPreferences, ['Halal']);
      expect(restored.allergies, ['Kacang']);
      expect(restored.dailyCalorieTarget, profile.dailyCalorieTarget);
    });

    test('baris kosong dari trigger memakai nilai awal', () {
      final profile = UserProfile.fromRow({'full_name': null}, fallbackName: 'Budi');
      expect(profile.name, 'Budi');
      expect(profile.heightCm, UserProfile.initial.heightCm);
    });

    test('target kalori tidak pernah di bawah batas aman', () {
      const small = UserProfile(
        name: 'A',
        age: 60,
        gender: 'female',
        heightCm: 145,
        currentWeightKg: 42,
        activityLevel: 'sedentary',
        goalType: 'weight_loss',
        targetWeightKg: 40,
        targetWeeks: 8,
      );
      expect(small.dailyCalorieTarget, 1200);
      expect(small.copyWith(gender: 'male').dailyCalorieTarget, 1500);
    });
  });

  group('TrackingNotifier + repository', () {
    test('entri lokal diganti id server setelah tersimpan', () async {
      final repository = InMemoryFoodLogRepository();
      final notifier = TrackingNotifier(
        TrackingState(date: DateTime.now()),
        repository: repository,
      );

      notifier.addFoodLog(name: 'Tempe goreng', calories: 134, mealType: 'sarapan', source: 'database');
      expect(notifier.state.foodLogs.single.isPending, isTrue);

      await Future<void>.delayed(Duration.zero);
      expect(notifier.state.foodLogs.single.isPending, isFalse);
      expect(repository.entries.single.source, 'database');

      notifier.removeFoodLog(notifier.state.foodLogs.single.id);
      await Future<void>.delayed(Duration.zero);
      expect(repository.entries, isEmpty);
    });

    test('loadToday memuat catatan dari server', () async {
      final repository = InMemoryFoodLogRepository();
      await repository.insert(FoodEntry(
        id: 'x',
        name: 'Bubur ayam',
        calories: 315,
        protein: 16,
        carbs: 39,
        fat: 10,
        mealType: 'sarapan',
        time: DateTime.now(),
      ));
      final notifier = TrackingNotifier(TrackingState(date: DateTime.now()), repository: repository);
      await notifier.loadToday();
      expect(notifier.state.consumedCalories, 315);
      expect(notifier.state.isLoading, isFalse);
    });
  });
}
