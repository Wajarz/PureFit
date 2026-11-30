import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/demo/demo_mode.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/core/widgets/food_photo.dart';
import 'package:purefit/features/ai_coach/presentation/ai_coach_screen.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/screens/food_log_screen.dart';
import 'package:purefit/features/calorie_tracker/presentation/widgets/dashboard_widget.dart';
import 'package:purefit/features/calorie_tracker/presentation/widgets/water_card.dart';
import 'package:purefit/features/gamification/presentation/gamification_provider.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';
import 'package:purefit/features/meal_plan/data/indonesian_meals.dart';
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
    const SizedBox.shrink(), // Pindai: tombol, bukan halaman
    const AiCoachScreen(),
    const ProfileScreen(),
  ];

  void _selectTab(int index) {
    if (index == 2) return FoodLogScreen.openScan(context);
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
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Beranda',
          ),
          const NavigationDestination(
            icon: Icon(Icons.restaurant_outlined),
            selectedIcon: Icon(Icons.restaurant_rounded),
            label: 'Makanan',
          ),
          NavigationDestination(
            // Setinggi ikon lain (32) agar labelnya sejajar; lingkarannya menonjol ke atas.
            icon: SizedBox(
              width: 48,
              height: 32,
              child: OverflowBox(
                maxHeight: 46,
                alignment: Alignment.bottomCenter,
                child: CircleAvatar(
                  radius: 23,
                  backgroundColor: AppPalette.lime,
                  child: const Icon(Icons.document_scanner_rounded, color: AppPalette.ink),
                ),
              ),
            ),
            label: 'Pindai',
          ),
          const NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome_rounded),
            label: 'AI Coach',
          ),
          const NavigationDestination(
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

  static void _open(BuildContext context, Widget screen) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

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
                          style: theme.textTheme.titleLarge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  _Avatar(name: profile.name, onTap: () => onOpenTab(4)),
                ],
              ),
              if (ref.watch(demoModeProvider)) ...[const SizedBox(height: 12), const _DemoBanner()],
              const SizedBox(height: 18),
              Text('Yuk, penuhi gizimu hari ini', style: theme.textTheme.headlineMedium),
              const SizedBox(height: 16),
              DashboardWidget(state: tracking, onTap: () => onOpenTab(1)),
              const SizedBox(height: 16),
              SectionHeader(
                title: 'Rekomendasi hari ini',
                actionLabel: 'Lihat semua',
                onAction: () => _open(context, const MealPlanScreen()),
              ),
              _RecommendedMeal(
                meal: mealPlanFor(mealSeedFor(now))[MealType.suggestedFor(now)]!,
                onTap: () => _open(context, const MealPlanScreen()),
              ),
              const SizedBox(height: 24),
              const SectionHeader(title: 'Makan hari ini'),
              MealListCard(
                state: tracking,
                onAdd: (meal) => FoodLogScreen.openAddFood(context, mealType: meal),
              ),
              const SizedBox(height: 4),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ShortcutTile(
                      icon: Icons.directions_run_rounded,
                      label: 'Olahraga',
                      subtitle: 'Rekam aktivitas',
                      color: context.palette.carbsTile,
                      onTap: () => _open(context, const WorkoutScreen()),
                    ),
                    const SizedBox(width: 12),
                    _ShortcutTile(
                      icon: Icons.monitor_weight_outlined,
                      label: 'Timbang',
                      subtitle: 'Catat dan prediksi',
                      color: context.palette.fatTile,
                      onTap: () => _open(context, const WeightScreen()),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              WaterCard(
                waterMl: tracking.waterMl,
                onAdd: ref.read(trackingProvider.notifier).addWater,
                compact: true,
              ),
              const SizedBox(height: 12),
              const _StreakCard(),
              const SizedBox(height: 12),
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
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Profil',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: scheme.primaryContainer),
          child: Text(
            initials,
            style: TextStyle(color: scheme.onPrimaryContainer, fontWeight: FontWeight.w500),
          ),
        ),
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _ShortcutTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Card(
        color: color,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: theme.colorScheme.onSurface),
                    const Spacer(),
                    Icon(Icons.chevron_right_rounded, color: theme.colorScheme.onSurface),
                  ],
                ),
                const SizedBox(height: 20),
                Text(label, style: theme.textTheme.titleMedium),
                Text(subtitle, style: theme.textTheme.bodySmall),
              ],
            ),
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
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: PhotoBackdrop(
        asset: PhotoBackdrop.campur,
        child: Container(
          width: double.infinity,
          decoration: PhotoBackdrop.scrim(Alignment.centerLeft, Alignment.centerRight),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Streak ${state.dailyStreak} hari',
                style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white),
              ),
              Text(
                '${state.badgesEarned} badge terkumpul',
                style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  backgroundColor: AppPalette.lime,
                  foregroundColor: AppPalette.ink,
                  disabledBackgroundColor: const Color(0xFF3A423A),
                  disabledForegroundColor: Colors.white,
                ),
                onPressed: state.checkedInToday
                    ? null
                    : () {
                        final success = ref.read(gamificationProvider.notifier).checkIn();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              success
                                  ? 'Check-in berhasil! Terus jaga konsistensi.'
                                  : 'Kamu sudah check-in hari ini.',
                            ),
                          ),
                        );
                      },
                child: Text(state.checkedInToday ? 'Sudah check-in' : 'Check-in'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Satu menu rekomendasi untuk waktu makan sekarang: foto besar + gizinya.
class _RecommendedMeal extends StatelessWidget {
  final MealIdea meal;
  final VoidCallback onTap;

  const _RecommendedMeal({required this.meal, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.palette;
    Widget stat(String value, String label, Color bar) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: theme.textTheme.titleLarge),
          Text(label, style: theme.textTheme.bodySmall),
          const SizedBox(height: 6),
          Container(
            width: 40,
            height: 5,
            decoration: BoxDecoration(color: bar, borderRadius: BorderRadius.circular(3)),
          ),
        ],
      ),
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          children: [
            PhotoBackdrop(
              asset: menuPhoto(meal.name) ?? PhotoBackdrop.campur,
              child: Container(
                constraints: const BoxConstraints(minHeight: 208),
                alignment: Alignment.bottomLeft,
                child: Container(
                  width: double.infinity,
                  // Ruang di atas teks = bagian lapisan gelap yang memudar.
                  padding: const EdgeInsets.fromLTRB(16, 48, 16, 14),
                  decoration: PhotoBackdrop.scrim(Alignment.bottomCenter, Alignment.topCenter),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        meal.name,
                        style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        meal.description,
                        style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  stat('${meal.calories}', 'kkal', AppPalette.lime),
                  stat('${meal.protein} g', 'Protein', palette.protein),
                  stat('${meal.carbs} g', 'Karbo', palette.carbs),
                ],
              ),
            ),
          ],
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
            IconBadge(
              icon: Icons.lightbulb_outline_rounded,
              color: theme.colorScheme.primary,
              size: 40,
            ),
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
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.science_outlined, size: 20),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Mode Demo · data hanya tersimpan sementara di perangkat ini.',
              style: TextStyle(fontSize: 12.5, height: 1.35),
            ),
          ),
          TextButton(onPressed: () => _exit(context, ref), child: const Text('Keluar')),
        ],
      ),
    );
  }
}
