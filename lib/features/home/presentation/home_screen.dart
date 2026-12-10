import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
            // Setinggi ikon lain (32) agar labelnya sejajar; kotaknya menonjol ke atas.
            icon: SizedBox(
              width: 56,
              height: 32,
              child: OverflowBox(
                maxHeight: 44,
                alignment: Alignment.bottomCenter,
                child: Container(
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppPalette.kunyit,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  alignment: Alignment.center,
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

    final suggestedType = MealType.suggestedFor(now);
    final plan = mealPlanFor(mealSeedFor(now), profile);
    final suggestion = plan.items.isEmpty
        ? null
        : plan.items.firstWhere((i) => i.meal.mealType == suggestedType, orElse: () => plan.items.first);
    final photo = suggestion == null ? null : menuPhoto(suggestion.meal.name);

    return Scaffold(
      body: _StatusBarShade(
        child: RefreshIndicator(
          edgeOffset: MediaQuery.paddingOf(context).top,
          onRefresh: ref.read(trackingProvider.notifier).loadToday,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              // Ikon status bar putih selama foto berada di baliknya.
              AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle.light,
                child: PhotoHeader(
                  asset: PhotoBackdrop.nasi,
                  top: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  formatLongDate(now),
                                  style: theme.textTheme.bodySmall?.copyWith(color: Colors.white),
                                ),
                                Text(
                                  '${greetingFor(now)}, ${profile.name.split(' ').first}!',
                                  style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          _Avatar(name: profile.name, onTap: () => onOpenTab(4)),
                        ],
                      ),
                    ),
                  ),
                  bottom: DashboardWidget(state: tracking, onTap: () => onOpenTab(1)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (ref.watch(demoModeProvider)) ...[
                      const _DemoBanner(),
                      const SizedBox(height: 12),
                    ],
                    dayMacroTiles(tracking),
                    const SizedBox(height: 12),
                    Text(
                      DashboardWidget.tipForProgress(tracking.rawCalorieProgress),
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 8),
                    MealListCard(
                      state: tracking,
                      onAdd: (meal) => FoodLogScreen.openAddFood(context, mealType: meal),
                    ),
                    if (suggestion != null)
                    MealRow(
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: SizedBox(
                          width: 52,
                          child: FoodPhoto(asset: photo ?? PhotoBackdrop.campur, height: 52),
                        ),
                      ),
                      label: 'Saran ${MealType.byKey(suggestion.meal.mealType).label.toLowerCase()}',
                      title: suggestion.meal.name,
                      calories: suggestion.calories,
                      onTap: () => _open(context, const MealPlanScreen()),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        _ShortcutTile(
                          icon: Icons.directions_run_rounded,
                          label: 'Olahraga',
                          onTap: () => _open(context, const WorkoutScreen()),
                        ),
                        const SizedBox(width: 10),
                        _ShortcutTile(
                          icon: Icons.monitor_weight_outlined,
                          label: 'Timbang',
                          onTap: () => _open(context, const WeightScreen()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    WaterCard(
                      waterMl: tracking.waterMl,
                      onAdd: ref.read(trackingProvider.notifier).addWater,
                      compact: true,
                    ),
                    const SizedBox(height: 10),
                    const _StreakCard(),
                    const SizedBox(height: 10),
                    const _TipCard(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Begitu foto tergulir ke atas, area status bar diberi warna latar agar isinya tidak bertumpuk.
class _StatusBarShade extends StatefulWidget {
  final Widget child;

  const _StatusBarShade({required this.child});

  @override
  State<_StatusBarShade> createState() => _StatusBarShadeState();
}

class _StatusBarShadeState extends State<_StatusBarShade> {
  bool _shaded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return NotificationListener<ScrollUpdateNotification>(
      onNotification: (notification) {
        final shaded = notification.depth == 0 && notification.metrics.pixels > 120;
        if (notification.depth == 0 && shaded != _shaded) setState(() => _shaded = shaded);
        return false;
      },
      child: Stack(
        children: [
          widget.child,
          if (_shaded)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: MediaQuery.paddingOf(context).top,
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: theme.brightness == Brightness.dark
                    ? SystemUiOverlayStyle.light
                    : SystemUiOverlayStyle.dark,
                child: ColoredBox(color: theme.scaffoldBackgroundColor),
              ),
            ),
        ],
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
  final VoidCallback onTap;

  const _ShortcutTile({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(label, style: theme.textTheme.titleMedium),
                  ),
                ),
                Icon(icon, color: theme.colorScheme.primary),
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
                style: theme.textTheme.headlineMedium?.copyWith(color: AppPalette.dark.heroNumber),
              ),
              Text(
                '${state.badgesEarned} badge terkumpul',
                style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  backgroundColor: AppPalette.kunyit,
                  foregroundColor: AppPalette.ink,
                  disabledBackgroundColor: const Color(0xFF4A3125),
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
