import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/config/app_config.dart';
import 'package:purefit/core/demo/demo_mode.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Client Supabase global. Bernilai null jika Supabase belum diinisialisasi
/// (misalnya saat widget test) atau Mode Demo aktif, sehingga repository
/// memakai penyimpanan lokal.
final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  if (ref.watch(demoModeProvider)) return null;
  if (!AppConfig.supabaseReady) return null;
  return Supabase.instance.client;
});
