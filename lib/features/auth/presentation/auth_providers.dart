import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/demo/demo_mode.dart';
import 'package:purefit/core/supabase/supabase_provider.dart';
import 'package:purefit/features/auth/data/auth_repository.dart';
import 'package:purefit/features/auth/data/demo_auth_repository.dart';
import 'package:purefit/features/auth/domain/app_user.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  if (ref.watch(demoModeProvider)) {
    return DemoAuthRepository(
      onExit: () => ref.read(demoModeProvider.notifier).state = false,
    );
  }
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return const UnavailableAuthRepository();
  return SupabaseAuthRepository(client);
});

/// User yang sedang login (null jika belum login).
final authUserProvider = StreamProvider<AppUser?>((ref) async* {
  final repository = ref.watch(authRepositoryProvider);
  yield repository.currentUser;
  yield* repository.userChanges();
});

/// Id user saat ini. Provider data lain bergantung pada ini, sehingga state
/// otomatis di-reset saat ganti akun/logout tanpa ikut rebuild ketika token
/// di-refresh.
final currentUserIdProvider = Provider<String?>((ref) {
  return ref.watch(authUserProvider).valueOrNull?.id;
});
