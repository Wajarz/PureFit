import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/supabase/supabase_provider.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/workout_tracker/data/workout_repository.dart';
import 'package:purefit/features/workout_tracker/domain/workout_log.dart';

class WorkoutState {
  /// Catatan, terlama dulu.
  final List<WorkoutLog> logs;
  final bool isLoading;
  final String? syncError;

  const WorkoutState({this.logs = const [], this.isLoading = false, this.syncError});

  WorkoutWeekSummary weekSummary(DateTime now) => WorkoutWeekSummary.of(logs, now);
  int caloriesOn(DateTime day) => caloriesOnDay(logs, day);

  WorkoutState copyWith({
    List<WorkoutLog>? logs,
    bool? isLoading,
    String? syncError,
    bool clearSyncError = false,
  }) =>
      WorkoutState(
        logs: logs ?? this.logs,
        isLoading: isLoading ?? this.isLoading,
        syncError: clearSyncError ? null : (syncError ?? this.syncError),
      );
}

final workoutRepositoryProvider = Provider<WorkoutRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final userId = ref.watch(currentUserIdProvider);
  if (client == null || userId == null) return null;
  return SupabaseWorkoutRepository(client, userId);
});

final workoutProvider = StateNotifierProvider<WorkoutNotifier, WorkoutState>((ref) {
  // Reset saat ganti user, termasuk saat repository tetap null (Mode Demo).
  ref.watch(currentUserIdProvider);
  final notifier = WorkoutNotifier(repository: ref.watch(workoutRepositoryProvider));
  notifier.load();
  return notifier;
});

class WorkoutNotifier extends StateNotifier<WorkoutState> {
  final WorkoutRepository? _repository;
  final DateTime Function() _now;
  int _localCount = 0;

  WorkoutNotifier({this._repository, DateTime Function()? now})
      : _now = now ?? DateTime.now,
        super(const WorkoutState());

  /// Riwayat yang dimuat: 12 minggu terakhir.
  static const historyDays = 84;

  void _set(List<WorkoutLog> logs) {
    state = state.copyWith(logs: [...logs]..sort((a, b) => a.loggedAt.compareTo(b.loggedAt)));
  }

  Future<void> load() async {
    final repository = _repository;
    if (repository == null) return;
    state = state.copyWith(isLoading: true);
    try {
      final today = _now();
      final since = DateTime(today.year, today.month, today.day).subtract(const Duration(days: historyDays));
      final logs = await repository.fetchSince(since);
      if (!mounted) return;
      final pending = state.logs.where((l) => l.isPending);
      _set([...logs, ...pending]);
      state = state.copyWith(isLoading: false, clearSyncError: true);
    } catch (error) {
      debugPrint('Gagal memuat catatan olahraga: $error');
      if (mounted) {
        state = state.copyWith(isLoading: false, syncError: 'Catatan olahraga belum bisa dimuat dari server.');
      }
    }
  }

  Future<WorkoutLog> add(WorkoutLog log) async {
    final local = log.copyWith(id: 'local-${_now().microsecondsSinceEpoch}-${_localCount++}');
    _set([...state.logs, local]);
    final repository = _repository;
    if (repository == null) return local;
    try {
      final saved = await repository.insert(local);
      if (!mounted) return saved;
      _set([for (final l in state.logs) l.id == local.id ? saved : l]);
      state = state.copyWith(clearSyncError: true);
      return saved;
    } catch (error) {
      debugPrint('Gagal menyimpan olahraga: $error');
      if (mounted) {
        state = state.copyWith(syncError: '"${log.activityName}" belum tersimpan ke server. Cek koneksi internetmu.');
      }
      return local;
    }
  }

  Future<bool> update(WorkoutLog log) async {
    final before = state.logs.where((l) => l.id == log.id).firstOrNull;
    if (before == null) return false;
    _set([for (final l in state.logs) l.id == log.id ? log : l]);
    final repository = _repository;
    if (repository == null || log.isPending) return true;
    try {
      final saved = await repository.update(log);
      if (mounted) _set([for (final l in state.logs) l.id == log.id ? saved : l]);
      return true;
    } catch (error) {
      debugPrint('Gagal mengubah olahraga: $error');
      if (mounted) _set([for (final l in state.logs) l.id == log.id ? before : l]);
      return false;
    }
  }

  /// Sembunyikan dulu (untuk tombol "Batalkan"); hapus di server lewat [commitDelete].
  WorkoutLog? hide(String id) {
    final log = state.logs.where((l) => l.id == id).firstOrNull;
    if (log != null) _set(state.logs.where((l) => l.id != id).toList());
    return log;
  }

  void restore(WorkoutLog log) {
    if (state.logs.any((l) => l.id == log.id)) return;
    _set([...state.logs, log]);
  }

  Future<void> commitDelete(WorkoutLog log) async {
    final repository = _repository;
    if (repository == null || log.isPending) return;
    try {
      await repository.delete(log.id);
    } catch (error) {
      debugPrint('Gagal menghapus olahraga: $error');
      if (mounted) {
        restore(log);
        state = state.copyWith(syncError: 'Catatan olahraga belum terhapus. Cek koneksi internetmu.');
      }
    }
  }

  void dismissSyncError() => state = state.copyWith(clearSyncError: true);
}
