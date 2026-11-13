import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/features/ai_coach/presentation/ai_coach_screen.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/screens/food_log_screen.dart';
import 'package:purefit/features/calorie_tracker/presentation/widgets/dashboard_widget.dart';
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
  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    _pages = [
      HomeTab(onOpenTab: _selectTab),
      const FoodLogScreen(),
      const WorkoutScreen(),
      const AiCoachScreen(),
      const ProfileScreen(),
    ];
  }

  void _selectTab(int index) {
    if (index == _selectedIndex) return;
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _pages,
      ),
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
            icon: Icon(Icons.smart_toy_outlined),
            selectedIcon: Icon(Icons.smart_toy_rounded),
            label: 'AI Coach',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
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
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('PureFit'),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: 'Tentang AI Coach',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'PureFit membantu memantau kebiasaan sehat. Bukan pengganti dokter atau ahli gizi.',
                  ),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: 'Profil',
            onPressed: () => onOpenTab(4),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Halo, ${profile.name}',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Bagaimana progresmu hari ini?',
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              CircleAvatar(
                radius: 24,
                backgroundColor: scheme.primary.withValues(alpha: 0.10),
                child: Icon(Icons.spa_outlined, color: scheme.primary),
              ),
            ],
          ),
          const SizedBox(height: 16),
          DashboardWidget(state: tracking),
          const SizedBox(height: 20),
          const Text(
            'Akses Cepat',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          _QuickActionGrid(
            actions: [
              _QuickAction(
                icon: Icons.restaurant_menu,
                label: 'Catat Makanan',
                subtitle: 'Sarapan, makan, camilan',
                color: scheme.primary,
                onTap: () => onOpenTab(1),
              ),
              _QuickAction(
                icon: Icons.directions_run,
                label: 'Olahraga',
                subtitle: 'Mulai sesi atau catat manual',
                color: const Color(0xFFE07A3F),
                onTap: () => onOpenTab(2),
              ),
              _QuickAction(
                icon: Icons.monitor_weight_outlined,
                label: 'Berat Badan',
                subtitle: 'Tren & prediksi',
                color: const Color(0xFF4A90E2),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const WeightScreen()),
                ),
              ),
              _QuickAction(
                icon: Icons.smart_toy_outlined,
                label: 'AI Coach',
                subtitle: 'Tanya soal diet & fitness',
                color: const Color(0xFF8B5CF6),
                onTap: () => onOpenTab(3),
              ),
              _QuickAction(
                icon: Icons.restaurant_menu,
                label: 'Rekomendasi Menu',
                subtitle: 'Menu Indonesia seimbang',
                color: const Color(0xFF0E9F8A),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const MealPlanScreen()),
                ),
              ),
              _QuickAction(
                icon: Icons.person_outline,
                label: 'Profil',
                subtitle: 'Data tubuh & target',
                color: const Color(0xFFD46A8C),
                onTap: () => onOpenTab(4),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const _StreakCard(),
          const SizedBox(height: 16),
          const _TipCard(),
        ],
      ),
    );
  }
}

class _QuickAction {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _QuickAction({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });
}

class _QuickActionGrid extends StatelessWidget {
  final List<_QuickAction> actions;

  const _QuickActionGrid({required this.actions});

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.6,
      children: actions.map((action) {
        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: action.onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: action.color.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(action.icon, color: action.color, size: 20),
                  ),
                  const Spacer(),
                  Text(
                    action.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    action.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      height: 1.25,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _StreakCard extends ConsumerWidget {
  const _StreakCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(gamificationProvider);
    final scheme = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.local_fire_department,
                color: Colors.orange.shade700,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Streak ${state.dailyStreak} hari',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${state.badgesEarned} badge terkumpul',
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            FilledButton.tonal(
              onPressed: state.checkedInToday
                  ? null
                  : () {
                      final success =
                          ref.read(gamificationProvider.notifier).checkIn();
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
              child: Text(
                state.checkedInToday ? 'Sudah' : 'Check-in',
                style: const TextStyle(fontSize: 11),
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
    'Jalan 10 menit setelah makan dapat membantu pencernaan dan menambah aktivitas harian.',
    'Tidur cukup membantu mengatur hormon lapar. Targetkan 7–9 jam per malam.',
    'Timbang berat badan di waktu yang konsisten, lalu lihat trennya dalam 2–4 minggu.',
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tip = _tips[DateTime.now().day % _tips.length];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.lightbulb_outline, color: Colors.amber.shade700),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tips Hari Ini',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    tip,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
