import 'package:flutter/material.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/core/widgets/progress_ring.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';

/// Ringkasan di Beranda: cincin makro, lalu sisa kalori dengan angka besar.
class DashboardWidget extends StatelessWidget {
  final TrackingState state;
  final VoidCallback? onTap;

  const DashboardWidget({super.key, required this.state, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.palette;
    final over = state.calorieBalance < 0;
    final macros = state.macrosConsumed;
    final targets = state.macroTargets;
    double ratio(String key) {
      final target = targets[key] ?? 0;
      return target <= 0 ? 0 : (macros[key] ?? 0) / target;
    }

    Widget legend(String label, String key, Color color) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            children: [
              Text(label, style: TextStyle(color: color)),
              Text.rich(
                TextSpan(
                  text: '${macros[key] ?? 0}',
                  style: const TextStyle(fontWeight: FontWeight.w500),
                  children: [
                    TextSpan(text: ' / ${targets[key] ?? 0} g', style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('Ringkasan Hari Ini', style: theme.textTheme.titleSmall)),
                      const SizedBox(width: 8),
                      Text(_statusLabel(state.rawCalorieProgress), style: theme.textTheme.bodySmall),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      ExcludeSemantics(
                        child: MacroRings(
                          protein: ratio('protein'),
                          carbs: ratio('carbs'),
                          fat: ratio('fat'),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            legend('Protein', 'protein', palette.protein),
                            legend('Karbo', 'carbs', palette.carbs),
                            legend('Lemak', 'fat', palette.fat),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 8,
          children: [
            Text(
              formatThousands(over ? -state.calorieBalance : state.remainingCalories),
              style: theme.textTheme.displayMedium,
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                over ? 'kkal lebih' : 'kkal tersisa',
                style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
        Text(
          'Target ${formatThousands(state.targetCalories)} · Dimakan ${formatThousands(state.consumedCalories)}'
          ' · Olahraga +${formatThousands(state.burnedCalories)}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Text(_tipForProgress(state.rawCalorieProgress), style: theme.textTheme.bodyMedium),
      ],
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

/// Kalori per waktu makan; ketuk untuk mencatat.
class MealListCard extends StatelessWidget {
  final TrackingState state;
  final ValueChanged<String> onAdd;

  const MealListCard({super.key, required this.state, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final meal in MealType.all) ...[
            if (meal != MealType.all.first) const Divider(indent: 16, endIndent: 16),
            InkWell(
              onTap: () => onAdd(meal.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Icon(meal.icon, size: 20, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 12),
                    Expanded(child: Text(meal.label, style: theme.textTheme.bodyLarge)),
                    if (state.caloriesForMeal(meal.key) > 0)
                      Text(
                        '${formatThousands(state.caloriesForMeal(meal.key))} kkal',
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      )
                    else
                      Text('Tambah', style: theme.textTheme.labelLarge?.copyWith(color: scheme.primary)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
