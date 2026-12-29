import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/storage/local_json_store.dart';

void main() {
  test('InMemoryLocalJsonStore: tulis lalu baca, kunci kosong null', () async {
    final store = InMemoryLocalJsonStore();
    expect(await store.read('a'), isNull);
    await store.write('a', {'x': [1, 2], 'y': 'z'});
    expect(await store.read('a'), {'x': [1, 2], 'y': 'z'});
  });

  test('sanitizeKey hanya menyisakan a-z 0-9 _ -', () {
    expect(FileLocalJsonStore.sanitizeKey('favorites_ab-12'), 'favorites_ab-12');
    expect(FileLocalJsonStore.sanitizeKey('../Fav orit/x'), '___fav_orit_x');
  });
}
