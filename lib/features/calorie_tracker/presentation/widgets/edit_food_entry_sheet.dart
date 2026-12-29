import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';

/// Sheet ubah catatan makan; hasilnya [FoodEntry] baru (null jika dibatalkan).
Future<FoodEntry?> showEditFoodEntrySheet(BuildContext context, FoodEntry entry) {
  return showModalBottomSheet<FoodEntry>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => EditFoodEntrySheet(entry: entry),
  );
}

class EditFoodEntrySheet extends StatefulWidget {
  final FoodEntry entry;

  const EditFoodEntrySheet({super.key, required this.entry});

  @override
  State<EditFoodEntrySheet> createState() => _EditFoodEntrySheetState();
}

class _EditFoodEntrySheetState extends State<EditFoodEntrySheet> {
  late final FoodEntry _entry = widget.entry;
  late final bool _byAmount = _entry.amount != null && _entry.amount! > 0;
  late final _amountController = TextEditingController(text: _fmt(_entry.amount ?? 0));
  late final _caloriesController = TextEditingController(text: '${_entry.calories}');
  late final _proteinController = TextEditingController(text: '${_entry.protein}');
  late final _carbsController = TextEditingController(text: '${_entry.carbs}');
  late final _fatController = TextEditingController(text: '${_entry.fat}');
  late String _mealType = _entry.mealType;
  String? _error;

  static String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  @override
  void dispose() {
    _amountController.dispose();
    _caloriesController.dispose();
    _proteinController.dispose();
    _carbsController.dispose();
    _fatController.dispose();
    super.dispose();
  }

  /// Kosong = 0; bukan angka = null. Koma dan titik sama-sama boleh.
  double? _decimal(TextEditingController controller) {
    final text = controller.text.trim();
    if (text.isEmpty) return 0;
    return double.tryParse(text.replaceAll(',', '.'));
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  void _submit() {
    if (_byAmount) {
      final amount = double.tryParse(_amountController.text.trim().replaceAll(',', '.'));
      if (amount == null || amount.isNaN || amount < 1 || amount > 5000) {
        setState(() => _error = 'Porsi harus antara 1 dan 5000.');
        return;
      }
      final factor = amount / _entry.amount!;
      Navigator.of(context).pop(_entry.copyWith(
        calories: (_entry.calories * factor).round(),
        protein: (_entry.protein * factor).round(),
        carbs: (_entry.carbs * factor).round(),
        fat: (_entry.fat * factor).round(),
        mealType: _mealType,
        amount: amount,
      ));
      return;
    }
    final calories = int.tryParse(_caloriesController.text.trim()) ?? 0;
    final protein = _decimal(_proteinController);
    final carbs = _decimal(_carbsController);
    final fat = _decimal(_fatController);
    bool bad(double? v) => v == null || v.isNaN || v < 0 || v > 1000;
    if (calories < 1 || calories > 5000) {
      setState(() => _error = 'Kalori harus antara 1 dan 5000 kkal.');
      return;
    }
    if (bad(protein) || bad(carbs) || bad(fat)) {
      setState(() =>
          _error = 'Protein, karbo dan lemak harus angka 0-1000 g (boleh pakai koma, misal 1,5).');
      return;
    }
    Navigator.of(context).pop(_entry.copyWith(
      calories: calories,
      protein: protein!.round(),
      carbs: carbs!.round(),
      fat: fat!.round(),
      mealType: _mealType,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const decimal = TextInputType.numberWithOptions(decimal: true);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ubah catatan', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(_entry.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
            const SizedBox(height: 14),
            MealTypeSelector(value: _mealType, onChanged: (v) => setState(() => _mealType = v)),
            const SizedBox(height: 14),
            if (_byAmount) ...[
              TextField(
                controller: _amountController,
                keyboardType: decimal,
                onChanged: (_) => _clearError(),
                decoration: InputDecoration(labelText: 'Porsi', suffixText: _entry.unit ?? 'g'),
              ),
              const SizedBox(height: 6),
              Text('Kalori dan gizi ikut menyesuaikan.', style: theme.textTheme.bodySmall),
            ] else ...[
              TextField(
                controller: _caloriesController,
                keyboardType: TextInputType.number,
                onChanged: (_) => _clearError(),
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Kalori', suffixText: 'kkal'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final (label, controller) in [
                    ('Protein', _proteinController),
                    ('Karbo', _carbsController),
                    ('Lemak', _fatController),
                  ]) ...[
                    Expanded(
                      child: TextField(
                        controller: controller,
                        keyboardType: decimal,
                        onChanged: (_) => _clearError(),
                        decoration: InputDecoration(labelText: label, suffixText: 'g'),
                      ),
                    ),
                    if (label != 'Lemak') const SizedBox(width: 8),
                  ],
                ],
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error, fontSize: 13)),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.save_rounded),
                label: const Text('Simpan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
