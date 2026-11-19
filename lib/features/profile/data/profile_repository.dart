import 'package:purefit/features/profile/domain/user_profile.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class ProfileRepository {
  /// Ambil profil user. Null jika baris profil belum ada.
  Future<ProfileRecord?> fetch(String userId, {String? fallbackName});

  /// Simpan profil. [completeOnboarding] menandai onboarding selesai dan
  /// mencatat waktu persetujuan pemrosesan data kesehatan.
  Future<void> save(
    String userId,
    UserProfile profile, {
    bool completeOnboarding = false,
  });
}

class SupabaseProfileRepository implements ProfileRepository {
  final SupabaseClient _client;

  SupabaseProfileRepository(this._client);

  @override
  Future<ProfileRecord?> fetch(String userId, {String? fallbackName}) async {
    final row = await _client
        .from('profiles')
        .select()
        .eq('id', userId)
        .maybeSingle();
    if (row == null) return null;
    return ProfileRecord(
      profile: UserProfile.fromRow(row, fallbackName: fallbackName),
      onboardingCompleted: row['onboarding_completed'] == true,
    );
  }

  @override
  Future<void> save(
    String userId,
    UserProfile profile, {
    bool completeOnboarding = false,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await _client.from('profiles').upsert({
      'id': userId,
      ...profile.toRow(),
      if (completeOnboarding) 'onboarding_completed': true,
      if (completeOnboarding) 'health_data_consent_at': now,
    });
  }
}

/// Penyimpanan di memori: untuk test dan mode tanpa server.
class InMemoryProfileRepository implements ProfileRepository {
  final Map<String, ProfileRecord> _store = {};

  InMemoryProfileRepository([Map<String, ProfileRecord>? initial]) {
    if (initial != null) _store.addAll(initial);
  }

  @override
  Future<ProfileRecord?> fetch(String userId, {String? fallbackName}) async =>
      _store[userId];

  @override
  Future<void> save(
    String userId,
    UserProfile profile, {
    bool completeOnboarding = false,
  }) async {
    final previous = _store[userId];
    _store[userId] = ProfileRecord(
      profile: profile,
      onboardingCompleted:
          completeOnboarding || (previous?.onboardingCompleted ?? false),
    );
  }
}
