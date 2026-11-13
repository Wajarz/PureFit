import 'package:flutter/material.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';

class DashboardWidget extends StatelessWidget {
  final TrackingState state;

  const DashboardWidget({
    super.key,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final targets = state.macroTargets;
    final macros = state.macrosConsumed;
    final rawProgress = state.rawCalorieProgress;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Ringkasan Hari Ini',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatDate(state.date),
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                _StatusBadge(progress: rawProgress),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _CalorieRing(
                  consumed: state.consumedCalories,
                  remaining: state.remainingCalories,
                  progress: state.calorieProgress,
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    children: [
                      _MacroBar(
                        label: 'Protein',
                        consumed: macros['protein'] ?? 0,
                        target: targets['protein'] ?? 0,
                        color: const Color(0xFFE05A5A),
                      ),
                      const SizedBox(height: 12),
                      _MacroBar(
                        label: 'Karbo',
                        consumed: macros['carbs'] ?? 0,
                        target: targets['carbs'] ?? 0,
                        color: const Color(0xFFF2A65A),
                      ),
                      const SizedBox(height: 12),
                      _MacroBar(
                        label: 'Lemak',
                        consumed: macros['fat'] ?? 0,
                        target: targets['fat'] ?? 0,
                        color: const Color(0xFF4A90E2),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _StatTile(
                    icon: Icons.restaurant_outlined,
                    value: '${state.consumedCalories}',
                    label: 'Dimakan (kcal)',
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatTile(
                    icon: Icons.local_fire_department_outlined,
                    value: '${state.burnedCalories}',
                    label: 'Dibakar (kcal)',
                    color: const Color(0xFFE07A3F),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatTile(
                    icon: Icons.water_drop_outlined,
                    value: '${state.waterMl}',
                    label: 'Air (ml)',
                    color: const Color(0xFF4A90E2),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.tips_and_updates_outlined,
                      size: 18, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _tipForProgress(rawProgress),
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: scheme.onSurfaceVariant,
                      ),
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

  String _tipForProgress(double progress) {
    if (progress <= 0) {
      return 'Belum ada makanan tercatat. Mulai dari sarapan atau camilan sehat, ya.';
    }
    if (progress < 0.6) {
      return 'Progresmu masih di jalur yang baik. Jaga pola makan seimbang sepanjang hari.';
    }
    if (progress <= 1) {
      return 'Kamu hampir mencapai target. Pilih makanan bergizi untuk sisa harimu.';
    }
    return 'Melewati target itu wajar sesekali. Besok kita mulai lagi dengan seimbang, tanpa perlu menghukum diri.';
  }

  String _formatDate(DateTime date) {
    const days = [
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];
    return '${days[date.weekday - 1]}, ${date.day} ${months[date.month - 1]} ${date.year}';
  }
}

class _CalorieRing extends StatelessWidget {
  final int consumed;
  final int remaining;
  final double progress;

  const _CalorieRing({
    required this.consumed,
    required this.remaining,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 132,
      height: 132,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 12,
              backgroundColor: scheme.primary.withValues(alpha: 0.10),
              color: scheme.primary,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$remaining',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: scheme.primary,
                ),
              ),
              Text(
                'sisa kcal',
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$consumed masuk',
                style: TextStyle(
                  fontSize: 10,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MacroBar extends StatelessWidget {
  final String label;
  final int consumed;
  final int target;
  final Color color;

  const _MacroBar({
    required this.label,
    required this.consumed,
    required this.target,
    required this.color,
  });

  double get _progress {
    if (target <= 0) return 0;
    final value = consumed / target;
    if (value < 0) return 0;
    if (value > 1) return 1;
    return value;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '$consumed / $target g',
              style: TextStyle(
                fontSize: 10,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: _progress,
            minHeight: 7,
            backgroundColor: color.withValues(alpha: 0.12),
            color: color,
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;

  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            maxLines: 2,
            style: TextStyle(
              fontSize: 9,
              height: 1.2,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final double progress;

  const _StatusBadge({required this.progress});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = progress <= 0
        ? 'Mulai'
        : progress < 0.9
            ? 'Sesuai jalur'
            : progress <= 1
                ? 'Hampir target'
                : 'Tetap seimbang';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: scheme.primary,
        ),
      ),
    );
  }
}
