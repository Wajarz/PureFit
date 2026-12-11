import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_database/domain/food_estimate.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';

/// Data dari input manual.
class ManualFoodInput {
  final String name;
  final int calories;
  final double protein;
  final double carbs;
  final double fat;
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
    double per100(num value) =>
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
  FoodItem? initialFood,
  List<FoodItem> Function(String query)? suggest,
  ValueChanged<FoodItem>? onUseFood,
  Future<FoodEstimate> Function(String name, double? grams)? estimate,
}) {
  return showModalBottomSheet<ManualFoodInput>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => ManualFoodSheet(
      initialMealType: mealType,
      initialName: initialName,
      initialFood: initialFood,
      suggest: suggest,
      onUseFood: onUseFood,
      estimate: estimate,
    ),
  );
}

class ManualFoodSheet extends StatefulWidget {
  final String initialMealType;
  final String initialName;

  /// Jika diisi: mode ubah makanan "Makananku" (tidak mencatat makan).
  final FoodItem? initialFood;

  /// Makanan PureFit yang cocok dengan nama yang diketik, supaya user cukup pilih porsi.
  final List<FoodItem> Function(String query)? suggest;

  /// Dipanggil saat user memilih saran; sheet lalu ditutup tanpa hasil.
  final ValueChanged<FoodItem>? onUseFood;

  /// Perkiraan kalori dari AI (hanya saat masuk dengan akun).
  final Future<FoodEstimate> Function(String name, double? grams)? estimate;

  const ManualFoodSheet({
    super.key,
    required this.initialMealType,
    this.initialName = '',
    this.initialFood,
    this.suggest,
    this.onUseFood,
    this.estimate,
  });

  @override
  State<ManualFoodSheet> createState() => _ManualFoodSheetState();
}

class _ManualFoodSheetState extends State<ManualFoodSheet> {
  late final _nameController =
      TextEditingController(text: widget.initialFood?.name ?? widget.initialName);
  late final _caloriesController = TextEditingController(
      text: _food == null ? '' : '${_food!.perServing.calories.round()}');
  late final _proteinController = TextEditingController(text: _macroText(_food?.perServing.protein));
  late final _carbsController = TextEditingController(text: _macroText(_food?.perServing.carbs));
  late final _fatController = TextEditingController(text: _macroText(_food?.perServing.fat));
  late final _gramsController = TextEditingController(
      text: _food == null ? '' : _macroText(_food!.servingSize));
  late String _mealType = widget.initialMealType;
  late bool _save = _food != null;
  String? _error;
  bool _estimating = false;
  String? _estimateNote;

  FoodItem? get _food => widget.initialFood;
  bool get _editing => _food != null;

  /// 1 desimal, tanpa ".0" di belakang.
  static String _macroText(double? value) {
    if (value == null) return '';
    final text = value.toStringAsFixed(1);
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }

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

