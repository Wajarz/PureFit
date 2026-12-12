import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/calorie_tracker/data/food_log_repository.dart';
import 'package:purefit/features/calorie_tracker/domain/food_history.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/screens/food_history_screen.dart';
import 'package:purefit/features/profile/data/profile_repository.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';

import '../../helpers/fakes.dart';

FoodEntry _entry(String id, String name, DateTime time, int calories) => FoodEntry(
      id: id,
      name: name,
      calories: calories,
      protein: 10,
      carbs: 20,
      fat: 5,
      mealType: 'makan_siang',
      time: time,
    );

void main() {
  late InMemoryFoodLogRepository repository;
  late ProviderContainer container;

  Future<void> pumpHistory(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuthRepository(user: testUser)),
        profileRepositoryProvider.overrideWithValue(
          InMemoryProfileRepository({
            testUser.id: const ProfileRecord(profile: testProfile, onboardingCompleted: true),
          }),
        ),
        foodLogRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: FoodHistoryScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Pilih hari lewat tabel ringkasan hari sebelumnya.
  Future<void> selectDay(WidgetTester tester, DateTime day) async {
    final label = find.text(shortDayLabel(day, today: dayOf(DateTime.now())));
    await tester.ensureVisible(label.first);
    await tester.pumpAndSettle();
    await tester.tap(label.first);
    await tester.pumpAndSettle();
  }

  setUp(() {
    final today = dayOf(DateTime.now());
    repository = InMemoryFoodLogRepository()
      ..entries.addAll([
        _entry('a', 'Gado-gado', addDays(today, -3).add(const Duration(hours: 12)), 350),
        _entry('b', 'Soto ayam', addDays(today, -1).add(const Duration(hours: 12)), 312),
        _entry('c', 'Nasi uduk', today.add(const Duration(minutes: 1)), 400),
      ]);
  });

  testWidgets('menampilkan riwayat per hari dengan grafik 7 hari', (tester) async {
    await pumpHistory(tester);

    final today = dayOf(DateTime.now());
    expect(find.text('Kalori 7 hari terakhir'), findsOneWidget);
    expect(find.text('Hari ini'), findsWidgets);
    // Hari terpilih (hari ini) tampil detailnya; hari lain di tabel ringkasan.
    expect(find.text('Nasi uduk'), findsOneWidget);
    expect(find.text('Soto ayam'), findsNothing);
    expect(find.text(shortDayLabel(addDays(today, -1), today: today)), findsWidgets);

    await selectDay(tester, addDays(today, -1));
    expect(find.text('Kemarin'), findsWidgets);
    expect(find.text('Soto ayam'), findsOneWidget);

    await selectDay(tester, addDays(today, -3));
    expect(find.text('Gado-gado'), findsOneWidget);
  });

  testWidgets('pencarian hanya menampilkan makanan yang cocok', (tester) async {
    await pumpHistory(tester);

    await tester.enterText(find.byType(TextField), 'soto');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('1 catatan cocok dengan "soto".'), findsOneWidget);
    expect(find.text('Soto ayam'), findsOneWidget);
    expect(find.text('Gado-gado'), findsNothing);
    expect(find.text('Kalori 7 hari terakhir'), findsNothing);
  });

  testWidgets('catat lagi makanan kemarin ke hari ini', (tester) async {
    await pumpHistory(tester);
    await selectDay(tester, addDays(dayOf(DateTime.now()), -1));

    await tester.ensureVisible(find.text('Soto ayam'));
    await tester.tap(find.text('Soto ayam'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Catat lagi hari ini').last);
    await tester.pumpAndSettle();

    final today = container.read(trackingProvider).foodLogs.map((e) => e.name);
    expect(today, containsAll(['Nasi uduk', 'Soto ayam']));
  });

  testWidgets('hapus catatan lama', (tester) async {
    await pumpHistory(tester);
    await selectDay(tester, addDays(dayOf(DateTime.now()), -3));

    await tester.ensureVisible(find.text('Gado-gado'));
    await tester.tap(find.text('Gado-gado'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus catatan ini'));
    await tester.pumpAndSettle();
    // Konfirmasi hapus.
    await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
    await tester.pumpAndSettle();

    expect(find.text('Gado-gado'), findsNothing);
    expect(find.text('Batalkan'), findsOneWidget);
    // Server baru dihapus setelah SnackBar "Batalkan" lewat (5 detik).
    expect(repository.entries.any((e) => e.name == 'Gado-gado'), isTrue);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(repository.entries.any((e) => e.name == 'Gado-gado'), isFalse);
  });
}
