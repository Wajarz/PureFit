import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/core/widgets/progress_ring.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/widgets/water_card.dart';
import 'package:purefit/features/food_database/presentation/add_food_screen.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';
import 'package:purefit/features/food_scanner/presentation/food_scan_screen.dart';

class FoodLogScreen extends ConsumerWidget {
  const FoodLogScreen({super.key});

  static void openAddFood(BuildContext context, {String? mealType}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AddFoodScreen(
          mealType: mealType ?? MealType.suggestedFor(DateTime.now()),
        ),
      ),
    );
  }

  static void openScan(BuildContext context, {String? mealType}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FoodScanScreen(mealType: mealType ?? MealType.suggestedFor(DateTime.now())),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(trackingProvider);
    final notifier = ref.read(trackingProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Catat Makanan'),
        actions: [
          IconButton(
            tooltip: 'Pindai makanan',
            onPressed: () => openScan(context),
            icon: const Icon(Icons.document_scanner_outlined),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: notifier.loadToday,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
          children: [
            if (state.syncError != null)
              _SyncBanner(message: state.syncError!, onClose: notifier.dismissSyncError),
            _IntakeSummaryCard(state: state),
            const SizedBox(height: 12),
            WaterCard(waterMl: state.waterMl, onAdd: notifier.addWater),
            const SizedBox(height: 20),
            const SectionHeader(title: 'Catatan hari ini'),
            if (state.isLoading && state.foodLogs.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            for (final meal in MealType.all)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _MealSection(
                  meal: meal,
                  entries: state.entriesForMeal(meal.key),
                  calories: state.caloriesForMeal(meal.key),
                  onAdd: () => openAddFood(context, mealType: meal.key),
                  onDelete: (entry) {
                    notifier.removeFoodLog(entry.id);
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(content: Text('${entry.name} dihapus.')),
                      );
                  },
                ),
              ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'food-log-fab',
        onPressed: () => openAddFood(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah Makanan'),
      ),
    );
  }
}

class _SyncBanner extends StatelessWidget {
  final String message;
  final VoidCallback onClose;

  const _SyncBanner({required this.message, required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(
        color: context.palette.burn.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 20, color: context.palette.burn),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 12.5))),
          IconButton(
            onPressed: onClose,
            tooltip: 'Tutup',
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}

class _IntakeSummaryCard extends StatelessWidget {
  final TrackingState state;

  const _IntakeSummaryCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final macros = state.macrosConsumed;
    final targets = state.macroTargets;
    final over = state.calorieBalance < 0;

    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Row(
              children: [
                ProgressRing(
                  progress: state.calorieProgress,
                  size: 104,
                  strokeWidth: 11,
                  color: scheme.primary,
                  trackColor: scheme.surface.withValues(alpha: 0.65),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        formatThousands(state.consumedCalories),
                        style: theme.textTheme.titleLarge,
                      ),
                      Text('kkal', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        over
                            ? 'Lebih ${formatThousands(-state.calorieBalance)} kkal'
                            : 'Sisa ${formatThousands(state.remainingCalories)} kkal',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: over ? context.palette.burn : scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Target ${formatThousands(state.targetCalories)} kkal'
                        '${state.burnedCalories > 0 ? ' + olahraga ${formatThousands(state.burnedCalories)}' : ''}',
                        style: theme.textTheme.bodySmall,
                      ),
                      if (over) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Tidak apa-apa sesekali. Besok mulai lagi dengan seimbang.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                _MacroColumn(
                  label: 'Protein',
                  value: macros['protein'] ?? 0,
                  target: targets['protein'] ?? 0,
                  color: context.palette.protein,
                ),
                const SizedBox(width: 12),
                _MacroColumn(
                  label: 'Karbo',
                  value: macros['carbs'] ?? 0,
                  target: targets['carbs'] ?? 0,
                  color: context.palette.carbs,
                ),
                const SizedBox(width: 12),
                _MacroColumn(
                  label: 'Lemak',
                  value: macros['fat'] ?? 0,
                  target: targets['fat'] ?? 0,
                  color: context.palette.fat,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MacroColumn extends StatelessWidget {
  final String label;
  final int value;
  final int target;
  final Color color;

  const _MacroColumn({
    required this.label,
    required this.value,
    required this.target,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w500)),
          const SizedBox(height: 6),
          SoftProgressBar(value: target <= 0 ? 0 : value / target, color: color, height: 7),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              text: '$value',
              style: const TextStyle(fontWeight: FontWeight.w500),
              children: [
                TextSpan(
                  text: ' / $target g',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MealSection extends StatelessWidget {
  final MealType meal;
  final List<FoodEntry> entries;
  final int calories;
  final VoidCallback onAdd;
  final ValueChanged<FoodEntry> onDelete;

  const _MealSection({
    required this.meal,
    required this.entries,
    required this.calories,
    required this.onAdd,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: onAdd,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Row(
                children: [
                  IconBadge(icon: meal.icon, color: scheme.primary, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(meal.label, style: theme.textTheme.titleSmall),
                        Text(
                          entries.isEmpty
                              ? 'Belum ada catatan'
                              : '${entries.length} item · ${formatThousands(calories)} kkal',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    onPressed: onAdd,
                    tooltip: 'Tambah ${meal.label}',
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
            ),
          ),
          for (final entry in entries)
            Dismissible(
              key: ValueKey(entry.id),
              direction: DismissDirection.endToStart,
              onDismissed: (_) => onDelete(entry),
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                color: scheme.error.withValues(alpha: 0.12),
                child: Icon(Icons.delete_outline_rounded, color: scheme.error),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                child: Row(
                  children: [
                    const SizedBox(width: 52),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (entry.source == 'ai_photo')
                                Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: Icon(Icons.photo_camera_outlined,
                                      size: 14, color: scheme.primary),
                                ),
                              Flexible(
                                child: Text(
                                  entry.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13.5),
                                ),
                              ),
                              if (entry.isPending)
                                Padding(
                                  padding: const EdgeInsets.only(left: 6),
                                  child: Icon(Icons.cloud_upload_outlined,
                                      size: 14, color: scheme.onSurfaceVariant),
                                ),
                            ],
                          ),
                          Text(
                            [
                              '${entry.calories} kkal',
                              if (entry.amount != null)
                                '${entry.amount!.toStringAsFixed(0)} ${entry.unit ?? 'g'}',
                              'P${entry.protein} K${entry.carbs} L${entry.fat}',
                            ].join(' · '),
                            style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => onDelete(entry),
                      tooltip: 'Hapus',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
