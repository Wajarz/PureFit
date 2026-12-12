import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/features/ai_coach/domain/coach_card.dart';
import 'package:purefit/features/ai_coach/domain/coach_router.dart';
import 'package:purefit/features/ai_coach/engine/coach_food.dart';
import 'package:purefit/features/ai_coach/engine/food_lookup.dart';
import 'package:purefit/features/ai_coach/engine/seeded_random.dart';
import 'package:purefit/features/ai_coach/presentation/widgets/coach_cards.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';

void main() {
  final input = CoachRouterInput(
    name: 'Rina',
    gender: 'female',
    weightKg: 68,
    minimumCalories: 1200,
    targetCalories: 1650,
    consumedCalories: 0,
    burnedCalories: 0,
    consumedProtein: 0,
    targetProtein: 124,
    filter: const DietFilter(),
    now: DateTime(2026, 12, 4, 12),
  );

  Future<ProviderContainer> pumpCard(WidgetTester tester, CoachCard card) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(child: CoachCardView(messageId: 'm1', card: card)),
        ),
      ),
    ));
    return container;
  }

  testWidgets('kartu menu: simpan satu pilihan ke catatan makan', (tester) async {
    final card = CoachRouter(random: SeededRandom(1)).route('Rekomendasi makan siang', input)!.card as MenuCard;
    final container = await pumpCard(tester, card);

    await tester.tap(find.text('Simpan ke catatan makan').first);
    await tester.pump();

    final logs = container.read(trackingProvider).foodLogs;
    expect(logs, hasLength(1));
    expect(logs.single.calories, card.options.first.calories);
    expect(logs.single.mealType, 'makan_siang');
    expect(logs.single.source, 'meal_plan');
    expect(find.text('Tersimpan di catatan makan'), findsOneWidget);
  });

  testWidgets('kartu gizi: pilih waktu makan lalu simpan dengan jumlah gram', (tester) async {
    final lookup = lookupNutrition('nasi uduk')!;
    final container = await pumpCard(tester, NutritionCard([lookup]));

    await tester.tap(find.text('Simpan ke catatan makan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sarapan').last);
    await tester.pumpAndSettle();

    final log = container.read(trackingProvider).foodLogs.single;
    expect(log.name, 'Nasi uduk');
    expect(log.mealType, 'sarapan');
    expect(log.amount, lookup.amount);
    expect(log.calories, lookup.nutrition.calories.round());
  });

  testWidgets('kartu meal plan: simpan semua menu hari pertama', (tester) async {
    final card = CoachRouter(random: SeededRandom(2)).route('Buatkan menu sehari', input)!.card as MealPlanCard;
    final container = await pumpCard(tester, card);

    await tester.tap(find.text('Simpan ke catatan makan'));
    await tester.pump();

    final logs = container.read(trackingProvider).foodLogs;
    final day = card.plan.days.first;
    expect(logs, hasLength(day.meals.length));
    expect(logs.fold(0, (sum, l) => sum + l.calories), day.meals.fold(0, (sum, m) => sum + m.calories));
  });
}