  /// Kosong = 0; bukan angka = null. Koma dan titik sama-sama boleh.
  double? _macro(TextEditingController controller) {
    final text = controller.text.trim();
    if (text.isEmpty) return 0;
    return double.tryParse(text.replaceAll(',', '.'));
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _estimate() async {
    final name = _nameController.text.trim();
    final grams = double.tryParse(_gramsController.text.trim().replaceAll(',', '.'));
    setState(() {
      _estimating = true;
      _error = null;
      _estimateNote = null;
    });
    try {
      final e = await widget.estimate!(name, grams != null && grams > 0 ? grams : null);
      if (!mounted) return;
      setState(() {
        _caloriesController.text = '${e.calories}';
        _gramsController.text = _macroText(e.grams);
        _proteinController.text = _macroText(e.protein);
        _carbsController.text = _macroText(e.carbs);
        _fatController.text = _macroText(e.fat);
        _estimateNote = 'Perkiraan AI untuk ${e.portionLabel} (${_macroText(e.grams)} g). '
            'Ubah angkanya kalau porsimu berbeda.';
      });
    } on FoodEstimateException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _estimating = false);
    }
  }

  void _submit() {
    final name = _nameController.text.trim();
    final calories = _int(_caloriesController);
    final grams = double.tryParse(_gramsController.text.trim().replaceAll(',', '.'));
    final protein = _macro(_proteinController);
    final carbs = _macro(_carbsController);
    final fat = _macro(_fatController);
    bool badMacro(double? v) => v == null || v.isNaN || v < 0 || v > 1000;

    String? error;
    if (name.isEmpty) {
      error = 'Nama makanan wajib diisi.';
    } else if (name.length > 100) {
      error = 'Nama makanan maksimal 100 karakter.';
    } else if (calories <= 0 || calories > 5000) {
      error = 'Kalori harus antara 1 dan 5000 kkal.';
    } else if (badMacro(protein) || badMacro(carbs) || badMacro(fat)) {
      error = 'Protein, karbo dan lemak harus angka 0-1000 g (boleh pakai koma, misal 1,5).';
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
      protein: protein!,
      carbs: carbs!,
      fat: fat!,
      mealType: _mealType,
      grams: grams,
      saveToDatabase: _save,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final digits = [FilteringTextInputFormatter.digitsOnly];
    const decimal = TextInputType.numberWithOptions(decimal: true);
    final query = _nameController.text.trim();
    final matches = _editing || widget.suggest == null || widget.onUseFood == null || query.length < 2
        ? const <FoodItem>[]
        : widget.suggest!(query).take(3).toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_editing ? 'Ubah makanan' : 'Input manual', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              _editing
                  ? 'Catatan makan yang sudah ada tidak ikut berubah.'
                  : 'Ketik nama makanannya. Kalau ada di PureFit, tinggal pilih porsinya.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            if (!_editing) ...[
              MealTypeSelector(value: _mealType, onChanged: (v) => setState(() => _mealType = v)),
              const SizedBox(height: 14),
            ],
            TextField(
              controller: _nameController,
              // Rebuild juga untuk memperbarui saran makanan.
              onChanged: (_) => setState(() {
                _error = null;
                _estimateNote = null;
              }),
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nama makanan',
                hintText: 'Misal: sayur sop buatan ibu',
              ),
            ),
            if (matches.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Ada di PureFit, kalorinya dihitung otomatis:', style: theme.textTheme.labelLarge),
              for (final food in matches)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: const Icon(Icons.restaurant_rounded),
                  title: Text(food.name),
                  subtitle: Text(food.servingDescription),
                  trailing: Text('${food.perServing.calories.round()} kkal'),
                  onTap: () {
                    widget.onUseFood!(food);
                    Navigator.of(context).pop();
                  },
                ),
              const SizedBox(height: 4),
              Text(
                widget.estimate == null
                    ? 'Tidak ada yang cocok? Isi kalorinya dari label kemasan:'
                    : 'Tidak ada yang cocok? Hitung dengan AI, atau isi dari label kemasan:',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (!_editing && widget.estimate != null && query.length >= 2) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _estimating ? null : _estimate,
                icon: _estimating
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text(_estimating ? 'AI sedang menghitung…' : 'Hitung kalori dengan AI'),
              ),
              if (_estimateNote != null) ...[
                const SizedBox(height: 6),
                Text(_estimateNote!, style: theme.textTheme.bodySmall),
              ],
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _caloriesController,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => _clearError(),
                    inputFormatters: digits,
                    decoration: const InputDecoration(labelText: 'Kalori (kkal)'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _gramsController,
                    onChanged: (_) => _clearError(),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Berat porsi (g)', hintText: 'Opsional'),
                  ),
                ),
              ],
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 4),
              initiallyExpanded: _editing,
              title: Text('Protein, karbo, lemak (opsional)', style: theme.textTheme.bodyMedium),
              children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _proteinController,
                    keyboardType: decimal,
                    onChanged: (_) => _clearError(),
                    decoration: const InputDecoration(labelText: 'Protein', suffixText: 'g'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _carbsController,
                    keyboardType: decimal,
                    onChanged: (_) => _clearError(),
                    decoration: const InputDecoration(labelText: 'Karbo', suffixText: 'g'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _fatController,
                    keyboardType: decimal,
                    onChanged: (_) => _clearError(),
                    decoration: const InputDecoration(labelText: 'Lemak', suffixText: 'g'),
                  ),
                ),
              ],
            ),
              ],
            ),
            if (!_editing)
              CheckboxListTile(
                value: _save,
                onChanged: (value) => setState(() {
                  _save = value ?? false;
                  _error = null;
                }),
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
                label: Text(_editing ? 'Simpan' : 'Simpan catatan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
