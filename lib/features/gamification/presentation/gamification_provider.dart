import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/supabase/supabase_provider.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/gamification/data/gamification_repository.dart';
import 'package:purefit/features/gamification/domain/gamification.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/weight_prediction/domain/weight_input_check.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';

export 'package:purefit/features/gamification/domain/gamification.dart';

class GamificationState {
  final List<CheckIn> checkIns;

  /// XP per aksi per hari (kunci "yyyy-mm-dd:aksi"), sudah unik.
  final Map<String, XpEvent> xpEvents;

  /// Badge yang didapat → waktu didapat.
  final Map<String, DateTime> badges;

  /// Tanggal "hari ini" saat state dibuat (tanggal lokal).
  final DateTime today;
  final bool isLoading;
  final String? syncError;

  final StreakInfo streak;

  GamificationState({
    this.checkIns = const [],
    this.xpEvents = const {},
    this.badges = const {},
    required DateTime today,
    this.isLoading = false,
    this.syncError,
  })  : today = dayOf(today),
        streak = computeStreak(checkIns.map((c) => c.day), today);

  int get dailyStreak => streak.current;
  int get totalStreak => streak.best;
  int get badgesEarned => badges.length;

  int get totalXp => xpEvents.values.fold(0, (sum, e) => sum + e.xp);
  LevelInfo get level => Levels.of(totalXp);

  CheckIn? get todayCheckIn {
    for (final c in checkIns) {
      if (c.day == today) return c;
    }
    return null;
  }

  bool get checkedInToday => todayCheckIn != null;

  bool hasXp(XpAction action, [DateTime? day]) => xpEvents.containsKey(XpEvent(day ?? today, action).key);

  int xpOn(DateTime day) =>
      xpEvents.values.where((e) => e.day == dayOf(day)).fold(0, (sum, e) => sum + e.xp);

  Set<DateTime> get checkInDays => {for (final c in checkIns) c.day};

  int get waterGoalDays => xpEvents.values.where((e) => e.action == XpAction.waterGoal).length;

  DailyMission get mission => missionFor(today);
  bool get missionDone => hasXp(XpAction.mission);

  /// Nama badge yang didapat, urut sesuai daftar badge.
  List<String> get badgeNames => [
        for (final b in Badges.all)
          if (badges.containsKey(b.id)) b.name,
      ];

  GamificationState copyWith({
    List<CheckIn>? checkIns,
    Map<String, XpEvent>? xpEvents,
    Map<String, DateTime>? badges,
    DateTime? today,
    bool? isLoading,
    String? syncError,
    bool clearSyncError = false,
  }) {
    return GamificationState(
      checkIns: checkIns ?? this.checkIns,
      xpEvents: xpEvents ?? this.xpEvents,
      badges: badges ?? this.badges,
      today: today ?? this.today,
      isLoading: isLoading ?? this.isLoading,
      syncError: clearSyncError ? null : (syncError ?? this.syncError),
    );
  }
}

/// Hasil check-in untuk animasi dan pesan di layar.
class CheckInResult {
  final int xpGained;
  final int streak;
  final List<BadgeDef> newBadges;
  final DailyMission mission;
  final bool missionDone;
  final LevelInfo level;
  final bool leveledUp;

  const CheckInResult({
    required this.xpGained,
    required this.streak,
    required this.newBadges,
    required this.mission,
    required this.missionDone,
    required this.level,
    required this.leveledUp,
  });
}

final gamificationRepositoryProvider = Provider<GamificationRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final userId = ref.watch(currentUserIdProvider);
  if (client == null || userId == null) return null;
  return SupabaseGamificationRepository(client, userId);
});

/// Progres hari ini dari catatan makan, air, olahraga, dan berat.
final dailyProgressProvider = Provider<DailyProgress>((ref) {
  final tracking = ref.watch(trackingProvider);
  final workouts = ref.watch(workoutProvider);
  final weights = ref.watch(weightProvider.select((s) => s.entries));
  final now = DateTime.now();
  final today = dayOf(now);
  bool has(String meal) => tracking.entriesForMeal(meal).isNotEmpty;
  return DailyProgress(
    breakfast: has('sarapan'),
    lunch: has('makan_siang'),
    dinner: has('makan_malam'),
    waterMl: tracking.waterMl,
    waterTargetMl: TrackingState.waterTargetMl,
    workoutMinutes: workouts.logs.where((w) => dayOf(w.loggedAt) == today).fold(0, (s, w) => s + w.minutes),
    weighed: weights.any((w) => dayOf(w.date) == today),
  );
});

