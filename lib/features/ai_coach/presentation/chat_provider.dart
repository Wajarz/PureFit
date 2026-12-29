import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/supabase/supabase_provider.dart';
import 'package:purefit/features/ai_coach/data/ai_coach_repository.dart';
import 'package:purefit/features/ai_coach/data/coach_memory_store.dart';
import 'package:purefit/features/ai_coach/data/router_stats_store.dart';
import 'package:purefit/features/ai_coach/domain/chat_message.dart';
import 'package:purefit/features/ai_coach/domain/coach_card.dart';
import 'package:purefit/features/ai_coach/domain/coach_memory.dart';
import 'package:purefit/features/ai_coach/domain/coach_router.dart';
import 'package:purefit/features/ai_coach/domain/offline_coach.dart';
import 'package:purefit/features/ai_coach/domain/router_stats.dart';
import 'package:purefit/features/ai_coach/engine/coach_faq.dart';
import 'package:purefit/features/ai_coach/engine/coach_food.dart';
import 'package:purefit/features/ai_coach/engine/exercise_advisor.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';
import 'package:purefit/features/workout_tracker/domain/workout_log.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';

class ChatState {
  final List<ChatMessage> messages;
  final bool isSending;
  final bool historyLoaded;

  /// Kuota chat AI hari ini (diketahui setelah pesan pertama ke server).
  final CoachQuota? quota;

  const ChatState({
    this.messages = const [],
    this.isSending = false,
    this.historyLoaded = false,
    this.quota,
  });

  ChatState copyWith({
    List<ChatMessage>? messages,
    bool? isSending,
    bool? historyLoaded,
    CoachQuota? quota,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      isSending: isSending ?? this.isSending,
      historyLoaded: historyLoaded ?? this.historyLoaded,
      quota: quota ?? this.quota,
    );
  }
}

final aiCoachRepositoryProvider = Provider<AiCoachRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final userId = ref.watch(currentUserIdProvider);
  if (client == null || userId == null) return null;
  return SupabaseAiCoachRepository(client, userId);
});

/// FAQ untuk router di HP; null jika aset gagal dimuat (pesan ke LLM saja).
final coachFaqProvider = FutureProvider<FaqRetriever?>((ref) async {
  try {
    return LexicalFaqRetriever(await loadCoachFaq());
  } catch (_) {
    return null;
  }
});

final routerStatsStoreProvider = Provider<RouterStatsStore>((ref) => SecureRouterStatsStore());

/// Ingatan menu 3 hari dan log pertanyaan offline (di perangkat saja).
final coachMemoryStoreProvider = Provider<CoachMemoryStore>((ref) => SecureCoachMemoryStore());

/// Statistik router di perangkat ini: berapa persen pesan dijawab di HP.
final routerStatsProvider = StateNotifierProvider<RouterStatsNotifier, RouterStats>((ref) {
  return RouterStatsNotifier(ref.watch(routerStatsStoreProvider));
});

class RouterStatsNotifier extends StateNotifier<RouterStats> {
  final RouterStatsStore _store;
  var _recorded = false;

  RouterStatsNotifier(this._store) : super(const RouterStats()) {
    _load();
  }

  Future<void> _load() async {
    try {
      final saved = await _store.load();
      // Jangan timpa pesan yang tercatat selama data lama dimuat.
      if (mounted && !_recorded) state = saved;
    } catch (_) {
      // Statistik hanya pelengkap; abaikan jika penyimpanan tidak tersedia.
    }
  }

  void record(CoachIntent intent) {
    _recorded = true;
    state = state.record(intent);
    _save();
  }

  void reset() {
    state = const RouterStats();
    _save();
  }

  Future<void> _save() async {
    try {
      await _store.save(state);
    } catch (_) {}
  }
}

final chatProvider = StateNotifierProvider<ChatNotifier, ChatState>((ref) {
  // Reset saat ganti user, termasuk saat repository tetap null (Mode Demo).
  ref.watch(currentUserIdProvider);
  return ChatNotifier(ref, ref.watch(aiCoachRepositoryProvider));
});

