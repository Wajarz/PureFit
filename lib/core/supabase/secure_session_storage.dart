import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Menyimpan session Supabase di Keychain (iOS) / Keystore (Android),
/// bukan di SharedPreferences, sesuai standar keamanan data kesehatan.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _key = 'purefit.supabase.session';

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() => _storage.containsKey(key: _key);

  @override
  Future<String?> accessToken() => _storage.read(key: _key);

  @override
  Future<void> removePersistedSession() => _storage.delete(key: _key);

  @override
  Future<void> persistSession(String persistSessionString) {
    // Validasi ringan agar tidak menyimpan data rusak.
    jsonDecode(persistSessionString);
    return _storage.write(key: _key, value: persistSessionString);
  }
}

/// PKCE verifier juga disimpan di secure storage.
class SecurePkceStorage extends GotrueAsyncStorage {
  SecurePkceStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> getItem({required String key}) => _storage.read(key: 'purefit.pkce.$key');

  @override
  Future<void> removeItem({required String key}) => _storage.delete(key: 'purefit.pkce.$key');

  @override
  Future<void> setItem({required String key, required String value}) =>
      _storage.write(key: 'purefit.pkce.$key', value: value);
}
