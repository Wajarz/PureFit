import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/profile/data/account_repository.dart';

void main() {
  test('fetchAllPages: lanjut sampai halaman kurang dari pageSize', () async {
    final ranges = <(int, int)>[];
    final rows = await fetchAllPages((from, to) async {
      ranges.add((from, to));
      return List.generate(from == 0 ? 1000 : 3, (i) => {'i': from + i});
    });
    expect(rows.length, 1003);
    expect(ranges, [(0, 999), (1000, 1999)]);
  });

  test('collectExport: tabel yang gagal dicatat, sisanya tetap diekspor', () async {
    final result = await collectExport(
      userId: 'u1',
      now: DateTime.utc(2026, 12, 5),
      fetchTable: (table) async {
        if (table == 'workout_logs') throw Exception('relation does not exist');
        return [
          {'t': table}
        ];
      },
    );
    final tables = result['tables'] as Map<String, dynamic>;
    expect(result['unavailable'], ['workout_logs']);
    expect(tables.containsKey('workout_logs'), isFalse);
    expect(tables.keys, containsAll(['profiles', 'food_logs', 'weight_logs', 'chat_messages', 'ai_usage_logs', 'food_items']));
    expect(result['user_id'], 'u1');
  });
}
