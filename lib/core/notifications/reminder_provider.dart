import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/notifications/reminder_service.dart';

export 'package:purefit/core/notifications/reminder_service.dart';

final reminderStoreProvider = Provider<ReminderStore>((ref) => SecureReminderStore());

final reminderSchedulerProvider = Provider<ReminderScheduler>(
  (ref) => LocalReminderScheduler.supported ? LocalReminderScheduler() : NoopReminderScheduler(),
);

final reminderProvider = StateNotifierProvider<ReminderNotifier, ReminderSettings>((ref) {
  return ReminderNotifier(ref.watch(reminderStoreProvider), ref.watch(reminderSchedulerProvider));
});

/// Pengingat check-in: default aktif jam 19.00. Izin notifikasi diminta
/// setelah check-in pertama atau saat diaktifkan di Profil.
class ReminderNotifier extends StateNotifier<ReminderSettings> {
  final ReminderStore _store;
  final ReminderScheduler _scheduler;
  final DateTime Function() _now;

  ReminderNotifier(this._store, this._scheduler, {DateTime Function()? now})
      : _now = now ?? DateTime.now,
        super(const ReminderSettings()) {
    _loaded = _load();
  }

  late final Future<void> _loaded;
  var _touched = false;

  /// false jika izin notifikasi ditolak (ditampilkan di Profil).
  bool permissionDenied = false;

  Future<void> _load() async {
    try {
      final saved = await _store.load();
      if (mounted && !_touched) state = saved;
    } catch (_) {}
  }

  /// Dipanggil setelah check-in: minta izin (sekali) lalu jadwalkan mulai besok.
  Future<void> afterCheckIn() async {
    await _loaded;
    if (!state.enabled) return;
    await _apply(checkedInToday: true, askPermission: true);
  }

  Future<void> setEnabled(bool enabled, {required bool checkedInToday}) async {
    await _loaded;
    _touched = true;
    state = state.copyWith(enabled: enabled);
    await _save();
    await _apply(checkedInToday: checkedInToday, askPermission: enabled);
  }

  Future<void> setTime(int hour, int minute, {required bool checkedInToday}) async {
    await _loaded;
    _touched = true;
    state = state.copyWith(hour: hour, minute: minute);
    await _save();
    await _apply(checkedInToday: checkedInToday, askPermission: false);
  }

  Future<void> _save() async {
    try {
      await _store.save(state);
    } catch (_) {}
  }

  Future<void> _apply({required bool checkedInToday, required bool askPermission}) async {
    try {
      if (!state.enabled) {
        await _scheduler.cancel();
        return;
      }
      if (askPermission) {
        permissionDenied = !await _scheduler.requestPermission();
        if (permissionDenied) return;
      }
      final now = _now();
      final first = nextReminderTime(state, now, checkedInToday: checkedInToday);
      final (title, body) = ReminderTexts.forDay(first);
      await _scheduler.schedule(first, title, body);
    } catch (error) {
      debugPrint('Gagal menjadwalkan pengingat: $error');
    }
  }
}
