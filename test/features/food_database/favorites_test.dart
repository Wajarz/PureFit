import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/storage/local_json_store.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_database/presentation/favorites_provider.dart';
import 'package:purefit/features/food_database/presentation/widgets/food_portion_sheet.dart';

FoodItem _food(int i) => FoodItem(
      id: 'f$i',
      name: 'Makanan $i',
      category: 'Lainnya',
      servingLabel: '1 porsi',
      servingSize: 100,
      caloriesPer100: 100,
      proteinPer100: 1,
      carbsPer100: 2,
      fatPer100: 3,
    );

void main() {
  test('toggle menambah di depan lalu menghapus', () async {
    final n = FavoritesNotifier(InMemoryLocalJsonStore(), 'u1');
    await n.toggle(_food(1));
    await n.toggle(_food(2));
    expect(n.state.map((e) => e.id), ['f2', 'f1']);
    expect(n.isFavorite(_food(1)), isTrue);
    await n.toggle(_food(1));
    expect(n.state.map((e) => e.id), ['f2']);
  });

  test('favorit ke-31 membuang yang paling lama', () async {
    final n = FavoritesNotifier(InMemoryLocalJsonStore(), 'u1');
    for (var i = 1; i <= 31; i++) {
      await n.toggle(_food(i));
    }
    expect(n.state.length, 30);
    expect(n.isFavorite(_food(1)), isFalse);
    expect(n.state.first.id, 'f31');
  });

  test('notifier baru memuat daftar tersimpan; user lain kosong', () async {
    final store = InMemoryLocalJsonStore();
    await FavoritesNotifier(store, 'u1').toggle(_food(1));
    final same = FavoritesNotifier(store, 'u1');
    await same.load();
    expect(same.state.map((e) => e.id), ['f1']);
    final other = FavoritesNotifier(store, 'u2');
    await other.load();
    expect(other.state, isEmpty);
  });

  test('tanpa id, kunci pakai source:name', () async {
    final n = FavoritesNotifier(InMemoryLocalJsonStore(), null);
    const quick = FoodItem(
      id: '',
      name: 'Bakso',
      category: 'Lainnya',
      servingLabel: '1 porsi',
      servingSize: 100,
      caloriesPer100: 100,
      proteinPer100: 1,
      carbsPer100: 1,
      fatPer100: 1,
      source: 'recent',
    );
    await n.toggle(quick);
    expect(n.isFavorite(quick), isTrue);
    await n.toggle(quick);
    expect(n.state, isEmpty);
  });

  test('FoodItem.fromJson(toJson()) utuh', () {
    const off = FoodItem(
      id: 'off_123',
      name: 'Biskuit',
      category: 'Camilan',
      servingLabel: '1 bungkus',
      servingSize: 25.5,
      caloriesPer100: 450,
      proteinPer100: 6.5,
      carbsPer100: 70,
      fatPer100: 15,
      aliases: ['cracker'],
      source: 'openfoodfacts',
      barcode: '8999999',
      brand: 'Merek',
    );
    const custom = FoodItem(
      id: 'abc',
      name: 'Jus',
      category: 'Minuman',
      servingLabel: '1 gelas',
      servingSize: 250,
      unit: 'ml',
      caloriesPer100: 40,
      proteinPer100: 0.5,
      carbsPer100: 9,
      fatPer100: 0,
      source: 'custom',
    );
    for (final item in [off, custom]) {
      final back = FoodItem.fromJson(item.toJson());
      expect(back.toJson(), item.toJson());
      expect(back.id, item.id);
      expect(back.barcode, item.barcode);
      expect(back.brand, item.brand);
      expect(back.unit, item.unit);
      expect(back.aliases, item.aliases);
    }
  });

  testWidgets('bintang di sheet porsi menyimpan favorit', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [localJsonStoreProvider.overrideWithValue(InMemoryLocalJsonStore())],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: FoodPortionSheet(food: _food(1), initialMealType: 'breakfast'),
        ),
      ),
    ));
    expect(find.byIcon(Icons.star_border_rounded), findsOneWidget);
    await tester.tap(find.byTooltip('Tambah ke favorit'));
    await tester.pump();
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    expect(container.read(favoritesProvider).map((e) => e.id), ['f1']);
    await tester.tap(find.byTooltip('Hapus dari favorit'));
    await tester.pump();
    expect(container.read(favoritesProvider), isEmpty);
  });
}
