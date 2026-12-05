import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:purefit/core/config/app_config.dart';
import 'package:purefit/features/ai_coach/data/sse_parser.dart';
import 'package:purefit/features/ai_coach/domain/chat_message.dart';
import 'package:purefit/features/ai_coach/engine/meal_plan_generator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class AiCoachRepository {
  Future<List<ChatMessage>> loadHistory();

  /// Kirim pesan dan terima jawaban sebagai potongan teks (streaming).
  /// [onQuota] dipanggil dengan sisa kuota harian jika server mengirimnya.
  /// [onReplace] dipanggil jika guardrail server mengganti seluruh jawaban.
  /// [onMessageId] menerima id jawaban di chat_messages (untuk tombol jempol).
  Stream<String> streamReply(
    String message,
    CoachSnapshot snapshot, {
    void Function(CoachQuota quota)? onQuota,
    void Function(String text)? onReplace,
    void Function(String messageId)? onMessageId,
  });

  Future<void> clearHistory();

  /// Simpan tanya-jawab yang dijawab router di HP ke riwayat, supaya
  /// percakapan lanjutan ke LLM tetap nyambung. Mengembalikan id jawaban.
  Future<String?> saveLocalExchange(String userMessage, String reply);

  /// Simpan atau perbarui jempol untuk satu jawaban Coach.
  Future<void> sendFeedback(CoachFeedback feedback);

  /// Hapus jempol (pengguna membatalkan pilihannya).
  Future<void> removeFeedback(String messageId);

  /// Simpan meal plan dari router sebagai meal plan aktif (dibaca konteks Coach).
  Future<void> saveMealPlan(MealPlan plan, int targetCalories);
}

/// Bentuk JSON meal plan yang sama dengan keluaran tool `buat_meal_plan`
/// di server (lihat supabase/functions/ai-coach/tools.ts).
Map<String, Object> mealPlanToJson(MealPlan plan) => {
      'hari': [
        for (final day in plan.days)
          {
            'hari': day.dayIndex + 1,
            'total_kkal': day.calories,
            'protein_g': day.totals.protein.round(),
            'karbohidrat_g': day.totals.carbs.round(),
            'lemak_g': day.totals.fat.round(),
            'perkiraan_harga_rp': day.priceRp,
            'menu': [
              for (final meal in day.meals)
                {
                  'waktu': meal.mealTime.label,
                  'menu': meal.components.map((c) => c.label).join(' + '),
                  'kkal': meal.calories,
                  'protein_g': (meal.protein * 10).round() / 10,
                  'perkiraan_harga_rp': meal.priceRp,
                },
            ],
          },
      ],
    };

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
    final ratings = await _ratingsFor([
      for (final row in rows)
        if (row['role'] == 'assistant') row['id'].toString(),
    ]);
    return rows.reversed.map((row) {
      final id = row['id'].toString();
      return ChatMessage(
        id: id,
        role: row['role'] as String,
        content: row['content'] as String,
        createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
        serverId: id,
        rating: ratings[id],
      );
    }).toList();
  }

  /// Jempol yang sudah diberikan; kosong jika tabel belum ada atau gagal.
  Future<Map<String, int>> _ratingsFor(List<String> messageIds) async {
    if (messageIds.isEmpty) return const {};
    try {
      final rows = await _client
          .from('coach_feedback')
          .select('message_id, rating')
          .eq('user_id', _userId)
          .inFilter('message_id', messageIds);
      return {
        for (final row in rows) row['message_id'].toString(): (row['rating'] as num).toInt(),
      };
    } catch (_) {
      return const {};
    }
  }

  @override
  Future<void> sendFeedback(CoachFeedback feedback) async {
    await _client
        .from('coach_feedback')
        .upsert(feedback.toRow(_userId), onConflict: 'user_id,message_id');
  }

  @override
  Future<void> removeFeedback(String messageId) async {
    await _client.from('coach_feedback').delete().eq('user_id', _userId).eq('message_id', messageId);
  }

  @override
  Future<void> clearHistory() async {
    await _client.from('chat_messages').delete().eq('user_id', _userId);
    // Memori Coach adalah ringkasan riwayat, jadi ikut dihapus.
    await _client.from('coach_memory').delete().eq('user_id', _userId);
  }

  @override
  Future<String?> saveLocalExchange(String userMessage, String reply) async {
    // Dua insert berurutan (bukan satu batch) supaya created_at dari jam
    // server berbeda dan urutan riwayat tetap user → assistant.
    await _client.from('chat_messages').insert({'user_id': _userId, 'role': 'user', 'content': userMessage});
    final row = await _client
        .from('chat_messages')
        .insert({
          'user_id': _userId,
          'role': 'assistant',
          'content': reply.length > 12000 ? reply.substring(0, 12000) : reply,
        })
        .select('id')
        .single();
    return row['id']?.toString();
  }

  @override
  Future<void> saveMealPlan(MealPlan plan, int targetCalories) async {
    final json = mealPlanToJson(plan);
    final summary = plan.days
        .map((d) => 'Hari ${d.dayIndex + 1}: ${d.meals.map((m) => m.components.map((c) => c.label).join(' + ')).join('; ')}')
        .join(' | ');
    await _client.from('meal_plans').insert({
      'user_id': _userId,
      'source': 'app',
      'days': plan.days.length,
      'target_calories': targetCalories,
      'plan': json,
      'summary': summary.length > 2000 ? summary.substring(0, 2000) : summary,
    });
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
    void Function(CoachQuota quota)? onQuota,
    void Function(String text)? onReplace,
    void Function(String messageId)? onMessageId,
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
            final quota = CoachQuota.fromJson(event['quota']);
            if (quota != null) onQuota?.call(quota);
            final messageId = event['message_id'];
            if (messageId is String && messageId.isNotEmpty) onMessageId?.call(messageId);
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
