import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/auth/presentation/screens/login_screen.dart';
import 'package:purefit/features/home/presentation/home_screen.dart';
import 'package:purefit/features/onboarding/presentation/onboarding_screen.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';

/// Menentukan layar awal: Login → Onboarding → Beranda.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Saat logout, tutup semua layar yang sedang terbuka di atas gate.
    ref.listen(authUserProvider, (previous, next) {
      final wasSignedIn = previous?.valueOrNull != null;
      if (wasSignedIn && next.valueOrNull == null) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });

    final auth = ref.watch(authUserProvider);
    final Widget page = auth.when(
      loading: () => const SplashScreen(key: ValueKey('splash')),
      error: (_, _) => const LoginScreen(key: ValueKey('login')),
      data: (user) {
        if (user == null) return const LoginScreen(key: ValueKey('login'));
        final profile = ref.watch(remoteProfileProvider);
        return profile.when(
          loading: () => const SplashScreen(key: ValueKey('splash')),
          error: (error, _) => _ProfileErrorScreen(
            key: const ValueKey('profile-error'),
            onRetry: () => ref.invalidate(remoteProfileProvider),
          ),
          data: (record) => record != null && record.onboardingCompleted
              ? const HomeScreen(key: ValueKey('home'))
              : const OnboardingScreen(key: ValueKey('onboarding')),
        );
      },
    );

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      switchInCurve: Curves.easeOutCubic,
      child: page,
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.brandGradient),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandLogo(size: 76, onDark: true),
              const SizedBox(height: 18),
              Text(
                'PureFit',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                    ),
              ),
              const SizedBox(height: 24),
              const SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.6,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileErrorScreen extends ConsumerWidget {
  final VoidCallback onRetry;

  const _ProfileErrorScreen({super.key, required this.onRetry});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Profil belum bisa dimuat',
            message: 'Periksa koneksi internetmu lalu coba lagi.',
            action: Column(
              children: [
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Coba lagi'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => ref.read(authRepositoryProvider).signOut(),
                  child: const Text('Keluar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
