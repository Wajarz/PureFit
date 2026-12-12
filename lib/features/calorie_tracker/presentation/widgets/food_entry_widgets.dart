import 'package:flutter/material.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/calorie_tracker/domain/food_history.dart';
import 'package:purefit/features/calorie_tracker/domain/food_merge.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';

/// "Nasi putih 150 g ×2 · 390 kkal" dalam satu baris yang bisa diketuk.
class FoodEntryRow extends StatelessWidget {
  final FoodEntry entry;
  final VoidCallback? onTap;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  const FoodEntryRow({
    super.key,
    required this.entry,
    this.onTap,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(16, 6, 8, 6),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final portion = servingText(entry);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: padding,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (entry.source == 'ai_photo')
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(Icons.photo_camera_outlined, size: 14, color: scheme.primary),
                        ),
                      Flexible(
                        child: Text(
                          entry.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13.5),
                        ),
                      ),
                      if (entry.servings > 1)
                        Container(
                          margin: const EdgeInsets.only(left: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '×${entry.servings}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      if (entry.isPending)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Icon(Icons.cloud_upload_outlined, size: 14, color: scheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                  Text(
                    [
                      if (portion.isNotEmpty) portion,
                      'P${entry.protein} K${entry.carbs} L${entry.fat}',
                    ].join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text('${formatThousands(entry.calories)} kkal', style: theme.textTheme.bodySmall),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// Baris "+2 lainnya" di bawah 3 catatan pertama satu waktu makan.
class MoreEntriesButton extends StatelessWidget {
  final int hidden;
  final bool expanded;
  final VoidCallback onTap;

  const MoreEntriesButton({super.key, required this.hidden, required this.expanded, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: onTap,
        icon: Icon(expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 18),
        label: Text(expanded ? 'Sembunyikan' : '+$hidden lainnya'),
      ),
    );
  }
}

/// Lembar detail satu catatan: ubah porsi (− / +), pisahkan, catat lagi, hapus.
class FoodEntrySheet extends StatefulWidget {
  final FoodEntry entry;
  final String dayLabel;

  /// Null = porsi tidak bisa diubah (misalnya Mode Demo untuk hari lain).
  final ValueChanged<int>? onServings;
  final VoidCallback? onSplit;

  /// Null = tidak ada bagian "Catat lagi hari ini".
  final ValueChanged<String>? onRelog;
  final String? relogMealType;
  final VoidCallback? onDelete;

  /// Ubah nama, porsi atau kalori catatan ini. Null = tidak ditawarkan.
  final ValueChanged<FoodEntry>? onEdit;

  const FoodEntrySheet({
    super.key,
    required this.entry,
    required this.dayLabel,
    this.onServings,
    this.onSplit,
    this.onRelog,
    this.relogMealType,
    this.onDelete,
    this.onEdit,
  });

  @override
  State<FoodEntrySheet> createState() => _FoodEntrySheetState();
}

class _FoodEntrySheetState extends State<FoodEntrySheet> {
  late FoodEntry _entry = widget.entry;
  late String _mealType = widget.relogMealType ?? MealType.suggestedFor(DateTime.now());

  void _changeServings(int value) {
    if (value < 1 || value > maxServings) return;
    setState(() => _entry = _entry.withServings(value));
    widget.onServings?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final entry = _entry;
    final portion = servingText(entry.copyWith(servings: 1));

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
                '${formatThousands(entry.calories)} kkal',
                'P${entry.protein} K${entry.carbs} L${entry.fat}',
              ].join(' · '),
              style: theme.textTheme.bodySmall,
            ),
            if (widget.onServings != null) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Jumlah porsi', style: theme.textTheme.labelLarge),
                        Text(
                          '${portion.isEmpty ? '1 porsi' : portion} = '
                          '${formatThousands(entry.caloriesPerServing)} kkal per porsi',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Kurangi porsi',
                    onPressed: entry.servings > 1 ? () => _changeServings(entry.servings - 1) : null,
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${entry.servings}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Tambah porsi',
                    onPressed: entry.servings < maxServings ? () => _changeServings(entry.servings + 1) : null,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              if (entry.servings > 1 && widget.onSplit != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onSplit!();
                    },
                    icon: const Icon(Icons.call_split_rounded, size: 18),
                    label: Text('Pisahkan jadi ${entry.servings} catatan'),
                  ),
                ),
            ],
            if (widget.onRelog != null) ...[
              const SizedBox(height: 14),
              Text('Catat lagi hari ini sebagai', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              MealTypeSelector(
                value: _mealType,
                onChanged: (value) => setState(() => _mealType = value),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onRelog!(_mealType);
                },
                icon: const Icon(Icons.replay_rounded),
                label: const Text('Catat lagi hari ini'),
              ),
            ],
            if (widget.onEdit != null) ...[
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onEdit!(_entry);
                },
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Ubah catatan'),
              ),
            ],
            if (widget.onDelete != null) ...[
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onDelete!();
                },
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

/// Judul dialog hapus: "Hapus Nasi putih ×2 (Makan siang, Hari ini)?"
String deleteTitleFor(FoodEntry entry, {required DateTime today}) {
  final count = entry.servings > 1 ? ' ×${entry.servings}' : '';
  return 'Hapus ${entry.name}$count '
      '(${MealType.byKey(entry.mealType).label}, ${formatDayLabel(entry.time, today: today)})?';
}
