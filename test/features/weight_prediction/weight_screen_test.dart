import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/profile/data/profile_repository.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/weight_prediction/domain/weight_input_check.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_screen.dart';

import '../../helpers/fakes.dart';

void main() {
  testWidgets('Catatan perkiraan minggu tampil sesuai profil', (tester) async {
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
    expect(find.textContaining('perkiraannya sekitar'),
        testProfile.targetWeeksTooShort ? findsOneWidget : findsNothing);
  });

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
    expect(find.text('Berat harus antara 30 dan 200 kg.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '58,5');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('58,5 kg'), findsWidgets);
    expect(container.read(weightProvider).currentWeight, 58.5);
  });

  testWidgets('Hapus timbangan: berat profil dan target kalori mengikuti timbangan terbaru', (tester) async {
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

    for (final w in ['60', '61']) {
      await tester.tap(find.text('Catat timbangan'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), w);
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
    }
    expect(container.read(userProfileProvider).currentWeightKg, 61);
    final target61 = container.read(userProfileProvider).dailyCalorieTarget;

    // Hapus lewat dialog konfirmasi, lalu muncul "Batalkan".
    Future<void> deleteFirst() async {
      await tester.tap(find.byTooltip('Hapus').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
      await tester.pumpAndSettle();
    }

    Future<void> closeSnackBar() async {
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    }

    await closeSnackBar();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    await deleteFirst();
    expect(container.read(userProfileProvider).currentWeightKg, 60);
    await tester.tap(find.text('Batalkan'));
    await tester.pumpAndSettle();
    expect(container.read(userProfileProvider).currentWeightKg, 61, reason: 'Batalkan memulihkan berat profil');

    await deleteFirst();
    await closeSnackBar();
    expect(container.read(weightProvider).currentWeight, 60);
    expect(container.read(userProfileProvider).currentWeightKg, 60);
    final target60 = container.read(userProfileProvider).dailyCalorieTarget;
    expect(target60, testProfile.copyWith(currentWeightKg: 60).dailyCalorieTarget);
    expect(target60, isNot(target61));

    // Hapus semua sisa timbangan; daftar lazy, jadi gulir dulu sebelum cek.
    for (var i = 0; i < 10; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      if (find.byTooltip('Hapus').evaluate().isEmpty) break;
      await deleteFirst();
      await closeSnackBar();
    }
    expect(find.byTooltip('Hapus'), findsNothing);
    expect(container.read(userProfileProvider).currentWeightKg, 60);
  });

  testWidgets('Lonjakan berat minta konfirmasi; grafik satu titik per hari', (tester) async {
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

    Future<void> add(String w) async {
      await tester.tap(find.text('Catat timbangan'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), w);
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
    }

    await add('60');
    expect(find.text('Cek lagi angkanya'), findsNothing);

    await tester.tap(find.text('Catat timbangan'));
    await tester.pumpAndSettle();
    final count = container.read(weightProvider).entries.length;
    await tester.enterText(find.byType(TextField), '70');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Cek lagi angkanya'), findsOneWidget);
    await tester.tap(find.text('Perbaiki'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(container.read(weightProvider).entries.length, count);
    expect(container.read(weightProvider).latest!.weightKg, 60);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tetap simpan'));
    await tester.pumpAndSettle();
    expect(container.read(weightProvider).latest!.weightKg, 70);

    await add('70.5');
    expect(find.text('Cek lagi angkanya'), findsNothing);
    expect(container.read(weightProvider).latest!.weightKg, 70.5);

    final days = container
        .read(weightProvider)
        .entries
        .map((e) => DateTime(e.date.year, e.date.month, e.date.day))
        .toSet()
        .length;
    final chart = tester.widget<LineChart>(find.byType(LineChart));
    final actual = chart.data.lineBarsData[1].spots;
    expect(actual.length, days);
    // Satu titik per hari: timbangan pagi pertama, atau rata-rata hari itu (aturan dailyWeights).
    expect(actual.last.y, dailyWeights(container.read(weightProvider).entries).last.weightKg);
  });

  testWidgets('Target menjaga berat: lencana Stabil, bukan Naik', (tester) async {
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuthRepository(user: testUser)),
        profileRepositoryProvider.overrideWithValue(
          InMemoryProfileRepository({
            testUser.id: ProfileRecord(
              profile: testProfile.copyWith(goalType: 'maintain', targetWeightKg: 62),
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
        child: const MaterialApp(home: WeightScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Stabil'), findsOneWidget);
    expect(find.textContaining('Naik'), findsNothing);
    expect(find.textContaining('+0'), findsNothing);
  });
}
