/// Validasi form autentikasi. Mengembalikan pesan error atau null jika valid.
class AuthValidators {
  const AuthValidators._();

  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  static String? email(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Email wajib diisi.';
    if (!_emailPattern.hasMatch(text)) return 'Format email tidak valid.';
    return null;
  }

  static String? loginPassword(String? value) {
    if ((value ?? '').isEmpty) return 'Password wajib diisi.';
    return null;
  }

  static String? newPassword(String? value) {
    final text = value ?? '';
    if (text.length < 8) return 'Password minimal 8 karakter.';
    if (!RegExp(r'[A-Za-z]').hasMatch(text) || !RegExp(r'\d').hasMatch(text)) {
      return 'Gunakan kombinasi huruf dan angka.';
    }
    return null;
  }

  static String? fullName(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Nama wajib diisi.';
    if (text.length < 2) return 'Nama terlalu pendek.';
    if (text.length > 60) return 'Nama maksimal 60 karakter.';
    return null;
  }

  /// 0 (lemah) sampai 3 (kuat), untuk indikator kekuatan password.
  static int passwordStrength(String value) {
    var score = 0;
    if (value.length >= 8) score++;
    if (RegExp(r'[A-Za-z]').hasMatch(value) && RegExp(r'\d').hasMatch(value)) {
      score++;
    }
    if (value.length >= 12 || RegExp(r'[^A-Za-z0-9]').hasMatch(value)) score++;
    return score;
  }
}
