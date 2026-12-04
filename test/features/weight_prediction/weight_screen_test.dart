import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/profile/data/profile_repository.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_screen.dart';

import '../../helpers/fakes.dart';

void main() {
  testWidgets('Catat timbangan: angka salah ditolak, angka benar tersimpan', (tester) async {
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuthRepository(user: testUser)),
        profileRepositoryProvider.overrideWithValue(
          InMemoryProfileRepository({
            testUser.id: const ProfileRecord(profile: testProfile, onboardingCompleted: true),
          }),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: WeightScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('TDEE (rumus)'), findsOneWidget);

    await tester.tap(find.text('Catat timbangan'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '500');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Berat harus antara 30 dan 300 kg.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '58,5');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('58.5 kg'), findsWidgets);
    expect(container.read(weightProvider).currentWeight, 58.5);
  });
}
