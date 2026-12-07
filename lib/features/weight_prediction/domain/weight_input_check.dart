import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';

/// Hasil pemeriksaan input berat sebelum disimpan.
enum WeightCheckKind {
  /// Aman, langsung simpan.
  ok,

  /// < 30 kg atau > 300 kg: tolak.
  outOfRange,

  /// Tanggal lewat dari hari ini: tolak.
  futureDate,

  /// > 5 simpan dalam 1 menit: tombol simpan dinonaktifkan 30 detik.
  rateLimited,

  /// Angka sama di hari yang sama: tidak disimpan ulang.
  duplicate,

  /// Sudah > 3 catatan hari itu: tawarkan mengganti, bukan menambah.
  tooManyToday,

  /// Lonjakan besar dari catatan terdekat: minta konfirmasi.
  bigJump,
}

class WeightCheckResult {
  final WeightCheckKind kind;
  final String? message;

  /// Untuk [WeightCheckKind.tooManyToday]: catatan yang ditawarkan untuk diganti.
  final WeightEntry? replaceCandidate;

  /// Untuk [WeightCheckKind.bigJump].
  final double? deltaKg;
  final int? days;

  const WeightCheckResult(
    this.kind, {
    this.message,
    this.replaceCandidate,
    this.deltaKg,
    this.days,
  });

  bool get canSave => kind == WeightCheckKind.ok;

  /// Butuh keputusan pengguna (dialog), bukan ditolak.
  bool get needsConfirmation =>
      kind == WeightCheckKind.bigJump || kind == WeightCheckKind.tooManyToday;
}

class WeightRules {
  static const minKg = 30.0;
  static const maxKg = 300.0;
  static const maxKgPerDay = 2.0;
  static const maxPercentPerWeek = 0.05;
  static const maxEntriesPerDay = 3;
  static const maxSavesPerMinute = 5;
  static const cooldown = Duration(seconds: 30);
}

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

/// Format "4,1" (koma desimal).
String formatKg(double kg) => kg.toStringAsFixed(1).replaceAll('.', ',');

/// Periksa berat [newKg] untuk tanggal [date] terhadap catatan [entries].
/// [recentSaves] = waktu simpan berhasil sebelumnya (untuk batas laju).
WeightCheckResult checkWeightInput(
  double newKg,
  DateTime date,
  List<WeightEntry> entries, {
  DateTime? now,
  List<DateTime> recentSaves = const [],
}) {
  final current = now ?? DateTime.now();
  if (newKg.isNaN || newKg < WeightRules.minKg || newKg > WeightRules.maxKg) {
    return const WeightCheckResult(
      WeightCheckKind.outOfRange,
      message: 'Berat harus antara 30 dan 300 kg.',
    );
  }
  if (_day(date).isAfter(_day(current))) {
    return const WeightCheckResult(
      WeightCheckKind.futureDate,
      message: 'Tanggal tidak boleh lewat dari hari ini.',
    );
  }
  final lastMinute = recentSaves
      .where((t) => current.difference(t) < const Duration(minutes: 1) && !t.isAfter(current))
      .length;
  if (lastMinute >= WeightRules.maxSavesPerMinute) {
    return const WeightCheckResult(
      WeightCheckKind.rateLimited,
      message: 'Terlalu banyak percobaan, tunggu sebentar.',
    );
  }

  final sameDay = entries.where((e) => _day(e.date) == _day(date)).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  final rounded = double.parse(newKg.toStringAsFixed(1));
  if (sameDay.any((e) => double.parse(e.weightKg.toStringAsFixed(1)) == rounded)) {
    final isToday = _day(date) == _day(current);
    return WeightCheckResult(
      WeightCheckKind.duplicate,
      message: 'Berat yang sama sudah dicatat ${isToday ? 'hari ini' : 'di tanggal itu'}.',
    );
  }
  if (sameDay.length >= WeightRules.maxEntriesPerDay) {
    final last = sameDay.last;
    return WeightCheckResult(
      WeightCheckKind.tooManyToday,
      message: 'Sudah ada ${sameDay.length} catatan di hari itu. '
          'Ganti catatan terakhir (${formatKg(last.weightKg)} kg) dengan ${formatKg(rounded)} kg?',
      replaceCandidate: last,
    );
  }

  // Lonjakan: bandingkan dengan catatan terdekat (sebelum atau sesudah).
  WeightEntry? nearest;
  Duration? nearestGap;
  for (final entry in entries) {
    final gap = entry.date.difference(date).abs();
    if (nearestGap == null || gap < nearestGap) {
      nearest = entry;
      nearestGap = gap;
    }
  }
  if (nearest != null) {
    final days = _day(date).difference(_day(nearest.date)).inDays.abs();
    final perDayDays = days < 1 ? 1 : days;
    final delta = rounded - nearest.weightKg;
    final jumpPerDay = delta.abs() > WeightRules.maxKgPerDay * perDayDays;
    final jumpWeek = days <= 7 && delta.abs() > nearest.weightKg * WeightRules.maxPercentPerWeek;
    if (jumpPerDay || jumpWeek) {
      return WeightCheckResult(
        WeightCheckKind.bigJump,
        message: 'Berat berubah ${formatKg(delta.abs())} kg dalam $perDayDays hari. Yakin angkanya benar?',
        deltaKg: delta,
        days: perDayDays,
      );
    }
  }
  return const WeightCheckResult(WeightCheckKind.ok);
}

/// Satu berat per hari untuk grafik dan prediksi: catatan pagi pertama
/// (sebelum jam 12) jika ada, selain itu rata-rata hari itu. Terlama dulu.
List<WeightEntry> dailyWeights(List<WeightEntry> entries) {
  final byDay = <DateTime, List<WeightEntry>>{};
  for (final entry in entries) {
    byDay.putIfAbsent(_day(entry.date), () => []).add(entry);
  }
  final days = byDay.keys.toList()..sort();
  return [
    for (final day in days) _representative(day, byDay[day]!),
  ];
}

WeightEntry _representative(DateTime day, List<WeightEntry> items) {
  if (items.length == 1) return items.single;
  final sorted = [...items]..sort((a, b) => a.date.compareTo(b.date));
  final morning = sorted.where((e) => e.date.hour < 12).firstOrNull;
  if (morning != null) return morning;
  final mean = sorted.fold(0.0, (s, e) => s + e.weightKg) / sorted.length;
  return WeightEntry(
    id: sorted.first.id,
    weightKg: double.parse(mean.toStringAsFixed(1)),
    date: sorted.first.date,
  );
}
