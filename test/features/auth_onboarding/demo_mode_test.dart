import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/demo/demo_mode.dart';
import 'package:purefit/core/supabase/supabase_provider.dart';
import 'package:purefit/features/ai_coach/presentation/chat_provider.dart';
import 'package:purefit/features/auth/data/demo_auth_repository.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/gamification/presentation/gamification_provider.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _demoId = 'demo-user';

/// Tunggu sampai stream auth mengirim user yang diharapkan.
Future<void> _waitForUser(ProviderContainer container, String? id) async {
  for (var i = 0; i < 50 && container.read(currentUserIdProvider) != id; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  expect(container.read(currentUserIdProvider), id);
}

Future<void> _enterDemo(ProviderContainer container) async {
  container.read(demoModeProvider.notifier).state = true;
  await _waitForUser(container, _demoId);
}

Future<void> _exitDemo(ProviderContainer container) async {
  await container.read(authRepositoryProvider).signOut();
  await _waitForUser(container, null);
}

void main() {
  test('DemoAuthRepository: user tamu, aksi akun ditolak, signOut keluar demo', () async {
    var exited = false;
    final repository = DemoAuthRepository(onExit: () => exited = true);

    expect(repository.currentUser?.id, _demoId);
    expect(repository.currentUser?.isEmailUser, isFalse);
    await expectLater(
      repository.signInWithEmail(email: 'a@b.id', password: 'sehat2026'),
      throwsA(isA<Object>()),
    );
    await repository.signOut();
    expect(exited, isTrue);
  });

  test('Keluar lalu masuk Mode Demo lagi dimulai dari data kosong', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    // Seperti UI: provider data tetap didengarkan selama aplikasi berjalan.
    container
      ..listen(remoteProfileProvider, (_, _) {})
      ..listen(trackingProvider, (_, _) {})
      ..listen(weightProvider, (_, _) {})
      ..listen(chatProvider, (_, _) {})
      ..listen(gamificationProvider, (_, _) {});

    await _enterDemo(container);
    await container.read(profileRepositoryProvider).save(
          _demoId,
          UserProfile.initial.copyWith(name: 'Budi'),
          completeOnboarding: true,
        );
    container.invalidate(remoteProfileProvider);
    expect((await container.read(remoteProfileProvider.future))?.profile.name, 'Budi');
    container
        .read(trackingProvider.notifier)
        .addFoodLog(name: 'Nasi goreng', calories: 450, mealType: 'makan_siang');
    await container.read(weightProvider.notifier).addEntry(70);
    container.read(gamificationProvider.notifier).checkIn();
    final demoChat = container.read(chatProvider.notifier);

    expect(container.read(trackingProvider).foodLogs, hasLength(1));
    expect(container.read(weightProvider).entries, hasLength(1));
    expect(container.read(gamificationProvider).dailyStreak, 1);

    await _exitDemo(container);
    expect(container.read(demoModeProvider), isFalse);
    await _enterDemo(container);

    expect(await container.read(remoteProfileProvider.future), isNull,
        reason: 'profil demo lama tidak boleh terbawa (harus onboarding lagi)');
    expect(container.read(trackingProvider).foodLogs, isEmpty);
    expect(container.read(weightProvider).entries, isEmpty);
    expect(container.read(gamificationProvider).dailyStreak, 0);
    expect(container.read(chatProvider.notifier), isNot(same(demoChat)));
  });

  test('Keluar Mode Demo tidak membuat repository server untuk user demo', () async {
    // Simulasikan app dengan Supabase terkonfigurasi (tanpa jaringan).
    final client = SupabaseClient('https://demo.invalid', 'anon-key');
    addTearDown(client.dispose);
    final container = ProviderContainer(
      overrides: [
        supabaseClientProvider.overrideWith(
          (ref) => ref.watch(demoModeProvider) ? null : client,
        ),
      ],
    );
    addTearDown(container.dispose);

    final built = <Object?>[];
    container
      ..listen(foodLogRepositoryProvider, (_, next) => built.add(next))
      ..listen(weightRepositoryProvider, (_, next) => built.add(next))
      ..listen(aiCoachRepositoryProvider, (_, next) => built.add(next));

    await _enterDemo(container);
    await _exitDemo(container);

    // Setelah keluar user = null, jadi repository server apa pun yang
    // sempat dibuat pasti memakai id 'demo-user' (bocor ke server).
    expect(built.whereType<Object>(), isEmpty);
  });
}