class ChatNotifier extends StateNotifier<ChatState> {
  final Ref _ref;
  final AiCoachRepository? _repository;

  static const maxMessageLength = 1000;

  ChatNotifier(this._ref, this._repository) : super(const ChatState()) {
    state = state.copyWith(messages: [_welcome()]);
    _loadHistory();
    _loadMemory();
    // Mulai memuat FAQ sekarang supaya siap saat pesan pertama dikirim.
    _ref.read(coachFaqProvider);
  }

  CoachMemoryStore get _memoryStore => _ref.read(coachMemoryStoreProvider);
  MenuMemory _menuMemory = const MenuMemory();
  var _menuMemoryTouched = false;

  /// Nama makanan (huruf kecil) → jumlah catatan 7 hari sebelum hari ini.
  Map<String, int> _pastWeekFoods = const {};
  DateTime? _pastWeekFoodsDay;

  Future<void> _loadMemory() async {
    try {
      final memory = await _memoryStore.loadMenu();
      if (mounted && !_menuMemoryTouched) _menuMemory = memory;
    } catch (_) {
      // Ingatan menu hanya pelengkap variasi.
    }
    if (mounted) await _loadPastWeekFoods(DateTime.now());
  }

  /// Muat catatan makan 7 hari sebelum hari ini (sekali per hari) untuk
  /// penalti makanan yang terlalu sering.
  Future<void> _loadPastWeekFoods(DateTime now) async {
    final today = DateTime(now.year, now.month, now.day);
    if (!mounted || _pastWeekFoodsDay == today) return;
    final repository = _ref.read(foodLogRepositoryProvider);
    if (repository == null) return;
    _pastWeekFoodsDay = today;
    try {
      final entries = await repository.fetchRange(today.subtract(const Duration(days: 7)), today);
      final counts = <String, int>{};
      for (final e in entries) {
        if (!e.time.isBefore(today)) continue;
        final key = e.name.toLowerCase().trim();
        counts[key] = (counts[key] ?? 0) + e.servings;
      }
      if (mounted) _pastWeekFoods = counts;
    } catch (_) {
      _pastWeekFoodsDay = null; // Coba lagi lain kali.
    }
  }

  Map<String, int> _weekFoodCounts(TrackingState tracking) {
    final counts = {..._pastWeekFoods};
    for (final e in tracking.foodLogs) {
      final key = e.name.toLowerCase().trim();
      counts[key] = (counts[key] ?? 0) + e.servings;
    }
    return counts;
  }

  /// Ringkasan olahraga minggu ini untuk saran olahraga.
  ({int moderate, Map<ActivityKind, int> byKind, bool yesterdayHard}) _workoutContext(DateTime now) {
    final logs = _ref.read(workoutProvider).logs;
    final weekStart = startOfWeek(now);
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    var moderate = 0;
    var yesterdayMinutes = 0;
    var yesterdayVigorous = 0;
    final byKind = <ActivityKind, int>{};
    for (final log in logs) {
      final activity = log.activity;
      if (!log.loggedAt.isBefore(weekStart) && log.loggedAt.isBefore(today.add(const Duration(days: 1)))) {
        moderate += log.moderateMinutes;
        byKind[activity.kind] = (byKind[activity.kind] ?? 0) + log.minutes;
      }
      if (!log.loggedAt.isBefore(yesterday) && log.loggedAt.isBefore(today)) {
        yesterdayMinutes += log.minutes;
        if (activity.intensity == Intensity.berat) yesterdayVigorous += log.minutes;
      }
    }
    return (
      moderate: moderate,
      byKind: byKind,
      yesterdayHard: yesterdayVigorous >= 30 || yesterdayMinutes >= 75,
    );
  }

  void _rememberMenu(MenuCard card, DateTime now) {
    _menuMemoryTouched = true;
    _menuMemory = _menuMemory.remember(card.options.map((o) => o.main.id), now);
    _memoryStore.saveMenu(_menuMemory).catchError((_) {});
  }

