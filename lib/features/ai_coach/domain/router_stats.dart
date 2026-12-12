import 'package:purefit/features/ai_coach/domain/coach_router.dart';

/// Hitungan pesan per niat, untuk mengukur berapa persen pesan yang dijawab
/// router di HP tanpa request ke LLM (target awal panduan: 50–70%).
/// Hanya angka per niat; isi pesan tidak pernah disimpan.
class RouterStats {
  final Map<CoachIntent, int> counts;

  const RouterStats([this.counts = const {}]);

  int get total => counts.values.fold(0, (a, b) => a + b);
  int get local => counts.entries.where((e) => e.key.isLocal).fold(0, (a, e) => a + e.value);
  int get forwarded => counts[CoachIntent.llm] ?? 0;

  /// 0..1; 0 jika belum ada pesan.
  double get localShare => total == 0 ? 0 : local / total;

  RouterStats record(CoachIntent intent) =>
      RouterStats({...counts, intent: (counts[intent] ?? 0) + 1});

  Map<String, int> toJson() => {for (final e in counts.entries) e.key.name: e.value};

  factory RouterStats.fromJson(Map<String, dynamic> json) {
    final counts = <CoachIntent, int>{};
    for (final intent in CoachIntent.values) {
      final value = json[intent.name];
      if (value is int && value > 0) counts[intent] = value;
    }
    return RouterStats(counts);
  }
}
