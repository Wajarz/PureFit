import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/calorie_tracker/domain/food_history.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/food_history_provider.dart';
import 'package:purefit/features/food_database/presentation/add_food_screen.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';

/// Riwayat makanan yang pernah dicatat, dikelompokkan per hari.
class FoodHistoryScreen extends ConsumerStatefulWidget {
  /// Jam sekarang; bisa diganti di test.
  final DateTime Function() now;

  const FoodHistoryScreen({super.key, this.now = DateTime.now});

  @override
  ConsumerState<FoodHistoryScreen> createState() => _FoodHistoryScreenState();
}

class _FoodHistoryScreenState extends ConsumerState<FoodHistoryScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    final position = _scrollController.position;
    if (position.extentAfter < 600 && !ref.read(foodHistoryProvider).inSearch) {
      ref.read(foodHistoryProvider.notifier).loadMore();
    }
  }

  void _onSearchChanged(String value) {
    setState(() {}); // tombol hapus di kolom cari
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) ref.read(foodHistoryProvider.notifier).search(value);
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    ref.read(foodHistoryProvider.notifier).clearSearch();
    setState(() {});
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2)));
  }

  void _openAdd(DateTime day) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AddFoodScreen(
          mealType: MealType.suggestedFor(widget.now()),
          date: day,
        ),
      ),
    );
  }

  Future<void> _pickDateAndAdd() async {
    final today = dayOf(widget.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: addDays(today, -1),
      firstDate: addDays(today, -365),
      lastDate: today,
      helpText: 'Tambah makanan ke tanggal',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (picked != null && mounted) _openAdd(picked);
  }

  Future<void> _openEntry(FoodEntry entry, {required bool canDelete}) async {
    final now = widget.now();
    final action = await showModalBottomSheet<_EntryAction>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _EntrySheet(
        entry: entry,
        dayLabel: formatDayLabel(entry.time, today: now),
        initialMealType: MealType.suggestedFor(now),
        canDelete: canDelete,
      ),
    );
    if (action == null || !mounted) return;
    final notifier = ref.read(foodHistoryProvider.notifier);
    switch (action) {
      case _Relog(:final mealType):
        notifier.relogToday(entry, mealType: mealType);
        _showSnack('${entry.name} dicatat lagi di ${MealType.byKey(mealType).label} hari ini.');
      case _Delete():
        final ok = await notifier.delete(entry);
        if (ok && mounted) _showSnack('${entry.name} dihapus dari riwayat.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(foodHistoryProvider);
    final tracking = ref.watch(trackingProvider);
    final notifier = ref.read(foodHistoryProvider.notifier);
    final now = widget.now();
    final todayEntries = tracking.foodLogs.where((e) => isSameDay(e.time, now)).toList();

    final entries = history.inSearch
        ? [...todayEntries.where((e) => matchesQuery(e, history.query)), ...history.searchResults]
        : [...todayEntries, ...history.past];
    final days = groupByDay(entries);
    final matchCount = days.fold(0, (total, d) => total + d.entries.length);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Makanan'),
        actions: [
          if (history.canEditPast)
            IconButton(
              tooltip: 'Tambah ke tanggal lain',
              onPressed: _pickDateAndAdd,
              icon: const Icon(Icons.edit_calendar_outlined),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            notifier.load(),
            ref.read(trackingProvider.notifier).loadToday(),
            if (history.inSearch) notifier.search(history.query),
          ]);
        },
        child: ListView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Cari makanan, misalnya nasi goreng',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Hapus pencarian',
                        onPressed: _clearSearch,
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            if (history.error != null)
              _Banner(
                icon: Icons.cloud_off_rounded,
                message: history.error!,
                onClose: notifier.dismissError,
              ),
            if (!history.canEditPast)
              const _Banner(
                icon: Icons.info_outline_rounded,
                message: 'Mode Demo hanya menyimpan catatan hari ini. '
                    'Masuk dengan akun supaya riwayatmu tersimpan.',
              ),
            if (!history.inSearch) ...[
              _WeekSummaryCard(
                summary: summarize([...todayEntries, ...history.past], today: now),
                targetCalories: tracking.targetCalories,
                today: now,
              ),
              const SizedBox(height: 20),
              const SectionHeader(title: 'Per hari'),
            ] else
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  history.isSearching
                      ? 'Mencari...'
                      : matchCount == 0
                          ? 'Tidak ada catatan yang cocok dengan "${history.query}".'
                          : '$matchCount catatan cocok dengan "${history.query}".',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            if ((history.isLoading || history.isSearching) && days.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (days.isEmpty && !history.inSearch)
              EmptyState(
                icon: Icons.history_rounded,
                title: 'Belum ada riwayat makanan',
                message: 'Makanan yang kamu catat akan muncul di sini, dikelompokkan per hari.',
                action: history.canEditPast
                    ? OutlinedButton.icon(
                        onPressed: _pickDateAndAdd,
                        icon: const Icon(Icons.edit_calendar_outlined),
                        label: const Text('Catat untuk tanggal lain'),
                      )
                    : null,
              ),
            for (final day in days)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _DayCard(
                  history: day,
                  today: now,
                  targetCalories: history.inSearch ? null : tracking.targetCalories,
                  onAdd: history.canEditPast || isSameDay(day.day, now)
                      ? () => _openAdd(day.day)
                      : null,
                  onTapEntry: (entry) => _openEntry(
                    entry,
                    canDelete: history.canEditPast || isSameDay(entry.time, now),
                  ),
                ),
              ),
            if (!history.inSearch && days.isNotEmpty) _Footer(state: history, onMore: notifier.loadMore),
          ],
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  final FoodHistoryState state;
  final VoidCallback onMore;

  const _Footer({required this.state, required this.onMore});

  @override
  Widget build(BuildContext context) {
    if (state.isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (state.canEditPast && state.hasMore) {
      return Center(
        child: TextButton.icon(
          onPressed: onMore,
          icon: const Icon(Icons.expand_more_rounded),
          label: const Text('Muat riwayat lebih lama'),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Text(
        state.canEditPast ? 'Itu semua riwayatmu.' : '',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  final IconData icon;
  final String message;
  final VoidCallback? onClose;

  const _Banner({required this.icon, required this.message, this.onClose});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.fromLTRB(14, 10, onClose == null ? 14 : 6, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 12.5))),
          if (onClose != null)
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

/// Grafik batang kalori 7 hari + rata-rata dan makanan tersering.
class _WeekSummaryCard extends StatelessWidget {
  final HistorySummary summary;
  final int targetCalories;
  final DateTime today;

  const _WeekSummaryCard({
    required this.summary,
    required this.targetCalories,
    required this.today,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final average = summary.averageCalories;
    final top = summary.maxCalories > targetCalories ? summary.maxCalories : targetCalories;
    final maxY = top <= 0 ? 100.0 : top * 1.18;
    final semantics = [
      for (final d in summary.days)
        '${formatDayLabel(d.day, today: today)}: '
            '${d.isLogged ? '${formatThousands(d.calories)} kkal' : 'belum dicatat'}',
    ].join(', ');

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Kalori 7 hari terakhir', style: theme.textTheme.titleSmall),
            const SizedBox(height: 2),
            Text(
              'Garis putus-putus: target harian saat ini (${formatThousands(targetCalories)} kkal)',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            Semantics(
              label: 'Grafik kalori 7 hari. $semantics',
              child: SizedBox(
                height: 150,
                child: BarChart(
                  BarChartData(
                    minY: 0,
                    maxY: maxY,
                    alignment: BarChartAlignment.spaceAround,
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(
                      show: true,
                      border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 24,
                          getTitlesWidget: (value, meta) {
                            final index = value.toInt();
                            if (index < 0 || index >= summary.days.length) {
                              return const SizedBox.shrink();
                            }
                            final day = summary.days[index].day;
                            final isToday = isSameDay(day, today);
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                weekdayShort(day),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                                  color: isToday ? scheme.onSurface : scheme.onSurfaceVariant,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    extraLinesData: ExtraLinesData(
                      horizontalLines: [
                        if (targetCalories > 0)
                          HorizontalLine(
                            y: targetCalories.toDouble(),
                            color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                            strokeWidth: 1,
                            dashArray: const [4, 4],
                          ),
                      ],
                    ),
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => scheme.inverseSurface,
                        tooltipBorderRadius: BorderRadius.circular(8),
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          final d = summary.days[group.x];
                          return BarTooltipItem(
                            '${formatDayLabel(d.day, today: today)}\n'
                            '${d.isLogged ? '${formatThousands(d.calories)} kkal' : 'Belum dicatat'}',
                            TextStyle(color: scheme.onInverseSurface, fontSize: 12),
                          );
                        },
                      ),
                    ),
                    barGroups: [
                      for (var i = 0; i < summary.days.length; i++)
                        BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: summary.days[i].calories.toDouble(),
                              width: 18,
                              color: scheme.primary,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _Stat(
                    label: 'Rata-rata',
                    value: average == null ? '-' : '${formatThousands(average)} kkal',
                    note: '${summary.loggedDays} dari 7 hari tercatat',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Stat(
                    label: 'Paling sering',
                    value: summary.topFoods.isEmpty ? '-' : summary.topFoods.first.name,
                    note: summary.topFoods.isEmpty
                        ? 'Belum ada yang berulang'
                        : [
                            '${summary.topFoods.first.count}× dalam 7 hari',
                            for (final f in summary.topFoods.skip(1)) '${f.name} ${f.count}×',
                          ].join(' · '),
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

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final String note;

  const _Stat({required this.label, required this.value, required this.note});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodySmall),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall,
        ),
        Text(
          note,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
        ),
      ],
    );
  }
}

class _DayCard extends StatelessWidget {
  final DayHistory history;
  final DateTime today;

  /// Null saat mencari (total hanya dari makanan yang cocok).
  final int? targetCalories;
  final VoidCallback? onAdd;
  final ValueChanged<FoodEntry> onTapEntry;

  const _DayCard({
    required this.history,
    required this.today,
    required this.targetCalories,
    required this.onAdd,
    required this.onTapEntry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final target = targetCalories;
    final label = formatDayLabel(history.day, today: today);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: theme.textTheme.titleSmall),
                      Text(
                        [
                          target == null
                              ? '${formatThousands(history.calories)} kkal'
                              : '${formatThousands(history.calories)} / ${formatThousands(target)} kkal',
                          'P${history.protein} K${history.carbs} L${history.fat}',
                        ].join(' · '),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (onAdd != null)
                  IconButton.filledTonal(
                    onPressed: onAdd,
                    tooltip: 'Tambah makanan ke $label',
                    icon: const Icon(Icons.add_rounded),
                  ),
              ],
            ),
          ),
          for (final meal in MealType.all)
            if (history.entriesForMeal(meal.key).isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                child: Row(
                  children: [
                    Icon(meal.icon, size: 16, color: scheme.primary),
                    const SizedBox(width: 6),
                    Text(
                      '${meal.label} · ${formatThousands(history.caloriesForMeal(meal.key))} kkal',
                      style: theme.textTheme.labelMedium,
                    ),
                  ],
                ),
              ),
              for (final entry in history.entriesForMeal(meal.key))
                InkWell(
                  onTap: () => onTapEntry(entry),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(38, 6, 16, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13.5),
                              ),
                              Text(
                                [
                                  if (entry.amount != null)
                                    '${entry.amount!.toStringAsFixed(0)} ${entry.unit ?? 'g'}',
                                  'P${entry.protein} K${entry.carbs} L${entry.fat}',
                                ].join(' · '),
                                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text('${entry.calories} kkal', style: theme.textTheme.bodySmall),
                        if (entry.isPending)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Icon(Icons.cloud_upload_outlined,
                                size: 14, color: scheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

sealed class _EntryAction {
  const _EntryAction();
}

class _Relog extends _EntryAction {
  final String mealType;
  const _Relog(this.mealType);
}

class _Delete extends _EntryAction {
  const _Delete();
}

class _EntrySheet extends StatefulWidget {
  final FoodEntry entry;
  final String dayLabel;
  final String initialMealType;
  final bool canDelete;

  const _EntrySheet({
    required this.entry,
    required this.dayLabel,
    required this.initialMealType,
    required this.canDelete,
  });

  @override
  State<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<_EntrySheet> {
  late String _mealType = widget.initialMealType;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final entry = widget.entry;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(entry.name, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              [
                '${widget.dayLabel}, ${MealType.byKey(entry.mealType).label}',
                '${entry.calories} kkal',
                if (entry.amount != null) '${entry.amount!.toStringAsFixed(0)} ${entry.unit ?? 'g'}',
                'P${entry.protein} K${entry.carbs} L${entry.fat}',
              ].join(' · '),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 18),
            Text('Catat lagi hari ini sebagai', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            MealTypeSelector(
              value: _mealType,
              onChanged: (value) => setState(() => _mealType = value),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(_Relog(_mealType)),
              icon: const Icon(Icons.replay_rounded),
              label: const Text('Catat lagi hari ini'),
            ),
            if (widget.canDelete) ...[
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: () => Navigator.of(context).pop(const _Delete()),
                style: TextButton.styleFrom(foregroundColor: scheme.error),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Hapus catatan ini'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
