import 'package:purefit/features/auth/data/auth_repository.dart';
import 'package:purefit/features/auth/domain/app_user.dart';

/// Auth untuk Mode Demo: langsung masuk sebagai tamu tanpa server.
class DemoAuthRepository implements AuthRepository {
  DemoAuthRepository({required this._onExit});

  /// Dipanggil saat user keluar dari demo.
  final void Function() _onExit;

  static const demoUser = AppUser(
    id: 'demo-user',
    email: 'demo@purefit.app',
    provider: 'demo',
  );

  static const _unavailable = AuthFailure(
    'Tidak tersedia di Mode Demo. Keluar dari demo untuk memakai akun asli.',
  );

  @override
  AppUser? get currentUser => demoUser;

  @override
  Stream<AppUser?> userChanges() => const Stream.empty();

  @override
  Future<void> signOut() async => _onExit();

  @override
  Future<void> signInWithEmail({required String email, required String password}) =>
      Future.error(_unavailable);

  @override
  Future<SignUpResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
  }) =>
      Future.error(_unavailable);

  @override
  Future<void> signInWithGoogle() => Future.error(_unavailable);

  @override
  Future<void> sendPasswordReset(String email) => Future.error(_unavailable);

  @override
  Future<void> updatePassword(String newPassword) => Future.error(_unavailable);
}
