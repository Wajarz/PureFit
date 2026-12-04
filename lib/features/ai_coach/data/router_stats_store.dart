import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:purefit/features/ai_coach/domain/router_stats.dart';

/// Tempat menyimpan statistik router di perangkat.
abstract class RouterStatsStore {
  Future<RouterStats> load();
  Future<void> save(RouterStats stats);
}

/// Disimpan di secure storage yang sudah dipakai aplikasi (tanpa dependensi
/// baru). Isinya hanya hitungan per niat.
class SecureRouterStatsStore implements RouterStatsStore {
  SecureRouterStatsStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _key = 'purefit.coach.router_stats.v1';

  @override
  Future<RouterStats> load() async {
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) return const RouterStats();
    final data = jsonDecode(raw);
    return data is Map<String, dynamic> ? RouterStats.fromJson(data) : const RouterStats();
  }

  @override
  Future<void> save(RouterStats stats) =>
      _storage.write(key: _key, value: jsonEncode(stats.toJson()));
}

/// Untuk uji dan Mode Demo tanpa penyimpanan.
class MemoryRouterStatsStore implements RouterStatsStore {
  RouterStats _stats;

  MemoryRouterStatsStore([this._stats = const RouterStats()]);

  @override
  Future<RouterStats> load() async => _stats;

  @override
  Future<void> save(RouterStats stats) async => _stats = stats;
}
