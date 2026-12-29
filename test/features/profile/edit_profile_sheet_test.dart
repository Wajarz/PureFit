import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/profile/data/profile_repository.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/profile/presentation/profile_screen.dart';

import '../../helpers/fakes.dart';

void main() {
  late ProviderContainer container;

  Future<void> openSheet(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container = ProviderContainer(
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
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: ProfileScreen()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit profil'));
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, String label, String text) async {
    final f = find.widgetWithText(TextField, label);
    await tester.ensureVisible(f);
    await tester.enterText(f, text);
  }

  Future<void> save(WidgetTester tester) async {
    final b = find.text('Simpan Profil');
    await tester.ensureVisible(b);
    await tester.tap(b);
    await tester.pumpAndSettle();
  }

  Future<void> pickGoal(WidgetTester tester, String label) async {
    final f = find.text('Menurunkan berat');
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  testWidgets('170 cm, 35 kg, target 30, turun: ditolak', (tester) async {
    await openSheet(tester);
    await fill(tester, 'Tinggi (cm)', '170');
    await fill(tester, 'Berat (kg)', '35');
    await fill(tester, 'Target (kg)', '30');
    await save(tester);
    expect(find.textContaining('batas bawah'), findsOneWidget);
    expect(find.textContaining('Yakin'), findsNothing);
    expect(find.text('Simpan Profil'), findsOneWidget);
    expect(container.read(userProfileProvider).currentWeightKg, 62);
  });

  testWidgets('Menaikkan berat dengan target di bawah berat: ditolak', (tester) async {
    await openSheet(tester);
    await fill(tester, 'Berat (kg)', '120');
    await fill(tester, 'Target (kg)', '100');
    await pickGoal(tester, 'Menaikkan berat');
    await save(tester);
    expect(find.textContaining('Menaikkan berat", isi Target'), findsOneWidget);
    expect(container.read(userProfileProvider).currentWeightKg, 62);
  });

  testWidgets('Berat 300 kg ditolak', (tester) async {
    await openSheet(tester);
    await fill(tester, 'Berat (kg)', '300');
    await save(tester);
    expect(find.text('Berat harus antara 30 dan 200 kg.'), findsOneWidget);
  });

  testWidgets('Tanpa perubahan: tersimpan', (tester) async {
    await openSheet(tester);
    await save(tester);
    expect(find.text('Simpan Profil'), findsNothing);
    expect(find.text('Profil berhasil diperbarui.'), findsOneWidget);
  });
}
