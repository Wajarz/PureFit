import 'package:flutter/material.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/core/widgets/progress_ring.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';

/// Kartu utama di Beranda: sisa kalori + ringkasan masuk/keluar.
class DashboardWidget extends StatelessWidget {
  final TrackingState state;
  final VoidCallback? onTap;

  const DashboardWidget({super.key, required this.state, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final over = state.calorieBalance < 0;

    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: AppColors.brandGradient,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: AppColors.brand.withValues(alpha: 0.28),
              blurRadius: 24,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Ringkasan Hari Ini',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    _StatusPill(label: _statusLabel(state.rawCalorieProgress)),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    ProgressRing(
                      progress: state.calorieProgress,
                      size: 132,
                      strokeWidth: 12,
                      color: Colors.white,
                      trackColor: Colors.white.withValues(alpha: 0.22),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            formatThousands(over ? -state.calorieBalance : state.remainingCalories),
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: Colors.white,
                              fontSize: 30,
                            ),
                          ),
                          Text(
                            over ? 'kkal lebih' : 'kkal tersisa',
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        children: [
                          _HeroStat(
                            icon: Icons.flag_rounded,
                            label: 'Target',
                            value: formatThousands(state.targetCalories),
                          ),
                          const SizedBox(height: 10),
                          _HeroStat(
                            icon: Icons.restaurant_rounded,
                            label: 'Dimakan',
                            value: formatThousands(state.consumedCalories),
                          ),
                          const SizedBox(height: 10),
                          _HeroStat(
                            icon: Icons.local_fire_department_rounded,
                            label: 'Olahraga',
                            value: '+${formatThousands(state.burnedCalories)}',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.tips_and_updates_rounded, size: 18, color: Colors.white),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _tipForProgress(state.rawCalorieProgress),
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _statusLabel(double progress) {
    if (progress <= 0) return 'Mulai';
    if (progress < 0.9) return 'Sesuai jalur';
    if (progress <= 1) return 'Hampir target';
    return 'Tetap seimbang';
  }

  static String _tipForProgress(double progress) {
    if (progress <= 0) {
      return 'Belum ada makanan tercatat. Mulai dari sarapan atau camilan sehat, ya.';
    }
    if (progress < 0.6) {
      return 'Progresmu di jalur yang baik. Jaga pola makan seimbang sepanjang hari.';
    }
    if (progress <= 1) {
      return 'Hampir mencapai target. Pilih makanan bergizi untuk sisa harimu.';
    }
    return 'Melewati target itu wajar sesekali. Besok mulai lagi dengan seimbang, tanpa menghukum diri.';
  }
}

class _HeroStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _HeroStat({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 16, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
        ),
        Text(
          value,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;

  const _StatusPill({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Tiga makro dalam satu kartu.
class MacroSummaryCard extends StatelessWidget {
  final TrackingState state;

  const MacroSummaryCard({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final macros = state.macrosConsumed;
    final targets = state.macroTargets;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Row(
          children: [
            _MacroRing(label: 'Protein', value: macros['protein'] ?? 0, target: targets['protein'] ?? 0, color: AppColors.protein),
            _MacroRing(label: 'Karbo', value: macros['carbs'] ?? 0, target: targets['carbs'] ?? 0, color: AppColors.carbs),
            _MacroRing(label: 'Lemak', value: macros['fat'] ?? 0, target: targets['fat'] ?? 0, color: AppColors.fat),
          ],
        ),
      ),
    );
  }
}

class _MacroRing extends StatelessWidget {
  final String label;
  final int value;
  final int target;
  final Color color;

  const _MacroRing({required this.label, required this.value, required this.target, required this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        children: [
          ProgressRing(
            progress: target <= 0 ? 0 : value / target,
            size: 64,
            strokeWidth: 7,
            color: color,
            child: Text('$value', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ),
          const SizedBox(height: 8),
          Text(label, style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: theme.colorScheme.onSurface)),
          Text('dari $target g', style: theme.textTheme.bodySmall?.copyWith(fontSize: 11)),
        ],
      ),
    );
  }
}
