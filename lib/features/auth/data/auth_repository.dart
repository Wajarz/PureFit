import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:purefit/core/config/app_config.dart';
import 'package:purefit/features/auth/domain/app_user.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Hasil pendaftaran akun baru.
enum SignUpResult {
  /// Akun dibuat dan langsung login.
  signedIn,

  /// Akun dibuat, user perlu konfirmasi lewat email.
  needsEmailConfirmation,
}

abstract class AuthRepository {
  AppUser? get currentUser;
  Stream<AppUser?> userChanges();

  Future<void> signInWithEmail({required String email, required String password});
  Future<SignUpResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
  });
  Future<void> signInWithGoogle();
  Future<void> sendPasswordReset(String email);
  Future<void> updatePassword(String newPassword);
  Future<void> signOut();
}

/// Implementasi dengan Supabase Auth. Session disimpan oleh supabase_flutter
/// dan otomatis di-refresh.
class SupabaseAuthRepository implements AuthRepository {
  final SupabaseClient _client;

  SupabaseAuthRepository(this._client);

  GoTrueClient get _auth => _client.auth;

  static AppUser? _map(User? user) {
    if (user == null) return null;
    final meta = user.userMetadata ?? const {};
    final name = (meta['full_name'] ?? meta['name'])?.toString();
    final provider = user.appMetadata['provider']?.toString() ?? 'email';
    return AppUser(
      id: user.id,
      email: user.email,
      displayName: (name == null || name.trim().isEmpty) ? null : name.trim(),
      provider: provider,
    );
  }

  @override
  AppUser? get currentUser => _map(_auth.currentUser);

  @override
  Stream<AppUser?> userChanges() =>
      _auth.onAuthStateChange.map((state) => _map(state.session?.user));

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) {
    return _guard(() => _auth.signInWithPassword(
          email: email.trim(),
          password: password,
        ));
  }

  @override
  Future<SignUpResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
  }) async {
    final response = await _guard(() => _auth.signUp(
          email: email.trim(),
          password: password,
          data: {'full_name': fullName.trim()},
          emailRedirectTo: kIsWeb ? null : AppConfig.authRedirectUrl,
        ));
    // Supabase mengembalikan user dengan identities kosong jika email sudah
    // terdaftar (demi mencegah enumerasi email).
    final identities = response.user?.identities;
    if (response.user != null && identities != null && identities.isEmpty) {
      throw const AuthFailure('Email ini sudah terdaftar. Silakan masuk.');
    }
    return response.session == null
        ? SignUpResult.needsEmailConfirmation
        : SignUpResult.signedIn;
  }

  @override
  Future<void> signInWithGoogle() async {
    final launched = await _guard(() => _auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: kIsWeb ? null : AppConfig.authRedirectUrl,
        ));
    if (!launched) {
      throw const AuthFailure('Tidak bisa membuka halaman login Google.');
    }
  }

  @override
  Future<void> sendPasswordReset(String email) {
    return _guard(() => _auth.resetPasswordForEmail(
          email.trim(),
          redirectTo: kIsWeb ? null : AppConfig.authRedirectUrl,
        ));
  }

  @override
  Future<void> updatePassword(String newPassword) {
    return _guard(() => _auth.updateUser(UserAttributes(password: newPassword)));
  }

  @override
  Future<void> signOut() => _guard(() => _auth.signOut());

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AuthException catch (error) {
      throw AuthFailure(describeAuthError(error));
    } on TimeoutException {
      throw const AuthFailure('Koneksi lambat. Coba lagi sebentar lagi.');
    }
  }
}

/// Terjemahkan error Supabase Auth ke pesan bahasa Indonesia.
String describeAuthError(AuthException error) {
  final code = error.code ?? '';
  final message = error.message.toLowerCase();

  if (error is AuthRetryableFetchException) {
    return 'Tidak ada koneksi internet. Cek jaringanmu lalu coba lagi.';
  }
  if (code == 'invalid_credentials' || message.contains('invalid login credentials')) {
    return 'Email atau password salah.';
  }
  if (code == 'email_not_confirmed' || message.contains('email not confirmed')) {
    return 'Email belum dikonfirmasi. Cek kotak masuk (atau folder spam) email kamu.';
  }
  if (code == 'user_already_exists' ||
      code == 'email_exists' ||
      message.contains('already registered')) {
    return 'Email ini sudah terdaftar. Silakan masuk.';
  }
  if (code == 'weak_password' || message.contains('password should')) {
    return 'Password terlalu lemah. Gunakan minimal 8 karakter berisi huruf dan angka.';
  }
  if (code == 'same_password') {
    return 'Password baru harus berbeda dari password lama.';
  }
  if (code == 'email_address_invalid' || message.contains('invalid email')) {
    return 'Format email tidak valid.';
  }
  if (code.startsWith('over_') || error.statusCode == '429') {
    return 'Terlalu banyak percobaan. Tunggu beberapa menit lalu coba lagi.';
  }
  if (code == 'provider_disabled' || message.contains('provider is not enabled')) {
    return 'Metode login ini belum diaktifkan di server.';
  }
  if (code == 'signup_disabled') {
    return 'Pendaftaran akun baru sedang ditutup.';
  }
  return 'Terjadi kesalahan saat autentikasi. Coba lagi.';
}

/// Dipakai saat Supabase belum siap (misalnya di test). Semua aksi gagal
/// dengan pesan jelas.
class UnavailableAuthRepository implements AuthRepository {
  const UnavailableAuthRepository();

  static const _failure = AuthFailure('Server belum terhubung. Coba lagi nanti.');

  @override
  AppUser? get currentUser => null;

  @override
  Stream<AppUser?> userChanges() => const Stream.empty();

  @override
  Future<void> sendPasswordReset(String email) => Future.error(_failure);

  @override
  Future<void> signInWithEmail({required String email, required String password}) =>
      Future.error(_failure);

  @override
  Future<void> signInWithGoogle() => Future.error(_failure);

  @override
  Future<void> signOut() async {}

  @override
  Future<SignUpResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
  }) =>
      Future.error(_failure);

  @override
  Future<void> updatePassword(String newPassword) => Future.error(_failure);
}