  /// Catat pertanyaan yang tidak dipahami mode offline (tanpa data pribadi).
  Future<void> _logFallback(String question) async {
    try {
      final name = _ref.read(userProfileProvider).name;
      final log = await _memoryStore.loadFallback();
      await _memoryStore.saveFallback(log.add(question, names: [name]));
    } catch (_) {}
  }

  CoachRouter? _router;
  FaqRetriever? _routerFaq;

  CoachRouter get _coachRouter {
    final faq = _ref.read(coachFaqProvider).valueOrNull;
    if (_router == null || !identical(faq, _routerFaq)) {
      _router = CoachRouter(faq: faq);
      _routerFaq = faq;
    }
    return _router!;
  }

  /// Data hari ini untuk router; null jika catatan makan masih dimuat
  /// (angka belum lengkap, jadi lebih aman diteruskan ke server).
  CoachRouterInput? _routerInput(DateTime now) {
    final tracking = _ref.read(trackingProvider);
    if (tracking.isLoading) return null;
    final profile = _ref.read(userProfileProvider);
    final weight = _ref.read(weightProvider).currentWeight ?? profile.currentWeightKg;
    final workouts = _workoutContext(now);
    return CoachRouterInput(
      name: profile.name,
      gender: profile.gender,
      weightKg: weight,
      minimumCalories: profile.minimumCalories,
      targetCalories: tracking.targetCalories,
      consumedCalories: tracking.consumedCalories,
      burnedCalories: tracking.burnedCalories,
      consumedProtein: tracking.macrosConsumed['protein'] ?? 0,
      targetProtein: tracking.macroTargets['protein'] ?? 0,
      filter: DietFilter.fromProfile(profile),
      now: now,
      eatenToday: [for (final entry in tracking.foodLogs) entry.name],
      activityLevel: profile.activityLevel,
      goalType: profile.pregnantOrBreastfeeding && profile.goalType == 'weight_loss' ? 'maintain' : profile.goalType,
      pregnantOrBreastfeeding: profile.pregnantOrBreastfeeding,
      menuRequestCount: _menuMemory.countFor(now),
      recentMenuIds: _menuMemory.recentIds(now),
      weekFoodCounts: _weekFoodCounts(tracking),
      weekModerateMinutes: workouts.moderate,
      weekKindMinutes: workouts.byKind,
      yesterdayHard: workouts.yesterdayHard,
    );
  }

  /// Tombol "Kasih pilihan lain" pada kartu menu.
  void anotherMenu(MenuCard card) {
    if (state.isSending) return;
    final now = DateTime.now();
    final input = _routerInput(now);
    if (input == null) return;
    RoutedAnswer answer;
    try {
      answer = _coachRouter.moreMenu(input, card);
    } catch (_) {
      return;
    }
    const prompt = 'Kasih pilihan lain';
    state = state.copyWith(
      isSending: true,
      messages: [
        ...state.messages,
        ChatMessage(id: 'user-${now.microsecondsSinceEpoch}', role: 'user', content: prompt, createdAt: now),
        ChatMessage(
          id: 'reply-${now.microsecondsSinceEpoch}',
          role: 'assistant',
          content: '',
          createdAt: now,
          status: ChatStatus.streaming,
        ),
      ],
    );
    _ref.read(routerStatsProvider.notifier).record(answer.intent);
    _answerRouted(prompt, answer, now: now);
  }

  ChatMessage _welcome() {
    final name = _ref.read(userProfileProvider).name;
    return ChatMessage(
      id: 'welcome',
      role: 'assistant',
      content:
          'Halo, $name! Aku **Coach PureFit**. Aku bisa bantu soal ide menu, sisa kalori, olahraga, dan progres beratmu. Mau mulai dari mana?',
      createdAt: DateTime.now(),
    );
  }

