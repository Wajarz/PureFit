import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/supabase/supabase_provider.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/weight_prediction/data/weight_repository.dart';

class WeightEntry {
  final String id;
  final double weightKg;
  final DateTime date;

  const WeightEntry({
    required this.id,
    required this.weightKg,
    required this.date,
  });
}

class WeightState {
  final List<WeightEntry> entries;

  const WeightState({this.entries = const []});

  WeightEntry? get latest => entries.isEmpty ? null : entries.last;
  WeightEntry? get previous =>
      entries.length < 2 ? null : entries[entries.length - 2];
  double? get currentWeight => latest?.weightKg;

  WeightState copyWith({List<WeightEntry>? entries}) {
    return WeightState(entries: entries ?? this.entries);
  }
}

class WeightNotifier extends StateNotifier<WeightState> {
  final WeightRepository? _repository;

  WeightNotifier({this._repository}) : super(const WeightState());

  Future<void> load() async {
    final repository = _repository;
    if (repository == null) return;
    try {
      final entries = await repository.fetchAll();
      if (!mounted) return;
      // Pertahankan entri lokal yang belum selesai tersimpan.
      final pending = state.entries.where((e) => e.id.startsWith('local-'));
      state = WeightState(
        entries: [...entries, ...pending]..sort((a, b) => a.date.compareTo(b.date)),
      );
    } catch (error) {
      debugPrint('Gagal memuat riwayat berat: $error');
    }
  }

  Future<void> addEntry(double weightKg, {DateTime? date}) async {
    final when = date ?? DateTime.now();
    final local = WeightEntry(
      id: 'local-${when.microsecondsSinceEpoch}',
      weightKg: weightKg,
      date: when,
    );
    _put(local);

    final repository = _repository;
    if (repository == null) return;
    try {
      final saved = await repository.insert(weightKg, when);
      if (!mounted) return;
      state = WeightState(
        entries: [
          for (final entry in state.entries) entry.id == local.id ? saved : entry,
        ],
      );
    } catch (error) {
      debugPrint('Gagal menyimpan berat: $error');
    }
  }

  /// Waktu simpan berhasil 1 menit terakhir (untuk batas laju di form).
  final List<DateTime> recentSaves = [];

  void recordSave(DateTime at) {
    recentSaves
      ..add(at)
      ..removeWhere((t) => at.difference(t) > const Duration(minutes: 1));
  }

  /// Ganti catatan [old] dengan berat baru (dipakai saat hari itu sudah penuh).
  Future<void> replaceEntry(WeightEntry old, double weightKg, {DateTime? date}) async {
    final removed = hide(old.id);
    await addEntry(weightKg, date: date);
    if (removed != null) await commitDelete(removed);
  }

  /// Sembunyikan dulu (untuk tombol "Batalkan"); hapus di server lewat [commitDelete].
  WeightEntry? hide(String id) {
    final entry = state.entries.where((e) => e.id == id).firstOrNull;
    if (entry != null) {
      state = WeightState(entries: state.entries.where((e) => e.id != id).toList());
    }
    return entry;
  }

  void restore(WeightEntry entry) {
    if (state.entries.any((e) => e.id == entry.id)) return;
    _put(entry);
  }

  Future<void> commitDelete(WeightEntry entry) async {
    final repository = _repository;
    if (repository == null || entry.id.startsWith('local-')) return;
    try {
      await repository.delete(entry.id);
    } catch (error) {
      debugPrint('Gagal menghapus berat: $error');
      if (mounted) restore(entry);
    }
  }

  /// Hapus langsung tanpa "Batalkan".
  Future<void> removeEntry(String id) async {
    final entry = hide(id);
    if (entry != null) await commitDelete(entry);
  }

  /// Hanya membersihkan tampilan lokal.
  void clear() {
    state = const WeightState();
  }

  void _put(WeightEntry entry) {
    final updated = [...state.entries, entry]
      ..sort((a, b) => a.date.compareTo(b.date));
    state = WeightState(entries: updated);
  }
}

final weightRepositoryProvider = Provider<WeightRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final userId = ref.watch(currentUserIdProvider);
  if (client == null || userId == null) return null;
  return SupabaseWeightRepository(client, userId);
});

final weightProvider =
    StateNotifierProvider<WeightNotifier, WeightState>((ref) {
  // Reset saat ganti user, termasuk saat repository tetap null (Mode Demo).
  ref.watch(currentUserIdProvider);
  final notifier = WeightNotifier(repository: ref.watch(weightRepositoryProvider));
  notifier.load();
  return notifier;
});
