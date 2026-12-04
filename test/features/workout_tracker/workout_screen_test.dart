import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/profile/data/profile_repository.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_screen.dart';

import '../../helpers/fakes.dart';

void main() {
  testWidgets(
    'Form manual menolak 99999 menit; 30 menit tersimpan dan bisa dihapus',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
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
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: WorkoutScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tambah Aktivitas Manual'));
      await tester.pumpAndSettle();
      final minutes = find.widgetWithText(TextField, 'Durasi (menit)');
      await tester.enterText(minutes, '99999');
      await tester.tap(find.text('Simpan Aktivitas'));
      await tester.pumpAndSettle();
      expect(find.text('Durasi maksimal 600 menit (10 jam).'), findsOneWidget);
      expect(container.read(workoutProvider).history, isEmpty);

      await tester.enterText(minutes, '30');
      await tester.tap(find.text('Simpan Aktivitas'));
      await tester.pumpAndSettle();
      expect(container.read(workoutProvider).history, hasLength(1));
      expect(find.text('Aktivitas berhasil dicatat.'), findsOneWidget);

      final delete = find.byTooltip('Hapus aktivitas');
      await tester.dragUntilVisible(
        delete,
        find.byType(ListView).first,
        const Offset(0, -200),
      );
      await tester.tap(delete);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();
      expect(container.read(workoutProvider).history, isEmpty);
    },
  );
}
