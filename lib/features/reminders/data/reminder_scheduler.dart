import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/features/reminders/domain/reminder_settings.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

abstract class ReminderScheduler {
  Future<bool> requestPermission();
  Future<void> apply(List<Reminder> reminders);
}

class LocalNotificationsScheduler implements ReminderScheduler {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _init;

  Future<void> _ensureInit() => _init ??= _initialize();

  Future<void> _initialize() async {
    tz_data.initializeTimeZones();
    tz.setLocalLocation(localLocationFromOffset(DateTime.now().timeZoneOffset));
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // Izin diminta nanti lewat requestPermission, bukan saat start.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }

  @override
  Future<bool> requestPermission() async {
    try {
      await _ensureInit();
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) return await android.requestNotificationsPermission() ?? false;
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        return await ios.requestPermissions(alert: true, sound: true) ?? false;
      }
      return false;
    } catch (error) {
      debugPrint('Gagal meminta izin notifikasi: $error');
      return false;
    }
  }

  @override
  Future<void> apply(List<Reminder> reminders) async {
    try {
      await _ensureInit();
      for (final d in defaultReminders) {
        await _plugin.cancel(id: notificationIdFor(d.id));
      }
      for (final r in reminders.where((r) => r.enabled)) {
        await _plugin.zonedSchedule(
          id: notificationIdFor(r.id),
          title: r.title,
          body: r.body,
          scheduledDate: _nextOccurrence(r),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails('pengingat', 'Pengingat',
                importance: Importance.defaultImportance),
            iOS: DarwinNotificationDetails(),
          ),
          // Inexact: tidak butuh izin alarm tepat; bisa bergeser beberapa menit.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: r.weekday == null
              ? DateTimeComponents.time
              : DateTimeComponents.dayOfWeekAndTime,
        );
      }
    } catch (error) {
      debugPrint('Gagal menjadwalkan pengingat: $error');
    }
  }

  tz.TZDateTime _nextOccurrence(Reminder r) {
    final now = tz.TZDateTime.now(tz.local);
    var date = tz.TZDateTime(tz.local, now.year, now.month, now.day, r.hour, r.minute);
    while (date.isBefore(now) || (r.weekday != null && date.weekday != r.weekday)) {
      date = date.add(const Duration(days: 1));
    }
    return date;
  }
}

class FakeReminderScheduler implements ReminderScheduler {
  bool grant;
  int permissionRequests = 0;
  final List<List<Reminder>> applied = [];

  FakeReminderScheduler({this.grant = true});

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return grant;
  }

  @override
  Future<void> apply(List<Reminder> reminders) async => applied.add(reminders);
}

final reminderSchedulerProvider =
    Provider<ReminderScheduler>((ref) => LocalNotificationsScheduler());
