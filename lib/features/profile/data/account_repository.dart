import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:purefit/core/config/app_config.dart';
import 'package:purefit/core/supabase/supabase_provider.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Server belum punya Edge Function `delete-account` (belum di-deploy).
class AccountDeletionUnavailable implements Exception {
  const AccountDeletionUnavailable();
}

/// Ambil semua baris halaman demi halaman; Supabase membatasi 1000 baris per query.
Future<List<Map<String, dynamic>>> fetchAllPages(
  Future<List<Map<String, dynamic>>> Function(int from, int to) page, {
  int pageSize = 1000,
}) async {
  final all = <Map<String, dynamic>>[];
  for (var from = 0;; from += pageSize) {
    final rows = await page(from, from + pageSize - 1);
    all.addAll(rows);
    if (rows.length < pageSize) return all;
  }
}

/// Tabel yang diekspor. food_items hanya makanan buatan user, bukan database bersama.
const exportTables = [
  'profiles',
  'food_logs',
  'weight_logs',
  'workouts',
  'chat_messages',
  'ai_usage_logs',
  'food_items',
  'water_logs',
  'workout_logs',
  'meal_plans',
  'check_ins',
  'xp_events',
  'user_badges',
  'coach_memory',
  'coach_feedback',
  'ai_usage',
  'user_plans',
];

/// Tabel yang gagal dibaca (mis. belum ada di produksi) dicatat di `unavailable`.
Future<Map<String, dynamic>> collectExport({
  required String userId,
  required DateTime now,
  required Future<List<Map<String, dynamic>>> Function(String table) fetchTable,
}) async {
  final tables = <String, dynamic>{};
  final unavailable = <String>[];
  for (final table in exportTables) {
    try {
      tables[table] = await fetchTable(table);
    } catch (_) {
      unavailable.add(table);
    }
  }
  return {
    'app': 'PureFit',
    'exported_at': now.toUtc().toIso8601String(),
    'user_id': userId,
    'tables': tables,
    'unavailable': unavailable,
  };
}

abstract class AccountRepository {
  Future<Map<String, dynamic>> exportData();
  Future<void> deleteAccount();
}

class SupabaseAccountRepository implements AccountRepository {
  final SupabaseClient _client;
  final String _userId;

  SupabaseAccountRepository(this._client, this._userId);

  @override
  Future<Map<String, dynamic>> exportData() {
    return collectExport(
      userId: _userId,
      now: DateTime.now(),
      fetchTable: (table) {
        // food_items: wajib difilter created_by, RLS juga mengembalikan database bersama.
        final (filterCol, orderCol) = switch (table) {
          'profiles' => ('id', 'id'),
          'food_items' => ('created_by', 'created_at'),
          'chat_messages' || 'ai_usage_logs' || 'ai_usage' || 'meal_plans' || 'coach_feedback' => ('user_id', 'created_at'),
          'water_logs' || 'check_ins' || 'xp_events' => ('user_id', 'day'),
          'user_badges' => ('user_id', 'earned_at'),
          'coach_memory' || 'user_plans' => ('user_id', 'updated_at'),
          _ => ('user_id', 'logged_at'),
        };
        return fetchAllPages((from, to) => _client
            .from(table)
            .select()
            .eq(filterCol, _userId)
            .order(orderCol, ascending: true)
            .range(from, to));
      },
    );
  }

  @override
  Future<void> deleteAccount() async {
    final token = _client.auth.currentSession?.accessToken;
    if (token == null) throw Exception('Sesi berakhir. Silakan login ulang.');
    final response = await http.post(
      Uri.parse(AppConfig.functionUrl('delete-account')),
      headers: {
        'Authorization': 'Bearer $token',
        'apikey': AppConfig.supabasePublishableKey,
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'confirm': 'HAPUS'}),
    ).timeout(const Duration(seconds: 30));
    if (response.statusCode == 404) throw const AccountDeletionUnavailable();
    if (response.statusCode != 200) {
      String? message;
      try {
        message = (jsonDecode(response.body) as Map)['error'] as String?;
      } catch (_) {}
      throw Exception(message ?? 'Akun belum bisa dihapus.');
    }
    // Refresh token sudah hilang di server, jadi cukup bersihkan sesi lokal.
    try {
      await _client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
  }
}

final accountRepositoryProvider = Provider<AccountRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final userId = ref.watch(currentUserIdProvider);
  if (client == null || userId == null) return null;
  return SupabaseAccountRepository(client, userId);
});
