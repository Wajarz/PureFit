import 'dart:async';

import 'package:purefit/features/ai_coach/data/ai_coach_repository.dart';
import 'package:purefit/features/ai_coach/domain/chat_message.dart';
import 'package:purefit/features/ai_coach/engine/meal_plan_generator.dart';
import 'package:purefit/features/auth/data/auth_repository.dart';
import 'package:purefit/features/auth/domain/app_user.dart';
import 'package:purefit/features/profile/domain/user_profile.dart';

/// Auth palsu untuk widget test.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this._user});

  AppUser? _user;
  final _controller = StreamController<AppUser?>.broadcast();
  int signInCalls = 0;

  @override
  AppUser? get currentUser => _user;

  @override
  Stream<AppUser?> userChanges() => _controller.stream;

  void emit(AppUser? user) {
    _user = user;
    _controller.add(user);
  }

  @override
  Future<void> signInWithEmail({required String email, required String password}) async {
    signInCalls++;
    if (password != 'benar123') throw const AuthFailure('Email atau password salah.');
    emit(AppUser(id: 'user-1', email: email));
  }

  @override
  Future<SignUpResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
  }) async =>
      SignUpResult.needsEmailConfirmation;

  @override
  Future<void> signInWithGoogle() async {}

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<void> updatePassword(String newPassword) async {}

  @override
  Future<void> signOut() async => emit(null);
}

const testUser = AppUser(id: 'user-1', email: 'rina@contoh.id', displayName: 'Rina');

const testProfile = UserProfile(
  name: 'Rina',
  age: 27,
  gender: 'female',
  heightCm: 158,
  currentWeightKg: 62,
  activityLevel: 'lightly_active',
  goalType: 'weight_loss',
  targetWeightKg: 56,
  targetWeeks: 12,
);

/// AI Coach palsu: mengalirkan potongan teks atau melempar error.
class FakeAiCoachRepository implements AiCoachRepository {
  FakeAiCoachRepository({
    this.chunks = const [],
    this.error,
    this.quota,
    this.replaceWith,
    this.messageId,
    this.history = const [],
    this.feedbackError = false,
  });

  final List<String> chunks;
  final AiCoachException? error;
  final CoachQuota? quota;

  /// Jika diisi, server "mengganti" jawaban (event replace) setelah stream.
  final String? replaceWith;

  /// Id jawaban yang dikirim di event done.
  final String? messageId;
  final List<ChatMessage> history;
  final bool feedbackError;
  final feedback = <CoachFeedback>[];
  final removedFeedback = <String>[];
  final sent = <String>[];
  var clearCalls = 0;
  final savedExchanges = <(String, String)>[];
  final savedPlans = <(MealPlan, int)>[];

  @override
  Future<String?> saveLocalExchange(String userMessage, String reply) async {
    savedExchanges.add((userMessage, reply));
    return 'local-${savedExchanges.length}';
  }

  @override
  Future<void> sendFeedback(CoachFeedback value) async {
    if (feedbackError) throw Exception('offline');
    feedback.add(value);
  }

  @override
  Future<void> removeFeedback(String messageId) async {
    if (feedbackError) throw Exception('offline');
    removedFeedback.add(messageId);
  }

  @override
  Future<void> saveMealPlan(MealPlan plan, int targetCalories) async =>
      savedPlans.add((plan, targetCalories));

  @override
  Future<void> clearHistory() async => clearCalls++;

  @override
  Future<List<ChatMessage>> loadHistory() async => history;

  @override
  Stream<String> streamReply(
    String message,
    CoachSnapshot snapshot, {
    void Function(CoachQuota quota)? onQuota,
    void Function(String text)? onReplace,
    void Function(String messageId)? onMessageId,
  }) async* {
    sent.add(message);
    if (error != null) throw error!;
    for (final chunk in chunks) {
      yield chunk;
    }
    if (replaceWith != null) onReplace?.call(replaceWith!);
    if (quota != null) onQuota?.call(quota!);
    if (messageId != null) onMessageId?.call(messageId!);
  }
}
