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

  Future<void> removeEntry(String id) async {
    state = WeightState(
      entries: state.entries.where((entry) => entry.id != id).toList(),
    );
    final repository = _repository;
    if (repository == null || id.startsWith('local-')) return;
    try {
      await repository.delete(id);
    } catch (error) {
      debugPrint('Gagal menghapus berat: $error');
    }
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
