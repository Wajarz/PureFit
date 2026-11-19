/// Konfigurasi aplikasi.
///
/// Nilai default memakai project Supabase PureFit. Untuk project lain,
/// jalankan dengan:
///   flutter run --dart-define=SUPABASE_URL=https://xxx.supabase.co \
///               --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_xxx
///
/// Publishable key memang aman berada di aplikasi (akses dibatasi RLS).
/// API key Claude TIDAK pernah disimpan di aplikasi, hanya di Edge Function.
class AppConfig {
  const AppConfig._();

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://mwhodzwlierppceoilwe.supabase.co',
  );

  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_xIZtuhaKNoEkhIzd2osghw_cECZkoQY',
  );

  /// Deep link untuk kembali ke aplikasi setelah login Google / reset
  /// password. Harus didaftarkan di Supabase > Authentication > URL
  /// Configuration > Redirect URLs.
  static const authRedirectUrl = 'io.supabase.purefit://login-callback/';

  static String functionUrl(String name) => '$supabaseUrl/functions/v1/$name';

  /// Diset true oleh main() setelah Supabase.initialize berhasil.
  static bool supabaseReady = false;
}
