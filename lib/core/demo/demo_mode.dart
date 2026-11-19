import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Mode Demo: aplikasi berjalan tanpa server. Saat aktif, client Supabase
/// dianggap tidak ada sehingga semua data (profil, catatan makan, berat,
/// chat) hanya tersimpan di memori perangkat dan hilang saat keluar demo.
///
/// Tombolnya hanya muncul jika [AppConfig.demoEnabled] (default: build debug).
final demoModeProvider = StateProvider<bool>((ref) => false);
