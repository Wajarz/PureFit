import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/supabase/supabase_provider.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/profile/data/profile_repository.dart';
import 'package:purefit/features/profile/domain/user_profile.dart';

export 'package:purefit/features/profile/domain/user_profile.dart';

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    // Penyimpanan lokal hanya berlaku satu sesi (mis. Mode Demo): buat baru
    // setiap ganti user agar profil sesi sebelumnya tidak terbawa.
    ref.watch(currentUserIdProvider);
    return InMemoryProfileRepository();
  }
  return SupabaseProfileRepository(client);
});

/// Profil dari server untuk user yang sedang login.
final remoteProfileProvider = FutureProvider<ProfileRecord?>((ref) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return null;
  final displayName = ref.read(authUserProvider).valueOrNull?.displayName;
  return ref
      .watch(profileRepositoryProvider)
      .fetch(userId, fallbackName: displayName);
});

class UserProfileNotifier extends StateNotifier<UserProfile> {
  final Future<void> Function(UserProfile profile)? _persist;

  UserProfileNotifier({this._persist}) : super(UserProfile.initial);

  /// Ubah profil di memori saja.
  void updateProfile(UserProfile profile) {
    state = profile;
  }

  /// Ubah profil dan simpan ke server.
  Future<void> saveProfile(UserProfile profile) async {
    state = profile;
    await _persist?.call(profile);
  }

  void updateCurrentWeight(double weightKg) {
    final updated = state.copyWith(currentWeightKg: weightKg);
    state = updated;
    _persist?.call(updated).catchError((Object error) {
      debugPrint('Gagal menyimpan berat terbaru ke profil: $error');
    });
  }
}

final userProfileProvider =
    StateNotifierProvider<UserProfileNotifier, UserProfile>((ref) {
  final userId = ref.watch(currentUserIdProvider);
  final repository = ref.watch(profileRepositoryProvider);
  final notifier = UserProfileNotifier(
    persist: userId == null ? null : (profile) => repository.save(userId, profile),
  );
  ref.listen<AsyncValue<ProfileRecord?>>(
    remoteProfileProvider,
    (_, next) {
      final record = next.valueOrNull;
      if (record != null) notifier.updateProfile(record.profile);
    },
    fireImmediately: true,
  );
  return notifier;
});
