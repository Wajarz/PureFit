import 'package:flutter/material.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/core/widgets/food_photo.dart';
import 'package:purefit/core/widgets/progress_ring.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';

/// Ringkasan di Beranda: blok limau dengan busur sisa kalori, lalu tiga ubin makro.
class DashboardWidget extends StatelessWidget {
  final TrackingState state;
  final VoidCallback? onTap;

  const DashboardWidget({super.key, required this.state, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = context.palette;
    final ink = scheme.onPrimaryContainer;
    final over = state.calorieBalance < 0;

    Widget stat(String label, String value) => Expanded(
          child: Column(
            children: [
              Text(value, style: theme.textTheme.titleMedium?.copyWith(color: ink)),
              Text(label, textAlign: TextAlign.center, style: theme.textTheme.bodySmall?.copyWith(color: ink)),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: scheme.primaryContainer,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('Ringkasan Hari Ini', style: theme.textTheme.titleSmall?.copyWith(color: ink)),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _statusLabel(state.rawCalorieProgress),
                        style: theme.textTheme.bodySmall?.copyWith(color: ink),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  HalfGauge(
                    progress: state.calorieProgress,
                    color: scheme.primary,
                    trackColor: scheme.surface.withValues(alpha: 0.65),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          formatThousands(over ? -state.calorieBalance : state.remainingCalories),
                          style: theme.textTheme.displayMedium?.copyWith(color: ink, height: 1.1),
                        ),
                        Text(
                          over ? 'kkal lebih' : 'kkal tersisa',
                          style: theme.textTheme.bodyMedium?.copyWith(color: ink),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      stat('Dimakan', formatThousands(state.consumedCalories)),
                      stat('Target', formatThousands(state.targetCalories)),
                      stat('Olahraga', '+${formatThousands(state.burnedCalories)}'),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _MacroTile(state: state, label: 'Karbo', macro: 'carbs', tile: palette.carbsTile, color: palette.carbs),
              const SizedBox(width: 12),
              _MacroTile(state: state, label: 'Protein', macro: 'protein', tile: palette.proteinTile, color: palette.protein),
              const SizedBox(width: 12),
              _MacroTile(state: state, label: 'Lemak', macro: 'fat', tile: palette.fatTile, color: palette.fat),
            ],
          ),
        ),
        const SizedBox(height: 12),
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

class _MacroTile extends StatelessWidget {
  final TrackingState state;
  final String label;
  final String macro;
  final Color tile;
  final Color color;

  const _MacroTile({
    required this.state,
    required this.label,
    required this.macro,
    required this.tile,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = state.macrosConsumed[macro] ?? 0;
    final target = state.macroTargets[macro] ?? 0;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: tile, borderRadius: BorderRadius.circular(20)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: theme.textTheme.bodyMedium)),
            const SizedBox(height: 10),
            Text.rich(
              TextSpan(
                text: '$value',
                style: theme.textTheme.titleLarge,
                children: [TextSpan(text: ' / $target g', style: theme.textTheme.bodySmall)],
              ),
            ),
            const SizedBox(height: 10),
            SoftProgressBar(
              value: target <= 0 ? 0 : value / target,
              color: color,
              height: 6,
            ),
          ],
        ),
      ),
    );
  }
}

/// Waktu makan hari ini: isi catatan, kalori, dan tombol tambah.
class MealListCard extends StatelessWidget {
  final TrackingState state;
  final ValueChanged<String> onAdd;

  const MealListCard({super.key, required this.state, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      children: [
        for (final meal in MealType.all)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onAdd(meal.key),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      if (_photo(meal.key) case final photo?)
                        FoodPhoto.square(asset: photo, size: 48, radius: 24)
                      else
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: scheme.surfaceContainer,
                          child: Icon(meal.icon, size: 22, color: scheme.onSurface),
                        ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(meal.label, style: theme.textTheme.titleMedium),
                            Text(
                              _subtitle(meal.key),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ExcludeSemantics(
                        child: CircleAvatar(
                          radius: 20,
                          backgroundColor: scheme.primaryContainer,
                          child: Icon(Icons.add_rounded, color: scheme.onPrimaryContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Foto catatan pertama yang punya foto.
  String? _photo(String meal) =>
      state.entriesForMeal(meal).map((e) => foodPhoto(e.name)).nonNulls.firstOrNull;

  String _subtitle(String meal) {
    final entries = state.entriesForMeal(meal);
    if (entries.isEmpty) return 'Belum ada catatan';
    return '${formatThousands(state.caloriesForMeal(meal))} kkal · ${entries.map((e) => e.name).join(', ')}';
  }
}