  Future<void> _loadHistory() async {
    final repository = _repository;
    if (repository == null) {
      state = state.copyWith(historyLoaded: true);
      return;
    }
    try {
      final history = await repository.loadHistory();
      if (!mounted) return;
      // Pertahankan pesan yang sudah dikirim selama riwayat dimuat.
      final current = state.messages.where((m) => m.id != 'welcome');
      state = state.copyWith(
        messages: [_welcome(), ...history, ...current],
        historyLoaded: true,
      );
    } catch (_) {
      if (mounted) state = state.copyWith(historyLoaded: true);
    }
  }

  Future<void> send(String text) async {
    final message = text.trim();
    if (message.isEmpty || state.isSending) return;
    final clipped =
        message.length > maxMessageLength ? message.substring(0, maxMessageLength) : message;

    final now = DateTime.now();
    final reply = ChatMessage(
      id: 'reply-${now.microsecondsSinceEpoch}',
      role: 'assistant',
      content: '',
      createdAt: now,
      status: ChatStatus.streaming,
    );
    state = state.copyWith(
      isSending: true,
      messages: [
        ...state.messages,
        ChatMessage(id: 'user-${now.microsecondsSinceEpoch}', role: 'user', content: clipped, createdAt: now),
        reply,
      ],
    );

    // Tahap 4: pertanyaan sederhana dijawab instan di HP oleh mesin hitung.
    final routerInput = _routerInput(now);
    RoutedAnswer? routed;
    try {
      routed = routerInput == null ? null : _coachRouter.route(clipped, routerInput);
    } catch (_) {
      routed = null; // Router gagal: teruskan ke server seperti biasa.
    }
    _ref.read(routerStatsProvider.notifier).record(routed?.intent ?? CoachIntent.llm);
    if (routed != null) {
      _answerRouted(clipped, routed, now: now);
      return;
    }
    _loadPastWeekFoods(now);

    final repository = _repository;
    if (repository == null) {
      _answerOffline(clipped, reason: 'Mode Demo, belum terhubung ke server AI.');
      return;
    }

    final tracking = _ref.read(trackingProvider);
    final workouts = _ref.read(workoutProvider).logs;
    final snapshot = CoachSnapshot(
      waterMl: tracking.waterMl,
      burnedCalories: tracking.burnedCalories,
      timezoneOffsetMinutes: now.timeZoneOffset.inMinutes,
      workouts: CoachSnapshot.recentWorkouts(
        workouts.map((w) => (
              type: w.activityName,
              minutes: w.minutes.toDouble(),
              calories: w.calories.toDouble(),
              date: w.loggedAt,
            )),
        now,
      ),
    );

    var received = false;
    try {
      final replies = repository.streamReply(
        clipped,
        snapshot,
        onQuota: (quota) {
          if (mounted) state = state.copyWith(quota: quota);
        },
        // Guardrail server mengganti jawaban yang melanggar batas aman.
        onReplace: (text) {
          if (mounted) _updateById(reply.id, (m) => m.copyWith(content: text));
        },
        onMessageId: (id) {
          if (mounted) _updateById(reply.id, (m) => m.copyWith(serverId: id));
        },
      );
      await for (final delta in replies) {
        if (!mounted) return;
        received = true;
        _updateReply((m) => m.copyWith(content: m.content + delta));
      }
      if (!mounted) return;
      if (received) {
        _updateReply((m) => m.copyWith(status: ChatStatus.done));
      } else {
        _updateReply((m) => m.copyWith(
              content: 'Maaf, belum ada jawaban. Coba kirim ulang ya.',
              status: ChatStatus.error,
            ));
      }
    } on AiCoachException catch (error) {
      if (!mounted) return;
      if (!received && error.canUseOffline) {
        _answerOffline(clipped, reason: error.message);
        return;
      }
      _updateReply((m) => m.copyWith(
            content: received ? '${m.content}\n\n${error.message}' : error.message,
            status: ChatStatus.error,
          ));
    } catch (_) {
      if (!mounted) return;
      if (!received) {
        _answerOffline(clipped, reason: 'Server AI tidak bisa dihubungi.');
        return;
      }
      _updateReply((m) => m.copyWith(status: ChatStatus.error));
    } finally {
      if (mounted) state = state.copyWith(isSending: false);
    }
  }

