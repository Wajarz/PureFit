import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/profile/data/profile_repository.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/workout_tracker/data/workout_repository.dart';
import 'package:purefit/features/workout_tracker/domain/workout_log.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';

import '../../helpers/fakes.dart';

WorkoutLog _log(int calories, DateTime at) => WorkoutLog(
      id: '',
      activityId: 'jogging',
      activityName: 'Jogging',
      minutes: 30,
      calories: calories,
      loggedAt: at,
    );

void main() {
  test('olahraga hari ini menambah sisa kalori; dihapus, kembali semula', () async {
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuthRepository(user: testUser)),
        profileRepositoryProvider.overrideWithValue(
          InMemoryProfileRepository({
            testUser.id: const ProfileRecord(profile: testProfile, onboardingCompleted: true),
          }),
        ),
        workoutRepositoryProvider.overrideWithValue(InMemoryWorkoutRepository()),
      ],
    );
    addTearDown(container.dispose);
    container.listen(trackingProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);

    expect(container.read(trackingProvider).burnedCalories, 0);

    final now = DateTime.now();
    final notifier = container.read(workoutProvider.notifier);
    final saved = await notifier.add(_log(184, now));
    await notifier.add(_log(500, DateTime(now.year, now.month, now.day - 1, 12)));

    final today = container.read(trackingProvider);
    expect(today.burnedCalories, 184, reason: 'olahraga kemarin tidak ikut dihitung');
    expect(today.remainingCalories, today.targetCalories + 184);

    notifier.hide(saved.id);
    expect(container.read(trackingProvider).burnedCalories, 0);
  });
}
