import 'dart:math';

/// Intensitas menurut panduan WHO: 1 menit berat setara 2 menit sedang.
enum Intensity { ringan, sedang, berat }

enum ActivityKind { kardio, kekuatan, kelenturan }

/// Aktivitas dengan nilai MET (Compendium of Physical Activities, dibulatkan).
class ExerciseActivity {
  final String id;
  final String name;
  final double met;
  final Intensity intensity;
  final ActivityKind kind;

  /// Alat yang dibutuhkan; null = tanpa alat.
  final String? equipment;
  final List<String> aliases;

  const ExerciseActivity(
    this.id,
    this.name,
    this.met,
    this.intensity,
    this.kind, {
    this.equipment,
    this.aliases = const [],
  });
}

/// Alat yang bisa dimiliki pengguna.
class Equipment {
  static const sepeda = 'sepeda';
  static const dumbbell = 'dumbbell';
  static const tali = 'tali';
  static const kolam = 'kolam';
}

/// Tabel MET aktivitas umum.
const exerciseActivities = [
  ExerciseActivity('jalan_santai', 'Jalan santai', 3.0, Intensity.ringan, ActivityKind.kardio,
      aliases: ['jalan kaki', 'jalan']),
  ExerciseActivity('jalan_cepat', 'Jalan cepat', 4.3, Intensity.sedang, ActivityKind.kardio,
      aliases: ['brisk walking', 'jalan cepat']),
  ExerciseActivity('jogging', 'Jogging', 7.0, Intensity.berat, ActivityKind.kardio,
      aliases: ['lari pelan', 'lari', 'running']),
  ExerciseActivity('bersepeda_santai', 'Bersepeda santai', 4.0, Intensity.sedang, ActivityKind.kardio,
      equipment: Equipment.sepeda, aliases: ['sepeda santai', 'gowes santai']),
  ExerciseActivity('bersepeda', 'Bersepeda sedang (16–19 km/jam)', 6.8, Intensity.berat,
      ActivityKind.kardio, equipment: Equipment.sepeda, aliases: ['sepeda', 'gowes', 'cycling']),
  ExerciseActivity('senam_aerobik', 'Senam aerobik', 6.5, Intensity.sedang, ActivityKind.kardio,
      aliases: ['senam', 'aerobik', 'zumba']),
  ExerciseActivity('lompat_tali', 'Lompat tali', 11.0, Intensity.berat, ActivityKind.kardio,
      equipment: Equipment.tali, aliases: ['skipping', 'jump rope']),
  ExerciseActivity('renang', 'Renang santai', 6.0, Intensity.sedang, ActivityKind.kardio,
      equipment: Equipment.kolam, aliases: ['berenang', 'swimming']),
  ExerciseActivity('latihan_beban_tubuh', 'Latihan beban tubuh (push up, squat, plank)', 3.8,
      Intensity.sedang, ActivityKind.kekuatan, aliases: ['bodyweight', 'push up', 'squat', 'calisthenics']),
  ExerciseActivity('angkat_beban', 'Angkat beban', 5.0, Intensity.sedang, ActivityKind.kekuatan,
      equipment: Equipment.dumbbell, aliases: ['gym', 'beban', 'dumbbell', 'weight training']),
  ExerciseActivity('yoga', 'Yoga / peregangan', 2.5, Intensity.ringan, ActivityKind.kelenturan,
      aliases: ['peregangan', 'stretching', 'pilates']),
];

/// Cari aktivitas dari teks bebas ("jalan cepat 30 menit"). Kecocokan
/// terpanjang menang, supaya "jalan cepat" tidak terbaca "jalan santai".
ExerciseActivity? findActivity(String query) {
  final q = query.toLowerCase().trim();
  ExerciseActivity? best;
  var bestLength = 0;
  for (final activity in exerciseActivities) {
    if (activity.id == q) return activity;
    for (final key in [activity.name.toLowerCase(), ...activity.aliases]) {
      if (q.contains(key) && key.length > bestLength) {
        best = activity;
        bestLength = key.length;
      }
    }
  }
  return best;
}

