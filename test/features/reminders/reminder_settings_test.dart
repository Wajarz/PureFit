import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/reminders/domain/reminder_settings.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(tz_data.initializeTimeZones);

  test('JSON round trip dan entri rusak diabaikan', () {
    final r = defaultReminders.firstWhere((r) => r.id == 'timbang').copyWith(hour: 6, minute: 15, enabled: true);
    final back = Reminder.fromJson(r.toJson())!;
    expect(back.toJson(), r.toJson());
    expect(back.weekday, DateTime.monday);
    expect(Reminder.fromJson({'id': 'x'}), isNull);
    expect(Reminder.fromJson('rusak'), isNull);
  });

  test('mergeWithDefaults', () {
    final saved = [
      defaultReminders[1].copyWith(hour: 13, minute: 5, enabled: true),
      const Reminder(id: 'asing', title: 't', body: 'b', hour: 1, minute: 1),
    ];
    final merged = mergeWithDefaults(saved);
    expect(merged.map((r) => r.id), defaultReminders.map((r) => r.id));
    final siang = merged.firstWhere((r) => r.id == 'makan_siang');
    expect([siang.hour, siang.minute, siang.enabled], [13, 5, true]);
    expect(merged.first.enabled, isFalse);
  });

  test('localLocationFromOffset', () {
    for (final h in [7, 8, 9, 0]) {
      final loc = localLocationFromOffset(Duration(hours: h));
      expect(tz.TZDateTime.now(loc).timeZoneOffset, Duration(hours: h));
    }
    expect(localLocationFromOffset(const Duration(hours: 5, minutes: 30)), tz.UTC);
  });

  test('notificationIdFor stabil dan unik', () {
    final ids = defaultReminders.map((r) => notificationIdFor(r.id)).toList();
    expect(ids.toSet().length, defaultReminders.length);
    expect(notificationIdFor('sarapan'), 100);
    // Sama dengan v1.1.0: jadwal check-in lama ikut diganti.
    expect(notificationIdFor('check_in'), 1907);
  });
}
