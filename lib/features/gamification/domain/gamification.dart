import 'dart:math';

/// Logika check-in harian, streak, XP, level, misi, dan badge.
/// Semua tanggal memakai tanggal lokal HP (jam diabaikan).

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

/// Kunci tanggal "yyyy-mm-dd" untuk kolom `date` di database.
String dayKey(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

DateTime? parseDayKey(Object? value) {
  if (value is! String) return null;
  final parsed = DateTime.tryParse(value);
  return parsed == null ? null : dayOf(parsed);
}

// ───────────────────────── Check-in ─────────────────────────

class Mood {
  const Mood._();

  static const emojis = ['😞', '😕', '😐', '🙂', '😄'];
  static const labels = ['Berat', 'Kurang', 'Biasa', 'Baik', 'Senang'];

  static String emoji(int mood) => emojis[(mood - 1).clamp(0, 4)];
  static String label(int mood) => labels[(mood - 1).clamp(0, 4)];
}

enum SleepQuality {
  kurang('Kurang'),
  cukup('Cukup'),
  nyenyak('Nyenyak');

  const SleepQuality(this.label);
  final String label;

  static SleepQuality? byName(Object? name) {
    for (final s in values) {
      if (s.name == name) return s;
    }
    return null;
  }
}

class CheckIn {
  final DateTime day;
  final int mood; // 1–5
  final SleepQuality? sleep;

  CheckIn({required DateTime day, required this.mood, this.sleep}) : day = dayOf(day);
}

// ───────────────────────── Streak & perisai ─────────────────────────

class StreakInfo {
  /// Jumlah hari check-in berturut-turut (hari yang dilindungi perisai
  /// menyambung streak tetapi tidak menambah hitungan).
  final int current;
  final int best;

  /// Perisai yang tersisa (maks [StreakRules.maxShields]).
  final int shields;

  /// Hari terlewat yang ditutup perisai secara otomatis.
  final Set<DateTime> shieldedDays;

  const StreakInfo({this.current = 0, this.best = 0, this.shields = 0, this.shieldedDays = const {}});
}

class StreakRules {
  const StreakRules._();

  /// Dapat 1 perisai setiap 7 hari check-in berturut-turut.
  static const daysPerShield = 7;
  static const maxShields = 2;
}

/// Hitung streak dari tanggal check-in. Hari ini yang belum check-in tidak
/// memutus streak (masih ada waktu). Hari terlewat otomatis ditutup perisai
/// jika ada; jika tidak, streak mulai dari nol.
StreakInfo computeStreak(Iterable<DateTime> checkInDays, DateTime now) {
  final days = {for (final d in checkInDays) dayOf(d)};
  final today = dayOf(now);
  if (days.isEmpty) return const StreakInfo();
  final first = days.reduce((a, b) => a.isBefore(b) ? a : b);

  var current = 0;
  var best = 0;
  var shields = 0;
  var towardShield = 0;
  final shielded = <DateTime>{};
  for (var d = first; !d.isAfter(today); d = DateTime(d.year, d.month, d.day + 1)) {
    if (days.contains(d)) {
      current++;
      best = max(best, current);
      towardShield++;
      if (towardShield == StreakRules.daysPerShield) {
        shields = min(StreakRules.maxShields, shields + 1);
        towardShield = 0;
      }
    } else if (d == today) {
      // Hari ini belum check-in: belum terlewat.
    } else if (current > 0 && shields > 0) {
      shields--;
      shielded.add(d);
    } else {
      current = 0;
      towardShield = 0;
    }
  }
  return StreakInfo(current: current, best: best, shields: shields, shieldedDays: shielded);
}

// ───────────────────────── XP & level ─────────────────────────

enum XpAction {
  checkIn('check_in', 10, 'Check-in'),
  allMeals('all_meals', 15, 'Catat semua makan utama'),
  waterGoal('water_goal', 10, 'Target air minum'),
  workout('workout', 15, 'Olahraga'),
  weighIn('weigh_in', 10, 'Timbang berat'),
  mission('mission', 20, 'Misi harian');

  const XpAction(this.key, this.xp, this.label);
  final String key;
  final int xp;
  final String label;

  static XpAction? byKey(Object? key) {
    for (final a in values) {
      if (a.key == key) return a;
    }
    return null;
  }
}

class XpEvent {
  final DateTime day;
  final XpAction action;

  XpEvent(DateTime day, this.action) : day = dayOf(day);

  int get xp => action.xp;

  /// Kunci unik: XP sekali per aksi per hari.
  String get key => '${dayKey(day)}:${action.key}';
}

class LevelInfo {
  /// Level mulai dari 1.
  final int level;
  final String name;
  final int xp;
  final int floor;
  final int next;

  const LevelInfo({required this.level, required this.name, required this.xp, required this.floor, required this.next});

  int get toNext => next - xp;
  double get progress => next == floor ? 1 : ((xp - floor) / (next - floor)).clamp(0.0, 1.0);
}

class Levels {
  const Levels._();

  static const names = ['Pemula', 'Konsisten', 'Disiplin', 'Inspirasi'];

  /// Ambang XP level ke-n: 0, 100, 250, 450, 700, 1000, ... (selisih naik 50).
  static int threshold(int level) {
    if (level <= 1) return 0;
    var total = 0;
    for (var i = 1; i < level; i++) {
      total += 100 + 50 * (i - 1);
    }
    return total;
  }

  static String nameFor(int level) => names[min(level, names.length) - 1];

  static LevelInfo of(int xp) {
    var level = 1;
    while (xp >= threshold(level + 1)) {
      level++;
    }
    return LevelInfo(
      level: level,
      name: nameFor(level),
      xp: xp,
      floor: threshold(level),
      next: threshold(level + 1),
    );
  }
}

// ───────────────────────── Progres harian & misi ─────────────────────────

/// Ringkasan aktivitas satu hari untuk XP, misi, dan badge.
class DailyProgress {
  final bool breakfast;
  final bool lunch;
  final bool dinner;
  final int waterMl;
  final int waterTargetMl;
  final int workoutMinutes;
  final bool weighed;

  const DailyProgress({
    this.breakfast = false,
    this.lunch = false,
    this.dinner = false,
    this.waterMl = 0,
    this.waterTargetMl = 2500,
    this.workoutMinutes = 0,
    this.weighed = false,
  });

  bool get allMainMeals => breakfast && lunch && dinner;
  bool get waterGoal => waterMl >= waterTargetMl;
  bool get worked => workoutMinutes > 0;

  /// Aksi yang berhak mendapat XP hari ini (selain check-in dan misi).
  Set<XpAction> get earnedActions => {
        if (allMainMeals) XpAction.allMeals,
        if (waterGoal) XpAction.waterGoal,
        if (worked) XpAction.workout,
        if (weighed) XpAction.weighIn,
      };
}

class DailyMission {
  final String id;
  final String title;
  final bool Function(DailyProgress progress) isDone;

  const DailyMission(this.id, this.title, this.isDone);
}

final dailyMissions = <DailyMission>[
  DailyMission('sarapan', 'Catat sarapanmu hari ini', (p) => p.breakfast),
  DailyMission('air_2l', 'Minum minimal 2.000 ml air', (p) => p.waterMl >= 2000),
  DailyMission('gerak_15', 'Bergerak minimal 15 menit', (p) => p.workoutMinutes >= 15),
  DailyMission('lengkap', 'Catat sarapan, makan siang, dan makan malam', (p) => p.allMainMeals),
  DailyMission('timbang', 'Timbang berat badan hari ini', (p) => p.weighed),
  DailyMission('gerak_30', 'Olahraga 30 menit, boleh dicicil', (p) => p.workoutMinutes >= 30),
  DailyMission('air_target', 'Capai target air minum harianmu', (p) => p.waterGoal),
];

/// Satu misi per hari, sama sepanjang hari itu.
DailyMission missionFor(DateTime day) {
  final d = dayOf(day);
  final index = d.difference(DateTime(2026)).inDays % dailyMissions.length;
  return dailyMissions[index < 0 ? index + dailyMissions.length : index];
}

// ───────────────────────── Badge ─────────────────────────

class BadgeDef {
  final String id;
  final String name;
  final String requirement;

  const BadgeDef(this.id, this.name, this.requirement);
}

class Badges {
  const Badges._();

  static const langkahPertama = BadgeDef('langkah_pertama', 'Langkah Pertama', 'Check-in pertama kali');
  static const konsisten3 = BadgeDef('konsisten_3', 'Konsisten 3 Hari', 'Streak check-in 3 hari');
  static const seminggu = BadgeDef('seminggu_hebat', 'Seminggu Hebat', 'Streak check-in 7 hari');
  static const konsisten30 = BadgeDef('konsisten_30', 'Konsisten 30 Hari', 'Streak check-in 30 hari');
  static const catatMakan7 = BadgeDef('catat_makan_7', 'Catat Makan 7 Hari', 'Catat makanan 7 hari berturut-turut');
  static const pejuangAir = BadgeDef('pejuang_air', 'Pejuang Air', 'Capai target air minum 7 hari');
  static const aktif150 = BadgeDef('aktif_150', 'Aktif 150 Menit', '150 menit aktivitas sedang dalam seminggu');
  static const trenTurun = BadgeDef('tren_turun', 'Tren Turun', 'Rata-rata berat mingguan turun 4 minggu berturut-turut');
  static const pagiSehat = BadgeDef('pagi_sehat', 'Pagi Sehat', 'Catat sarapan 5 hari dalam seminggu');

  static const all = [
    langkahPertama,
    konsisten3,
    seminggu,
    konsisten30,
    catatMakan7,
    pejuangAir,
    aktif150,
    trenTurun,
    pagiSehat,
  ];

  static BadgeDef? byId(String id) {
    for (final b in all) {
      if (b.id == id) return b;
    }
    return null;
  }
}

/// Data untuk menilai badge.
class BadgeInputs {
  final int bestStreak;

  /// Hari yang punya catatan makan (30 hari terakhir cukup).
  final Set<DateTime> foodLogDays;
  final Set<DateTime> breakfastDays;

  /// Berapa hari target air tercapai (dari XP water_goal).
  final int waterGoalDays;
  final int weekModerateMinutes;

  /// Berat harian (satu angka per hari).
  final Map<DateTime, double> dailyWeights;

  /// Badge Tren Turun hanya untuk tujuan menurunkan berat.
  final bool losingWeightGoal;

  const BadgeInputs({
    this.bestStreak = 0,
    this.foodLogDays = const {},
    this.breakfastDays = const {},
    this.waterGoalDays = 0,
    this.weekModerateMinutes = 0,
    this.dailyWeights = const {},
    this.losingWeightGoal = false,
  });
}

int longestRun(Set<DateTime> days) {
  if (days.isEmpty) return 0;
  final sorted = days.map(dayOf).toSet().toList()..sort();
  var best = 1;
  var run = 1;
  for (var i = 1; i < sorted.length; i++) {
    final gap = DateTime(sorted[i - 1].year, sorted[i - 1].month, sorted[i - 1].day + 1);
    run = gap == sorted[i] ? run + 1 : 1;
    best = max(best, run);
  }
  return best;
}

/// Ada jendela 7 hari dengan minimal [count] hari di [days].
bool hasDaysInAnyWeek(Set<DateTime> days, int count) {
  final sorted = days.map(dayOf).toSet().toList()..sort();
  for (var i = 0; i + count - 1 < sorted.length; i++) {
    if (sorted[i + count - 1].difference(sorted[i]).inDays < 7) return true;
  }
  return false;
}

/// Rata-rata berat per minggu (berakhir hari ini) turun 4 kali berturut-turut:
/// perlu 5 minggu data dan setiap minggu lebih rendah dari minggu sebelumnya.
bool weightTrendDown(Map<DateTime, double> dailyWeights, DateTime now, {int weeks = 4}) {
  final today = dayOf(now);
  final means = <double>[];
  for (var w = weeks; w >= 0; w--) {
    final end = today.subtract(Duration(days: 7 * w));
    final start = end.subtract(const Duration(days: 6));
    final values = [
      for (final e in dailyWeights.entries)
        if (!dayOf(e.key).isBefore(start) && !dayOf(e.key).isAfter(end)) e.value,
    ];
    if (values.isEmpty) return false;
    means.add(values.reduce((a, b) => a + b) / values.length);
  }
  for (var i = 1; i < means.length; i++) {
    if (means[i] >= means[i - 1]) return false;
  }
  return true;
}

/// Badge yang syaratnya terpenuhi.
Set<String> qualifiedBadges(BadgeInputs inputs, DateTime now) => {
      if (inputs.bestStreak >= 1) Badges.langkahPertama.id,
      if (inputs.bestStreak >= 3) Badges.konsisten3.id,
      if (inputs.bestStreak >= 7) Badges.seminggu.id,
      if (inputs.bestStreak >= 30) Badges.konsisten30.id,
      if (longestRun(inputs.foodLogDays) >= 7) Badges.catatMakan7.id,
      if (inputs.waterGoalDays >= 7) Badges.pejuangAir.id,
      if (inputs.weekModerateMinutes >= 150) Badges.aktif150.id,
      if (inputs.losingWeightGoal && weightTrendDown(inputs.dailyWeights, now)) Badges.trenTurun.id,
      if (hasDaysInAnyWeek(inputs.breakfastDays, 5)) Badges.pagiSehat.id,
    };
