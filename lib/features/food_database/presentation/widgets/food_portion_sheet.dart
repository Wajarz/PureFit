import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_database/presentation/favorites_provider.dart';
import 'package:purefit/features/food_database/presentation/food_providers.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';

/// Hasil pilihan porsi.
class PortionSelection {
  final FoodItem food;
  final double amount;
  final NutritionValues nutrition;
  final String mealType;

  const PortionSelection({
    required this.food,
    required this.amount,
    required this.nutrition,
    required this.mealType,
  });
}

/// Tampilkan sheet porsi dan kembalikan pilihan user (null jika batal).
Future<PortionSelection?> showFoodPortionSheet(
  BuildContext context, {
  required FoodItem food,
  required String mealType,
}) {
  return showModalBottomSheet<PortionSelection>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FoodPortionSheet(food: food, initialMealType: mealType),
  );
}

class FoodPortionSheet extends ConsumerStatefulWidget {
  final FoodItem food;
  final String initialMealType;

  const FoodPortionSheet({super.key, required this.food, required this.initialMealType});

  @override
  ConsumerState<FoodPortionSheet> createState() => _FoodPortionSheetState();
}

enum _Mode { serving, weight }

class _FoodPortionSheetState extends ConsumerState<FoodPortionSheet> {
  late String _mealType = widget.initialMealType;
  _Mode _mode = _Mode.serving;
  double _servings = 1;
  late double _grams = widget.food.servingSize;

  double get _amount =>
      _mode == _Mode.serving ? widget.food.servingSize * _servings : _grams;

  String _fmt(double value) =>
      value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(1);

  void _changeServings(double delta) {
    setState(() => _servings = (_servings + delta).clamp(0.5, 10));
  }

  void _changeGrams(double delta) {
    setState(() => _grams = (_grams + delta).clamp(5, 3000));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final food = widget.food;
    final nutrition = food.nutritionFor(_amount);
    final isFavorite = ref.watch(favoritesProvider).any(
          (e) => FavoritesNotifier.keyOf(e) == FavoritesNotifier.keyOf(food),
        );

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              height: 132,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Icon(foodCategoryIcon(food.category), size: 76, color: scheme.onPrimaryContainer),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(food.name, style: theme.textTheme.headlineMedium)),
                IconButton(
                  tooltip: isFavorite ? 'Hapus dari favorit' : 'Tambah ke favorit',
                  icon: Icon(isFavorite ? Icons.star_rounded : Icons.star_border_rounded),
                  color: isFavorite ? scheme.primary : null,
                  onPressed: () => ref.read(favoritesProvider.notifier).toggle(food),
                ),
                const SizedBox(width: 4),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: Text(
                    formatThousands(nutrition.calories),
                    key: ValueKey(nutrition.calories.round()),
                    style: theme.textTheme.headlineMedium?.copyWith(color: scheme.primary),
                  ),
                ),
              ],
            ),
            Text(
              [
                'kkal · ${_fmt(_amount)} ${food.unit}',
                if (food.brand != null) food.brand!,
                foodSourceLabel(food),
              ].join(' · '),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            MacroTiles(
              values: {
                'protein': _grams1(nutrition.protein),
                'carbs': _grams1(nutrition.carbs),
                'fat': _grams1(nutrition.fat),
              },
            ),
            const SizedBox(height: 18),
            SegmentedButton<_Mode>(
              segments: [
                ButtonSegment(
                  value: _Mode.serving,
                  label: Text(food.servingLabel),
                  icon: const Icon(Icons.restaurant_rounded),
                ),
                ButtonSegment(
                  value: _Mode.weight,
                  label: Text(food.unit == 'ml' ? 'Mililiter' : 'Gram'),
                  icon: const Icon(Icons.scale_rounded),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (selection) => setState(() {
                _mode = selection.first;
                if (_mode == _Mode.weight) _grams = _amount;
              }),
              style: const ButtonStyle(visualDensity: VisualDensity.comfortable),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                IconButton.filledTonal(
                  onPressed: () => _mode == _Mode.serving ? _changeServings(-0.5) : _changeGrams(-10),
                  icon: const Icon(Icons.remove_rounded),
                  tooltip: 'Kurangi',
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        _mode == _Mode.serving ? '${_fmt(_servings)} ×' : '${_fmt(_grams)} ${food.unit}',
                        style: theme.textTheme.headlineSmall,
                      ),
                      Text(
                        _mode == _Mode.serving
                            ? '${food.servingLabel} (${_fmt(food.servingSize)} ${food.unit})'
                            : 'Berat bersih yang dimakan',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  onPressed: () => _mode == _Mode.serving ? _changeServings(0.5) : _changeGrams(10),
                  icon: const Icon(Icons.add_rounded),
                  tooltip: 'Tambah',
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: _mode == _Mode.serving
                  ? [
                      for (final value in const [0.5, 1.0, 1.5, 2.0])
                        ChoiceChip(
                          label: Text(value == 0.5 ? '½' : _fmt(value)),
                          selected: _servings == value,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _servings = value),
                        ),
                    ]
                  : [
                      for (final value in const [50.0, 100.0, 150.0, 200.0, 250.0])
                        ChoiceChip(
                          label: Text('${_fmt(value)} ${food.unit}'),
                          selected: _grams == value,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _grams = value),
                        ),
                    ],
            ),
            const SizedBox(height: 18),
            Text('Waktu makan', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            MealTypeSelector(value: _mealType, onChanged: (v) => setState(() => _mealType = v)),
            const SizedBox(height: 12),
            Text(
              'Nilai gizi adalah perkiraan. Porsi rumahan bisa berbeda.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => Navigator.of(context).pop(
                  PortionSelection(
                    food: food,
                    amount: _amount,
                    nutrition: nutrition,
                    mealType: _mealType,
                  ),
                ),
                icon: const Icon(Icons.add_task_rounded),
                label: Text('Tambahkan · ${formatThousands(nutrition.calories)} kkal'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _grams1(double value) => value.toStringAsFixed(value < 10 ? 1 : 0);
