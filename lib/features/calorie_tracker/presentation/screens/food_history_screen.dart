import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/core/widgets/confirm_delete.dart';
import 'package:purefit/features/calorie_tracker/domain/food_history.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/calorie_tracker/presentation/food_history_provider.dart';
import 'package:purefit/features/calorie_tracker/presentation/widgets/food_added_snackbar.dart';
import 'package:purefit/features/calorie_tracker/presentation/widgets/food_entry_widgets.dart';
import 'package:purefit/features/food_database/presentation/add_food_screen.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';

/// Riwayat makanan: pemilih tanggal di atas, detail satu hari, lalu tabel
/// ringkas hari-hari sebelumnya.
class FoodHistoryScreen extends ConsumerStatefulWidget {
  /// Jam sekarang; bisa diganti di test.
  final DateTime Function() now;

  const FoodHistoryScreen({super.key, this.now = DateTime.now});

  @override
  ConsumerState<FoodHistoryScreen> createState() => _FoodHistoryScreenState();
}

class _FoodHistoryScreenState extends ConsumerState<FoodHistoryScreen> {
  static const _tablePage = 7;

  final _searchController = TextEditingController();
  Timer? _debounce;
  late DateTime _selected = dayOf(widget.now());
  int _tableDays = _tablePage;
  bool _summaryOpen = true;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  DateTime get _today => dayOf(widget.now());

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

  void _select(DateTime day) {
    final target = dayOf(day);
    if (target.isAfter(_today)) return;
    setState(() => _selected = target);
    ref.read(foodHistoryProvider.notifier).loadDay(target);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selected,
      firstDate: addDays(_today, -365),
      lastDate: _today,
      helpText: 'Lihat tanggal',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (picked != null && mounted) _select(picked);
  }

