import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';

/// Data dari input manual.
class ManualFoodInput {
  final String name;
  final int calories;
  final int protein;
  final int carbs;
  final int fat;
  final String mealType;

  /// Berat porsi (gram). Wajib jika [saveToDatabase] true.
  final double? grams;
  final bool saveToDatabase;

  const ManualFoodInput({
    required this.name,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.mealType,
    required this.grams,
    required this.saveToDatabase,
  });

  /// Konversi ke makanan custom (nilai per 100 g).
  FoodItem toCustomFood() {
    final portion = grams ?? 100;
    double per100(int value) =>
        double.parse((value * 100 / portion).toStringAsFixed(1));
    return FoodItem(
      id: '',
      name: name,
      category: FoodCategories.lainnya,
      servingLabel: '1 porsi',
      servingSize: portion,
      caloriesPer100: per100(calories),
      proteinPer100: per100(protein),
      carbsPer100: per100(carbs),
      fatPer100: per100(fat),
      source: 'custom',
    );
  }
}

Future<ManualFoodInput?> showManualFoodSheet(
  BuildContext context, {
  required String mealType,
  String initialName = '',
}) {
  return showModalBottomSheet<ManualFoodInput>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => ManualFoodSheet(initialMealType: mealType, initialName: initialName),
  );
}

class ManualFoodSheet extends StatefulWidget {
  final String initialMealType;
  final String initialName;

  const ManualFoodSheet({super.key, required this.initialMealType, this.initialName = ''});

  @override
  State<ManualFoodSheet> createState() => _ManualFoodSheetState();
}

class _ManualFoodSheetState extends State<ManualFoodSheet> {
  late final _nameController = TextEditingController(text: widget.initialName);
  final _caloriesController = TextEditingController();
  final _proteinController = TextEditingController();
  final _carbsController = TextEditingController();
  final _fatController = TextEditingController();
  final _gramsController = TextEditingController();
  late String _mealType = widget.initialMealType;
  bool _save = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _caloriesController.dispose();
    _proteinController.dispose();
    _carbsController.dispose();
    _fatController.dispose();
    _gramsController.dispose();
    super.dispose();
  }

  int _int(TextEditingController controller) =>
      int.tryParse(controller.text.trim()) ?? 0;

  void _submit() {
    final name = _nameController.text.trim();
    final calories = _int(_caloriesController);
    final grams = double.tryParse(_gramsController.text.trim().replaceAll(',', '.'));

    String? error;
    if (name.isEmpty) {
      error = 'Nama makanan wajib diisi.';
    } else if (name.length > 100) {
      error = 'Nama makanan maksimal 100 karakter.';
    } else if (calories <= 0 || calories > 5000) {
      error = 'Kalori harus antara 1 dan 5000 kkal.';
    } else if (_save && (grams == null || grams <= 0 || grams > 3000)) {
      error = 'Isi berat porsi (gram) untuk menyimpan ke database.';
    } else if (_save && grams != null && calories * 100 / grams > 1000) {
      error = 'Kalori terlalu tinggi untuk berat porsi tersebut. Cek kembali angkanya.';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }

    Navigator.of(context).pop(ManualFoodInput(
      name: name,
      calories: calories,
      protein: _int(_proteinController),
      carbs: _int(_carbsController),
      fat: _int(_fatController),
      mealType: _mealType,
      grams: grams,
      saveToDatabase: _save,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final digits = [FilteringTextInputFormatter.digitsOnly];

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Input manual', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Cocok untuk makanan rumahan atau dari label kemasan.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            MealTypeSelector(value: _mealType, onChanged: (v) => setState(() => _mealType = v)),
            const SizedBox(height: 14),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nama makanan',
                hintText: 'Misal: sayur sop buatan ibu',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _caloriesController,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    decoration: const InputDecoration(labelText: 'Kalori (kkal)'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _gramsController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Berat porsi (g)', hintText: 'Opsional'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _proteinController,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    decoration: const InputDecoration(labelText: 'Protein (g)'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _carbsController,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    decoration: const InputDecoration(labelText: 'Karbo (g)'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _fatController,
                    keyboardType: TextInputType.number,
                    inputFormatters: digits,
                    decoration: const InputDecoration(labelText: 'Lemak (g)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            CheckboxListTile(
              value: _save,
              onChanged: (value) => setState(() => _save = value ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Simpan ke "Makananku"'),
              subtitle: const Text('Supaya bisa dicari lagi lain kali'),
            ),
            if (_error != null) ...[
              Text(_error!, style: TextStyle(color: theme.colorScheme.error, fontSize: 13)),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.save_rounded),
                label: const Text('Simpan catatan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