/// Hari yang punya catatan makan dan sarapan, 30 hari sebelum hari ini.
final pastFoodDaysProvider = FutureProvider<({Set<DateTime> all, Set<DateTime> breakfast})>((ref) async {
  final repository = ref.watch(foodLogRepositoryProvider);
  if (repository == null) return (all: <DateTime>{}, breakfast: <DateTime>{});
  final today = dayOf(DateTime.now());
  final entries = await repository.fetchRange(today.subtract(const Duration(days: 30)), today);
  final all = <DateTime>{};
  final breakfast = <DateTime>{};
  for (final e in entries) {
    final day = dayOf(e.time);
    if (!day.isBefore(today)) continue;
    all.add(day);
    if (e.mealType == 'sarapan') breakfast.add(day);
  }
  return (all: all, breakfast: breakfast);
});

/// Data badge dari fitur lain (catatan makan, olahraga, berat).
final badgeInputsProvider = Provider<BadgeInputs>((ref) {
  final past = ref.watch(pastFoodDaysProvider).valueOrNull;
  final tracking = ref.watch(trackingProvider);
  final workouts = ref.watch(workoutProvider);
  final weights = ref.watch(weightProvider.select((s) => s.entries));
  final goal = ref.watch(userProfileProvider.select((p) => p.goalType));
  final now = DateTime.now();
  final today = dayOf(now);
  return BadgeInputs(
    foodLogDays: {...?past?.all, if (tracking.foodLogs.isNotEmpty) today},
    breakfastDays: {...?past?.breakfast, if (tracking.entriesForMeal('sarapan').isNotEmpty) today},
    weekModerateMinutes: workouts.weekSummary(now).moderateMinutes,
    dailyWeights: {for (final w in dailyWeights(weights)) dayOf(w.date): w.weightKg},
    losingWeightGoal: goal == 'weight_loss',
  );
});

final gamificationProvider = StateNotifierProvider<GamificationNotifier, GamificationState>((ref) {
  // Reset saat ganti user, termasuk saat repository tetap null (Mode Demo).
  ref.watch(currentUserIdProvider);
  final notifier = GamificationNotifier(repository: ref.watch(gamificationRepositoryProvider));
  notifier.load();
  ref.listen(dailyProgressProvider, (_, next) => notifier.updateProgress(next), fireImmediately: true);
  ref.listen(badgeInputsProvider, (_, next) => notifier.updateBadgeInputs(next), fireImmediately: true);
  return notifier;
});

class GamificationNotifier extends StateNotifier<GamificationState> {
  final GamificationRepository? _repository;
  final DateTime Function() _now;

  GamificationNotifier({GamificationRepository? repository, DateTime Function()? now})
      : _repository = repository,
        _now = now ?? DateTime.now,
        super(GamificationState(today: (now ?? DateTime.now)(), isLoading: repository != null));

  var _loaded = false;
  DailyProgress _progress = const DailyProgress();
  BadgeInputs _inputs = const BadgeInputs();

  /// Badge baru yang belum diumumkan di layar.
  final List<BadgeDef> _unannounced = [];

  Future<void> load() async {
    final repository = _repository;
    if (repository == null) {
      _loaded = true;
      _evaluateBadges();
      return;
    }
    try {
      final results = await Future.wait([
        repository.fetchCheckIns(),
        repository.fetchXpEvents(),
        repository.fetchBadges(),
      ]);
      if (!mounted) return;
      final remoteCheckIns = results[0] as List<CheckIn>;
      final remoteXp = results[1] as List<XpEvent>;
      final remoteBadges = results[2] as Map<String, DateTime>;
      // Gabungkan dengan yang dibuat selama memuat.
      final days = {for (final c in remoteCheckIns) c.day};
      state = state.copyWith(
        today: _now(),
        checkIns: [...remoteCheckIns, ...state.checkIns.where((c) => !days.contains(c.day))],
        xpEvents: {for (final e in remoteXp) e.key: e, ...state.xpEvents},
        badges: {...remoteBadges, ...state.badges},
        isLoading: false,
        clearSyncError: true,
      );
      _loaded = true;
      updateProgress(_progress);
      _evaluateBadges(announce: false);
    } catch (error) {
      debugPrint('Gagal memuat check-in: $error');
      if (!mounted) return;
      _loaded = true;
      state = state.copyWith(isLoading: false, syncError: 'Data check-in belum bisa dimuat.');
    }
  }

