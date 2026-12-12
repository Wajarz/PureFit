import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:purefit/core/config/app_config.dart';
import 'package:purefit/features/ai_coach/data/sse_parser.dart';
import 'package:purefit/features/ai_coach/domain/chat_message.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class AiCoachRepository {
  Future<List<ChatMessage>> loadHistory();

  /// Kirim pesan dan terima jawaban sebagai potongan teks (streaming).
  /// [onReplace] dipanggil jika server mengganti seluruh jawaban yang sudah
  /// terkirim (guardrail menilai jawaban AI tidak aman).
  Stream<String> streamReply(
    String message,
    CoachSnapshot snapshot, {
    void Function(String text)? onReplace,
  });

  Future<void> clearHistory();
}

/// Memanggil Edge Function `ai-coach`. API key Claude hanya ada di server;
/// aplikasi hanya mengirim access token user.
class SupabaseAiCoachRepository implements AiCoachRepository {
  final SupabaseClient _client;
  final String _userId;
  final http.Client _http;

  SupabaseAiCoachRepository(this._client, this._userId, {http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  @override
  Future<List<ChatMessage>> loadHistory() async {
    final rows = await _client
        .from('chat_messages')
        .select('id, role, content, created_at')
        .eq('user_id', _userId)
        .order('created_at', ascending: false)
        .limit(40);
    return rows.reversed
        .map((row) => ChatMessage(
              id: row['id'].toString(),
              role: row['role'] as String,
              content: row['content'] as String,
              createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
            ))
        .toList();
  }

  @override
  Future<void> clearHistory() async {
    await _client.from('chat_messages').delete().eq('user_id', _userId);
  }

  Future<String> _accessToken() async {
    var session = _client.auth.currentSession;
    if (session == null) {
      throw const AiCoachException('Sesi berakhir. Silakan login ulang.', statusCode: 401);
    }
    if (session.isExpired) {
      final refreshed = await _client.auth.refreshSession();
      session = refreshed.session ?? session;
    }
    return session.accessToken;
  }

  @override
  Stream<String> streamReply(
    String message,
    CoachSnapshot snapshot, {
    void Function(String text)? onReplace,
  }) async* {
    final token = await _accessToken();
    final request = http.Request('POST', Uri.parse(AppConfig.functionUrl('ai-coach')))
      ..headers.addAll({
        'Authorization': 'Bearer $token',
        'apikey': AppConfig.supabasePublishableKey,
        'Content-Type': 'application/json',
        'Accept': 'text/event-stream',
      })
      ..body = jsonEncode({'message': message, ...snapshot.toJson()});

    final http.StreamedResponse response;
    try {
      response = await _http.send(request).timeout(const Duration(seconds: 40));
    } on TimeoutException {
      throw const AiCoachException('Server AI tidak merespons.', canUseOffline: true);
    } on http.ClientException {
      throw const AiCoachException('Tidak bisa terhubung ke server AI.', canUseOffline: true);
    }

    if (response.statusCode != 200) {
      final body = await response.stream.bytesToString();
      throw _errorFrom(response.statusCode, body);
    }

    final events = parseSseEvents(
      response.stream.timeout(const Duration(seconds: 60)),
    );
    try {
      await for (final event in events) {
        switch (event['type']) {
          case 'delta':
            final text = event['text'];
            if (text is String && text.isNotEmpty) yield text;
          case 'error':
            throw AiCoachException(
              (event['message'] as String?) ?? 'AI Coach sedang bermasalah.',
            );
          case 'replace':
            final text = event['text'];
            if (text is String && text.isNotEmpty) onReplace?.call(text);
          case 'done':
            return;
        }
      }
    } on TimeoutException {
      throw const AiCoachException('Koneksi ke AI terputus. Coba kirim ulang.');
    }
  }

  static AiCoachException _errorFrom(int status, String body) {
    String? message;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['error'] is String) message = decoded['error'] as String;
    } catch (_) {}
    // 404: function belum di-deploy; 503: API key belum diset; 5xx: server error.
    final offline = status == 404 || status >= 500;
    return AiCoachException(
      message ?? 'AI Coach belum bisa dihubungi (kode $status).',
      statusCode: status,
      canUseOffline: offline,
    );
  }
}
