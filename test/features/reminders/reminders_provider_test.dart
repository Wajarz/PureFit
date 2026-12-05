import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/storage/local_json_store.dart';
import 'package:purefit/features/reminders/data/reminder_scheduler.dart';
import 'package:purefit/features/reminders/presentation/reminders_provider.dart';

Future<RemindersNotifier> make(LocalJsonStore store, FakeReminderScheduler s) async {
  final n = RemindersNotifier(store, s, 'u1');
  await n.load();
  return n;
}

void main() {
  test('menyalakan meminta izin lalu menjadwalkan', () async {
    final s = FakeReminderScheduler();
    final n = await make(InMemoryLocalJsonStore(), s);
    expect(await n.setEnabled('sarapan', true), isNull);
    expect(s.permissionRequests, 1);
    expect(n.state.firstWhere((r) => r.id == 'sarapan').enabled, isTrue);
    expect(s.applied.last.firstWhere((r) => r.id == 'sarapan').enabled, isTrue);
  });

  test('izin ditolak: tetap mati dan ada pesan', () async {
    final s = FakeReminderScheduler(grant: false);
    final n = await make(InMemoryLocalJsonStore(), s);
    final before = s.applied.length;
    expect(await n.setEnabled('sarapan', true),
        'Izin notifikasi belum diberikan. Aktifkan di pengaturan HP.');
    expect(n.state.any((r) => r.enabled), isFalse);
    expect(s.applied.length, before);
  });

  test('setTime tersimpan, diterapkan, dan bertahan setelah reload', () async {
    final store = InMemoryLocalJsonStore();
    final s = FakeReminderScheduler();
    final n = await make(store, s);
    await n.setEnabled('minum', true);
    await n.setTime('minum', 9, 45);
    expect(s.applied.last.firstWhere((r) => r.id == 'minum').hour, 9);

    final again = await make(store, s);
    final r = again.state.firstWhere((r) => r.id == 'minum');
    expect([r.hour, r.minute, r.enabled], [9, 45, true]);
  });
}
