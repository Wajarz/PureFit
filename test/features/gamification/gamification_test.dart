import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/notifications/reminder_provider.dart';
import 'package:purefit/features/gamification/data/gamification_repository.dart';
import 'package:purefit/features/gamification/presentation/gamification_provider.dart';

DateTime d(int day, [int hour = 9]) => DateTime(2026, 12, day, hour);

void main() {
  group('streak', () {
    test('kosong = 0', () {
      expect(computeStreak(const [], d(10)).current, 0);
    });

    test('berturut-turut, hari ini belum check-in tidak memutus', () {
      final info = computeStreak([d(7), d(8), d(9)], d(10, 8));
      expect(info.current, 3);
      expect(info.best, 3);
    });

    test('terlewat tanpa perisai: mulai dari nol', () {
      final info = computeStreak([d(1), d(2), d(3), d(5)], d(5, 20));
      expect(info.current, 1);
      expect(info.best, 3);
    });

    test('perisai didapat tiap 7 hari dan otomatis menutup hari terlewat', () {
      // 1–7 check-in (dapat 1 perisai), 8 terlewat, 9–10 check-in.
      final days = [for (var i = 1; i <= 7; i++) d(i), d(9), d(10)];
      final info = computeStreak(days, d(10, 21));
      expect(info.current, 9);
      expect(info.shields, 0);
      expect(info.shieldedDays, {DateTime(2026, 12, 8)});
    });

    test('perisai maksimal 2', () {
      final days = [for (var i = 1; i <= 28; i++) d(i)];
      expect(computeStreak(days, d(28, 21)).shields, StreakRules.maxShields);
    });

    test('dua hari terlewat dengan satu perisai: streak putus', () {
      final days = [for (var i = 1; i <= 7; i++) d(i), d(10)];
      final info = computeStreak(days, d(10, 21));
      expect(info.current, 1);
      expect(info.best, 7);
    });

    test('tanggal lokal: jam diabaikan', () {
      final info = computeStreak([DateTime(2026, 12, 1, 23, 50), DateTime(2026, 12, 2, 0, 10)], d(2));
      expect(info.current, 2);
    });
  });

  group('level', () {
    test('ambang 100/250/450 dan nama', () {
      expect(Levels.of(0).name, 'Pemula');
      expect(Levels.of(99).level, 1);
      expect(Levels.of(100).name, 'Konsisten');
      expect(Levels.of(249).name, 'Konsisten');
      expect(Levels.of(250).name, 'Disiplin');
      expect(Levels.of(450).name, 'Inspirasi');
      expect(Levels.of(700).level, 5);
      expect(Levels.of(700).name, 'Inspirasi');
      expect(Levels.of(120).toNext, 130);
      expect(Levels.of(175).progress, closeTo(0.5, 0.001));
    });
  });

  group('XP & misi', () {
    test('aksi harian yang berhak XP', () {
      const progress = DailyProgress(
        breakfast: true,
        lunch: true,
        dinner: true,
        waterMl: 2500,
        waterTargetMl: 2500,
        workoutMinutes: 20,
        weighed: true,
      );
      expect(progress.earnedActions, {XpAction.allMeals, XpAction.waterGoal, XpAction.workout, XpAction.weighIn});
      expect(const DailyProgress(breakfast: true, lunch: true).earnedActions, isEmpty);
    });

    test('nilai XP sesuai panduan', () {
      expect(XpAction.checkIn.xp, 10);
      expect(XpAction.allMeals.xp, 15);
      expect(XpAction.waterGoal.xp, 10);
      expect(XpAction.workout.xp, 15);
      expect(XpAction.weighIn.xp, 10);
      expect(XpAction.mission.xp, 20);
    });

    test('satu misi per hari, sama sepanjang hari', () {
      expect(missionFor(d(5, 7)).id, missionFor(d(5, 22)).id);
      final week = {for (var i = 1; i <= 7; i++) missionFor(d(i)).id};
      expect(week.length, greaterThan(1));
    });
  });

  group('notifier', () {
    late DateTime now;
    late InMemoryGamificationRepository repository;
    late GamificationNotifier notifier;

    setUp(() async {
      now = d(10, 8);
      repository = InMemoryGamificationRepository();
      notifier = GamificationNotifier(repository: repository, now: () => now);
      await notifier.load();
    });

    tearDown(() => notifier.dispose());

    test('check-in sekali sehari: +10 XP, streak, badge Langkah Pertama', () async {
      final result = notifier.checkIn(mood: 4, sleep: SleepQuality.cukup);
      expect(result, isNotNull);
      expect(result!.xpGained, 10);
      expect(result.streak, 1);
      expect(result.newBadges.map((b) => b.id), contains(Badges.langkahPertama.id));
      expect(notifier.checkIn(mood: 2), isNull);
      await Future<void>.delayed(Duration.zero);
      expect(repository.checkIns.single.mood, 4);
      expect(repository.checkIns.single.sleep, SleepQuality.cukup);
      expect(repository.xpEvents.where((e) => e.action == XpAction.checkIn), hasLength(1));
      expect(repository.badges.keys, contains('langkah_pertama'));
    });

    test('XP aksi hanya sekali per hari, timbang maks 1×/hari', () {
      const progress = DailyProgress(weighed: true, workoutMinutes: 30);
      notifier.updateProgress(progress);
      notifier.updateProgress(progress);
      final weighIns = notifier.state.xpEvents.values.where((e) => e.action == XpAction.weighIn);
      expect(weighIns, hasLength(1));
      now = d(11, 8);
      notifier.updateProgress(progress);
      expect(notifier.state.xpEvents.values.where((e) => e.action == XpAction.weighIn), hasLength(2));
    });

    test('misi selesai memberi +20 XP', () {
      final mission = notifier.state.mission;
      // Progres yang memenuhi semua misi.
      const all = DailyProgress(
        breakfast: true,
        lunch: true,
        dinner: true,
        waterMl: 3000,
        workoutMinutes: 45,
        weighed: true,
      );
      expect(mission.isDone(all), isTrue);
      notifier.updateProgress(all);
      expect(notifier.state.missionDone, isTrue);
      expect(notifier.state.totalXp, 15 + 10 + 15 + 10 + 20);
    });

    test('badge dari aktivitas lain diumumkan sekali', () {
      notifier.updateBadgeInputs(BadgeInputs(weekModerateMinutes: 150));
      expect(notifier.state.badges.keys, contains('aktif_150'));
      expect(notifier.takeNewBadges().map((b) => b.id), ['aktif_150']);
      expect(notifier.takeNewBadges(), isEmpty);
    });

    test('data server dimuat dan digabung', () async {
      final repo = InMemoryGamificationRepository(
        checkIns: [CheckIn(day: d(8), mood: 3), CheckIn(day: d(9), mood: 5)],
        xpEvents: [XpEvent(d(8), XpAction.checkIn), XpEvent(d(9), XpAction.checkIn)],
        badges: {'langkah_pertama': d(8)},
      );
      final n = GamificationNotifier(repository: repo, now: () => d(10, 8));
      addTearDown(n.dispose);
      await n.load();
      expect(n.state.dailyStreak, 2);
      expect(n.state.totalXp, 20);
      expect(n.takeNewBadges(), isEmpty, reason: 'badge lama tidak diumumkan ulang');
      n.checkIn(mood: 4);
      expect(n.state.dailyStreak, 3);
      expect(n.state.badges.keys, contains('konsisten_3'));
    });

    test('Mode Demo (tanpa repository) tetap jalan', () {
      final n = GamificationNotifier(now: () => d(10));
      addTearDown(n.dispose);
      n.load();
      expect(n.checkIn(), isNotNull);
      expect(n.state.dailyStreak, 1);
    });
  });

  group('badge', () {
    test('Catat Makan 7 Hari butuh 7 hari berturut-turut', () {
      final six = {for (var i = 1; i <= 6; i++) DateTime(2026, 12, i)};
      expect(qualifiedBadges(BadgeInputs(foodLogDays: six), d(10)), isNot(contains('catat_makan_7')));
      final seven = {...six, DateTime(2026, 12, 7)};
      expect(qualifiedBadges(BadgeInputs(foodLogDays: seven), d(10)), contains('catat_makan_7'));
      final gap = {...six, DateTime(2026, 12, 8)};
      expect(qualifiedBadges(BadgeInputs(foodLogDays: gap), d(10)), isNot(contains('catat_makan_7')));
    });

    test('Pagi Sehat: sarapan 5 hari dalam seminggu', () {
      final spread = {DateTime(2026, 12, 1), DateTime(2026, 12, 3), DateTime(2026, 12, 4), DateTime(2026, 12, 6), DateTime(2026, 12, 7)};
      expect(qualifiedBadges(BadgeInputs(breakfastDays: spread), d(10)), contains('pagi_sehat'));
      final tooSpread = {DateTime(2026, 12, 1), DateTime(2026, 12, 3), DateTime(2026, 12, 5), DateTime(2026, 12, 7), DateTime(2026, 12, 9)};
      expect(qualifiedBadges(BadgeInputs(breakfastDays: tooSpread), d(10)), isNot(contains('pagi_sehat')));
    });

    test('Pejuang Air dan Aktif 150 Menit', () {
      expect(qualifiedBadges(const BadgeInputs(waterGoalDays: 7), d(10)), contains('pejuang_air'));
      expect(qualifiedBadges(const BadgeInputs(waterGoalDays: 6), d(10)), isNot(contains('pejuang_air')));
      expect(qualifiedBadges(const BadgeInputs(weekModerateMinutes: 149), d(10)), isNot(contains('aktif_150')));
    });

    test('Tren Turun: rata-rata mingguan turun 4 minggu, hanya untuk target turun berat', () {
      final now = DateTime(2026, 12, 31);
      final weights = <DateTime, double>{
        for (var w = 0; w <= 4; w++) now.subtract(Duration(days: 7 * w + 1)): 70.0 + w * 0.4,
      };
      expect(weightTrendDown(weights, now), isTrue);
      expect(qualifiedBadges(BadgeInputs(dailyWeights: weights, losingWeightGoal: true), now), contains('tren_turun'));
      expect(qualifiedBadges(BadgeInputs(dailyWeights: weights), now), isNot(contains('tren_turun')));
      final flat = {...weights, now.subtract(const Duration(days: 8)): 69.0};
      flat[now.subtract(const Duration(days: 1))] = 70.5;
      expect(weightTrendDown(flat, now), isFalse);
      // Satu minggu tanpa data: belum bisa dinilai.
      final missing = Map.of(weights)..remove(now.subtract(const Duration(days: 15)));
      expect(weightTrendDown(missing, now), isFalse);
    });

    test('badge terkunci punya syarat yang jelas', () {
      for (final b in Badges.all) {
        expect(b.requirement, isNotEmpty);
        expect(RegExp(r'^[a-z0-9_]{2,40}$').hasMatch(b.id), isTrue, reason: b.id);
      }
    });
  });

  group('pengingat', () {
    test('jadwal berikutnya: hari ini jika belum lewat & belum check-in, selain itu besok', () {
      const settings = ReminderSettings();
      expect(nextReminderTime(settings, d(10, 8), checkedInToday: false), DateTime(2026, 12, 10, 19));
      expect(nextReminderTime(settings, d(10, 8), checkedInToday: true), DateTime(2026, 12, 11, 19));
      expect(nextReminderTime(settings, d(10, 20), checkedInToday: false), DateTime(2026, 12, 11, 19));
    });

    test('pengaturan default 19.00 aktif, JSON aman', () {
      expect(const ReminderSettings().timeLabel, '19.00');
      expect(ReminderSettings.decode('rusak').enabled, isTrue);
      final s = ReminderSettings.decode(const ReminderSettings(enabled: false, hour: 7, minute: 5).encode());
      expect(s, const ReminderSettings(enabled: false, hour: 7, minute: 5));
      expect(ReminderSettings.decode('{"hour": 30}').hour, 19);
    });

    test('check-in: minta izin lalu jadwalkan besok; dimatikan: dibatalkan', () async {
      final scheduler = NoopReminderScheduler();
      final notifier = ReminderNotifier(MemoryReminderStore(), scheduler, now: () => d(10, 8));
      addTearDown(notifier.dispose);
      await notifier.afterCheckIn();
      expect(scheduler.scheduledAt, DateTime(2026, 12, 11, 19));
      await notifier.setTime(6, 30, checkedInToday: true);
      expect(scheduler.scheduledAt, DateTime(2026, 12, 11, 6, 30));
      await notifier.setEnabled(false, checkedInToday: true);
      expect(scheduler.scheduledAt, isNull);
    });

    test('izin ditolak: tidak dijadwalkan', () async {
      final scheduler = NoopReminderScheduler(permission: false);
      final notifier = ReminderNotifier(MemoryReminderStore(), scheduler, now: () => d(10, 8));
      addTearDown(notifier.dispose);
      await notifier.afterCheckIn();
      expect(scheduler.scheduledAt, isNull);
      expect(notifier.permissionDenied, isTrue);
    });

    test('kalimat pengingat hangat dan tanpa angka berat', () {
      for (final (title, body) in ReminderTexts.messages) {
        expect('$title $body', isNot(matches(RegExp(r'gagal|gemuk|malas|kg', caseSensitive: false))));
      }
    });
  });
}
