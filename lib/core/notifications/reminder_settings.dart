import 'dart:convert';

/// Pengaturan pengingat check-in harian (notifikasi lokal saja).
class ReminderSettings {
  static const defaultHour = 19;
  static const defaultMinute = 0;

  final bool enabled;
  final int hour;
  final int minute;

  const ReminderSettings({this.enabled = true, this.hour = defaultHour, this.minute = defaultMinute});

  ReminderSettings copyWith({bool? enabled, int? hour, int? minute}) => ReminderSettings(
        enabled: enabled ?? this.enabled,
        hour: hour ?? this.hour,
        minute: minute ?? this.minute,
      );

  String get timeLabel => '${hour.toString().padLeft(2, '0')}.${minute.toString().padLeft(2, '0')}';

  String encode() => jsonEncode({'enabled': enabled, 'hour': hour, 'minute': minute});

  static ReminderSettings decode(String? raw) {
    if (raw == null || raw.isEmpty) return const ReminderSettings();
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return const ReminderSettings();
      final hour = data['hour'];
      final minute = data['minute'];
      return ReminderSettings(
        enabled: data['enabled'] != false,
        hour: hour is int && hour >= 0 && hour < 24 ? hour : defaultHour,
        minute: minute is int && minute >= 0 && minute < 60 ? minute : defaultMinute,
      );
    } catch (_) {
      return const ReminderSettings();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ReminderSettings && other.enabled == enabled && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(enabled, hour, minute);
}

/// Kalimat pengingat yang hangat dan tidak menghakimi.
class ReminderTexts {
  const ReminderTexts._();

  static const messages = [
    ('Sudah check-in hari ini? 🌱', 'Cukup 10 detik untuk menyapa dirimu sendiri. Yuk, catat suasana hatimu.'),
    ('Halo, apa kabar hari ini?', 'Check-in sebentar yuk, langkah kecil yang menjaga semangatmu.'),
    ('Waktunya check-in 🔥', 'Streak-mu menunggu. Apa pun harimu, kamu tetap hebat sudah mencoba.'),
    ('Jangan lupa dirimu ya 💚', 'Luangkan sebentar untuk check-in dan lihat progres harianmu.'),
  ];

  /// Satu kalimat per tanggal supaya tidak selalu sama.
  static (String, String) forDay(DateTime day) =>
      messages[(day.year * 400 + day.month * 31 + day.day) % messages.length];
}

/// Waktu notifikasi berikutnya: hari ini jika belum lewat dan belum
/// check-in, selain itu besok.
DateTime nextReminderTime(ReminderSettings settings, DateTime now, {required bool checkedInToday}) {
  final today = DateTime(now.year, now.month, now.day, settings.hour, settings.minute);
  if (!checkedInToday && today.isAfter(now)) return today;
  return DateTime(now.year, now.month, now.day + 1, settings.hour, settings.minute);
}
