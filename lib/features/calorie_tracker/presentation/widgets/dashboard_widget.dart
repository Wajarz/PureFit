import 'package:flutter/material.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';

/// Ringkasan di Beranda: sisa kalori besar (menimpa foto). Makro ada di [dayMacroTiles].
class DashboardWidget extends StatelessWidget {
  final TrackingState state;
  final VoidCallback? onTap;

  const DashboardWidget({super.key, required this.state, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final over = state.calorieBalance < 0;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                formatThousands(over ? -state.calorieBalance : state.remainingCalories),
                style: theme.textTheme.displayLarge?.copyWith(
                  color: theme.colorScheme.primary,
                  fontSize: 84,
                  height: 1.1,
                ),
              ),
            ),
            Text(
              '${over ? 'kkal lebih' : 'kkal tersisa'} dari ${formatThousands(state.targetCalories)}',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 6),
            Text('Ringkasan Hari Ini', style: theme.textTheme.titleSmall),
            Text(
              '${statusLabel(state.rawCalorieProgress)}. Dimakan ${formatThousands(state.consumedCalories)}, olahraga +${formatThousands(state.burnedCalories)}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  static String statusLabel(double progress) {
    if (progress <= 0) return 'Mulai';
    if (progress < 0.9) return 'Sesuai jalur';
    if (progress <= 1) return 'Hampir target';
    return 'Tetap seimbang';
  }

  static String tipForProgress(double progress) {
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

/// Ubin makro hari ini dengan target dan progresnya.
MacroTiles dayMacroTiles(TrackingState state) {
  final targets = state.macroTargets;
  return MacroTiles(
    values: state.macrosConsumed.map((k, v) => MapEntry(k, '$v')),
    notes: targets.map((k, v) => MapEntry(k, 'dari $v g')),
    progress: targets.map(
      (k, v) => MapEntry(k, v <= 0 ? 0.0 : (state.macrosConsumed[k] ?? 0) / v),
    ),
  );
}

/// Waktu makan hari ini: baris dengan isi catatan dan kalorinya, ketuk untuk menambah.
class MealListCard extends StatelessWidget {
  final TrackingState state;
  final ValueChanged<String> onAdd;

  const MealListCard({super.key, required this.state, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final meal in MealType.all)
          MealRow(
            leading: IconBadge(
              icon: meal.icon,
              color: Theme.of(context).colorScheme.primary,
              size: 52,
            ),
            label: meal.label,
            title: state.entriesForMeal(meal.key).isEmpty
                ? 'Belum ada catatan'
                : state.entriesForMeal(meal.key).map((e) => e.name).join(', '),
            calories: state.entriesForMeal(meal.key).isEmpty
                ? null
                : state.caloriesForMeal(meal.key),
            onTap: () => onAdd(meal.key),
          ),
      ],
    );
  }
}

/// Baris makan: gambar/ikon, label kecil, nama, dan kalori (atau tanda tambah).
class MealRow extends StatelessWidget {
  final Widget leading;
  final String label;
  final String title;
  final int? calories;
  final VoidCallback onTap;

  const MealRow({
    super.key,
    required this.leading,
    required this.label,
    required this.title,
    required this.calories,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: theme.textTheme.bodySmall),
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (calories == null)
              Icon(Icons.add_rounded, color: scheme.primary)
            else
              Text(
                formatThousands(calories!),
                style: theme.textTheme.titleLarge?.copyWith(color: scheme.primary),
              ),
          ],
        ),
      ),
    );
  }
}
