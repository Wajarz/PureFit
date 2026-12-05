import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_database/presentation/widgets/manual_food_sheet.dart';

const _errorText =
    'Protein, karbo dan lemak harus angka 0-1000 g (boleh pakai koma, misal 1,5).';

void main() {
  Future<void> openSheet(WidgetTester tester, void Function(ManualFoodInput?) onResult) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                onResult(await showManualFoodSheet(context, mealType: 'breakfast')),
            child: const Text('buka'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, String label, String text) async {
    await tester.enterText(find.widgetWithText(TextField, label), text);
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Simpan catatan'));
    await tester.pumpAndSettle();
  }

  testWidgets('makro desimal dengan koma/titik, kosong jadi 0', (tester) async {
    ManualFoodInput? result;
    await openSheet(tester, (r) => result = r);
    await fill(tester, 'Nama makanan', 'Tempe');
    await fill(tester, 'Kalori (kkal)', '150');
    await fill(tester, 'Protein', '1,5');
    await fill(tester, 'Karbo', '2.5');
    await fill(tester, 'Lemak', '');
    await save(tester);
    expect(result?.protein, 1.5);
    expect(result?.carbs, 2.5);
    expect(result?.fat, 0);
  });

  testWidgets('error hilang saat input diubah', (tester) async {
    ManualFoodInput? result;
    await openSheet(tester, (r) => result = r);
    await fill(tester, 'Nama makanan', 'Tempe');
    await fill(tester, 'Kalori (kkal)', '150');
    await fill(tester, 'Protein', 'abc');
    await save(tester);
    expect(find.text(_errorText), findsOneWidget);
    expect(find.text('Simpan catatan'), findsOneWidget);

    await fill(tester, 'Protein', '2');
    await tester.pump();
    expect(find.text(_errorText), findsNothing);
    await save(tester);
    expect(result?.protein, 2);
  });

  testWidgets('mode ubah: isian dari makanan, tanpa checkbox, hasil tetap benar', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ManualFoodInput? result;
    const food = FoodItem(
      id: 'abc',
      name: 'Tempe',
      category: 'Lainnya',
      servingLabel: '1 porsi',
      servingSize: 50,
      caloriesPer100: 200,
      proteinPer100: 3,
      carbsPer100: 0,
      fatPer100: 0,
      source: 'custom',
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await showManualFoodSheet(context, mealType: 'sarapan', initialFood: food),
            child: const Text('buka'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();

    expect(find.text('Ubah makanan'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(result?.calories, 100);
    expect(result?.protein, 1.5);
    expect(result?.grams, 50);
    expect(result?.saveToDatabase, isTrue);
  });

  test('toCustomFood memakai desimal', () {
    const input = ManualFoodInput(
      name: 'Tempe',
      calories: 150,
      protein: 1.5,
      carbs: 0,
      fat: 0,
      mealType: 'breakfast',
      grams: 50,
      saveToDatabase: true,
    );
    expect(input.toCustomFood().proteinPer100, 3.0);
  });
}
