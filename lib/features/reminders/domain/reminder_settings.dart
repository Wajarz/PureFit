import 'package:timezone/timezone.dart' as tz;

class Reminder {
  final String id;
  final String title;
  final String body;
  final int hour;
  final int minute;
  final bool enabled;

  /// null = tiap hari, selain itu `DateTime.monday..DateTime.sunday`.
  final int? weekday;

  const Reminder({
    required this.id,
    required this.title,
    required this.body,
    required this.hour,
    required this.minute,
    this.enabled = false,
    this.weekday,
  });

  Reminder copyWith({int? hour, int? minute, bool? enabled}) => Reminder(
        id: id,
        title: title,
        body: body,
        hour: hour ?? this.hour,
        minute: minute ?? this.minute,
        enabled: enabled ?? this.enabled,
        weekday: weekday,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'hour': hour,
        'minute': minute,
        'enabled': enabled,
        'weekday': weekday,
      };

  /// null jika data rusak.
  static Reminder? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final title = json['title'];
    final body = json['body'];
    final hour = json['hour'];
    final minute = json['minute'];
    final enabled = json['enabled'];
    final weekday = json['weekday'];
    if (id is! String || title is! String || body is! String) return null;
    if (hour is! int || hour < 0 || hour > 23) return null;
    if (minute is! int || minute < 0 || minute > 59) return null;
    if (enabled is! bool) return null;
    if (weekday != null && (weekday is! int || weekday < 1 || weekday > 7)) return null;
    return Reminder(
      id: id,
      title: title,
      body: body,
      hour: hour,
      minute: minute,
      enabled: enabled,
      weekday: weekday as int?,
    );
  }
}

const defaultReminders = <Reminder>[
  Reminder(id: 'sarapan', title: 'Waktunya sarapan', body: 'Catat sarapanmu supaya hitungan hari ini pas.', hour: 7, minute: 0),
  Reminder(id: 'makan_siang', title: 'Waktunya makan siang', body: 'Jangan lupa dicatat ya.', hour: 12, minute: 0),
  Reminder(id: 'makan_malam', title: 'Waktunya makan malam', body: 'Catat makan malammu di PureFit.', hour: 18, minute: 30),
  Reminder(id: 'minum', title: 'Minum air dulu', body: 'Segelas air membantu tubuh tetap segar.', hour: 10, minute: 0),
  Reminder(id: 'minum_sore', title: 'Minum air dulu', body: 'Sudah minum air sore ini?', hour: 15, minute: 0),
  Reminder(id: 'olahraga', title: 'Gerak sebentar yuk', body: 'Jalan kaki 15 menit juga sudah berarti.', hour: 17, minute: 0),
  Reminder(
    id: 'timbang',
    title: 'Waktunya timbang',
    body: 'Timbang di pagi hari, sebelum sarapan, agar hasilnya konsisten.',
    hour: 7,
    minute: 0,
    weekday: DateTime.monday,
  ),
  Reminder(id: 'check_in', title: 'Sudah check-in hari ini?', body: 'Cukup 10 detik untuk menyapa dirimu sendiri.', hour: 19, minute: 0),
];

/// Semua id bawaan muncul tepat sekali (nilai tersimpan menang); id asing dibuang.
List<Reminder> mergeWithDefaults(List<Reminder> saved) {
  return [
    for (final d in defaultReminders)
      saved.where((s) => s.id == d.id).firstOrNull ?? d,
  ];
}

/// Zona waktu lokal dari offset perangkat tanpa plugin tambahan.
// shortcut: hanya offset jam bulat (WIB/WITA/WIT, tanpa DST); selain itu pakai UTC, ganti dengan plugin zona waktu perangkat jika perlu.
tz.Location localLocationFromOffset(Duration offset) {
  if (offset.inMinutes % 60 != 0) return tz.UTC;
  final hours = offset.inHours;
  if (hours == 0) return tz.getLocation('UTC');
  // Nama zona Etc/GMT memakai tanda terbalik.
  return tz.getLocation('Etc/GMT${hours > 0 ? '-' : '+'}${hours.abs()}');
}

int notificationIdFor(String reminderId) {
  // Id pengingat check-in dari v1.1.0, supaya jadwal lama di HP diganti dan tidak dobel.
  if (reminderId == 'check_in') return 1907;
  final i = defaultReminders.indexWhere((r) => r.id == reminderId);
  return 100 + (i < 0 ? defaultReminders.length : i);
}
