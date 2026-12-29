import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/widgets/edit_food_entry_sheet.dart';

void main() {
  Future<void> open(WidgetTester tester, FoodEntry entry, void Function(FoodEntry?) onResult) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => onResult(await showEditFoodEntrySheet(context, entry)),
            child: const Text('buka'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, String label, String text) =>
      tester.enterText(find.widgetWithText(TextField, label), text);

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
  }

  final time = DateTime(2026, 1, 1, 8);

  testWidgets('ubah porsi menskalakan kalori dan makro', (tester) async {
    FoodEntry? result;
    await open(
      tester,
      FoodEntry(
        id: 'a', name: 'Nasi', calories: 200, protein: 10, carbs: 20, fat: 5,
        mealType: 'sarapan', time: time, amount: 100, unit: 'g',
      ),
      (r) => result = r,
    );
    await fill(tester, 'Porsi', '150');
    await save(tester);
    expect(result?.calories, 300);
    expect(result?.protein, 15);
    expect(result?.carbs, 30);
    expect(result?.fat, 8);
    expect(result?.amount, 150);
  });

  testWidgets('tanpa porsi: kalori dan makro desimal', (tester) async {
    FoodEntry? result;
    await open(
      tester,
      FoodEntry(
        id: 'a', name: 'Kue', calories: 100, protein: 0, carbs: 0, fat: 0,
        mealType: 'camilan', time: time,
      ),
      (r) => result = r,
    );
    await fill(tester, 'Kalori', '250');
    await fill(tester, 'Protein', '1,5');
    await save(tester);
    expect(result?.calories, 250);
    expect(result?.protein, 2);
  });

  testWidgets('kalori 0 menampilkan error dan tidak mengembalikan apa pun', (tester) async {
    FoodEntry? result;
    var closed = false;
    await open(
      tester,
      FoodEntry(
        id: 'a', name: 'Kue', calories: 100, protein: 0, carbs: 0, fat: 0,
        mealType: 'camilan', time: time,
      ),
      (r) {
        result = r;
        closed = true;
      },
    );
    await fill(tester, 'Kalori', '0');
    await save(tester);
    expect(find.text('Kalori harus antara 1 dan 5000 kkal.'), findsOneWidget);
    expect(closed, isFalse);
    expect(result, isNull);
  });
}
