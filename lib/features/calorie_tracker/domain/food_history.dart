// Logika riwayat makanan (tanpa Flutter): mengelompokkan catatan per hari,
// ringkasan 7 hari, pencarian nama, dan label tanggal berbahasa Indonesia.

import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart'
    show FoodEntry;

/// Tanggal tanpa jam (tengah malam waktu lokal).
DateTime dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Geser [day] sebanyak [days] hari kalender (aman saat pergantian jam musim panas).
DateTime addDays(DateTime day, int days) => DateTime(day.year, day.month, day.day + days);

/// Catatan makan satu hari.
class DayHistory {
  final DateTime day;

  /// Urut dari yang paling pagi.
  final List<FoodEntry> entries;

  const DayHistory({required this.day, required this.entries});

  int get calories => entries.fold(0, (total, e) => total + e.calories);
  int get protein => entries.fold(0, (total, e) => total + e.protein);
  int get carbs => entries.fold(0, (total, e) => total + e.carbs);
  int get fat => entries.fold(0, (total, e) => total + e.fat);

  List<FoodEntry> entriesForMeal(String mealType) =>
      entries.where((e) => e.mealType == mealType).toList();

  int caloriesForMeal(String mealType) =>
      entriesForMeal(mealType).fold(0, (total, e) => total + e.calories);
}

/// Kelompokkan catatan per hari: hari terbaru dulu, catatan dalam sehari urut jam.
/// Catatan dengan id sama hanya dihitung sekali.
List<DayHistory> groupByDay(Iterable<FoodEntry> entries) {
  final seen = <String>{};
  final byDay = <DateTime, List<FoodEntry>>{};
  for (final entry in entries) {
    if (!seen.add(entry.id)) continue;
    byDay.putIfAbsent(dayOf(entry.time), () => []).add(entry);
  }
  final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final day in days)
      DayHistory(
        day: day,
        entries: byDay[day]!..sort((a, b) => a.time.compareTo(b.time)),
      ),
  ];
}

class DailyCalories {
  final DateTime day;
  final int calories;
  final int entryCount;

  const DailyCalories(this.day, this.calories, this.entryCount);

  bool get isLogged => entryCount > 0;
}

class FoodCount {
  final String name;
  final int count;

  const FoodCount(this.name, this.count);
}

/// Ringkasan beberapa hari terakhir untuk grafik di atas riwayat.
class HistorySummary {
  /// Satu baris per hari, dari yang terlama sampai hari ini (hari kosong = 0).
  final List<DailyCalories> days;

  /// Makanan yang paling sering dicatat.
  final List<FoodCount> topFoods;

  const HistorySummary({required this.days, required this.topFoods});

  int get loggedDays => days.where((d) => d.isLogged).length;

  /// Rata-rata kalori per hari yang tercatat (hari kosong tidak dihitung,
  /// karena bisa jadi lupa mencatat, bukan tidak makan). Null jika belum ada.
  int? get averageCalories {
    final logged = days.where((d) => d.isLogged).toList();
    if (logged.isEmpty) return null;
    final total = logged.fold(0, (sum, d) => sum + d.calories);
    return (total / logged.length).round();
  }

  int get maxCalories => days.fold(0, (max, d) => d.calories > max ? d.calories : max);
}

HistorySummary summarize(
  Iterable<FoodEntry> entries, {
  required DateTime today,
  int days = 7,
  int topN = 3,
}) {
  final end = dayOf(today);
  final start = addDays(end, -(days - 1));
  final calories = <DateTime, int>{};
  final counts = <DateTime, int>{};
  final foods = <String, int>{};
  final names = <String, String>{};
  final seen = <String>{};
  for (final entry in entries) {
    if (!seen.add(entry.id)) continue;
    final day = dayOf(entry.time);
    if (day.isBefore(start) || day.isAfter(end)) continue;
    calories[day] = (calories[day] ?? 0) + entry.calories;
    counts[day] = (counts[day] ?? 0) + 1;
    final key = entry.name.trim().toLowerCase();
    foods[key] = (foods[key] ?? 0) + 1;
    names.putIfAbsent(key, () => entry.name.trim());
  }
  final ranked = foods.entries.where((e) => e.value >= 2).toList()
    ..sort((a, b) {
      final byCount = b.value.compareTo(a.value);
      return byCount != 0 ? byCount : names[a.key]!.compareTo(names[b.key]!);
    });
  return HistorySummary(
    days: [
      for (var i = 0; i < days; i++)
        DailyCalories(
          addDays(start, i),
          calories[addDays(start, i)] ?? 0,
          counts[addDays(start, i)] ?? 0,
        ),
    ],
    topFoods: [for (final e in ranked.take(topN)) FoodCount(names[e.key]!, e.value)],
  );
}

