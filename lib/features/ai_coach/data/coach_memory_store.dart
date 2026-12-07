import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:purefit/features/ai_coach/domain/coach_memory.dart';

/// Penyimpanan ingatan menu dan log pertanyaan offline di perangkat.
abstract class CoachMemoryStore {
  Future<MenuMemory> loadMenu();
  Future<void> saveMenu(MenuMemory memory);
  Future<FallbackLog> loadFallback();
  Future<void> saveFallback(FallbackLog log);
}

/// Secure storage yang sudah dipakai aplikasi (tanpa dependensi baru).
class SecureCoachMemoryStore implements CoachMemoryStore {
  SecureCoachMemoryStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _menuKey = 'purefit.coach.menu_memory.v1';
  static const _fallbackKey = 'purefit.coach.fallback_log.v1';

  @override
  Future<MenuMemory> loadMenu() async => MenuMemory.decode(await _storage.read(key: _menuKey));

  @override
  Future<void> saveMenu(MenuMemory memory) => _storage.write(key: _menuKey, value: memory.encode());

  @override
  Future<FallbackLog> loadFallback() async => FallbackLog.decode(await _storage.read(key: _fallbackKey));

  @override
  Future<void> saveFallback(FallbackLog log) => _storage.write(key: _fallbackKey, value: log.encode());
}

class MemoryCoachMemoryStore implements CoachMemoryStore {
  MenuMemory menu;
  FallbackLog fallback;

  MemoryCoachMemoryStore({this.menu = const MenuMemory(), this.fallback = const FallbackLog()});

  @override
  Future<MenuMemory> loadMenu() async => menu;

  @override
  Future<void> saveMenu(MenuMemory memory) async => menu = memory;

  @override
  Future<FallbackLog> loadFallback() async => fallback;

  @override
  Future<void> saveFallback(FallbackLog log) async => fallback = log;
}
