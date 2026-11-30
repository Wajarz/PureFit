import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/widgets/food_photo.dart';
import 'package:purefit/features/meal_plan/data/indonesian_meals.dart';

void main() {
  test('Setiap menu rekomendasi punya foto', () {
    for (final meal in indonesianMeals) {
      final asset = foodPhoto(meal.name);
      expect(asset, isNotNull, reason: meal.name);
      expect(File(asset!).existsSync(), isTrue, reason: asset);
    }
  });

  test('Setiap foto punya kredit & lisensi (wajib untuk CC BY)', () {
    final credits = File('assets/images/CREDITS.txt').readAsStringSync();
    for (final file in Directory('assets/images/food').listSync()) {
      final name = file.uri.pathSegments.last;
      final entry = RegExp(
        '^${RegExp.escape(name)}\\n  ".+" oleh .+\\n  Lisensi: CC(0| BY) .+\\n  Sumber: https://',
        multiLine: true,
      );
      expect(entry.hasMatch(credits.replaceAll('\\r', '')), isTrue, reason: name);
    }
  });

  testWidgets('Foto yang gagal dimuat jadi ikon seukuran fotonya, tanpa galat', (tester) async {
    Future<void> load(Widget photo) async {
      await tester.pumpWidget(MaterialApp(home: Center(child: photo)));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    await load(const FoodPhoto.square(asset: 'assets/images/food/tidak_ada.webp', size: 42));
    expect(find.byIcon(Icons.restaurant_rounded), findsOneWidget);
    expect(tester.getSize(find.byType(FoodPhoto)), const Size.square(42));

    await load(
      const SizedBox(
        width: 100,
        height: 80,
        child: PhotoBackdrop(asset: 'assets/images/food/tidak_ada.webp', child: Text('Apel')),
      ),
    );
    expect(find.text('Apel'), findsOneWidget);
  });

  test('Menu hari ini sama di Beranda dan layar menu, lengkap tiap waktu makan', () {
    final seed = mealSeedFor(DateTime(2026, 11, 30, 23));
    expect(seed, mealSeedFor(DateTime(2026, 11, 30, 1)));
    expect(mealPlanFor(seed).keys, mealPlanOrder);
    expect(mealPlanFor(seed), mealPlanFor(seed));
  });
}