  void _answerRouted(String userMessage, RoutedAnswer answer, {required DateTime now}) {
    if (answer.card case final MenuCard menu) _rememberMenu(menu, now);
    _updateReply((m) => m.copyWith(
          content: answer.text,
          status: ChatStatus.done,
          isRouted: true,
          card: answer.card,
        ));
    state = state.copyWith(isSending: false);

    final repository = _repository;
    if (repository == null) return;
    // Simpan di latar belakang; kegagalan tidak mengganggu jawaban di layar.
    final replyId = state.messages.last.id;
    repository.saveLocalExchange(userMessage, answer.historyText).then((id) {
      if (mounted && id != null) _updateById(replyId, (m) => m.copyWith(serverId: id));
    }).catchError((_) {});
    final card = answer.card;
    if (card is MealPlanCard) {
      repository.saveMealPlan(card.plan, card.targetCalories).catchError((_) {});
    }
  }

  /// Jawaban berbasis aturan di HP (bukan AI). Selalu ditandai isOffline
  /// beserta alasannya supaya pengguna tahu bedanya.
  void _answerOffline(String text, {required String reason}) {
    final profile = _ref.read(userProfileProvider);
    final tracking = _ref.read(trackingProvider);
    final weight = _ref.read(weightProvider).currentWeight ?? profile.currentWeightKg;
    final now = DateTime.now();
    final answer = OfflineCoach.reply(
      text,
      profile: profile,
      tracking: tracking,
      currentWeight: weight,
      weekWorkoutMinutes: _ref.read(workoutProvider).weekSummary(now).minutes,
      faq: _ref.read(coachFaqProvider).valueOrNull,
      now: now,
    );
    _updateReply((m) => m.copyWith(
          content: answer.text,
          status: ChatStatus.done,
          isOffline: true,
          offlineReason: reason,
          actionsTitle: answer.actionsTitle,
          actions: answer.actions,
        ));
    state = state.copyWith(isSending: false);
    if (answer.unanswered) _logFallback(text);
  }

  void _updateById(String id, ChatMessage Function(ChatMessage message) update) {
    state = state.copyWith(
      messages: [for (final m in state.messages) m.id == id ? update(m) : m],
    );
  }

  /// Jempol untuk satu jawaban: [rating] 1 atau -1; memilih jempol yang sama
  /// lagi membatalkannya. Mengembalikan false jika gagal tersimpan.
  Future<bool> rate(
    ChatMessage message,
    int rating, {
    List<FeedbackReason> reasons = const [],
    String? comment,
  }) async {
    final repository = _repository;
    final serverId = message.serverId;
    if (repository == null || serverId == null || !message.canRate) return false;
    final previous = state.messages.firstWhere((m) => m.id == message.id, orElse: () => message).rating;
    final undo = previous == rating && reasons.isEmpty && comment == null;
    _updateById(message.id, (m) => undo ? m.copyWith(clearRating: true) : m.copyWith(rating: rating));
    try {
      if (undo) {
        await repository.removeFeedback(serverId);
      } else {
        await repository.sendFeedback(CoachFeedback(
          messageId: serverId,
          rating: rating,
          reasons: reasons,
          comment: comment,
        ));
      }
      return true;
    } catch (_) {
      if (mounted) {
        _updateById(
          message.id,
          (m) => previous == null ? m.copyWith(clearRating: true) : m.copyWith(rating: previous),
        );
      }
      return false;
    }
  }

  void _updateReply(ChatMessage Function(ChatMessage message) update) {
    final messages = [...state.messages];
    if (messages.isEmpty) return;
    messages[messages.length - 1] = update(messages.last);
    state = state.copyWith(messages: messages);
  }

  Future<void> clearHistory() async {
    state = state.copyWith(messages: [_welcome()]);
    try {
      await _repository?.clearHistory();
    } catch (_) {
      // Riwayat lokal sudah dibersihkan; server akan dicoba lagi lain kali.
    }
  }
}
