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

  const ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
    this.status = ChatStatus.done,
    this.isOffline = false,
    this.offlineReason,
  });

  bool get isUser => role == 'user';
  bool get isStreaming => status == ChatStatus.streaming;
  bool get isError => status == ChatStatus.error;

  ChatMessage copyWith({
    String? content,
    ChatStatus? status,
    bool? isOffline,
    String? offlineReason,
  }) {
    return ChatMessage(
      id: id,
      role: role,
      content: content ?? this.content,
      createdAt: createdAt,
      status: status ?? this.status,
      isOffline: isOffline ?? this.isOffline,
      offlineReason: offlineReason ?? this.offlineReason,
    );
  }
}

/// Data ringan dari perangkat yang belum tersimpan di server.
class CoachSnapshot {
  final int waterMl;
  final int burnedCalories;
  final int timezoneOffsetMinutes;

  const CoachSnapshot({
    required this.waterMl,
    required this.burnedCalories,
    required this.timezoneOffsetMinutes,
  });

  Map<String, dynamic> toJson() => {
        'water_ml': waterMl,
        'burned_calories': burnedCalories,
        'timezone_offset_minutes': timezoneOffsetMinutes,
      };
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
