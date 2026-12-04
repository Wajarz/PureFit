import 'package:purefit/features/ai_coach/domain/coach_card.dart';

enum ChatStatus { done, streaming, error }

class ChatMessage {
  final String id;
  final String role; // 'user' | 'assistant'
  final String content;
  final DateTime createdAt;
  final ChatStatus status;

  /// true jika jawaban dibuat oleh mode offline (tanpa server AI).
  final bool isOffline;

  /// Alasan jawaban offline (misalnya Mode Demo atau server tidak terjangkau),
  /// ditampilkan kecil di bawah label "Mode offline".
  final String? offlineReason;

  /// true jika dijawab router niat di HP memakai mesin hitung (tanpa server).
  final bool isRouted;

  /// Kartu interaktif (menu, gizi, meal plan) untuk jawaban router.
  final CoachCard? card;

  const ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
    this.status = ChatStatus.done,
    this.isOffline = false,
    this.offlineReason,
    this.isRouted = false,
    this.card,
  });

  bool get isUser => role == 'user';
  bool get isStreaming => status == ChatStatus.streaming;
  bool get isError => status == ChatStatus.error;

  ChatMessage copyWith({
    String? content,
    ChatStatus? status,
    bool? isOffline,
    String? offlineReason,
    bool? isRouted,
    CoachCard? card,
  }) {
    return ChatMessage(
      id: id,
      role: role,
      content: content ?? this.content,
      createdAt: createdAt,
      status: status ?? this.status,
      isOffline: isOffline ?? this.isOffline,
      offlineReason: offlineReason ?? this.offlineReason,
      isRouted: isRouted ?? this.isRouted,
      card: card ?? this.card,
    );
  }
}

/// Satu sesi olahraga untuk ringkasan 7 hari di konteks Coach.
class CoachWorkout {
  final String type;
  final int minutes;
  final int calories;
  final DateTime date;

  const CoachWorkout({
    required this.type,
    required this.minutes,
    required this.calories,
    required this.date,
  });

  Map<String, dynamic> toJson() => {
        'type': type,
        'minutes': minutes,
        'calories': calories,
        'date': date.toUtc().toIso8601String(),
      };
}

/// Data ringan dari perangkat yang belum tersimpan di server.
class CoachSnapshot {
  /// Batas jumlah sesi yang dikirim (server juga membatasi 30).
  static const maxWorkouts = 30;

  final int waterMl;
  final int burnedCalories;
  final int timezoneOffsetMinutes;
  final List<CoachWorkout> workouts;

  const CoachSnapshot({
    required this.waterMl,
    required this.burnedCalories,
    required this.timezoneOffsetMinutes,
    this.workouts = const [],
  });

  /// Ambil sesi 7 hari terakhir (terbaru dulu) dari riwayat olahraga.
  static List<CoachWorkout> recentWorkouts(
    Iterable<({String type, double minutes, double calories, DateTime date})> history,
    DateTime now,
  ) {
    final since = now.subtract(const Duration(days: 7));
    final recent = history.where((w) => w.date.isAfter(since) && w.minutes > 0).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return [
      for (final w in recent.take(maxWorkouts))
        CoachWorkout(
          type: w.type,
          minutes: w.minutes.round(),
          calories: w.calories.round(),
          date: w.date,
        ),
    ];
  }

  Map<String, dynamic> toJson() => {
        'water_ml': waterMl,
        'burned_calories': burnedCalories,
        'timezone_offset_minutes': timezoneOffsetMinutes,
        'workouts_7d': [for (final w in workouts) w.toJson()],
      };
}

/// Kuota chat LLM harian dari server (event `done`). Pertanyaan yang dijawab
/// router di HP atau dari cache jawaban umum tidak mengurangi kuota.
class CoachQuota {
  final String plan; // 'free' | 'premium'
  final int used;
  final int limit;

  const CoachQuota({required this.plan, required this.used, required this.limit});

  int get remaining => (limit - used).clamp(0, limit);
  bool get isPremium => plan == 'premium';

  /// Null jika data dari server tidak lengkap.
  static CoachQuota? fromJson(Object? json) {
    if (json is! Map) return null;
    final used = json['used'];
    final limit = json['limit'];
    if (used is! int || limit is! int || limit <= 0) return null;
    return CoachQuota(plan: json['plan'] == 'premium' ? 'premium' : 'free', used: used, limit: limit);
  }
}

class AiCoachException implements Exception {
  final String message;
  final int? statusCode;

  /// true jika aman beralih ke jawaban offline (server tidak terjangkau
  /// atau fitur AI belum dikonfigurasi).
  final bool canUseOffline;

  const AiCoachException(this.message, {this.statusCode, this.canUseOffline = false});

  @override
  String toString() => message;
}
