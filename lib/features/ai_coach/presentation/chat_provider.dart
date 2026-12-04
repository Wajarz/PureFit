import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/supabase/supabase_provider.dart';
import 'package:purefit/features/ai_coach/data/ai_coach_repository.dart';
import 'package:purefit/features/ai_coach/domain/chat_message.dart';
import 'package:purefit/features/ai_coach/domain/offline_coach.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';

class ChatState {
  final List<ChatMessage> messages;
  final bool isSending;
  final bool historyLoaded;

  const ChatState({
    this.messages = const [],
    this.isSending = false,
    this.historyLoaded = false,
  });

  ChatState copyWith({
    List<ChatMessage>? messages,
    bool? isSending,
    bool? historyLoaded,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      isSending: isSending ?? this.isSending,
      historyLoaded: historyLoaded ?? this.historyLoaded,
    );
  }
}

final aiCoachRepositoryProvider = Provider<AiCoachRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final userId = ref.watch(currentUserIdProvider);
  if (client == null || userId == null) return null;
  return SupabaseAiCoachRepository(client, userId);
});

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

    final repository = _repository;
    if (repository == null) {
      _answerOffline(clipped, reason: 'Mode Demo, belum terhubung ke server AI.');
      return;
    }

    final tracking = _ref.read(trackingProvider);
    final workouts = _ref.read(workoutProvider).history;
    final snapshot = CoachSnapshot(
      waterMl: tracking.waterMl,
      burnedCalories: tracking.burnedCalories,
      timezoneOffsetMinutes: now.timeZoneOffset.inMinutes,
      workouts: CoachSnapshot.recentWorkouts(
        workouts.map((w) => (type: w.type, minutes: w.durationMinutes, calories: w.calories, date: w.date)),
        now,
      ),
    );

    var received = false;
    try {
      await for (final delta in repository.streamReply(clipped, snapshot)) {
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

  /// Jawaban berbasis aturan di HP (bukan AI). Selalu ditandai isOffline
  /// beserta alasannya supaya pengguna tahu bedanya.
  void _answerOffline(String text, {required String reason}) {
    final profile = _ref.read(userProfileProvider);
    final tracking = _ref.read(trackingProvider);
    final weight = _ref.read(weightProvider).currentWeight ?? profile.currentWeightKg;
    final answer = OfflineCoach.reply(
      text,
      profile: profile,
      tracking: tracking,
      currentWeight: weight,
    );
    _updateReply((m) => m.copyWith(
          content: answer,
          status: ChatStatus.done,
          isOffline: true,
          offlineReason: reason,
        ));
    state = state.copyWith(isSending: false);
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
