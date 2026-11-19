/// Pengguna yang sedang login (bentuk ringkas, tidak bergantung Supabase).
class AppUser {
  final String id;
  final String? email;
  final String? displayName;

  /// 'email' atau 'google'.
  final String provider;

  const AppUser({
    required this.id,
    this.email,
    this.displayName,
    this.provider = 'email',
  });

  bool get isEmailUser => provider == 'email';

  @override
  bool operator ==(Object other) =>
      other is AppUser &&
      other.id == id &&
      other.email == email &&
      other.displayName == displayName &&
      other.provider == provider;

  @override
  int get hashCode => Object.hash(id, email, displayName, provider);
}

/// Error autentikasi dengan pesan yang aman ditampilkan ke pengguna.
class AuthFailure implements Exception {
  final String message;
  const AuthFailure(this.message);

  @override
  String toString() => message;
}
