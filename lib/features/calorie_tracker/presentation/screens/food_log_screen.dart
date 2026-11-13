import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';

class FoodLogScreen extends ConsumerWidget {
  const FoodLogScreen({super.key});

  static const _mealTypes = [
    _MealType('sarapan', 'Sarapan', Icons.wb_sunny_outlined),
    _MealType('makan_siang', 'Makan Siang', Icons.lunch_dining_outlined),
    _MealType('makan_malam', 'Makan Malam', Icons.nightlight_outlined),
    _MealType('camilan', 'Camilan', Icons.apple_outlined),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(trackingProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Catat Makanan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          _DailyIntakeCard(state: state),
          const SizedBox(height: 12),
          _WaterCard(
            waterMl: state.waterMl,
            onAdd: (ml) => ref.read(trackingProvider.notifier).addWater(ml),
          ),
          const SizedBox(height: 18),
          ..._mealTypes.map(
            (meal) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _MealSection(
                meal: meal,
                state: state,
                onAdd: () => _openAddFoodSheet(context, ref, meal.key),
                onDelete: (id) =>
                    ref.read(trackingProvider.notifier).removeFoodLog(id),
              ),
            ),
          ),
          _QuickAddCard(
            onAdd: (food) {
              ref.read(trackingProvider.notifier).addFoodLog(
                    name: food.name,
                    calories: food.calories,
                    mealType: 'camilan',
                    protein: food.protein,
                    carbs: food.carbs,
                    fat: food.fat,
                  );
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('${food.name} ditambahkan ke camilan.')),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'food-log-fab',
        onPressed: () => _openAddFoodSheet(context, ref, 'sarapan'),
        icon: const Icon(Icons.add),
        label: const Text('Tambah Makanan'),
      ),
    );
  }

  void _openAddFoodSheet(
    BuildContext context,
    WidgetRef ref,
    String initialMealType,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return _AddFoodSheet(
          initialMealType: initialMealType,
          onSave: (name, calories, protein, carbs, fat, mealType) {
            ref.read(trackingProvider.notifier).addFoodLog(
                  name: name,
                  calories: calories,
                  mealType: mealType,
                  protein: protein,
                  carbs: carbs,
                  fat: fat,
                );
          },
        );
      },
    );
  }
}

class _MealType {
  final String key;
  final String label;
  final IconData icon;

  const _MealType(this.key, this.label, this.icon);
}

class _DailyIntakeCard extends StatelessWidget {
  final TrackingState state;

