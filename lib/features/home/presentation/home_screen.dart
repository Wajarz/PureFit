import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/demo/demo_mode.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/ai_coach/presentation/ai_coach_screen.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/screens/food_log_screen.dart';
import 'package:purefit/features/calorie_tracker/presentation/widgets/dashboard_widget.dart';
import 'package:purefit/features/calorie_tracker/presentation/widgets/water_card.dart';
import 'package:purefit/features/gamification/presentation/gamification_provider.dart';
import 'package:purefit/features/meal_plan/presentation/meal_plan_screen.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/profile/presentation/profile_screen.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_screen.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _selectedIndex = 0;
  late final List<Widget> _pages = [
    HomeTab(onOpenTab: _selectTab),
    const FoodLogScreen(),
    const WorkoutScreen(),
    const AiCoachScreen(),
    const ProfileScreen(),
  ];

  void _selectTab(int index) {
    if (index == _selectedIndex) return;
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _selectTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.restaurant_outlined),
            selectedIcon: Icon(Icons.restaurant_rounded),
            label: 'Makanan',
          ),
          NavigationDestination(
            icon: Icon(Icons.directions_run_outlined),
            selectedIcon: Icon(Icons.directions_run_rounded),
            label: 'Olahraga',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome_rounded),
            label: 'AI Coach',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}

class HomeTab extends ConsumerWidget {
  final ValueChanged<int> onOpenTab;

  const HomeTab({super.key, required this.onOpenTab});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracking = ref.watch(trackingProvider);
    final profile = ref.watch(userProfileProvider);
    final theme = Theme.of(context);
    final now = DateTime.now();

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: ref.read(trackingProvider.notifier).loadToday,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(formatLongDate(now), style: theme.textTheme.bodySmall),
                        const SizedBox(height: 2),
                        Text(
                          '${greetingFor(now)}, ${profile.name.split(' ').first}!',
                          style: theme.textTheme.headlineSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  _Avatar(name: profile.name, onTap: () => onOpenTab(4)),
                ],
              ),
              if (ref.watch(demoModeProvider)) ...[
                const SizedBox(height: 12),
                const _DemoBanner(),
              ],
              const SizedBox(height: 18),
              DashboardWidget(state: tracking, onTap: () => onOpenTab(1)),
              const SizedBox(height: 14),
              MacroSummaryCard(state: tracking),
              const SizedBox(height: 18),
              Row(
                children: [
                  _QuickAction(
                    icon: Icons.restaurant_menu_rounded,
                    label: 'Catat',
                    color: AppColors.brand,
                    onTap: () => FoodLogScreen.openAddFood(context),
                  ),
                  _QuickAction(
                    icon: Icons.document_scanner_rounded,
                    label: 'Pindai',
                    color: AppColors.coach,
                    onTap: () => FoodLogScreen.openScan(context),
                  ),
                  _QuickAction(
                    icon: Icons.monitor_weight_rounded,
                    label: 'Timbang',
                    color: AppColors.weight,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(builder: (_) => const WeightScreen()),
                    ),
                  ),
                  _QuickAction(
                    icon: Icons.directions_run_rounded,
                    label: 'Olahraga',
                    color: AppColors.burn,
                    onTap: () => onOpenTab(2),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              WaterCard(
                waterMl: tracking.waterMl,
                onAdd: ref.read(trackingProvider.notifier).addWater,
                compact: true,
              ),
              const SizedBox(height: 14),
              _CoachCard(onOpen: () => onOpenTab(3)),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(child: _StreakCard()),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MiniCard(
                      icon: Icons.menu_book_rounded,
                      color: AppColors.accent,
                      title: 'Menu hari ini',
                      subtitle: 'Rekomendasi menu Indonesia seimbang',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(builder: (_) => const MealPlanScreen()),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const _TipCard(),
            ],
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String name;
  final VoidCallback onTap;

  const _Avatar({required this.name, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final initials = parts.isEmpty
        ? 'PF'
        : parts.take(2).map((part) => part[0]).join().toUpperCase();
    return Tooltip(
      message: 'Profil',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppColors.brandGradient,
          ),
          child: Text(
            initials,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(icon, color: color, size: 27),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoachCard extends StatelessWidget {
  final VoidCallback onOpen;

  const _CoachCard({required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: AppColors.coachGradient,
          borderRadius: BorderRadius.circular(24),
        ),
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(Icons.auto_awesome_rounded, color: Colors.white),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tanya Coach PureFit',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                      SizedBox(height: 2),
                      Text(
                        '"Menu makan malam apa yang pas dengan sisa kaloriku?"',
                        style: TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.35),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_rounded, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _MiniCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBadge(icon: icon, color: color, size: 40),
              const SizedBox(height: 12),
              Text(title, style: theme.textTheme.titleSmall),
              const SizedBox(height: 2),
              Text(subtitle, style: theme.textTheme.bodySmall, maxLines: 2),
              if (trailing != null) ...[const SizedBox(height: 10), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

class _StreakCard extends ConsumerWidget {
  const _StreakCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(gamificationProvider);
    return _MiniCard(
      icon: Icons.local_fire_department_rounded,
      color: AppColors.streak,
      title: 'Streak ${state.dailyStreak} hari',
      subtitle: '${state.badgesEarned} badge terkumpul',
      trailing: SizedBox(
        width: double.infinity,
        child: FilledButton.tonal(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: state.checkedInToday
              ? null
              : () {
                  final success = ref.read(gamificationProvider.notifier).checkIn();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(success
                          ? 'Check-in berhasil! Terus jaga konsistensi.'
                          : 'Kamu sudah check-in hari ini.'),
                    ),
                  );
                },
          child: Text(state.checkedInToday ? 'Sudah check-in' : 'Check-in'),
        ),
      ),
    );
  }
}

class _TipCard extends StatelessWidget {
  const _TipCard();

  static const _tips = [
    'Tambahkan sayur di setiap kali makan agar lebih kenyang dan serat tercukupi.',
    'Minum segelas air sebelum makan bisa membantu mengenali rasa lapar yang sebenarnya.',
    'Jalan 10 menit setelah makan membantu pencernaan dan menambah aktivitas harian.',
    'Tidur cukup membantu mengatur hormon lapar. Targetkan 7–9 jam per malam.',
    'Timbang berat di waktu yang sama, lalu lihat trennya dalam 2–4 minggu.',
    'Tempe dan tahu adalah sumber protein lokal yang murah dan bergizi.',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tip = _tips[DateTime.now().day % _tips.length];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const IconBadge(icon: Icons.lightbulb_rounded, color: AppColors.carbs, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Tips hari ini', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 3),
                  Text(tip, style: theme.textTheme.bodySmall?.copyWith(fontSize: 12.5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DemoBanner extends ConsumerWidget {
  const _DemoBanner();

  Future<void> _exit(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Keluar dari Mode Demo?'),
        content: const Text(
          'Semua data demo (profil, catatan makan, chat) akan dihapus dari perangkat.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed == true) await ref.read(authRepositoryProvider).signOut();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(
        color: AppColors.coach.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.coach.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.science_outlined, size: 20, color: AppColors.coach),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Mode Demo · data hanya tersimpan sementara di perangkat ini.',
              style: TextStyle(fontSize: 12.5, height: 1.35),
            ),
          ),
          TextButton(
            onPressed: () => _exit(context, ref),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
  }
}