  /// Check-in hari ini. Null jika sudah check-in.
  CheckInResult? checkIn({int mood = 3, SleepQuality? sleep}) {
    final now = _now();
    if (state.today != dayOf(now)) state = state.copyWith(today: now);
    if (state.checkedInToday) return null;
    final before = state.level;
    final checkIn = CheckIn(day: now, mood: mood.clamp(1, 5), sleep: sleep);
    state = state.copyWith(checkIns: [...state.checkIns, checkIn]);
    _persist((r) => r.insertCheckIn(checkIn));
    final gained = _award(XpAction.checkIn) ? XpAction.checkIn.xp : 0;
    final badges = _evaluateBadges();
    _unannounced.removeWhere(badges.contains);
    final level = state.level;
    return CheckInResult(
      xpGained: gained,
      streak: state.dailyStreak,
      newBadges: badges,
      mission: state.mission,
      missionDone: state.missionDone,
      level: level,
      leveledUp: level.level > before.level,
    );
  }

  /// Beri XP untuk aksi yang sudah tercapai hari ini (sekali per hari).
  void updateProgress(DailyProgress progress) {
    _progress = progress;
    final now = _now();
    if (state.today != dayOf(now)) state = state.copyWith(today: now);
    for (final action in progress.earnedActions) {
      _award(action);
    }
    if (state.mission.isDone(progress)) _award(XpAction.mission);
    _evaluateBadges();
  }

  void updateBadgeInputs(BadgeInputs inputs) {
    _inputs = inputs;
    _evaluateBadges();
  }

  /// Badge baru sejak terakhir diambil (untuk SnackBar), lalu dikosongkan.
  List<BadgeDef> takeNewBadges() {
    final list = [..._unannounced];
    _unannounced.clear();
    return list;
  }

  void dismissSyncError() => state = state.copyWith(clearSyncError: true);

  bool _award(XpAction action) {
    final event = XpEvent(_now(), action);
    if (state.xpEvents.containsKey(event.key)) return false;
    state = state.copyWith(xpEvents: {...state.xpEvents, event.key: event});
    _persist((r) => r.insertXpEvent(event));
    return true;
  }

  List<BadgeDef> _evaluateBadges({bool announce = true}) {
    if (!_loaded || !mounted) return const [];
    final inputs = BadgeInputs(
      bestStreak: state.streak.best,
      foodLogDays: _inputs.foodLogDays,
      breakfastDays: _inputs.breakfastDays,
      waterGoalDays: state.waterGoalDays,
      weekModerateMinutes: _inputs.weekModerateMinutes,
      dailyWeights: _inputs.dailyWeights,
      losingWeightGoal: _inputs.losingWeightGoal,
    );
    final earned = qualifiedBadges(inputs, _now()).where((id) => !state.badges.containsKey(id)).toList();
    if (earned.isEmpty) return const [];
    final now = _now();
    state = state.copyWith(badges: {...state.badges, for (final id in earned) id: now});
    final defs = [for (final id in earned) ?Badges.byId(id)];
    for (final id in earned) {
      _persist((r) => r.insertBadge(id));
    }
    if (announce) _unannounced.addAll(defs);
    return defs;
  }

  void _persist(Future<void> Function(GamificationRepository repository) action) {
    final repository = _repository;
    if (repository == null) return;
    action(repository).catchError((Object error) {
      debugPrint('Gagal menyimpan gamifikasi: $error');
      if (mounted) state = state.copyWith(syncError: 'Sebagian progres belum tersimpan ke server.');
    });
  }
}
