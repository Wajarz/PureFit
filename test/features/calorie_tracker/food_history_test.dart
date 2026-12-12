import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/calorie_tracker/data/food_log_repository.dart';
import 'package:purefit/features/calorie_tracker/domain/food_history.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/food_history_provider.dart';

final _now = DateTime(2026, 12, 4, 13, 30); // Jumat

var _ids = 0;

FoodEntry _entry(
  String name,
  DateTime time, {
  int calories = 100,
  String mealType = 'makan_siang',
  String? id,
}) =>
    FoodEntry(
      id: id ?? 'e${_ids++}',
      name: name,
      calories: calories,
      protein: 5,
      carbs: 10,
      fat: 2,
      mealType: mealType,
      time: time,
    );

void main() {
  group('groupByDay', () {
    test('hari terbaru dulu, catatan dalam sehari urut jam, id kembar sekali saja', () {
      final pagi = _entry('Bubur ayam', DateTime(2026, 12, 3, 7), id: 'a', mealType: 'sarapan');
      final siang = _entry('Soto', DateTime(2026, 12, 3, 12), id: 'b');
      final lama = _entry('Gado-gado', DateTime(2026, 11, 28, 12), id: 'c');

      final days = groupByDay([siang, lama, pagi, siang]);

      expect(days.map((d) => d.day), [DateTime(2026, 12, 3), DateTime(2026, 11, 28)]);
      expect(days.first.entries.map((e) => e.name), ['Bubur ayam', 'Soto']);
      expect(days.first.calories, 200);
      expect(days.first.protein, 10);
      expect(days.first.caloriesForMeal('makan_siang'), 100);
    });
  });

  group('summarize', () {
    test('7 hari termasuk hari kosong; rata-rata hanya dari hari yang tercatat', () {
      final summary = summarize([
        _entry('Nasi putih', DateTime(2026, 12, 4, 8), calories: 600),
        _entry('Nasi putih', DateTime(2026, 12, 2, 8), calories: 400),
        _entry('Tempe goreng', DateTime(2026, 12, 2, 12), calories: 200),
        _entry('Nasi putih', DateTime(2026, 11, 28, 12), calories: 800),
        _entry('Di luar rentang', DateTime(2026, 11, 27, 12), calories: 5000),
      ], today: _now);

      expect(summary.days.length, 7);
      expect(summary.days.first.day, DateTime(2026, 11, 28));
      expect(summary.days.last.day, DateTime(2026, 12, 4));
      expect(summary.days.map((d) => d.calories), [800, 0, 0, 0, 600, 0, 600]);
      expect(summary.loggedDays, 3);
      expect(summary.averageCalories, 667); // (800 + 600 + 600) / 3
      expect(summary.maxCalories, 800);
      expect(summary.topFoods.single.name, 'Nasi putih');
      expect(summary.topFoods.single.count, 3);
    });

    test('belum ada catatan: rata-rata null, tidak ada makanan tersering', () {
      final summary = summarize(const [], today: _now);
      expect(summary.averageCalories, isNull);
      expect(summary.topFoods, isEmpty);
      expect(summary.days.every((d) => d.calories == 0), isTrue);
    });

    test('makanan tersering tidak membedakan huruf besar', () {
      final summary = summarize([
        _entry('Telur rebus', DateTime(2026, 12, 4, 7)),
        _entry('telur rebus ', DateTime(2026, 12, 3, 7)),
      ], today: _now);
      expect(summary.topFoods.single.name, 'Telur rebus');
      expect(summary.topFoods.single.count, 2);
    });
  });

  group('pencarian', () {
    test('semua kata harus ada, urutan bebas, tidak peka huruf besar', () {
      final entry = _entry('Nasi Goreng Kampung', _now);
      expect(matchesQuery(entry, 'nasi goreng'), isTrue);
      expect(matchesQuery(entry, 'goreng NASI'), isTrue);
      expect(matchesQuery(entry, 'nasi uduk'), isFalse);
      expect(matchesQuery(entry, '   '), isFalse);
    });

    test('kata kunci disanitasi: tanpa % dan _, paling banyak 40 huruf', () {
      expect(sanitizeSearch("  Nasi%_goreng!' "), 'nasi goreng');
      expect(sanitizeSearch('%%%'), '');
      expect(sanitizeSearch('a' * 100).length, 40);
    });
  });

  group('tanggal', () {
    test('label hari dalam bahasa Indonesia', () {
      expect(formatDayLabel(DateTime(2026, 12, 4), today: _now), 'Hari ini');
      expect(formatDayLabel(DateTime(2026, 12, 3), today: _now), 'Kemarin');
      expect(formatDayLabel(DateTime(2026, 11, 30), today: _now), 'Senin, 30 Nov');
      expect(formatDayLabel(DateTime(2025, 12, 31), today: _now), 'Rabu, 31 Des 2025');
      expect(weekdayShort(DateTime(2026, 12, 6)), 'Min');
    });

    test('jam catatan hari lama mengikuti waktu makan', () {
      final day = DateTime(2026, 12, 1);
      expect(timeForPastMeal(day, 'sarapan'), DateTime(2026, 12, 1, 7));
      expect(timeForPastMeal(day, 'makan_siang'), DateTime(2026, 12, 1, 12));
      expect(timeForPastMeal(day, 'makan_malam'), DateTime(2026, 12, 1, 19));
      expect(timeForPastMeal(day, 'camilan'), DateTime(2026, 12, 1, 15, 30));
    });
  });

  group('FoodHistoryNotifier', () {
    late InMemoryFoodLogRepository repository;
    late TrackingNotifier tracking;

    FoodHistoryNotifier create() => FoodHistoryNotifier(
          repository: repository,
          tracking: () => tracking,
          now: () => _now,
        );

    setUp(() {
      repository = InMemoryFoodLogRepository();
      tracking = TrackingNotifier(TrackingState(date: _now), repository: repository);
    });

    test('load memuat 30 hari terakhir tanpa catatan hari ini', () async {
      repository.entries.addAll([
        _entry('Hari ini', DateTime(2026, 12, 4, 8)),
        _entry('Kemarin', DateTime(2026, 12, 3, 8)),
        _entry('29 hari lalu', DateTime(2026, 11, 5, 8)),
        _entry('30 hari lalu', DateTime(2026, 11, 4, 8)),
      ]);
      final notifier = create();

      await notifier.load();

      expect(notifier.state.past.map((e) => e.name), ['Kemarin', '29 hari lalu']);
      expect(notifier.state.loadedFrom, DateTime(2026, 11, 5));
      expect(notifier.state.hasMore, isTrue);
    });

    test('loadMore melompati jeda panjang lalu berhenti saat riwayat habis', () async {
      repository.entries.addAll([
        _entry('Kemarin', DateTime(2026, 12, 3, 8)),
        _entry('Lima bulan lalu', DateTime(2026, 7, 1, 8)),
      ]);
      final notifier = create();
      await notifier.load();

      await notifier.loadMore();
      expect(notifier.state.past.map((e) => e.name), ['Kemarin', 'Lima bulan lalu']);
      expect(notifier.state.hasMore, isTrue);

      await notifier.loadMore();
      expect(notifier.state.hasMore, isFalse);
      expect(notifier.state.past.length, 2);
    });

    test('tambah ke hari lama tersimpan di tanggal itu, bukan di hari ini', () async {
      final notifier = create();
      await notifier.load();

      final result = await notifier.addToDay(
        DateTime(2026, 12, 1),
        name: 'Pecel lele',
        calories: 450,
        mealType: 'makan_malam',
      );

      expect(result, isNotNull);
      expect(result!.merged, isFalse);
      expect(repository.entries.single.time, DateTime(2026, 12, 1, 19));
      expect(notifier.state.past.single.name, 'Pecel lele');
      expect(tracking.state.foodLogs, isEmpty);
    });

    test('tambah ke hari ini lewat catatan hari ini; tanggal depan ditolak', () async {
      final notifier = create();

      expect(
        await notifier.addToDay(_now, name: 'Pisang', calories: 90, mealType: 'camilan'),
        isNotNull,
      );
      expect(tracking.state.foodLogs.single.name, 'Pisang');
      expect(
        await notifier.addToDay(DateTime(2026, 12, 5), name: 'Besok', calories: 1, mealType: 'camilan'),
        isNull,
      );
    });

    test('catat lagi hari ini menyalin gizi dengan waktu makan pilihan', () {
      final notifier = create();
      final old = _entry('Soto ayam', DateTime(2026, 11, 30, 12), calories: 312);

      notifier.relogToday(old, mealType: 'makan_malam');

      final copy = tracking.state.foodLogs.single;
      expect(copy.name, 'Soto ayam');
      expect(copy.calories, 312);
      expect(copy.mealType, 'makan_malam');
      expect(copy.source, 'quick_add');
      expect(isSameDay(copy.time, DateTime.now()), isTrue);
    });

    test('hapus catatan lama menghapus dari server dan daftar', () async {
      repository.entries.add(_entry('Martabak', DateTime(2026, 12, 2, 20), id: 'm1'));
      final notifier = create();
      await notifier.load();

      final ok = await notifier.delete(notifier.state.past.single);

      expect(ok, isTrue);
      expect(repository.entries, isEmpty);
      expect(notifier.state.past, isEmpty);
    });

    test('pencarian mencakup seluruh riwayat, catatan hari ini tidak digandakan', () async {
      repository.entries.addAll([
        _entry('Nasi goreng', DateTime(2026, 12, 4, 8)),
        _entry('Nasi goreng kampung', DateTime(2026, 3, 1, 8)),
        _entry('Mi goreng', DateTime(2026, 12, 2, 8)),
      ]);
      final notifier = create();

      await notifier.search('goreng nasi');

      expect(notifier.state.inSearch, isTrue);
      expect(notifier.state.searchResults.map((e) => e.name), ['Nasi goreng kampung']);

      notifier.clearSearch();
      await Future<void>.delayed(Duration.zero);
      expect(notifier.state.inSearch, isFalse);
      expect(notifier.state.searchResults, isEmpty);
    });

    test('Mode Demo: tidak bisa menulis ke hari lama', () async {
      final notifier = FoodHistoryNotifier(
        repository: null,
        tracking: () => tracking,
        now: () => _now,
      );
      await notifier.load();

      expect(notifier.state.canEditPast, isFalse);
      expect(notifier.state.hasMore, isFalse);
      expect(
        await notifier.addToDay(DateTime(2026, 12, 1), name: 'X', calories: 1, mealType: 'camilan'),
        isNull,
      );
    });
  });
}