  const _DailyIntakeCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final macros = state.macrosConsumed;
    final targets = state.macroTargets;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${state.consumedCalories} / ${state.targetCalories} kcal',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Sisa ${state.remainingCalories} kcal',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: state.calorieProgress,
                minHeight: 10,
                backgroundColor: scheme.primary.withValues(alpha: 0.10),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _MacroPill(
                  label: 'Protein',
                  value: macros['protein'] ?? 0,
                  target: targets['protein'] ?? 0,
                  color: const Color(0xFFE05A5A),
                ),
                _MacroPill(
                  label: 'Karbo',
                  value: macros['carbs'] ?? 0,
                  target: targets['carbs'] ?? 0,
                  color: const Color(0xFFF2A65A),
                ),
                _MacroPill(
                  label: 'Lemak',
                  value: macros['fat'] ?? 0,
                  target: targets['fat'] ?? 0,
                  color: const Color(0xFF4A90E2),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MacroPill extends StatelessWidget {
  final String label;
  final int value;
  final int target;
  final Color color;

  const _MacroPill({
    required this.label,
    required this.value,
    required this.target,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$label $value/$target g',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _WaterCard extends StatelessWidget {
  final int waterMl;
  final ValueChanged<int> onAdd;

  const _WaterCard({required this.waterMl, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final raw = waterMl / 2500;
    final progress = raw < 0 ? 0.0 : (raw > 1 ? 1.0 : raw);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.water_drop_outlined, color: Colors.blue.shade600),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Air Minum',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  '$waterMl / 2500 ml',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: Colors.blue.withValues(alpha: 0.10),
                color: Colors.blue.shade500,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [250, 500, 750].map((ml) {
                return OutlinedButton.icon(
                  onPressed: () => onAdd(ml),
                  icon: const Icon(Icons.add, size: 16),
                  label: Text('$ml ml'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _MealSection extends StatelessWidget {
  final _MealType meal;
  final TrackingState state;
  final VoidCallback onAdd;
  final ValueChanged<String> onDelete;

  const _MealSection({
    required this.meal,
    required this.state,
    required this.onAdd,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = state.entriesForMeal(meal.key);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: scheme.primary.withValues(alpha: 0.10),
                  child: Icon(meal.icon, size: 18, color: scheme.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    meal.label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                Text(
                  '${state.caloriesForMeal(meal.key)} kcal',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                IconButton(
                  onPressed: onAdd,
                  tooltip: 'Tambah ${meal.label}',
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 44, top: 2, bottom: 6),
                child: Text(
                  'Belum ada catatan.',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              ...entries.map(
                (entry) => Padding(
                  padding: const EdgeInsets.only(left: 44, top: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.name,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${entry.calories} kcal · P${entry.protein} K${entry.carbs} L${entry.fat}',
                              style: TextStyle(
                                fontSize: 10,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => onDelete(entry.id),
                        tooltip: 'Hapus',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _QuickFood {
  final String name;
  final int calories;
  final int protein;
  final int carbs;
  final int fat;

  const _QuickFood(
    this.name,
    this.calories,
    this.protein,
    this.carbs,
    this.fat,
  );
}

class _QuickAddCard extends StatelessWidget {
  final ValueChanged<_QuickFood> onAdd;

  const _QuickAddCard({required this.onAdd});

  static const _quickFoods = [
    _QuickFood('Nasi putih', 200, 4, 45, 1),
    _QuickFood('Ayam panggang', 250, 30, 0, 14),
    _QuickFood('Tempe goreng', 150, 10, 8, 9),
    _QuickFood('Sayur bening', 80, 4, 12, 2),
  ];

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Tambah Cepat',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Pilihan umum untuk camilan atau tambahan porsi.',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _quickFoods.map((food) {
                return ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: Text('${food.name} · ${food.calories}'),
                  onPressed: () => onAdd(food),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddFoodSheet extends StatefulWidget {
  final String initialMealType;
  final void Function(
    String name,
    int calories,
    int protein,
    int carbs,
    int fat,
    String mealType,
  ) onSave;

  const _AddFoodSheet({
    required this.initialMealType,
    required this.onSave,
  });

  @override
  State<_AddFoodSheet> createState() => _AddFoodSheetState();
}

class _AddFoodSheetState extends State<_AddFoodSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _caloriesController;
  late final TextEditingController _proteinController;
  late final TextEditingController _carbsController;
  late final TextEditingController _fatController;
  late String _mealType;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _caloriesController = TextEditingController();
    _proteinController = TextEditingController();
    _carbsController = TextEditingController();
    _fatController = TextEditingController();
    _mealType = widget.initialMealType;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _caloriesController.dispose();
    _proteinController.dispose();
    _carbsController.dispose();
    _fatController.dispose();
    super.dispose();
  }

  int _parse(TextEditingController controller) {
    return int.tryParse(controller.text.trim()) ?? 0;
  }

  void _submit() {
    final name = _nameController.text.trim();
    final calories = _parse(_caloriesController);
    if (name.isEmpty) {
      setState(() => _error = 'Nama makanan wajib diisi.');
      return;
    }
    if (calories <= 0) {
      setState(() => _error = 'Kalori harus lebih dari 0.');
      return;
    }
    widget.onSave(
      name,
      calories,
      _parse(_proteinController),
      _parse(_carbsController),
      _parse(_fatController),
      _mealType,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 4,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Tambah Makanan',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: FoodLogScreen._mealTypes.map((meal) {
                return ChoiceChip(
                  label: Text(meal.label),
                  selected: _mealType == meal.key,
                  onSelected: (_) => setState(() => _mealType = meal.key),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nama makanan',
                hintText: 'Misal: nasi goreng',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _caloriesController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Kalori (kcal)',
                hintText: '350',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _proteinController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Protein (g)'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _carbsController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Karbo (g)'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _fatController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Lemak (g)'),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(fontSize: 12, color: scheme.error),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Simpan Makanan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
