import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Pilihan tampilan (ikut HP / terang / gelap), diingat di perangkat ini.
class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier([super.state = ThemeMode.system]);

  static const _key = 'purefit.theme_mode';
  static const _storage = FlutterSecureStorage();

  /// Dibaca sebelum runApp supaya layar pertama langsung memakai tema yang benar.
  static Future<ThemeMode> load() async {
    try {
      return ThemeMode.values.asNameMap()[await _storage.read(key: _key)] ?? ThemeMode.system;
    } catch (error) {
      debugPrint('Gagal membaca pilihan tampilan: $error');
      return ThemeMode.system;
    }
  }

  Future<void> select(ThemeMode mode) async {
    state = mode;
    try {
      await _storage.write(key: _key, value: mode.name);
    } catch (error) {
      debugPrint('Gagal menyimpan pilihan tampilan: $error');
    }
  }
}

final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) => ThemeModeNotifier());
