import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/supabase/supabase_provider.dart';
import 'package:purefit/features/food_vision/domain/food_detection.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class FoodVisionRepository {
  Future<FoodDetection> analyze(Uint8List imageBytes, String mediaType, {String? note});
}

/// Memanggil Edge Function `food-vision` (Claude vision di server).
class SupabaseFoodVisionRepository implements FoodVisionRepository {
  final SupabaseClient _client;

  SupabaseFoodVisionRepository(this._client);

  static const maxBytes = 5 * 1024 * 1024;

  @override
  Future<FoodDetection> analyze(
    Uint8List imageBytes,
    String mediaType, {
    String? note,
  }) async {
    if (imageBytes.length > maxBytes) {
      throw const FoodVisionException('Ukuran foto terlalu besar (maks 5 MB).');
    }
    try {
      final response = await _client.functions
          .invoke(
            'food-vision',
            body: {
              'image_base64': base64Encode(imageBytes),
              'media_type': mediaType,
              if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
            },
          )
          .timeout(const Duration(seconds: 90));
      final data = response.data;
      final json = data is String ? jsonDecode(data) : data;
      if (json is! Map) {
        throw const FoodVisionException('Hasil analisis tidak terbaca. Coba lagi.');
      }
      return FoodDetection.fromJson(Map<String, dynamic>.from(json));
    } on FunctionException catch (error) {
      throw FoodVisionException(_messageFrom(error));
    } on TimeoutException {
      throw const FoodVisionException('Analisis terlalu lama. Coba lagi dengan koneksi yang lebih stabil.');
    } on FoodVisionException {
      rethrow;
    } catch (_) {
      throw const FoodVisionException('Tidak bisa terhubung ke server. Cek koneksi internetmu.');
    }
  }

  static String _messageFrom(FunctionException error) {
    final details = error.details;
    if (details is Map && details['error'] is String) return details['error'] as String;
    if (details is String) {
      try {
        final decoded = jsonDecode(details);
        if (decoded is Map && decoded['error'] is String) return decoded['error'] as String;
      } catch (_) {}
    }
    if (error.status == 404) {
      return 'Fitur foto makanan belum aktif di server (function belum di-deploy).';
    }
    return 'Analisis foto gagal (kode ${error.status}). Coba lagi.';
  }
}

final foodVisionRepositoryProvider = Provider<FoodVisionRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return null;
  return SupabaseFoodVisionRepository(client);
});