  void _showMoreDays() {
    setState(() => _tableDays += _tablePage);
    final history = ref.read(foodHistoryProvider);
    final oldest = addDays(_today, -_tableDays);
    final loadedFrom = history.loadedFrom;
    if (loadedFrom != null && oldest.isBefore(loadedFrom)) {
      ref.read(foodHistoryProvider.notifier).loadMore();
    }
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
    final picked = await showDatePicker(
      context: context,
      initialDate: addDays(_today, -1),
      firstDate: addDays(_today, -365),
      lastDate: _today,
      helpText: 'Tambah makanan ke tanggal',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (picked != null && mounted) _openAdd(picked);
  }

  Future<void> _delete(FoodEntry entry) async {
    final ok = await confirmDelete(context, title: deleteTitleFor(entry, today: widget.now()));
    if (!ok || !mounted) return;
    final notifier = ref.read(foodHistoryProvider.notifier);
    await deleteWithUndo<FoodEntry>(
      context,
      hide: () => notifier.hide(entry),
      restore: notifier.restore,
      commit: notifier.commitDelete,
      message: '${entry.name} dihapus',
    );
  }

  void _openEntry(FoodEntry entry, {required bool canEdit}) {
    final now = widget.now();
    final notifier = ref.read(foodHistoryProvider.notifier);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => FoodEntrySheet(
        entry: entry,
        dayLabel: formatDayLabel(entry.time, today: now),
        onServings: canEdit ? (n) => notifier.setServings(entry, n) : null,
        onSplit: canEdit ? () => notifier.split(entry) : null,
        relogMealType: MealType.suggestedFor(now),
        onRelog: (mealType) {
          final result = notifier.relogToday(entry, mealType: mealType);
          final tracking = ref.read(trackingProvider.notifier);
          showFoodAddedSnackBar(
            context,
            result: result,
            addedMessage: '${entry.name} dicatat lagi di ${MealType.byKey(mealType).label} hari ini.',
            onUndoMerge: () => tracking.undoMerge(result),
          );
        },
        onDelete: canEdit ? () => _delete(entry) : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(foodHistoryProvider);
    final tracking = ref.watch(trackingProvider);
    final notifier = ref.read(foodHistoryProvider.notifier);
    final now = widget.now();
    final todayEntries = tracking.foodLogs.where((e) => isSameDay(e.time, now)).toList();
    final all = [...todayEntries, ...history.past];
    final target = tracking.targetCalories;

    final searchDays = history.inSearch
        ? groupByDay([
            ...todayEntries.where((e) => matchesQuery(e, history.query)),
            ...history.searchResults,
          ])
        : const <DayHistory>[];
    final matchCount = searchDays.fold(0, (total, d) => total + d.entries.length);

    final days = {for (final d in groupByDay(all)) d.day: d};
    final selectedHistory = days[_selected] ?? DayHistory(day: _selected, entries: const []);
    bool canEdit(DateTime day) => history.canEditPast || isSameDay(day, now);
    final rows = daySummaryRows(all, from: addDays(_today, -1), days: _tableDays, targetCalories: target);
    final stripRows = {
      for (final r in daySummaryRows(all, from: addDays(startOfWeekDay(_selected), 6), days: 7, targetCalories: target))
        r.day: r,
    };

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
            if (history.inSearch) ...[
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
              for (final day in searchDays)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _DayDetail(
                    history: day,
                    today: now,
                    targetCalories: null,
                    limitPerMeal: false,
                    onAdd: null,
                    onTapEntry: (entry) => _openEntry(entry, canEdit: canEdit(entry.time)),
                  ),
                ),
            ] else ...[
              _CollapsibleSummary(
                open: _summaryOpen,
                onToggle: () => setState(() => _summaryOpen = !_summaryOpen),
                summary: summarize(all, today: now),
                targetCalories: target,
                today: now,
              ),
              const SizedBox(height: 12),
              _WeekStrip(
                selected: _selected,
                today: _today,
                rows: stripRows,
                onSelect: _select,
                onPickDate: _pickDate,
              ),
              const SizedBox(height: 12),
              if (history.isLoading && selectedHistory.entries.isEmpty && !isSameDay(_selected, now))
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                _DayDetail(
                  history: selectedHistory,
                  today: now,
                  targetCalories: target,
                  limitPerMeal: true,
                  onAdd: canEdit(_selected) ? () => _openAdd(_selected) : null,
                  onTapEntry: (entry) => _openEntry(entry, canEdit: canEdit(entry.time)),
                ),
              if (history.canEditPast) ...[
                const SizedBox(height: 20),
                const SectionHeader(title: 'Hari-hari sebelumnya'),
                _SummaryTable(
                  rows: rows,
                  today: now,
                  selected: _selected,
                  onSelect: _select,
                ),
                if (history.isLoadingMore)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_tableDays < 365)
                  Center(
                    child: TextButton.icon(
                      onPressed: _showMoreDays,
                      icon: const Icon(Icons.expand_more_rounded),
                      label: const Text('Lihat 7 hari sebelumnya'),
                    ),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Senin pada minggu [day].
DateTime startOfWeekDay(DateTime day) => addDays(dayOf(day), -(day.weekday - 1));

Color statusColor(BuildContext context, DayStatus status) {
  final scheme = Theme.of(context).colorScheme;
  return switch (status) {
    DayStatus.onTarget => const Color(0xFF2E9E5B),
    DayStatus.over => const Color(0xFFE0A100),
    DayStatus.under => context.palette.water,
    DayStatus.empty => scheme.outlineVariant,
  };
}

/// Strip Senin–Minggu dengan titik warna per hari; geser untuk pindah minggu.
class _WeekStrip extends StatelessWidget {
  final DateTime selected;
  final DateTime today;
  final Map<DateTime, DaySummaryRow> rows;
  final ValueChanged<DateTime> onSelect;
  final VoidCallback onPickDate;

  const _WeekStrip({
    required this.selected,
    required this.today,
    required this.rows,
    required this.onSelect,
    required this.onPickDate,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final monday = startOfWeekDay(selected);
    final canNext = addDays(monday, 7).compareTo(today) <= 0;

    void shift(int weeks) {
      var target = addDays(selected, 7 * weeks);
      if (target.isAfter(today)) target = today;
      onSelect(target);
    }

    return Card(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragEnd: (details) {
          final v = details.primaryVelocity ?? 0;
          if (v > 200) shift(-1);
          if (v < -200 && canNext) shift(1);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Minggu sebelumnya',
                    onPressed: () => shift(-1),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Text(
                      formatDayLabel(selected, today: today),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Pilih tanggal',
                    onPressed: onPickDate,
                    icon: const Icon(Icons.calendar_month_outlined),
                  ),
                  IconButton(
                    tooltip: 'Minggu berikutnya',
                    onPressed: canNext ? () => shift(1) : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: () {
                        final day = addDays(monday, i);
                        final future = day.isAfter(today);
                        final isSelected = isSameDay(day, selected);
                        final row = rows[day];
                        return Semantics(
                          button: true,
                          selected: isSelected,
                          label: '${formatDate(day, today: today)}, ${row?.statusLabel ?? ''}',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: future ? null : () => onSelect(day),
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              decoration: BoxDecoration(
                                color: isSelected ? scheme.primaryContainer : null,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    weekdayShort(day),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: future ? scheme.outline : null,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${day.day}',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      color: future
                                          ? scheme.outline
                                          : (isSelected ? scheme.onPrimaryContainer : null),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: future || row == null
                                          ? Colors.transparent
                                          : statusColor(context, row.status),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }(),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartu ringkasan 7 hari yang bisa dilipat.
class _CollapsibleSummary extends StatelessWidget {
  final bool open;
  final VoidCallback onToggle;
  final HistorySummary summary;
  final int targetCalories;
  final DateTime today;

  const _CollapsibleSummary({
    required this.open,
    required this.onToggle,
    required this.summary,
    required this.targetCalories,
    required this.today,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final average = summary.averageCalories;
    if (open) {
      return _WeekSummaryCard(
        summary: summary,
        targetCalories: targetCalories,
        today: today,
        onCollapse: onToggle,
      );
    }
    return Card(
      child: ListTile(
        onTap: onToggle,
        title: Text('Kalori 7 hari terakhir', style: theme.textTheme.titleSmall),
        subtitle: Text(
          average == null
              ? 'Belum ada catatan'
              : 'Rata-rata ${formatThousands(average)} kkal · ${summary.loggedDays} dari 7 hari tercatat',
          style: theme.textTheme.bodySmall,
        ),
        trailing: const Icon(Icons.expand_more_rounded),
      ),
    );
  }
}

/// Detail satu hari: ringkasan kalori dan makro, lalu per waktu makan
/// (maksimal 3 catatan, sisanya di balik "+N lainnya").
class _DayDetail extends StatefulWidget {
  final DayHistory history;
  final DateTime today;

  /// Null saat mencari (total hanya dari makanan yang cocok).
  final int? targetCalories;
  final bool limitPerMeal;
  final VoidCallback? onAdd;
  final ValueChanged<FoodEntry> onTapEntry;

  const _DayDetail({
    required this.history,
    required this.today,
    required this.targetCalories,
    required this.limitPerMeal,
    required this.onAdd,
    required this.onTapEntry,
  });

  @override
  State<_DayDetail> createState() => _DayDetailState();
}

class _DayDetailState extends State<_DayDetail> {
  final _expanded = <String>{};

  @override
  void didUpdateWidget(covariant _DayDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!isSameDay(oldWidget.history.day, widget.history.day)) _expanded.clear();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final history = widget.history;
    final target = widget.targetCalories;
    final label = formatDayLabel(history.day, today: widget.today);
    final status = target == null ? null : dayStatus(history.calories, history.entries.length, target);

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
                if (widget.onAdd != null)
                  IconButton.filledTonal(
                    onPressed: widget.onAdd,
                    tooltip: 'Tambah makanan ke $label',
                    icon: const Icon(Icons.add_rounded),
                  ),
              ],
            ),
          ),
          if (target != null && history.entries.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: SoftProgressBar(
                value: target <= 0 ? 0 : history.calories / target,
                color: statusColor(context, status!),
                height: 6,
              ),
            ),
          if (history.entries.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: Text(
                'Belum ada catatan di hari ini.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          for (final meal in MealType.all)
            if (history.entriesForMeal(meal.key).isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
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
              ...() {
                final all = history.entriesForMeal(meal.key);
                final visible = visibleEntries(all);
                final open = !widget.limitPerMeal || _expanded.contains(meal.key);
                return [
                  for (final entry in open ? all : visible.shown)
                    FoodEntryRow(
                      entry: entry,
                      onTap: () => widget.onTapEntry(entry),
                      padding: const EdgeInsets.fromLTRB(38, 6, 16, 6),
                    ),
                  if (widget.limitPerMeal && visible.hidden > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 26),
                      child: MoreEntriesButton(
                        hidden: visible.hidden,
                        expanded: open,
                        onTap: () => setState(() {
                          if (!_expanded.remove(meal.key)) _expanded.add(meal.key);
                        }),
                      ),
                    ),
                ];
              }(),
            ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// Tabel ringkas: satu baris per hari (Tanggal, Kalori, Catatan, Status).
class _SummaryTable extends StatelessWidget {
  final List<DaySummaryRow> rows;
  final DateTime today;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;

  const _SummaryTable({
    required this.rows,
    required this.today,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final header = theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                Expanded(flex: 4, child: Text('Tanggal', style: header)),
                Expanded(flex: 3, child: Text('Kalori', style: header, textAlign: TextAlign.end)),
                Expanded(flex: 2, child: Text('Catatan', style: header, textAlign: TextAlign.end)),
                Expanded(flex: 5, child: Text('Status', style: header, textAlign: TextAlign.end)),
              ],
            ),
          ),
          for (final row in rows)
            InkWell(
              onTap: () => onSelect(row.day),
              child: Container(
                color: isSameDay(row.day, selected) ? scheme.primaryContainer.withValues(alpha: 0.5) : null,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Text(
                        shortDayLabel(row.day, today: today),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        row.entryCount == 0 ? '–' : formatThousands(row.calories),
                        textAlign: TextAlign.end,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        '${row.entryCount}',
                        textAlign: TextAlign.end,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    Expanded(
                      flex: 5,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: statusColor(context, row.status),
                            ),
                          ),
                          Flexible(
                            child: Text(
                              row.statusLabel,
                              textAlign: TextAlign.end,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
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
  final VoidCallback? onCollapse;

  const _WeekSummaryCard({
    required this.summary,
    required this.targetCalories,
    required this.today,
    this.onCollapse,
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
            Row(
              children: [
                Expanded(child: Text('Kalori 7 hari terakhir', style: theme.textTheme.titleSmall)),
                if (onCollapse != null)
                  IconButton(
                    tooltip: 'Lipat ringkasan',
                    visualDensity: VisualDensity.compact,
                    onPressed: onCollapse,
                    icon: const Icon(Icons.expand_less_rounded),
                  ),
              ],
            ),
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
