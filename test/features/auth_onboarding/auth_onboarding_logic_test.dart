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

    String? problem(String g, double h, double w, double t, int wk) =>
        OnboardingRules.targetProblem(
            goalType: g, heightCm: h, currentKg: w, targetKg: t, weeks: wk);

    test('targetRange', () {
      expect(OnboardingRules.targetRange('weight_loss', 170, 35), isNull);
      expect(OnboardingRules.targetRange('maintain', 170, 70), isNull);
      final loss = OnboardingRules.targetRange('weight_loss', 158, 62)!;
      expect((loss.lower, loss.upper), (44.0, 61.5));
      final gain = OnboardingRules.targetRange('weight_gain', 160, 60)!;
      expect((gain.lower, gain.upper), (60.5, 90.0));
      expect(OnboardingRules.targetRange('weight_gain', 160, 185)!.upper, 200.0);
    });

    test('targetProblem', () {
      expect(problem('weight_loss', 170, 35, 30, 15), contains('batas bawah'));
      expect(problem('weight_gain', 160, 120, 100, 20), contains('Menaikkan berat'));
      expect(problem('weight_loss', 158, 62, 56, 12), isNull);
      expect(problem('weight_loss', 158, 62, 56, 4), allOf(contains('Target (minggu)'), contains('8 minggu')));
      expect(problem('maintain', 158, 62, 10, 4), isNull);
      expect(problem('weight_loss', 158, 62, 61.5, 12), isNull);
      expect(problem('weight_loss', 158, 62, 61.6, 12), contains('Target (kg)'));
    });

    test('profil dari onboarding selalu bisa disimpan ulang', () {
      for (final h in [120.0, 158.0, 220.0]) {
        for (final w in [30.0, 31.0, 62.0, 100.0, 199.5, 200.0]) {
          for (final g in ['weight_loss', 'weight_gain']) {
            final r = OnboardingRules.targetRange(g, h, w);
            if (r == null) continue; // onboarding menolak kombinasi ini
            for (final t in [r.lower, r.upper, (r.lower + r.upper) / 2]) {
              final weeks = OnboardingRules.minimumWeeks(w, t)
                  .clamp(8, OnboardingRules.maxWeeks);
              expect(problem(g, h, w, t, weeks), isNull, reason: '$g $h $w $t');
            }
          }
        }
      }
      // BMI 17,5 persis dan tanggal target panjang (54 minggu).
      final floor = OnboardingRules.minTargetWeight(158);
      expect(problem('weight_loss', 158, 62, floor, 54), isNull);
      expect(problem('weight_loss', 170, 100, 60, 54), isNull);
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
