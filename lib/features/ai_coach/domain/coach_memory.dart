import 'dart:convert';

/// Ingatan kecil Coach di perangkat (tanpa data pribadi):
///  - menu utama yang disarankan 3 hari terakhir, supaya tidak berulang,
///  - berapa kali menu diminta hari ini (bagian dari seed variasi).
class MenuMemory {
  static const keepDays = 3;
  static const maxIds = 60;

  /// Id menu → tanggal terakhir disarankan.
  final Map<String, DateTime> suggested;
  final DateTime? requestDay;
  final int requestCount;

  const MenuMemory({this.suggested = const {}, this.requestDay, this.requestCount = 0});

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  /// Id yang disarankan dalam [keepDays] hari terakhir.
  Set<String> recentIds(DateTime now) {
    final since = _day(now).subtract(const Duration(days: keepDays - 1));
    return {
      for (final e in suggested.entries)
        if (!e.value.isBefore(since)) e.key,
    };
  }

  /// Jumlah permintaan menu hari ini (0 jika sudah ganti hari).
  int countFor(DateTime now) =>
      requestDay != null && _day(requestDay!) == _day(now) ? requestCount : 0;

  /// Catat satu permintaan beserta id menu yang ditampilkan.
  MenuMemory remember(Iterable<String> ids, DateTime now) {
    final today = _day(now);
    final since = today.subtract(const Duration(days: keepDays - 1));
    final kept = <String, DateTime>{
      for (final e in suggested.entries)
        if (!e.value.isBefore(since)) e.key: e.value,
      for (final id in ids) id: today,
    };
    // Batasi ukuran: buang yang paling lama.
    final entries = kept.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return MenuMemory(
      suggested: Map.fromEntries(entries.take(maxIds)),
      requestDay: today,
      requestCount: countFor(now) + 1,
    );
  }

  Map<String, Object?> toJson() => {
        'suggested': {for (final e in suggested.entries) e.key: _dateKey(e.value)},
        'request_day': requestDay == null ? null : _dateKey(requestDay!),
        'request_count': requestCount,
      };

  static MenuMemory fromJson(Object? json) {
    if (json is! Map) return const MenuMemory();
    final raw = json['suggested'];
    final suggested = <String, DateTime>{};
    if (raw is Map) {
      for (final e in raw.entries) {
        final date = e.value is String ? DateTime.tryParse(e.value as String) : null;
        if (e.key is String && date != null) suggested[e.key as String] = date;
      }
    }
    final day = json['request_day'] is String ? DateTime.tryParse(json['request_day'] as String) : null;
    final count = json['request_count'];
    return MenuMemory(
      suggested: suggested,
      requestDay: day,
      requestCount: count is int && count >= 0 ? count : 0,
    );
  }

  String encode() => jsonEncode(toJson());

  static MenuMemory decode(String? raw) {
    if (raw == null || raw.isEmpty) return const MenuMemory();
    try {
      return fromJson(jsonDecode(raw));
    } catch (_) {
      return const MenuMemory();
    }
  }
}

String _dateKey(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

/// Daftar pertanyaan yang tidak bisa dijawab mode offline, untuk menambah
/// FAQ nanti. Disimpan di perangkat saja dan dibersihkan dari data pribadi.
class FallbackLog {
  static const maxItems = 30;
  static const maxLength = 120;

  final List<String> questions;

  const FallbackLog([this.questions = const []]);

  FallbackLog add(String question, {List<String> names = const []}) {
    final clean = sanitizeFallbackQuestion(question, names: names);
    if (clean.isEmpty) return this;
    final next = [clean, ...questions.where((q) => q != clean)];
    return FallbackLog(next.take(maxItems).toList());
  }

  String encode() => jsonEncode(questions);

  static FallbackLog decode(String? raw) {
    if (raw == null || raw.isEmpty) return const FallbackLog();
    try {
      final data = jsonDecode(raw);
      if (data is! List) return const FallbackLog();
      return FallbackLog([
        for (final q in data.whereType<String>().take(maxItems)) q,
      ]);
    } catch (_) {
      return const FallbackLog();
    }
  }
}

/// Hapus data pribadi dari pertanyaan sebelum dicatat: email, nomor
/// (telepon, berat, umur, dsb. diganti #), tautan, dan nama pengguna.
String sanitizeFallbackQuestion(String text, {List<String> names = const []}) {
  var s = text.toLowerCase();
  s = s.replaceAll(RegExp(r'[\u0000-\u001F\u007F]'), ' ');
  s = s.replaceAll(RegExp(r'\S+@\S+'), '[email]');
  s = s.replaceAll(RegExp(r'(https?://|www\.)\S+'), '[tautan]');
  s = s.replaceAll(RegExp(r'\d+([.,]\d+)?'), '#');
  for (final name in names) {
    for (final part in name.toLowerCase().split(RegExp(r'\s+'))) {
      if (part.length < 3) continue;
      s = s.replaceAll(RegExp('\\b${RegExp.escape(part)}\\b'), '[nama]');
    }
  }
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s.length > FallbackLog.maxLength) s = s.substring(0, FallbackLog.maxLength).trim();
  return s;
}