/// Kalori terbakar = MET × berat badan (kg) × durasi (jam).
int burnedCalories(ExerciseActivity activity, {required double weightKg, required int minutes}) {
  if (weightKg <= 0 || minutes <= 0) return 0;
  return (activity.met * weightKg * minutes / 60).round();
}

class ExerciseSession {
  final ExerciseActivity activity;
  final int minutes;
  final int calories;

  const ExerciseSession(this.activity, this.minutes, this.calories);

  /// Menit setara intensitas sedang (WHO): berat dihitung 2×.
  int get moderateEquivalent => switch (activity.intensity) {
        Intensity.berat => minutes * 2,
        Intensity.sedang => minutes,
        Intensity.ringan => 0,
      };
}

class ExerciseDay {
  final String dayName;
  final List<ExerciseSession> sessions;

  const ExerciseDay(this.dayName, this.sessions);

  bool get isRest => sessions.isEmpty;
  int get minutes => sessions.fold(0, (s, x) => s + x.minutes);
  int get calories => sessions.fold(0, (s, x) => s + x.calories);
}

class WeeklyExercisePlan {
  final List<ExerciseDay> days;

  /// Target menit setara sedang per minggu yang dipakai menyusun jadwal.
  final int targetModerateMinutes;
  final List<String> notes;

  const WeeklyExercisePlan(this.days, this.targetModerateMinutes, this.notes);

  int get moderateMinutes => days
      .expand((d) => d.sessions)
      .where((s) => s.activity.kind == ActivityKind.kardio)
      .fold(0, (sum, s) => sum + s.moderateEquivalent);

  int get strengthDays =>
      days.where((d) => d.sessions.any((s) => s.activity.kind == ActivityKind.kekuatan)).length;

  int get totalCalories => days.fold(0, (s, d) => s + d.calories);

  /// Memenuhi panduan WHO: ≥150 menit sedang (atau setaranya) + kekuatan 2×.
  bool get meetsWho => moderateMinutes >= ExerciseAdvisor.whoMinimumMinutes && strengthDays >= 2;
}

/// Saran olahraga tanpa LLM, mengacu panduan WHO.
class ExerciseAdvisor {
  static const whoMinimumMinutes = 150;
  static const whoExtraMinutes = 300;

  /// Kenaikan durasi per minggu jika pengguna konsisten.
  static const weeklyProgression = 0.10;

  static const dayNames = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

  /// Menit sedang awal per level aktivitas.
  static const _baseMinutes = {
    'sedentary': 150,
    'lightly_active': 150,
    'moderately_active': 200,
    'very_active': 250,
    'extra_active': 300,
  };

  /// Target menit setara sedang per minggu, naik 10% per minggu konsisten,
  /// tidak lebih dari 300 menit.
  static int targetMinutes({
    required String activityLevel,
    required String goalType,
    int consistentWeeks = 0,
  }) {
    var base = (_baseMinutes[activityLevel] ?? 150).toDouble();
    if (goalType == 'weight_loss') base += 30;
    final progressed = base * pow(1 + weeklyProgression, max(0, consistentWeeks));
    return min(whoExtraMinutes, (progressed / 5).round() * 5);
  }

