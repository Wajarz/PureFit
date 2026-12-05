import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// Penyimpanan JSON sederhana di perangkat (satu nilai per kunci).
abstract class LocalJsonStore {
  Future<Object?> read(String key);
  Future<void> write(String key, Object? value);
}

/// Satu file per kunci di folder dukungan aplikasi.
class FileLocalJsonStore implements LocalJsonStore {
  /// Kunci dibersihkan agar tidak bisa keluar dari folder.
  static String sanitizeKey(String key) =>
      key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]'), '_');

  Future<File> _file(String key) async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/${sanitizeKey(key)}.json');
  }

  @override
  Future<Object?> read(String key) async {
    try {
      final file = await _file(key);
      if (!await file.exists()) return null;
      return jsonDecode(await file.readAsString());
    } catch (error) {
      debugPrint('Gagal membaca $key: $error');
      return null;
    }
  }

  @override
  Future<void> write(String key, Object? value) async {
    final file = await _file(key);
    // Tulis ke file sementara dulu supaya file lama tidak rusak setengah jalan.
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(value), flush: true);
    await tmp.rename(file.path);
  }
}

/// Untuk tes.
class InMemoryLocalJsonStore implements LocalJsonStore {
  final Map<String, Object?> _data = {};

  @override
  Future<Object?> read(String key) async {
    final value = _data[key];
    return value == null ? null : jsonDecode(value as String);
  }

  @override
  Future<void> write(String key, Object? value) async {
    _data[key] = jsonEncode(value);
  }
}

final localJsonStoreProvider = Provider<LocalJsonStore>((ref) => FileLocalJsonStore());
