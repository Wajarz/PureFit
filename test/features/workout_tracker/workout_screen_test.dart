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

  Future<ProviderContainer> pumpScreen(WidgetTester tester) async {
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
    return container;
  }

  testWidgets('Form manual punya Yoga dan Renang; Yoga 30 menit = MET 2.5', (
    tester,
  ) async {
    final container = await pumpScreen(tester);
    container.read(userProfileProvider); // muat profil dulu: berat dipakai saat simpan
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah Aktivitas Manual'));
    await tester.pumpAndSettle();
    expect(find.text('Renang'), findsOneWidget);
    await tester.tap(find.text('Yoga'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Durasi (menit)'),
      '30',
    );
    await tester.tap(find.text('Simpan Aktivitas'));
    await tester.pumpAndSettle();
    final saved = container.read(workoutProvider).history.single;
    final weight = container.read(userProfileProvider).currentWeightKg;
    expect(saved.type, 'yoga');
    expect(saved.calories, closeTo(2.5 * weight * 0.0175 * 30, 0.001));
  });

  testWidgets('Detail sesi GPS tanpa rute menampilkan split dan pace', (
    tester,
  ) async {
    final container = await pumpScreen(tester);
    await container
        .read(workoutProvider.notifier)
        .saveSession(
          WorkoutSession(
            id: '',
            type: 'running',
            durationMinutes: 10,
            distanceKm: 2,
            calories: 100,
            date: DateTime.now(),
            source: 'gps',
            splitSeconds: const [333, 320],
          ),
        );
    await tester.pumpAndSettle();
    final tile = find.textContaining('menit · 2,00 km');
    await tester.dragUntilVisible(
      tile,
      find.byType(ListView).first,
      const Offset(0, -200),
    );
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.text('Km 1'), findsOneWidget);
    expect(find.text('Km 2'), findsOneWidget);
    expect(find.text("5'33\""), findsOneWidget);
    expect(find.text("5'00\"/km"), findsOneWidget);
  });
  testWidgets('Setelah Simpan kartu kembali kosong; kkal, bukan kcal', (
    tester,
  ) async {
    final container = await pumpScreen(tester);
    final n = container.read(workoutProvider.notifier);
    n.setActivityType('gym');
    await n.startTracking('gym');
    n.state = n.state.copyWith(
      startTime: DateTime.now().subtract(const Duration(minutes: 5)),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Stop Sesi'));
    await tester.pumpAndSettle();
    expect(find.textContaining('kkal'), findsWidgets);
    expect(find.textContaining('kcal'), findsNothing);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Tekan mulai untuk memulai sesi.'), findsOneWidget);
    expect(find.text('0 kkal'), findsOneWidget);
    // Baris riwayat Gym tidak memuat jarak.
    final tile = find.widgetWithText(ListTile, 'Gym');
    await tester.dragUntilVisible(
      tile,
      find.byType(ListView).first,
      const Offset(0, -200),
    );
    expect(
      find.descendant(of: tile, matching: find.textContaining('km')),
      findsNothing,
    );
  });

  testWidgets('Detail sesi manual selebar layar', (tester) async {
    final container = await pumpScreen(tester);
    await container
        .read(workoutProvider.notifier)
        .addManualSession(
          type: 'yoga',
          minutes: 30,
          distanceKm: 0,
          calories: 80,
        );
    await tester.pumpAndSettle();
    final tile = find.widgetWithText(ListTile, 'Yoga');
    await tester.dragUntilVisible(
      tile,
      find.byType(ListView).first,
      const Offset(0, -200),
    );
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(BottomSheet)).width,
      tester.view.physicalSize.width / tester.view.devicePixelRatio,
    );
  });

  testWidgets('Statistik minggu tanpa GPS tidak menulis km', (tester) async {
    final container = await pumpScreen(tester);
    container.read(userProfileProvider);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah Aktivitas Manual'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yoga'));
    await tester.enterText(find.widgetWithText(TextField, 'Durasi (menit)'), '30');
    await tester.tap(find.text('Simpan Aktivitas'));
    await tester.pumpAndSettle();
    final stat = find.textContaining('1 sesi');
    await tester.dragUntilVisible(find.text('Statistik'), find.byType(ListView).first, const Offset(0, -200));
    expect(stat, findsWidgets);
    expect(find.textContaining('1 sesi · 30 menit'), findsWidgets);
    expect(find.textContaining('1 sesi · 0'), findsNothing);
    expect(find.textContaining(RegExp(r'1 sesi.*km')), findsNothing);
  });
}
