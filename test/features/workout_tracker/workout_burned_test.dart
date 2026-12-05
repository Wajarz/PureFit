import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/profile/data/profile_repository.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/workout_tracker/data/location_source.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';

import '../../helpers/fakes.dart';

WorkoutSession _s(double kcal, DateTime date) => WorkoutSession(
  id: '$kcal',
  type: 'gym',
  durationMinutes: 10,
  distanceKm: 0,
  calories: kcal,
  date: date,
);

ProviderContainer _container() {
  final container = ProviderContainer(
    overrides: [
      locationSourceProvider.overrideWithValue(FakeLocationSource()),
      authRepositoryProvider.overrideWithValue(
        FakeAuthRepository(user: testUser),
      ),
      profileRepositoryProvider.overrideWithValue(
        InMemoryProfileRepository({
          testUser.id: const ProfileRecord(
            profile: testProfile,
            onboardingCompleted: true,
          ),
        }),
      ),
    ],
  );
  addTearDown(container.dispose);
  container.listen(trackingProvider, (_, _) {});
  return container;
}

void main() {
  test('todayBurnedKcal: hanya hari ini, dibulatkan sekali pada jumlah', () {
    final now = DateTime(2026, 12, 4, 20);
    final history = [
      _s(184.4, DateTime(2026, 12, 4, 7)),
      _s(9.2, DateTime(2026, 12, 4, 19)),
      _s(500, DateTime(2026, 12, 3, 23, 30)),
    ];
    expect(todayBurnedKcal(history, now), 194);
    expect(todayBurnedKcal(const [], now), 0);
  });

  test(
    'Sesi manual tersimpan masuk ke burnedCalories dan sisa kalori',
    () async {
      final container = _container();
      await Future<void>.delayed(Duration.zero);
      expect(container.read(trackingProvider).burnedCalories, 0);

      await container
          .read(workoutProvider.notifier)
          .addManualSession(
            type: 'gym',
            minutes: 30,
            distanceKm: 0,
            calories: 184,
          );

      final t = container.read(trackingProvider);
      expect(t.burnedCalories, 184);
      expect(t.remainingCalories, t.targetCalories + 184 - t.consumedCalories);
    },
  );

  test('Sesi berjalan tidak mengubah burnedCalories sampai disimpan', () async {
    final container = _container();
    await Future<void>.delayed(Duration.zero);
    final notifier = container.read(workoutProvider.notifier);

    await notifier.startTracking('running');
    expect(container.read(trackingProvider).burnedCalories, 0);

    final draft = notifier.stopTracking(); // membatalkan timer periodik
    expect(container.read(trackingProvider).burnedCalories, 0);
    expect(container.read(workoutProvider).history, isEmpty);

    await notifier.saveSession(draft);
    final history = container.read(workoutProvider).history;
    expect(
      container.read(trackingProvider).burnedCalories,
      todayBurnedKcal(history, DateTime.now()),
    );
  });
}