  static WeeklyExercisePlan weeklyPlan({
    required double weightKg,
    required String activityLevel,
    required String goalType,
    int? minutesPerDay,
    Set<String> equipment = const {},
    int consistentWeeks = 0,
    List<String> healthConditions = const [],
  }) {
    final notes = <String>[];
    final target = targetMinutes(
      activityLevel: activityLevel,
      goalType: goalType,
      consistentWeeks: consistentWeeks,
    );
    final available = minutesPerDay ?? 60;
    final strengthCount = goalType == 'weight_gain' ? 3 : 2;

    bool has(ExerciseActivity a) => a.equipment == null || equipment.contains(a.equipment);
    final moderate = exerciseActivities
        .where((a) => a.kind == ActivityKind.kardio && a.intensity == Intensity.sedang && has(a))
        .toList();
    final vigorous = exerciseActivities
        .where((a) => a.kind == ActivityKind.kardio && a.intensity == Intensity.berat && has(a))
        .toList();
    final strength = equipment.contains(Equipment.dumbbell)
        ? exerciseActivities.firstWhere((a) => a.id == 'angkat_beban')
        : exerciseActivities.firstWhere((a) => a.id == 'latihan_beban_tubuh');
    final stretch = exerciseActivities.firstWhere((a) => a.id == 'yoga');

    // Hari kekuatan tidak berurutan; Minggu istirahat aktif.
    final strengthDays = strengthCount == 3 ? {0, 2, 4} : {0, 3};
    const cardioDays = [0, 1, 2, 3, 4, 5];
    final strengthMinutes = min(available, 20);

    // Kebutuhan kardio dibagi rata ke hari yang masih punya waktu (≥10 menit
    // setelah latihan kekuatan); jika waktunya kurang, pakai intensitas berat.
    int roomOn(int day) => max(0, available - (strengthDays.contains(day) ? strengthMinutes : 0));
    final openDays = cardioDays.where((d) => roomOn(d) >= 10).toList();
    var remaining = target;
    final sessionsByDay = List.generate(7, (_) => <ExerciseSession>[]);
    var index = 0;
    for (var i = 0; i < openDays.length && remaining > 0; i++) {
      final day = openDays[i];
      final room = roomOn(day);
      final need = (remaining / (openDays.length - i) / 5).ceil() * 5;
      ExerciseSession session;
      if (need <= room) {
        final activity = moderate[index++ % moderate.length];
        session = ExerciseSession(activity, need,
            burnedCalories(activity, weightKg: weightKg, minutes: need));
      } else if (vigorous.isNotEmpty) {
        // Waktu terbatas: pakai intensitas berat (1 menit = 2 menit sedang).
        final activity = vigorous[index++ % vigorous.length];
        final minutes = min(room, (need / 2 / 5).ceil() * 5);
        session = ExerciseSession(activity, minutes,
            burnedCalories(activity, weightKg: weightKg, minutes: minutes));
      } else {
        final activity = moderate[index++ % moderate.length];
        session = ExerciseSession(activity, room,
            burnedCalories(activity, weightKg: weightKg, minutes: room));
      }
      sessionsByDay[day].add(session);
      remaining -= session.moderateEquivalent;
    }
    for (final day in strengthDays) {
      sessionsByDay[day].add(ExerciseSession(strength, strengthMinutes,
          burnedCalories(strength, weightKg: weightKg, minutes: strengthMinutes)));
    }
    sessionsByDay[6].add(ExerciseSession(stretch, min(available, 15),
        burnedCalories(stretch, weightKg: weightKg, minutes: min(available, 15))));

    final days = [
      for (var i = 0; i < 7; i++) ExerciseDay(dayNames[i], sessionsByDay[i]),
    ];
    final plan = WeeklyExercisePlan(days, target, notes);
    if (!plan.meetsWho) {
      notes.add('Waktu yang tersedia belum cukup untuk 150 menit aktivitas sedang per minggu. '
          'Tambah sedikit demi sedikit, misalnya 5 menit per hari.');
    }
    if (consistentWeeks > 0 && target < whoExtraMinutes) {
      notes.add('Kamu konsisten $consistentWeeks minggu, durasi dinaikkan sekitar 10% per minggu.');
    }
    if (healthConditions.isNotEmpty) {
      notes.add('Karena ada kondisi kesehatan, konsultasikan jenis dan intensitas olahraga ke dokter.');
    }
    return plan;
  }
}
