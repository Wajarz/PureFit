import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/core/widgets/confirm_delete.dart';
import 'package:purefit/core/widgets/progress_ring.dart';
import 'package:purefit/features/calorie_tracker/domain/food_history.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/screens/food_history_screen.dart';
import 'package:purefit/features/calorie_tracker/presentation/widgets/dashboard_widget.dart';
import 'package:purefit/features/calorie_tracker/presentation/widgets/edit_food_entry_sheet.dart';
import 'package:purefit/features/calorie_tracker/presentation/widgets/food_entry_widgets.dart';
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

  static Future<void> editEntry(BuildContext context, TrackingNotifier notifier, FoodEntry entry) async {
    final messenger = ScaffoldMessenger.of(context);
    if (entry.isPending) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Tunggu sampai tersimpan, lalu ubah.')));
      return;
    }
    final updated = await showEditFoodEntrySheet(context, entry);
    if (updated == null) return;
    notifier.updateFoodLog(updated);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Perubahan disimpan.')));
  }

  static void openHistory(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const FoodHistoryScreen()),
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
            tooltip: 'Riwayat makanan',
            onPressed: () => openHistory(context),
            icon: const Icon(Icons.history_rounded),
          ),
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
            TileTheme.hero(context, _IntakeSummaryCard(state: state)),
            const SizedBox(height: 10),
            dayMacroTiles(state),
            const SizedBox(height: 10),
            WaterCard(waterMl: state.waterMl, onAdd: notifier.addWater),
            const SizedBox(height: 20),
            SectionHeader(
              title: 'Catatan hari ini',
              actionLabel: 'Riwayat',
              onAction: () => openHistory(context),
            ),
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
                  onTap: (entry) => _openEntry(context, ref, entry),
                  confirmDelete: (entry) => _confirm(context, entry),
                  onDeleted: (entry) => _deleteWithUndo(context, ref, entry),
                ),
              ),
          ],
        ),
      ),
      // Tombol aksi baris ada di kanan.
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'food-log-fab',
        onPressed: () => openAddFood(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah Makanan'),
      ),
    );
  }
}

Future<bool> _confirm(BuildContext context, FoodEntry entry) =>
    confirmDelete(context, title: deleteTitleFor(entry, today: DateTime.now()));

/// Hapus setelah dikonfirmasi; bisa dibatalkan selama SnackBar tampil.
Future<void> _deleteWithUndo(BuildContext context, WidgetRef ref, FoodEntry entry) {
  final notifier = ref.read(trackingProvider.notifier);
  return deleteWithUndo<FoodEntry>(
    context,
    hide: () => notifier.hideFoodLog(entry.id),
    restore: notifier.restoreFoodLog,
    commit: notifier.commitDelete,
    message: '${entry.name} dihapus',
  );
}

void _openEntry(BuildContext context, WidgetRef ref, FoodEntry entry) {
  final notifier = ref.read(trackingProvider.notifier);
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => FoodEntrySheet(
      entry: entry,
      dayLabel: formatDayLabel(entry.time, today: DateTime.now()),
      onEdit: (current) => FoodLogScreen.editEntry(context, notifier, current),
      onServings: (n) => notifier.setServings(entry.id, n),
      onSplit: () => notifier.splitFoodLog(entry.id),
      onDelete: () async {
        if (await _confirm(context, entry) && context.mounted) {
          await _deleteWithUndo(context, ref, entry);
        }
      },
    ),
  );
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
                          color: scheme.onSurface,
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
          ],
        ),
      ),
    );
  }
}

class _MealSection extends StatefulWidget {
  final MealType meal;
  final List<FoodEntry> entries;
  final int calories;
  final VoidCallback onAdd;
  final ValueChanged<FoodEntry> onTap;
  final Future<bool> Function(FoodEntry entry) confirmDelete;
  final ValueChanged<FoodEntry> onDeleted;

  const _MealSection({
    required this.meal,
    required this.entries,
    required this.calories,
    required this.onAdd,
    required this.onTap,
    required this.confirmDelete,
    required this.onDeleted,
  });

  @override
  State<_MealSection> createState() => _MealSectionState();
}

class _MealSectionState extends State<_MealSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final meal = widget.meal;
    final entries = widget.entries;
    final visible = visibleEntries(entries);
    final shown = _expanded ? entries : visible.shown;
    final portions = entries.fold(0, (total, e) => total + e.servings);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: widget.onAdd,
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
                              : '$portions item · ${formatThousands(widget.calories)} kkal',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    onPressed: widget.onAdd,
                    tooltip: 'Tambah ${meal.label}',
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
            ),
          ),
          for (final entry in shown)
            Dismissible(
              key: ValueKey(entry.id),
              direction: DismissDirection.endToStart,
              confirmDismiss: (_) => widget.confirmDelete(entry),
              onDismissed: (_) => widget.onDeleted(entry),
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                color: scheme.error.withValues(alpha: 0.12),
                child: Icon(Icons.delete_outline_rounded, color: scheme.error),
              ),
              child: FoodEntryRow(
                entry: entry,
                onTap: () => widget.onTap(entry),
                padding: const EdgeInsets.fromLTRB(68, 6, 16, 6),
              ),
            ),
          if (visible.hidden > 0)
            Padding(
              padding: const EdgeInsets.only(left: 56),
              child: MoreEntriesButton(
                hidden: visible.hidden,
                expanded: _expanded,
                onTap: () => setState(() => _expanded = !_expanded),
              ),
            ),
          if (entries.isNotEmpty) const SizedBox(height: 6),
        ],
      ),
    );
  }
}
