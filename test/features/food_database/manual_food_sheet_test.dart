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
    // Makro ada di bagian lipat "opsional"; buka dulu kalau belum terlihat.
    if (find.widgetWithText(TextField, label).evaluate().isEmpty) {
      await tester.tap(find.text('Protein, karbo, lemak (opsional)'));
      await tester.pumpAndSettle();
    }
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

  testWidgets('nama yang ada di PureFit: pilih saran, tanpa isi kalori', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const nasiGoreng = FoodItem(
      id: 'nasi_goreng',
      name: 'Nasi goreng',
      category: 'Makanan pokok',
      servingLabel: '1 piring',
      servingSize: 250,
      caloriesPer100: 175,
      proteinPer100: 5.6,
      carbsPer100: 24,
      fatPer100: 6.4,
      source: 'local',
    );
    ManualFoodInput? result;
    FoodItem? used;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showManualFoodSheet(
              context,
              mealType: 'lunch',
              suggest: (q) => q.toLowerCase().contains('nasi') ? const [nasiGoreng] : const [],
              onUseFood: (food) => used = food,
            ),
            child: const Text('buka'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();

    await fill(tester, 'Nama makanan', 'seblak');
    await tester.pump();
    expect(find.text('Nasi goreng'), findsNothing);

    await fill(tester, 'Nama makanan', 'nasi gor');
    await tester.pump();
    expect(find.text('438 kkal'), findsOneWidget);
    await tester.tap(find.text('Nasi goreng'));
    await tester.pumpAndSettle();
    expect(used?.id, 'nasi_goreng');
    expect(result, isNull);
    expect(find.text('Input manual'), findsNothing);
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
