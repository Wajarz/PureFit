import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/storage/local_json_store.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/reminders/data/reminder_scheduler.dart';
import 'package:purefit/features/reminders/domain/reminder_settings.dart';

class RemindersNotifier extends StateNotifier<List<Reminder>> {
  final LocalJsonStore _store;
  final ReminderScheduler _scheduler;
  final String _key;

  RemindersNotifier(this._store, this._scheduler, String? userId)
      : _key = 'reminders_${userId ?? 'demo'}',
        super(mergeWithDefaults(const []));

  Future<void> load() async {
    try {
      final raw = await _store.read(_key);
      if (!mounted) return;
      final saved = raw is List
          ? [for (final e in raw) ?Reminder.fromJson(e)]
          : <Reminder>[];
      state = mergeWithDefaults(saved);
    } catch (error) {
      debugPrint('Gagal memuat pengingat: $error');
    }
    // Jadwal akun sebelumnya harus diganti dengan milik akun ini.
    await _scheduler.apply(state);
  }

  /// Mengembalikan pesan galat bila gagal, null jika sukses.
  Future<String?> setEnabled(String id, bool on) async {
    if (on && !await _scheduler.requestPermission()) {
      return 'Izin notifikasi belum diberikan. Aktifkan di pengaturan HP.';
    }
    await _update(id, (r) => r.copyWith(enabled: on));
    return null;
  }

  Future<void> setTime(String id, int hour, int minute) =>
      _update(id, (r) => r.copyWith(hour: hour, minute: minute));

  Future<void> _update(String id, Reminder Function(Reminder) change) async {
    state = [for (final r in state) r.id == id ? change(r) : r];
    try {
      await _store.write(_key, [for (final r in state) r.toJson()]);
    } catch (error) {
      debugPrint('Gagal menyimpan pengingat: $error');
    }
    await _scheduler.apply(state);
  }
}

final remindersProvider =
    StateNotifierProvider<RemindersNotifier, List<Reminder>>((ref) {
  // Reset saat ganti akun.
  final userId = ref.watch(currentUserIdProvider);
  final notifier = RemindersNotifier(
    ref.watch(localJsonStoreProvider),
    ref.watch(reminderSchedulerProvider),
    userId,
  );
  notifier.load();
  return notifier;
});
