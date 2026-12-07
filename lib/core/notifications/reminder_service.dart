import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:purefit/core/notifications/reminder_settings.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

export 'package:purefit/core/notifications/reminder_settings.dart';

/// Menjadwalkan pengingat check-in harian di perangkat.
abstract class ReminderScheduler {
  /// Minta izin notifikasi (Android 13+ / iOS). True jika diizinkan.
  Future<bool> requestPermission();

  /// Jadwalkan ulang: berulang setiap hari mulai [first].
  Future<void> schedule(DateTime first, String title, String body);
  Future<void> cancel();
}

/// Tempat menyimpan pengaturan pengingat.
abstract class ReminderStore {
  Future<ReminderSettings> load();
  Future<void> save(ReminderSettings settings);
}

class SecureReminderStore implements ReminderStore {
  SecureReminderStore({FlutterSecureStorage? storage}) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _key = 'purefit.reminder.v1';

  @override
  Future<ReminderSettings> load() async => ReminderSettings.decode(await _storage.read(key: _key));

  @override
  Future<void> save(ReminderSettings settings) => _storage.write(key: _key, value: settings.encode());
}

class MemoryReminderStore implements ReminderStore {
  ReminderSettings settings;

  MemoryReminderStore([this.settings = const ReminderSettings()]);

  @override
  Future<ReminderSettings> load() async => settings;

  @override
  Future<void> save(ReminderSettings value) async => settings = value;
}

/// Tidak melakukan apa-apa (web, desktop, uji).
class NoopReminderScheduler implements ReminderScheduler {
  DateTime? scheduledAt;
  bool permission;

  NoopReminderScheduler({this.permission = true});

  @override
  Future<bool> requestPermission() async => permission;

  @override
  Future<void> schedule(DateTime first, String title, String body) async => scheduledAt = first;

  @override
  Future<void> cancel() async => scheduledAt = null;
}

/// flutter_local_notifications untuk Android dan iOS.
class LocalReminderScheduler implements ReminderScheduler {
  static const _id = 1907;
  static const _channelId = 'purefit_checkin';

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  static bool get supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _init() => _ready ??= () async {
        tz_data.initializeTimeZones();
        tz.setLocalLocation(_localLocation(DateTime.now().timeZoneOffset));
        await _plugin.initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings('@mipmap/ic_launcher'),
            iOS: DarwinInitializationSettings(
              requestAlertPermission: false,
              requestSoundPermission: false,
              requestBadgePermission: false,
            ),
          ),
        );
      }();

  /// Zona waktu dari offset HP (tanpa plugin tambahan): WIB/WITA/WIT,
  /// atau zona offset tetap untuk lokasi lain.
  static tz.Location _localLocation(Duration offset) {
    final minutes = offset.inMinutes;
    const indonesia = {420: 'Asia/Jakarta', 480: 'Asia/Makassar', 540: 'Asia/Jayapura'};
    final name = indonesia[minutes];
    if (name != null) return tz.getLocation(name);
    if (minutes % 60 == 0) {
      final hours = minutes ~/ 60;
      // Penamaan Etc/GMT terbalik: UTC+7 = Etc/GMT-7.
      final etc = hours == 0 ? 'Etc/UTC' : 'Etc/GMT${hours > 0 ? '-' : '+'}${hours.abs()}';
      try {
        return tz.getLocation(etc);
      } catch (_) {}
    }
    return tz.UTC;
  }

  @override
  Future<bool> requestPermission() async {
    await _init();
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? true;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, sound: true) ?? false;
  }

  @override
  Future<void> schedule(DateTime first, String title, String body) async {
    await _init();
    await _plugin.cancel(id: _id);
    await _plugin.zonedSchedule(
      id: _id,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(first, tz.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          'Pengingat check-in',
          channelDescription: 'Pengingat harian untuk check-in di PureFit',
        ),
        iOS: DarwinNotificationDetails(),
      ),
      // Tidak perlu alarm tepat waktu (tanpa izin SCHEDULE_EXACT_ALARM).
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  @override
  Future<void> cancel() async {
    await _init();
    await _plugin.cancel(id: _id);
  }
}
