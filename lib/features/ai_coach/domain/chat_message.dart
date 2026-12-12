import 'package:purefit/features/ai_coach/domain/coach_card.dart';

enum ChatStatus { done, streaming, error }

/// Tombol saran di bawah jawaban (misalnya "Mungkin maksudmu:" atau jalan
/// pintas di mode offline). Mengetuknya mengirim [prompt] sebagai pesan.
class CoachAction {
  final String label;
  final String prompt;

  const CoachAction(this.label, [String? prompt]) : prompt = prompt ?? label;

  @override
  bool operator ==(Object other) => other is CoachAction && other.label == label && other.prompt == prompt;

  @override
  int get hashCode => Object.hash(label, prompt);
}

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

  /// Id baris chat_messages di server (untuk tombol jempol); null jika
  /// jawaban belum/tidak tersimpan (Mode Demo, offline, masih mengalir).
  final String? serverId;

  /// Jempol dari pengguna: 1 naik, -1 turun, null belum dinilai.
  final int? rating;

  /// Judul kecil di atas tombol saran, misalnya "Mungkin maksudmu:".
  final String? actionsTitle;
  final List<CoachAction> actions;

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
    this.serverId,
    this.rating,
    this.actionsTitle,
    this.actions = const [],
  });

  bool get isUser => role == 'user';

  /// Jawaban Coach yang sudah selesai dan tersimpan di server bisa dinilai.
  bool get canRate => !isUser && status == ChatStatus.done && serverId != null && !isOffline;
  bool get isStreaming => status == ChatStatus.streaming;
  bool get isError => status == ChatStatus.error;

  ChatMessage copyWith({
    String? content,
    ChatStatus? status,
    bool? isOffline,
    String? offlineReason,
    bool? isRouted,
    CoachCard? card,
    String? serverId,
    int? rating,
    bool clearRating = false,
    String? actionsTitle,
    List<CoachAction>? actions,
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
      serverId: serverId ?? this.serverId,
      rating: clearRating ? null : (rating ?? this.rating),
      actionsTitle: actionsTitle ?? this.actionsTitle,
      actions: actions ?? this.actions,
    );
  }
}

/// Alasan jempol turun (nilai disimpan di coach_feedback.reasons).
enum FeedbackReason {
  angkaSalah('angka_salah', 'Angka salah'),
  tidakSesuaiProfil('tidak_sesuai_profil', 'Tidak sesuai profilku'),
  kurangAman('kurang_aman', 'Kurang aman'),
  kurangMembantu('kurang_membantu', 'Kurang membantu'),
  lainnya('lainnya', 'Lainnya');

  const FeedbackReason(this.key, this.label);
  final String key;
  final String label;
}

/// Jempol naik/turun untuk satu jawaban Coach.
class CoachFeedback {
  static const maxCommentLength = 300;

  final String messageId;
  final int rating; // 1 atau -1
  final List<FeedbackReason> reasons;
  final String? comment;

  const CoachFeedback({
    required this.messageId,
    required this.rating,
    this.reasons = const [],
    this.comment,
  });

  /// Komentar dirapikan: tanpa karakter kontrol, spasi berlebih, dan paling
  /// banyak [maxCommentLength] huruf. Null jika kosong.
  static String? cleanComment(String? raw) {
    if (raw == null) return null;
    var text = raw.replaceAll(RegExp(r'[\u0000-\u001F\u007F]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.length > maxCommentLength) text = text.substring(0, maxCommentLength).trim();
    return text.isEmpty ? null : text;
  }

  Map<String, Object?> toRow(String userId) => {
        'user_id': userId,
        'message_id': messageId,
        'rating': rating,
        'reasons': rating < 0 ? [for (final r in reasons) r.key] : <String>[],
        'comment': rating < 0 ? cleanComment(comment) : null,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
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