String _normalize(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Kata kunci pencarian yang aman dikirim ke server: hanya huruf, angka,
/// dan spasi (tanpa % atau _ yang bermakna khusus di ILIKE), paling banyak 40 huruf.
String sanitizeSearch(String query) {
  final text = _normalize(query);
  return text.length > 40 ? text.substring(0, 40).trim() : text;
}

/// Semua kata di [query] ada di nama makanan (urutan bebas).
bool matchesQuery(FoodEntry entry, String query) {
  final words = sanitizeSearch(query).split(' ').where((w) => w.isNotEmpty);
  if (words.isEmpty) return false;
  final name = _normalize(entry.name);
  return words.every(name.contains);
}

/// Jam pencatatan untuk makanan yang ditambahkan ke hari sebelumnya, sesuai
/// waktu makannya, supaya urutan di riwayat masuk akal.
DateTime timeForPastMeal(DateTime day, String mealType) {
  final (hour, minute) = switch (mealType) {
    'sarapan' => (7, 0),
    'makan_siang' => (12, 0),
    'makan_malam' => (19, 0),
    _ => (15, 30),
  };
  return DateTime(day.year, day.month, day.day, hour, minute);
}

const _weekdays = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
const _weekdaysShort = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

/// "Sen", "Sel", ... untuk sumbu grafik.
String weekdayShort(DateTime day) => _weekdaysShort[day.weekday - 1];

/// "Senin, 30 Nov" (tahun ditambahkan jika bukan tahun ini).
String formatDate(DateTime day, {required DateTime today}) {
  final year = day.year == today.year ? '' : ' ${day.year}';
  return '${_weekdays[day.weekday - 1]}, ${day.day} ${_months[day.month - 1]}$year';
}

/// "Hari ini", "Kemarin", atau tanggal lengkap.
String formatDayLabel(DateTime day, {required DateTime today}) {
  if (isSameDay(day, today)) return 'Hari ini';
  if (isSameDay(day, addDays(dayOf(today), -1))) return 'Kemarin';
  return formatDate(day, today: today);
}

/// Status kalori satu hari terhadap target (bahasa netral, tanpa menghakimi).
enum DayStatus {
  /// Belum ada catatan.
  empty,

  /// Dalam ±10% target.
  onTarget,

  /// Lebih dari 10% di atas target.
  over,

  /// Lebih dari 10% di bawah target.
  under,
}

/// Toleransi "sesuai target".
const targetTolerance = 0.10;

DayStatus dayStatus(int calories, int entryCount, int target) {
  if (entryCount == 0) return DayStatus.empty;
  if (target <= 0) return DayStatus.onTarget;
  final ratio = calories / target;
  if (ratio > 1 + targetTolerance) return DayStatus.over;
  if (ratio < 1 - targetTolerance) return DayStatus.under;
  return DayStatus.onTarget;
}

/// Satu baris tabel ringkas riwayat.
class DaySummaryRow {
  final DateTime day;
  final int calories;
  final int entryCount;
  final DayStatus status;

  /// Selisih dari target (positif = lewat).
  final int difference;

  const DaySummaryRow({
    required this.day,
    required this.calories,
    required this.entryCount,
    required this.status,
    required this.difference,
  });

  /// "Sesuai target", "Lewat 340 kkal", "Kurang 200 kkal", "Tidak dicatat".
  String get statusLabel => switch (status) {
        DayStatus.empty => 'Tidak dicatat',
        DayStatus.onTarget => 'Sesuai target',
        DayStatus.over => 'Lewat ${_thousands(difference)} kkal',
        DayStatus.under => 'Kurang ${_thousands(-difference)} kkal',
      };
}

String _thousands(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// Baris ringkas untuk [days] hari mundur mulai [from] (inklusif), terbaru dulu.
/// Hari tanpa catatan tetap muncul sebagai "Tidak dicatat".
List<DaySummaryRow> daySummaryRows(
  Iterable<FoodEntry> entries, {
  required DateTime from,
  required int days,
  required int targetCalories,
}) {
  final grouped = {for (final d in groupByDay(entries)) d.day: d};
  return [
    for (var i = 0; i < days; i++)
      () {
        final day = addDays(dayOf(from), -i);
        final history = grouped[day];
        final calories = history?.calories ?? 0;
        final count = history?.entries.length ?? 0;
        return DaySummaryRow(
          day: day,
          calories: calories,
          entryCount: count,
          status: dayStatus(calories, count, targetCalories),
          difference: calories - targetCalories,
        );
      }(),
  ];
}

/// Catatan yang ditampilkan per waktu makan (maksimal [limit]) dan sisanya.
({List<FoodEntry> shown, int hidden}) visibleEntries(List<FoodEntry> entries, {int limit = 3}) {
  if (entries.length <= limit) return (shown: entries, hidden: 0);
  return (shown: entries.take(limit).toList(), hidden: entries.length - limit);
}

/// "Sab, 5 Des" untuk tabel ringkas (tahun ditambahkan jika bukan tahun ini).
String shortDayLabel(DateTime day, {required DateTime today}) {
  final year = day.year == today.year ? '' : ' ${day.year}';
  return '${weekdayShort(day)}, ${day.day} ${_months[day.month - 1]}$year';
}
